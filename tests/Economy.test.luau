--!strict
local Profile = require("../src/server/Domain/Profile")
local Economy = require("../src/server/Domain/Economy")
local passed = 0
local function test(name: string, run: () -> ()): ()
	run()
	passed += 1
	print("PASS", name)
end
local function ready(userId: number): Profile.Profile
	local profile = Profile.new(userId)
	profile.jobs.issuedSequence = 1
	profile.jobs.active = {
		id = "job-1",
		sequence = 1,
		templateId = "paint-tutorial-v1",
		status = "ReadyForInspection",
	}
	return profile
end

test("one accepted completion awards configured dollars and progression", function()
	local profile = ready(1)
	local receipt = Economy.completeJob(profile, "job-1", 100)
	assert(
		receipt ~= nil and receipt.dollarsDelta == 250,
		"Expected receipt ~= nil and receipt.dollarsDelta == 250"
	)
	assert(
		profile.wallet.dollars == 250 and profile.progression.paintingXP == 50,
		"Expected profile.wallet.dollars == 250 and profile.progression.paintingXP == 50"
	)
	assert(
		profile.jobs.completedCount == 1 and profile.jobs.settledSequence == 1,
		"Expected profile.jobs.completedCount == 1 and profile.jobs.settledSequence == 1"
	)
	assert(
		profile.onboarding.step == "BUY" and Profile.decode(profile, 1) ~= nil,
		'Expected profile.onboarding.step == "BUY" and Profile.decode(profile, 1) ~= nil'
	)
	receipt.dollarsDelta = 999
	local duplicate = Economy.completeJob(profile, "job-1", 200)
	assert(
		duplicate ~= nil and duplicate.dollarsDelta == 250 and duplicate.at == 100,
		"Expected duplicate ~= nil and duplicate.dollarsDelta == 250 and duplicate.at == 100"
	)
	assert(
		profile.wallet.dollars == 250
			and profile.progression.xp == 50
			and profile.progression.reputation == 1,
		"Repeated painting completion must preserve its one reputation award"
	)
end)

test("wrong job, phase, replayed sequence and non-finite timestamp do not pay", function()
	local profile = ready(1)
	assert(
		Economy.completeJob(profile, "other-job", 100) == nil,
		'Expected Economy.completeJob(profile, "other-job", 100) == nil'
	)
	assert(
		Economy.completeJob(profile, "job-1", 0 / 0) == nil,
		'Expected Economy.completeJob(profile, "job-1", 0 / 0) == nil'
	)
	local job = profile.jobs.active
	assert(job ~= nil, "Expected job ~= nil")
	job.status = "InProgress"
	assert(
		Economy.completeJob(profile, "job-1", 100) == nil,
		'Expected Economy.completeJob(profile, "job-1", 100) == nil'
	)
	job.status = "ReadyForInspection"
	profile.jobs.settledSequence = 1
	assert(
		Economy.completeJob(profile, "job-1", 100) == nil,
		'Expected Economy.completeJob(profile, "job-1", 100) == nil'
	)
	assert(
		profile.wallet.dollars == 0 and #profile.recentOperations == 0,
		"Expected profile.wallet.dollars == 0 and #profile.recentOperations == 0"
	)
end)

test("overflow and unknown template leave all state unchanged", function()
	local profile = ready(1)
	profile.wallet.dollars = 999999999
	assert(
		Economy.completeJob(profile, "job-1", 100) == nil,
		'Expected Economy.completeJob(profile, "job-1", 100) == nil'
	)
	assert(
		profile.progression.xp == 0 and profile.jobs.completedCount == 0,
		"Expected profile.progression.xp == 0 and profile.jobs.completedCount == 0"
	)
	local job = profile.jobs.active
	assert(job ~= nil, "Expected job ~= nil")
	job.templateId = "unknown"
	profile.wallet.dollars = 0
	assert(
		Economy.completeJob(profile, "job-1", 100) == nil,
		'Expected Economy.completeJob(profile, "job-1", 100) == nil'
	)
end)

