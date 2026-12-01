--!strict
local Team = require("../src/server/Domain/TeamProject")
local Journal = require("../src/server/Domain/TeamStore")
local Profile = require("../src/server/Domain/Profile")
local Store = require("../src/server/Domain/ProfileStore")
local Economy = require("../src/server/Domain/Economy")
local Gifts = require("../src/server/Domain/Gifts")

local data: { [string]: unknown } = {}
local time = 100
local failure = false
local function now(): number
	return time
end
local backend: Store.Adapter = {
	update = function(key, transform)
		local saved = transform(data[key])
		if saved ~= nil then
			data[key] = saved
		end
		if failure then
			failure = false
			return false, "Lost response"
		end
		return true, saved
	end,
}
local origin, id = string.rep("a", 32), string.rep("b", 32)
local first, second, third = string.rep("c", 32), string.rep("d", 32), string.rep("e", 32)
local function command(f: (Team.Project) -> boolean): Team.Project
	local project = Journal.update(backend, id, function(record)
		if record and f(record) then
			return record
		end
		return nil
	end)
	return assert(project, "Team was not readable")
end
local open = Journal.update(backend, id, function(old)
	return if old then nil else Team.new(origin, 1, first, now())
end)
assert(open and open.phase == "Lobby" and open.leader == 1, "Team did not start in lobby")
local project = command(function(p)
	assert(not Team.start(p, 2, Team.template), "Non-leader started the contract")
	assert(Team.join(p, 2, second) and Team.join(p, 3, third), "Invitees could not join")
	assert(not Team.join(p, 2, second), "Replayed invitation duplicated member")
	return Team.start(p, 1, Team.template)
end)
assert(
	project.phase == "Work" and project.seed and #project.members == 3,
	"Missing saved contract conditions"
)
project = command(function(p)
	assert(
		not Team.finish(p, 1) and not Team.claim(p, 4, "Assembly"),
		"Early submit or stranger claim"
	)
	assert(
		Team.claim(p, 1, "Assembly") and Team.claim(p, 2, "Lamp"),
		"Independent tasks could not progress together"
	)
	assert(not Team.claim(p, 3, "Lamp"), "Claimed station was stolen")
	assert(not Team.advance(p, 1, "Assembly", 1, "kitHammer"), "Wrong action counted")
	assert(
		not Team.advance(p, 3, "Assembly", 1, "kitUnpack"),
		"Idle member advanced another station"
	)
	return Team.advance(p, 1, "Assembly", 1, "kitUnpack")
end)
assert(project.assembly.step == 2 and project.members[1].units == 1, "First assembly unit was lost")
failure = true
local uncertain, known = Journal.update(backend, id, function(p)
	if p and Team.advance(p, 2, "Lamp", 1, "lampInspect") then
		return p
	end
	return nil
end)
assert(not known and not uncertain, "Unconfirmed journal commit changed the view")
project = command(function(p)
	assert(not Team.advance(p, 2, "Lamp", 1, "lampInspect"), "Lost reply counted station twice")
	return Team.presence(p, { [2] = true, [3] = true })
end)
assert(
	project.leader == 2 and project.assembly.worker == nil and project.lamp.worker == 2,
	"Leader handoff did not free the disconnected worker"
)
assert(
	project.members[1].units == 1 and project.members[2].units == 1,
	"Handoff removed confirmed contribution"
)
project = command(function(p)
	return Team.presence(p, {})
end)
assert(
	project.phase == "Paused" and project.leader == nil and project.lamp.worker == nil,
	"Empty team did not pause"
)
project = command(function(p)
	assert(Team.presence(p, { [2] = true, [3] = true }), "Returning teammate could not resume")
	assert(
		Team.claim(p, 2, "Lamp") and Team.claim(p, 3, "Assembly"),
		"Saved work could not be reclaimed"
	)
	assert(
		not Team.presence(p, { [1] = true, [2] = true, [3] = true }),
		"Returning founder displaced active leader"
	)
	return true
end)
while project.lamp.step < Team.lampEnd or project.assembly.step < Team.assemblyEnd do
	project = command(function(p)
		local action, other = Team.actions(p, "Lamp")
		if action then
			local step = p.lamp.step
			local advanced = Team.advance(p, 2, "Lamp", step, action)
			if not advanced then
				assert(
					other and Team.advance(p, 2, "Lamp", step, other),
					"Lamp scenario cannot reach two brightness tests"
				)
			end
		end
		local assembly = Team.actions(p, "Assembly")
		if assembly then
			assert(
				Team.advance(p, 3, "Assembly", p.assembly.step, assembly),
				"Assembly scenario could not finish"
			)
		end
		return true
	end)
