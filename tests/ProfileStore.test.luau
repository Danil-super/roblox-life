--!strict
local Profile = require("../src/server/Domain/Profile")
local Store = require("../src/server/Domain/ProfileStore")
local Economy = require("../src/server/Domain/Economy")
local Furniture = require("../src/server/Domain/Furniture")
local passed = 0
local function test(name: string, run: () -> ()): ()
	run()
	passed += 1
	print("PASS", name)
end

local function fixture()
	local now = 100
	local data: { [string]: unknown } = {}
	local failBefore, failAfter = false, false
	local adapter: Store.Adapter = {
		update = function(key: string, transform: (unknown) -> unknown): (boolean, unknown)
			if failBefore then
				return false, "Transport"
			end
			local result = transform(data[key])
			if result ~= nil then
				data[key] = result
			end
			if failAfter then
				return false, "UnknownWriteOutcome"
			end
			return true, result
		end,
	}
	return {
		new = function(token: string, userId: number?)
			return Store.new(adapter, userId or 1, token, function(): number
				return now
			end, 60)
		end,
		advance = function(seconds: number): ()
			now += seconds
		end,
		before = function(value: boolean): ()
			failBefore = value
		end,
		after = function(value: boolean): ()
			failAfter = value
		end,
		data = data,
	}
end

test("load atomically creates and exclusively locks a fresh profile", function()
	local f = fixture()
	local first, second = f.new("server-a"), f.new("server-b")
	assert(first.load(), "First load must acquire a lease")
	local profile = first.read()
	assert(profile ~= nil and profile.wallet.dollars == 0, "New wallet must be empty")
	assert(not second.load(), "A live foreign lease must block another server")
	assert(second.read() == nil, "Blocked load must expose no editable default")
	profile.wallet.dollars = 999
	assert(
		(first.read() :: Profile.Profile).wallet.dollars == 0,
		"Reads must return isolated copies"
	)
end)

test("starter choice survives an unknown write, other rewards and reconnect", function()
	for _, kind in { "Scooter", "Bike" } do
		local f = fixture()
		local session = f.new("first")
		assert(session.load(), "Fresh profile could not load")
		local legacy = Profile.new(1)
		assert(
			Economy.completeMove(legacy, 1, 100) and Profile.copy(legacy).starterVehicle == nil,
			"Legacy profile lost its free choice"
		)
		assert(not Profile.chooseVehicle(legacy, "Van"), "Rental registered as starter vehicle")
		f.after(true)
		assert(not session.transact(function(p)
			return Profile.chooseVehicle(p, kind)
		end) and not session.read(), "Unknown write must hide unconfirmed gift")
		f.after(false)
		assert(session.retry(), "Retry failed")
		local confirmed = session.read()
		assert(
			confirmed
				and confirmed.starterVehicle == kind
				and confirmed.wallet.dollars == 0
				and confirmed.progression.xp == 0,
			"Free selection changed balance or profession"
		)
		assert(
			not Profile.chooseVehicle(confirmed, if kind == "Bike" then "Scooter" else "Bike"),
			"Second choice replaced gift"
		)
		assert(
			session.transact(function(p)
				return Economy.completeMove(p, 1, 101)
			end),
			"Move failed after initial choice"
		)
		assert(session.close(), "Release failed")
		local nextSession = f.new("next")
		assert(nextSession.load(), "Reconnect failed")
		local reopened = nextSession.read()
		assert(
			reopened
				and reopened.schemaVersion == 10
				and reopened.starterVehicle == kind
				and reopened.movesCompleted == 1
				and reopened.wallet.dollars == 120,
			"Move downgraded choice or granted twice"
		)
		local bad = table.clone(reopened)
		bad.starterVehicle = nil
		assert(not Profile.decode(bad, 1), "Missing gift accepted")
	end
end)