test("purchase uses server price and duplicate request returns same owned instance", function()
	local profile = ready(1)
	assert(
		Economy.completeJob(profile, "job-1", 100) ~= nil,
		'Expected Economy.completeJob(profile, "job-1", 100) ~= nil'
	)
	local receipt = Economy.purchase(profile, "request-1", "floor-plant-v1", "item-1", 101)
	assert(
		receipt ~= nil and receipt.itemInstanceId == "item-1" and receipt.dollarsDelta == -180,
		'Expected receipt ~= nil and receipt.itemInstanceId == "item-1" and receipt.dollarsDelta == -180'
	)
	local duplicate = Economy.purchase(profile, "request-1", "floor-plant-v1", "new-server-id", 200)
	assert(
		duplicate ~= nil and duplicate.itemInstanceId == "item-1" and duplicate.at == 101,
		'Expected duplicate ~= nil and duplicate.itemInstanceId == "item-1" and duplicate.at == 101'
	)
	assert(
		profile.wallet.dollars == 70 and profile.inventory["new-server-id"] == nil,
		'Expected profile.wallet.dollars == 70 and profile.inventory["new-server-id"] == nil'
	)
	assert(
		profile.onboarding.step == "PLACE" and Profile.decode(profile, 1) ~= nil,
		'Expected profile.onboarding.step == "PLACE" and Profile.decode(profile, 1) ~= nil'
	)
end)

test(
	"insufficient funds, bad ids, unknown product and instance collision reject atomically",
	function()
		local profile = Profile.new(1)
		assert(
			Economy.purchase(profile, "one", "floor-plant-v1", "item-1", 1) == nil,
			'Expected Economy.purchase(profile, "one", "floor-plant-v1", "item-1", 1) == nil'
		)
		profile.wallet.dollars = 1000
		assert(
			Economy.purchase(profile, "bad request", "floor-plant-v1", "item-1", 1) == nil,
			'Expected Economy.purchase(profile, "bad request", "floor-plant-v1", "item-1", 1) == nil'
		)
		assert(
			Economy.purchase(profile, "one", "unknown", "item-1", 1) == nil,
			'Expected Economy.purchase(profile, "one", "unknown", "item-1", 1) == nil'
		)
		assert(
			Economy.purchase(profile, "one", "floor-plant-v1", "item-1", math.huge) == nil,
			'Expected Economy.purchase(profile, "one", "floor-plant-v1", "item-1", math.huge) == nil'
		)
		assert(
			profile.wallet.dollars == 1000 and next(profile.inventory) == nil,
			"Expected profile.wallet.dollars == 1000 and next(profile.inventory) == nil"
		)
		assert(
			Economy.purchase(profile, "one", "floor-plant-v1", "item-1", 1) ~= nil,
			'Expected Economy.purchase(profile, "one", "floor-plant-v1", "item-1", 1) ~= nil'
		)
		assert(
			Economy.purchase(profile, "two", "floor-plant-v1", "item-1", 2) == nil,
			'Expected Economy.purchase(profile, "two", "floor-plant-v1", "item-1", 2) == nil'
		)
		assert(
			Economy.purchase(profile, "one", "unknown", "item-2", 2) == nil,
			'Expected Economy.purchase(profile, "one", "unknown", "item-2", 2) == nil'
		)
		assert(
			profile.wallet.dollars == 820 and profile.inventory["item-2"] == nil,
			'Expected profile.wallet.dollars == 820 and profile.inventory["item-2"] == nil'
		)
	end
)