end
assert(
	Team.ready(project) and not Team.payout(project, 1, first),
	"Incomplete handover awarded a share"
)
project = command(function(p)
	assert(not Team.finish(p, 1), "Former leader handed over the project")
	return Team.finish(p, 2)
end)
assert(
	project.phase == "Completed"
		and not Team.finish(project, 2)
		and not Team.payout(project, 1, third),
	"Handover replay or borrowed ticket accepted"
)
assert(
	Team.payout(project, 1, first) == 1
		and Team.payout(project, 2, second) == 5
		and Team.payout(project, 3, third) == 14,
	"Persisted contributions do not match actions"
)

local sender = Store.new(backend, 1, "original", now, 300)
assert(sender.load(), "Departed contributor profile did not load")
assert(
	sender.transact(function(p)
		p.onboarding = { step = "DONE", completed = true }
		p.wallet.dollars = 200
		assert(Profile.setRoomAccess(p, "Friends"), "Visits fixture could not save")
		assert(
			Gifts.reserve(p, 1, string.rep("f", 32), 3, "side-table-v1", now()),
			"Gift fixture could not save"
		)
		return Profile.joinTeam(
			p,
			1,
			{ id = id, origin = origin, ticket = first, at = time, starter = true }
		)
	end),
	"Team link could not be saved with earlier features"
)
assert(sender.close(), "Departed contributor session could not release")
local returned = Store.new(backend, 1, "returning", now, 300)
assert(returned.load(), "Returning contributor profile did not load")
failure = true
assert(not returned.transact(function(p)
	return Economy.settleTeam(p, id, first, 1, now())
end), "Lost payout response became success")
assert(returned.retry(), "Payout could not be recovered")
assert(not returned.transact(function(p)
	return Economy.settleTeam(p, id, first, 1, now())
end), "Repeated claim paid again")
local paid = assert(returned.read(), "Final profile missing")
assert(
	paid.wallet.dollars == 92 and paid.progression.xp == 2 and paid.progression.paintingXP == 0,
	"Incorrect contribution payout"
)
assert(
	paid.teamReceipt and paid.teamReceipt.operationId == "team:" .. id and paid.team == nil,
	"Profile lost settlement evidence"
)
assert(paid.housing.access == "Friends" and paid.giftOutgoing, "Older features lost data at v24")
assert(
	Gifts.settleSender(paid, string.rep("f", 32), "Refund"),
	"Old gift could not refund after team credit"
)
assert(
	Gifts.reserve(paid, 2, string.rep("a", 32), 3, "side-table-v1", now())
		and Profile.decode(paid, 1),
	"New gift downgraded schema"
)
local expired = Team.new(origin, 7, first, now())
assert(
	not Team.expire(expired, expired.expires - 1) and Team.expire(expired, expired.expires),
	"Expiry boundary incorrect"
)
assert(
	not Team.presence(expired, { [7] = true }) and not Team.payout(expired, 7, first),
	"Expired team revived or paid"
)
print(
	"PASS team project: parallel stages, server actions, handoff/pause, durable shares and exact payout"
)
