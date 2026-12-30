--!strict
local Profile = require("../src/server/Domain/Profile")
local Store = require("../src/server/Domain/ProfileStore")
local Codec = require("../src/server/Domain/OwnWorkshopCodec")
local Recovery = require("../src/server/Domain/ProfileRecovery")

local history = assert(
	Codec.history({
		{
			quoteId = "test-quote",
			catalogId = "test-shop",
			templateId = "test-room",
			templateVersion = 1,
			dollars = 1,
		},
	}, {}),
	"No production terms; synthetic test registry failed"
)
local function fixture(): Profile.Profile
	local p = Profile.new(311)
	p.schemaVersion = 29
	p.onboarding = { step = "DONE", completed = true }
	p.ownWorkshop = {
		deed = {
			ownerUserId = 311,
			operationId = "personal-workshop:311",
			requestId = "test",
			quoteId = "test-quote",
			catalogId = "test-shop",
			templateId = "test-room",
			templateVersion = 1,
			paidDollars = 1,
			acquiredAt = 100,
		},
		revision = 0,
		placements = {},
	}
	return p
end
local function old(): Profile.Profile
	local p = Profile.new(311)
	p.schemaVersion = 27
	return p
end
type Envelope = {
	recordVersion: number,
	profile: Profile.Profile,
	fence: number,
	leaseOwner: string,
	leaseUntil: number,
	commitId: string,
}
local function record(p: Profile.Profile, token: string, expiry: number, commit: string): Envelope
	return {
		recordVersion = 1,
		profile = p,
		fence = 2,
		leaseOwner = token,
		leaseUntil = expiry,
		commitId = commit,
	}
end
local now = 1000
local function time(): number
	return now
end
local function memory(initial: Envelope?)
	local persisted: unknown = initial
	local calls, commits = 0, 0
	local lost, forged = false, false
	local adapter: Store.Adapter = {
		update = function(key, transform)
			assert(key == "player:311", "Unexpected persistence key")
			calls += 1
			local result = transform(persisted)
			if result ~= nil then
				persisted = result
				commits += 1
			end
			if lost then
				lost = false
				return false, nil
			end
			if forged and result ~= nil then
				forged = false
				local resultRecord = result :: Envelope
				local changed = table.clone(resultRecord)
				changed.profile = fixture()
				changed.profile.revision = resultRecord.profile.revision
				return true, changed
			end
			return true, result
		end,
	}
	return {
		adapter = adapter,
		read = function(): Envelope?
			return persisted :: Envelope?
		end,
		replace = function(value: Envelope)
			persisted = value
		end,
		counts = function(): (number, number)
			return calls, commits
		end,
		loseNext = function()
			lost = true
		end,
		forgeNext = function()
			forged = true
		end,
	}
end
assert(
	Profile.decode(fixture(), 311, history),
	"The fenced format must actually be readable with trusted history"
)
assert(
	Profile.MAX_WRITABLE_SCHEMA_VERSION == 28 and Profile.OWN_WORKSHOP_SCHEMA_VERSION == 29,
	"Readability cannot imply write capability"
)
for _, test in
	{
		{ token = "", expiry = 0, receipt = "previous" },
		{ token = "other", expiry = 1050, receipt = "previous" },
		{ token = "other", expiry = 900, receipt = "previous" },
		{ token = "same", expiry = 1050, receipt = "same:1" },
		{ token = "same", expiry = 900, receipt = "same:1" },
	}
do
	local preset = record(fixture(), test.token, test.expiry, test.receipt)
	local m = memory(preset)
	local session = Store.new(m.adapter, 311, "same", time, 60, history)
	local loaded, why = session.load()
	assert(
		not loaded and why == "UnsupportedWritableVersion" and session.status() == "Blocked",
		"A valid v29 record acquired a gameplay lease"
	)
	assert(
		not session.read() and not Recovery.action(session.status(), why, nil),
		"Readable v29 reached gameplay or an automatic retry"
	)
	local called = false
	assert(not session.transact(function()
		called = true
		return true
	end) and not called, "A mutation ran after the newer record was blocked")
	assert(
		not session.renew() and not session.close() and not session.retry(),
		"Lease-only or recovery request accepted a fenced record"
	)
	local _, commits = m.counts()
	assert(
		commits == 0
			and m.read() == preset
			and preset.profile.schemaVersion == 29
			and preset.leaseOwner == test.token
			and preset.leaseUntil == test.expiry
			and preset.commitId == test.receipt
			and preset.fence == 2,
		"Read-only load changed the record or lease"
	)
end
do
	local original = record(fixture(), "", 0, "last")
	local m = memory(original)
	local noHistory = Store.new(m.adapter, 311, "same", time, 60)
	assert(
		not noHistory.load() and m.read() == original,
		"Production reader without terms overwrote nonnil newer record"
	)
	local _, commits = m.counts()
	assert(commits == 0, "No-history reader must not write")
end