test("reading nook remembers delivery across uncertain writes and new servers", function()
	local f = fixture()
	local session = f.new("site-a")
	assert(session.load(), "Missing fresh profile")
	assert(not session.transact(function(p)
		return Profile.advanceRenovation(p, "Materials")
	end), "Project before onboarding")
	assert(
		session.transact(function(p)
			p.onboarding = { completed = true, step = "DONE" }
			return true
		end),
		"Fixture setup failed"
	)
	assert(not session.transact(function(p)
		return Profile.advanceRenovation(p, "Delivered")
	end), "Skipped brief")
	for i, stage in { "Materials", "Delivered" } do
		local function change(p: Profile.Profile): boolean
			return Profile.advanceRenovation(
				p,
				if stage == "Materials" then "Materials" else "Delivered"
			)
		end
		f.after(true)
		assert(
			not session.transact(change) and session.read() == nil,
			"Unknown response treated as success"
		)
		f.after(false)
		assert(session.retry() and session.close(), "Could not reconcile checkpoint")
		session = f.new("site-" .. tostring(i))
		assert(session.load(), "Missing reopened profile")
		local saved = session.read()
		assert(
			saved
				and saved.renovationStage == stage
				and saved.wallet.dollars == 0
				and saved.progression.xp == 0
				and saved.schemaVersion == 11,
			"Checkpoint or money changed"
		)
		assert(not session.transact(change), "Replay advanced checkpoint")
		if i == 1 then
			assert(
				session.transact(function(p)
					return Profile.chooseVehicle(p, "Bike")
				end),
				"Choice after brief failed"
			)
		else
			assert(saved.starterVehicle == "Bike", "Starter choice lost")
			assert(not Profile.advanceRenovation(saved, "Materials"), "Delivered project restarted")
		end
	end
end)

test("load failures stay closed and retry the same acquisition", function()
	local f = fixture()
	local session = f.new("server-a")
	f.before(true)
	assert(not session.load() and session.read() == nil, "Failed load must not produce a default")
	f.before(false)
	assert(session.retry(), "A safe retry must finish acquisition")
	assert(session.read() ~= nil, "Confirmed load must unlock gameplay")
end)

test("ambiguous acquisition is recovered with the original token", function()
	local f = fixture()
	f.after(true)
	local session = f.new("server-a")
	assert(
		not session.load() and session.read() == nil,
		"Unacknowledged acquisition must remain blocked"
	)
	f.after(false)
	assert(session.retry(), "Already committed acquisition must be recognized")
	assert(not f.new("server-b").load(), "Recovered lock must still be exclusive")
end)

test("a postponed load stops acquiring once its player leaves", function()
	local f = fixture()
	local a = f.new("leaving")
	local present = true
	f.before(true)
	assert(not a.load(function(): boolean
		return present
	end), "Fixture did not interrupt the acquisition")
	present = false
	f.before(false)
	local loaded, reason = a.retry()
	assert(
		not loaded and reason == "Cancelled" and a.status() == "Closed",
		"Departed load acquired a lease"
	)
	assert(a.read() == nil and f.data["player:1"] == nil, "Departed load created a profile")
	assert(f.new("rejoin").load(), "A fresh session was blocked by the departed player")
end)

test("a departed load can confirm and release its already acquired lease", function()
	local f = fixture()
	local a = f.new("leaving")
	local present = true
	f.after(true)
	assert(not a.load(function(): boolean
		return present
	end), "Fixture did not lose the acquisition reply")
	present = false
	f.after(false)
	assert(a.retry(), "Departed load could not recover the committed lease")
	assert(a.close(), "Recovered lease could not be released")
	assert(f.new("rejoin").load(), "Rejoin should not wait for lease expiry")
end)

test("expired owners cannot write even after the new owner releases", function()
	local f = fixture()
	local first, second = f.new("server-a"), f.new("server-b")
	assert(first.load(), "First acquisition failed")
	f.advance(61)
	assert(second.load(), "Expired lease must permit a new owner")
	assert(second.close(), "New owner must release successfully")
	assert(not first.transact(function(p: Profile.Profile): boolean
		p.wallet.dollars = 999
		return true
	end), "Stale owner must not regain a released lease")
	assert(first.read() == nil, "Stale session must become unusable")
end)