test("bounded receipt journal is not the only replay protection", function()
	local profile = ready(1)
	assert(
		Economy.completeJob(profile, "job-1", 1) ~= nil,
		'Expected Economy.completeJob(profile, "job-1", 1) ~= nil'
	)
	profile.wallet.dollars = 100000
	for i = 1, 70 do
		assert(
			Economy.purchase(profile, "buy-" .. i, "floor-plant-v1", "item-" .. i, i) ~= nil,
			'Expected Economy.purchase(profile, "buy-" .. i, "floor-plant-v1", "item-" .. i, i) ~= nil'
		)
	end
	assert(#profile.recentOperations == 64, "Expected #profile.recentOperations == 64")
	local balance = profile.wallet.dollars
	assert(
		Economy.completeJob(profile, "job-1", 999) ~= nil,
		'Expected Economy.completeJob(profile, "job-1", 999) ~= nil'
	)
	local purchase = Economy.purchase(profile, "buy-1", "floor-plant-v1", "retry-id", 999)
	assert(
		purchase ~= nil and purchase.itemInstanceId == "item-1",
		'Expected purchase ~= nil and purchase.itemInstanceId == "item-1"'
	)
	assert(
		profile.wallet.dollars == balance and profile.jobs.completedCount == 1,
		"Expected profile.wallet.dollars == balance and profile.jobs.completedCount == 1"
	)
	assert(Profile.decode(profile, 1) ~= nil, "Expected Profile.decode(profile, 1) ~= nil")
end)

test("players remain independent and finished onboarding does not regress", function()
	local first, second = ready(1), ready(2)
	first.onboarding.step, first.onboarding.completed = "DONE", true
	assert(
		Economy.completeJob(first, "job-1", 1) ~= nil,
		'Expected Economy.completeJob(first, "job-1", 1) ~= nil'
	)
	assert(
		Economy.purchase(first, "one", "floor-plant-v1", "item-1", 2) ~= nil,
		'Expected Economy.purchase(first, "one", "floor-plant-v1", "item-1", 2) ~= nil'
	)
	assert(
		second.wallet.dollars == 0 and next(second.inventory) == nil,
		"Expected second.wallet.dollars == 0 and next(second.inventory) == nil"
	)
	assert(
		first.onboarding.step == "DONE" and first.onboarding.completed,
		'Expected first.onboarding.step == "DONE" and first.onboarding.completed'
	)
end)

test("inventory and revision limits reject before any debit", function()
	local profile = ready(1)
	profile.wallet.dollars = 1000000
	for i = 1, 256 do
		assert(
			Economy.purchase(profile, "buy-" .. i, "floor-plant-v1", "item-" .. i, i) ~= nil,
			"Purchases up to the inventory limit must succeed"
		)
	end
	local balance = profile.wallet.dollars
	assert(
		Economy.purchase(profile, "overflow", "floor-plant-v1", "extra", 300) == nil,
		"Full inventory must reject"
	)
	assert(
		profile.wallet.dollars == balance and profile.inventory.extra == nil,
		"Rejected purchase must not mutate"
	)
	profile = ready(1)
	profile.wallet.dollars, profile.revision = 500, 9007199254740991
	assert(
		Economy.completeJob(profile, "job-1", 1) == nil,
		"Revision must not overflow during reward"
	)
	assert(
		Economy.purchase(profile, "one", "floor-plant-v1", "item", 1) == nil,
		"Revision must not overflow during purchase"
	)
	assert(
		profile.wallet.dollars == 500 and profile.progression.xp == 0,
		"Overflow must leave state unchanged"
	)
end)

test("professional experience follows paid career counters of existing profiles", function()
	local profile = ready(21)
	assert(Economy.completeJob(profile, "job-1", 1), "Paint fixture failed")
	local zero = Economy.professionXP(profile)
	assert(
		zero.assembly == 0 and zero.repair == 0 and zero.transport == 0,
		"Painting changed another trade"
	)
	profile.onboarding = { step = "DONE", completed = true }
	assert(Economy.deliverAssembly(profile, "stool", 1, 0, 2), "Stool did not pay")
	assert(Economy.deliverAssembly(profile, "shelf", 1, 1, 3), "Corrected shelf did not pay")
	assert(Economy.deliverAssembly(profile, "cabinet", 1, 0, 4), "Cabinet did not pay")
	assert(Economy.repairDoor(profile, 1, 5), "Door did not pay")
	assert(Economy.repairLamp(profile, 1, 6), "Lamp did not pay")
	assert(Economy.deliverParcel(profile, 1, 7), "Parcel did not pay")
	assert(Economy.deliverParcel(profile, 2, 8), "Ceramics did not pay")
	assert(Economy.completeMove(profile, 1, 9), "Move did not pay")
	assert(not Economy.deliverAssembly(profile, "stool", 1, 0, 10), "Stool paid twice")
	assert(
		not Economy.repairDoor(profile, 1, 10) and not Economy.completeMove(profile, 3, 10),
		"Repeat or skipped delivery paid"
	)
	local reloaded = assert(Profile.decode(profile, 21), "Earlier schema could not reload")
	local experience = Economy.professionXP(reloaded)
	assert(
		experience.assembly == 43 and experience.repair == 37 and experience.transport == 40,
		"Tier or replay changed the trade totals"
	)
	assert(
		reloaded.progression.paintingXP == 50
			and reloaded.progression.xp == 175
			and reloaded.wallet.dollars == 850,
		"Trade experience changed money or general/painting rewards"
	)
	assert(
		reloaded.progression.reputation == 9,
		"Every confirmed ordinary job should earn the existing reputation award once"
	)
	-- Historical profiles keep their stored reputation; never infer past awards from counters.
	local legacy = Profile.copy(reloaded)
	legacy.progression.reputation = 1
	local old = assert(Profile.decode(legacy, 21), "Historical district profile could not reload")
	assert(
		old.progression.reputation == 1 and not Economy.deliverParcel(old, 2, 11),
		"Reload/replay retroactively credited a past job"
	)
	assert(
		Economy.deliverParcel(old, 3, 12) and old.progression.reputation == 2,
		"Only a newly settled job may change historic reputation"
	)
	local capped = Profile.copy(old)
	capped.progression.reputation = 1000000000
	local before = Profile.copy(capped)
	assert(
		not Economy.deliverParcel(capped, 4, 13)
			and capped.progression.reputation == before.progression.reputation
			and capped.wallet.dollars == before.wallet.dollars
			and capped.progression.xp == before.progression.xp
			and capped.revision == before.revision
			and capped.parcelsDelivered == before.parcelsDelivered,
		"Reputation overflow must not partially settle a job"
	)
end)

test("reputation capacity is checked before any ordinary settlement", function()
	local payments: { (Profile.Profile) -> boolean } = {
		function(p)
			return Economy.deliverAssembly(p, "stool", 1, 0, 100)
		end,
		function(p)
			return Economy.repairDoor(p, 1, 100)
		end,
		function(p)
			return Economy.deliverParcel(p, 1, 100)
		end,
		function(p)
			return Economy.completeMove(p, 1, 100)
		end,
	}
	for index, pay in payments do
		local p = Profile.new(100 + index)
		p.onboarding = { step = "DONE", completed = true }
		p.progression.reputation = 999999999
		local capped = Profile.copy(p)
		capped.progression.reputation = 1000000000
		assert(
			not pay(capped)
				and capped.wallet.dollars == 0
				and capped.progression.xp == 0
				and capped.progression.reputation == 1000000000
				and capped.revision == p.revision
				and capped.schemaVersion == p.schemaVersion
				and #capped.recentOperations == 0
				and capped.stoolsBuilt == nil
				and capped.doorsRepaired == nil
				and capped.parcelsDelivered == nil
				and capped.movesCompleted == nil,
			"Reputation limit left a partially settled order"
		)
		assert(
			pay(p)
				and p.progression.reputation == 1000000000
				and p.wallet.dollars > 0
				and p.progression.xp > 0,
			"One remaining reputation point and valid order must settle"
		)
	end
end)

test("district result follows the latest confirmed reward through reload", function()
	local profile = ready(31)
	assert(Economy.completeJob(profile, "job-1", 1), "Paint fixture failed")
	assert(Economy.lastDistrictReward(profile) == nil, "Painting created a district receipt")
	profile.onboarding = { step = "DONE", completed = true }
	assert(Economy.deliverAssembly(profile, "stool", 1, 0, 2), "Stool did not pay")
	local stool = assert(Economy.lastDistrictReward(profile), "No workshop receipt")
	assert(
		stool.kind == "Workshop" and stool.next == "Workshop" and stool.dollars == 75,
		"Workshop quote did not match the actual reward"
	)
	assert(Economy.deliverParcel(profile, 1, 3), "Parcel did not pay")
	local parcel = assert(Economy.lastDistrictReward(profile), "No parcel receipt")
	assert(
		parcel.id == "parcel:1" and parcel.next == "Moving" and parcel.xp == 10,
		"First parcel did not lead to moving"
	)
	assert(Economy.completeMove(profile, 1, 4), "Move did not pay")
	assert(Economy.deliverParcel(profile, 2, 5), "Second parcel did not pay")
	assert(
		assert(Economy.lastDistrictReward(profile), "No second parcel receipt").next == "Courier",
		"Experienced courier got the first-parcel suggestion"
	)
	assert(Economy.repairDoor(profile, 1, 6), "Door did not pay")
	assert(
		Economy.purchase(profile, "buy-plant", "floor-plant-v1", "plant", 6),
		"Purchase fixture failed"
	)
	assert(not Economy.repairDoor(profile, 1, 7), "Door accepted a replay")
	local loaded = assert(Profile.decode(profile, 31), "Profile did not reload")
	local door =
		assert(Economy.lastDistrictReward(loaded), "Purchase hid the last district receipt")
	assert(
		door.id == "door:1" and door.dollars == 65 and door.xp == 15 and door.next == "Lamp",
		"First repair result wrong after reload"
	)
	assert(Economy.repairLamp(loaded, 1, 8), "Lamp did not pay")
	local lamp = assert(Economy.lastDistrictReward(loaded), "No lamp receipt")
	assert(
		lamp.kind == "Lamp" and lamp.next == "Lamp" and lamp.xp == 22,
		"Latest receipt did not follow the new payment"
	)
end)

print(string.format("%d economy tests passed", passed))