do
	local m = memory(record(old(), "", 0, "last"))
	local s = Store.new(m.adapter, 311, "normal", time, 60, history)
	assert(s.load(), "Old v27 lease failed")
	local calls, commits = m.counts()
	local before = m.read()
	local accepted, why = s.transact(function(candidate)
		local v29 = fixture()
		candidate.schemaVersion = v29.schemaVersion
		candidate.onboarding = v29.onboarding
		candidate.ownWorkshop = v29.ownWorkshop
		assert(
			Profile.decode(candidate, 311, history),
			"Mutation fixture should be a valid v29 record"
		)
		return true
	end)
	local afterCalls, afterCommits = m.counts()
	assert(
		not accepted
			and why == "UnsupportedWritableVersion"
			and calls == afterCalls
			and commits == afterCommits
			and m.read() == before
			and s.status() == "Ready",
		"Candidate upgrade reached a storage call or invalidated old gameplay"
	)
	assert(not s.transact(function(p)
		(p :: any).schemaVersion = "bad"
		return true
	end), "Malformed version must be rejected, not written")
	assert(
		s.transact(function(p)
			p.wallet.dollars = 5
			return true
		end),
		"Ordinary old writes must remain available"
	)
	assert(s.renew() and s.close(), "Ordinary old lease operations were broken")
	local reopened = Store.new(m.adapter, 311, "other", time, 60)
	assert(
		reopened.load() and assert(reopened.read(), "Reopen failed").wallet.dollars == 5,
		"Old data was lost"
	)
	assert(
		assert(reopened.read(), "Old session missing").schemaVersion == 27
			and not assert(reopened.read(), "Old session missing").ownWorkshop,
		"Ordinary play introduced new schema"
	)
end

for _, kind in { "renew", "close", "commit" } do
	local m = memory(record(old(), "", 0, "last"))
	local s = Store.new(m.adapter, 311, "normal", time, 60, history)
	assert(s.load(), "Old v27 lease did not open")
	local current = assert(m.read(), "Old record missing")
	local replacement = table.clone(current)
	replacement.profile = fixture()
	replacement.profile.revision = current.profile.revision
	m.replace(replacement)
	local _, before = m.counts()
	local accepted, why
	if kind == "renew" then
		accepted, why = s.renew()
	elseif kind == "close" then
		accepted, why = s.close()
	else
		accepted, why = s.transact(function(p)
			p.wallet.dollars += 1
			return true
		end)
	end
	local _, after = m.counts()
	assert(
		not accepted
			and why == "UnsupportedWritableVersion"
			and s.status() == "Lost"
			and not s.read(),
		"Externally replaced valid v29 passed " .. kind
	)
	assert(
		before == after
			and m.read() == replacement
			and replacement.profile.schemaVersion == 29
			and replacement.commitId == current.commitId
			and replacement.leaseOwner == current.leaseOwner
			and replacement.leaseUntil == current.leaseUntil,
		"Stale old session overwrote newer raw data"
	)
end

do
	local m = memory(record(old(), "", 0, "last"))
	local s = Store.new(m.adapter, 311, "normal", time, 60, history)
	assert(s.load(), "Old session load failed")
	m.loseNext()
	assert(not s.transact(function(p)
		p.wallet.dollars = 7
		return true
	end) and s.status() == "Uncertain", "Expected old commit acknowledgement loss")
	local committed = assert(m.read(), "Original old transaction must have committed")
	local replacement = table.clone(committed)
	replacement.profile = fixture()
	replacement.profile.revision = committed.profile.revision
	m.replace(replacement)
	local _, before = m.counts()
	local ok, why = s.retry()
	local _, after = m.counts()
	assert(
		not ok and why == "UnsupportedWritableVersion" and s.status() == "Lost" and not s.read(),
		"Same commitId retry acknowledged v29"
	)
	assert(
		before == after and m.read() == replacement and replacement.commitId == committed.commitId,
		"Retry overwrote externally installed v29"
	)
end

do
	local m = memory(record(old(), "", 0, "last"))
	local s = Store.new(m.adapter, 311, "normal", time, 60, history)
	m.loseNext()
	assert(not s.load() and s.status() == "Uncertain", "Expected old load write response loss")
	local committed = assert(m.read(), "Old acquisition missing")
	local replacement = table.clone(committed)
	replacement.profile = fixture()
	m.replace(replacement)
	local _, before = m.counts()
	local ok, why = s.retry()
	local _, after = m.counts()
	assert(
		not ok and why == "UnsupportedWritableVersion" and s.status() == "Blocked" and not s.read(),
		"Same-token load recovery acknowledged valid v29"
	)
	assert(before == after and m.read() == replacement, "Same-token recovery rewrote newer record")
end

for _, kind in { "load", "commit", "renew", "close" } do
	local m = memory(record(old(), "", 0, "last"))
	local s = Store.new(m.adapter, 311, "normal", time, 60, history)
	if kind ~= "load" then
		assert(s.load(), "Prior old session failed")
	end
	m.forgeNext()
	local ok, why
	if kind == "load" then
		ok, why = s.load()
	elseif kind == "commit" then
		ok, why = s.transact(function(p)
			p.wallet.dollars = 3
			return true
		end)
	elseif kind == "renew" then
		ok, why = s.renew()
	else
		ok, why = s.close()
	end
	assert(
		not ok and why == "InvalidAcknowledgement" and s.status() == "Lost" and not s.read(),
		"Unexpected valid v29 acknowledgement caused Ready/Closed in " .. kind
	)
	assert(
		assert(m.read(), "Actual old storage result missing").profile.schemaVersion == 27,
		"Fixture forged ack should not alter actually persisted old record"
	)
end
print(
	"PASS v29 write fence: current, same-token and late/retry raw versions, candidate and all acknowledgements; old session still works"
)