test("successful mutations persist before becoming visible and survive reopen", function()
	local f = fixture()
	local session = f.new("server-a")
	assert(session.load(), "Load failed")
	assert(
		session.transact(function(p: Profile.Profile): boolean
			p.wallet.dollars = 250
			return true
		end),
		"Commit failed"
	)
	assert((session.read() :: Profile.Profile).wallet.dollars == 250, "Confirmed mutation missing")
	assert(session.close(), "Release failed")
	local nextSession = f.new("server-b")
	assert(nextSession.load(), "Next session must acquire released profile")
	assert(
		(nextSession.read() :: Profile.Profile).wallet.dollars == 250,
		"Saved balance must survive session handoff"
	)
end)

test("unknown commit outcome freezes writes and retries the same snapshot once", function()
	local f = fixture()
	local session = f.new("server-a")
	assert(session.load(), "Load failed")
	local calls = 0
	f.after(true)
	assert(not session.transact(function(p: Profile.Profile): boolean
		calls += 1
		p.wallet.dollars += 250
		return true
	end), "Unknown result must not be acknowledged")
	assert(session.read() == nil, "Uncertain profile must not be editable")
	assert(not session.transact(function(): boolean
		error("New mutation ran while uncertain")
	end), "Later mutation must wait for resolution")
	f.after(false)
	assert(session.retry(), "Retry must acknowledge committed snapshot")
	assert(
		calls == 1 and (session.read() :: Profile.Profile).wallet.dollars == 250,
		"Retry must neither rerun mutation nor double reward"
	)
end)

test("pre-commit failure cannot publish the speculative profile", function()
	local f = fixture()
	local session = f.new("server-a")
	assert(session.load(), "Load failed")
	f.before(true)
	assert(not session.transact(function(p: Profile.Profile): boolean
		p.wallet.dollars = 250
		return true
	end), "Failed write must be uncertain")
	f.before(false)
	assert(session.retry(), "Retry must write the original pending profile")
	assert((session.read() :: Profile.Profile).wallet.dollars == 250, "Pending result lost")
end)

test("renew keeps ownership while expired sessions stop exposing data", function()
	local f = fixture()
	local session = f.new("server-a")
	assert(session.load(), "Load failed")
	f.advance(45)
	assert(session.renew(), "Heartbeat must renew lease")
	f.advance(30)
	assert(not f.new("server-b").load(), "Renewed lease must still block competitors")
	f.advance(31)
	assert(session.read() == nil, "Expired local lease must block gameplay")
	assert(not session.renew(), "Expired owner must not resurrect itself")
end)

test("corrupt records and rejected mutations never overwrite stored data", function()
	local f = fixture()
	f.data["player:1"] = { recordVersion = 999 }
	local session = f.new("server-a")
	assert(not session.load() and session.read() == nil, "Unknown record version must block load")
	local clean = fixture()
	session = clean.new("server-a")
	assert(session.load(), "Load failed")
	assert(not session.transact(function(p: Profile.Profile): boolean
		p.wallet.dollars = -1
		return true
	end), "Invalid profile must not be committed")
	assert(not session.transact(function(p: Profile.Profile): boolean
		p.wallet.dollars = 99
		return false
	end), "Rejected operation must discard its copy")
	assert((session.read() :: Profile.Profile).wallet.dollars == 0, "Failed mutation leaked")
end)

test("economy commits dollars, item and replay proof together across sessions", function()
	local f = fixture()
	local session = f.new("server-a")
	assert(session.load(), "Load failed")
	assert(
		session.transact(function(p: Profile.Profile): boolean
			p.jobs.issuedSequence = 1
			p.jobs.active = {
				id = "one",
				sequence = 1,
				templateId = "paint-tutorial-v1",
				status = "ReadyForInspection",
			}
			return Economy.completeJob(p, "one", 100) ~= nil
		end),
		"Reward commit failed"
	)
	f.after(true)
	assert(not session.transact(function(p: Profile.Profile): boolean
		return Economy.purchase(p, "one", "floor-plant-v1", "item-1", 100) ~= nil
	end), "Unknown purchase outcome must not be acknowledged")
	f.after(false)
	assert(session.retry() and session.close(), "Purchase resolution/release failed")
	local nextSession = f.new("server-b")
	assert(nextSession.load(), "Reopen failed")
	assert(
		nextSession.transact(function(p: Profile.Profile): boolean
			return Economy.purchase(p, "one", "floor-plant-v1", "item-2", 101) ~= nil
		end),
		"Idempotent retry must succeed"
	)
	local p = nextSession.read()
	assert(
		p ~= nil
			and p.wallet.dollars == 70
			and p.inventory["item-1"] ~= nil
			and p.inventory["item-2"] == nil,
		"Purchase was duplicated or ownership lost"
	)
end)

test(
	"ordinary settlements preserve reputation with the same uncertain commit and rejoin",
	function()
		local f = fixture()
		local session = f.new("district-a")
		assert(session.load(), "District profile must load")
		assert(
			session.transact(function(p)
				p.onboarding = { step = "DONE", completed = true }
				return true
			end),
			"Existing training completed fixture must be preserved"
		)

		local settlements: { (Profile.Profile) -> boolean } = {
			function(p)
				return Economy.deliverAssembly(p, "stool", 1, 1, 100)
			end,
			function(p)
				return Economy.repairDoor(p, 1, 101)
			end,
			function(p)
				return Economy.repairLamp(p, 1, 102)
			end,
			function(p)
				return Economy.deliverParcel(p, 1, 103)
			end,
			function(p)
				return Economy.completeMove(p, 1, 104)
			end,
		}
		for index, settle in settlements do
			local calls = 0
			f.after(true)
			assert(not session.transact(function(p)
				calls += 1
				return settle(p)
			end) and session.read() == nil, "Unconfirmed reward became visible")
			f.after(false)
			assert(session.retry(), "Uncertain district settlement must reconcile")
			local confirmed =
				assert(session.read(), "Reconciled district profile must become visible")
			assert(
				confirmed.progression.reputation == index and calls == 1,
				"Ordinary settlement must commit reputation exactly once"
			)
			assert(not session.transact(settle), "Confirmed order accepted a duplicate")
			assert(
				(assert(session.read(), "Profile lost after rejected replay")).progression.reputation
					== index,
				"Rejected replay changed reputation"
			)
		end
		assert(session.close(), "District lease must release before rejoin")
		local reopened = f.new("district-b")
		assert(reopened.load(), "District profile must load on a new lease")
		local p = assert(reopened.read(), "Reopened district profile must be visible")
		assert(
			p.progression.reputation == 5 and p.wallet.dollars == 380 and p.progression.xp == 82,
			"Rejoin must preserve exactly the original rewards and reputation"
		)
		for _, settle in settlements do
			assert(not reopened.transact(settle), "Historical district order accepted a replay")
		end
		assert(
			(assert(reopened.read(), "Reopened profile disappeared after rejected replays")).progression.reputation
				== 5,
			"Historical replays changed reputation"
		)
	end
)

test("stale data revisions are fenced without overwriting newer data", function()
	local f = fixture()
	local session = f.new("server-a")
	assert(session.load(), "Load failed")
	local raw = f.data["player:1"] :: { profile: Profile.Profile }
	raw.profile.revision += 1
	raw.profile.wallet.dollars = 700
	local ok, reason = session.transact(function(p: Profile.Profile): boolean
		p.wallet.dollars = 1
		return true
	end)
	assert(not ok and reason == "StaleRevision", "Stale revision must be rejected")
	assert(
		raw.profile.wallet.dollars == 700 and session.read() == nil,
		"Newer state must remain untouched"
	)
end)

test("release with a lost acknowledgement remains safely retryable", function()
	local f = fixture()
	local session = f.new("server-a")
	assert(session.load(), "Load failed")
	f.after(true)
	assert(not session.close(), "Unknown release cannot be acknowledged")
	f.after(false)
	assert(
		session.retry() and session.status() == "Closed",
		"Retry must recognize committed release"
	)
	assert(session.close(), "Repeated close must be harmless")
	assert(f.new("server-b").load(), "Released profile must load on another session")
end)

test("one yielding adapter call blocks reentrant work for the same key", function()
	local records: { [string]: unknown } = {}
	local session: Store.Session? = nil
	local attempted = false
	local adapter: Store.Adapter = {
		update = function(key: string, transform: (unknown) -> unknown): (boolean, unknown)
			local current = session
			if current ~= nil then
				attempted = true
				assert(not current.transact(function(): boolean
					error("Concurrent change executed")
				end), "Reentrant write must be blocked")
			end
			-- UpdateAsync may call a transform more than once before committing.
			transform(records[key])
			local result = transform(records[key])
			if result ~= nil then
				records[key] = result
			end
			return true, result
		end,
	}
	session = Store.new(adapter, 1, "server-a", function(): number
		return 100
	end, 60)
	assert(session.load(), "Load failed")
	assert(
		session.transact(function(p: Profile.Profile): boolean
			p.wallet.dollars = 250
			return true
		end),
		"Commit failed"
	)
	assert(
		attempted and (session.read() :: Profile.Profile).wallet.dollars == 250,
		"Repeated transforms must not duplicate the mutation"
	)
end)

test("commit eligibility is rechecked inside the yielding storage boundary", function()
	local record: unknown = nil
	local allowed, interrupt = true, false
	local adapter: Store.Adapter = {
		update = function(_key: string, transform: (unknown) -> unknown): (boolean, unknown)
			if interrupt then
				allowed = false
			end
			local result = transform(record)
			if result ~= nil then
				record = result
			end
			return true, result
		end,
	}
	local session = Store.new(adapter, 1, "guarded", function(): number
		return 100
	end, 60)
	assert(session.load(), "Load failed")
	interrupt = true
	local ok, reason = session.transact(function(p: Profile.Profile): boolean
		p.wallet.dollars = 250
		return true
	end, function(): boolean
		return allowed
	end)
	assert(not ok and reason == "Cancelled", "Departed character must be rejected at commit time")
	assert(
		(session.read() :: Profile.Profile).wallet.dollars == 0,
		"Cancelled transaction must not publish money"
	)
end)

test("a committed outcome is acknowledged even when its guard later becomes false", function()
	local f = fixture()
	local session = f.new("guarded")
	assert(session.load(), "Load failed")
	local allowed = true
	f.after(true)
	assert(not session.transact(function(p: Profile.Profile): boolean
		p.wallet.dollars = 250
		return true
	end, function(): boolean
		return allowed
	end), "Unknown outcome must remain pending")
	allowed = false
	f.after(false)
	assert(session.retry(), "A known commit must not be re-executed or denied by a later guard")
	assert(
		(session.read() :: Profile.Profile).wallet.dollars == 250,
		"Committed reward must remain exactly once"
	)
end)

test("fitted divider survives a lost write acknowledgment and a new session", function()
	local f = fixture()
	local session = f.new("owner")
	assert(session.load(), "Load failed")
	assert(
		session.transact(function(p)
			p.wallet.dollars = 250
			p.onboarding = { step = "DONE", completed = true }
			return Economy.purchase(p, "buy-divider", "oak-divider-v1", "divider", 1) ~= nil
		end),
		"Divider purchase failed"
	)
	assert(
		session.transact(function(p)
			local placed =
				Furniture.place(p, "divider", { x = 9, z = 1, rotationY = 0, mode = "Grid" }, 0)
			return placed
		end),
		"Placement failed"
	)
	local function fit(p: Profile.Profile): boolean
		return Profile.fitDividerDoor(p, "divider", true, 1)
	end
	f.after(true)
	assert(not session.transact(fit) and session.read() == nil, "Unconfirmed installation leaked")
	f.after(false)
	assert(session.retry() and session.close(), "Could not reconcile and release profile")
	local returning = f.new("returning")
	assert(returning.load(), "Rejoin failed")
	local p = returning.read()
	assert(
		p and p.inventory.divider.doorFitted and p.housing.revision == 2 and p.wallet.dollars == 30,
		"Rejoin lost fitted door or changed its cost"
	)
	assert(not returning.transact(fit), "Stale installation repeated after rejoin")
end)

print(string.format("%d profile store tests passed", passed))
