--!strict
local Assembly = require("../src/server/Domain/StoolAssembly")
local Economy = require("../src/server/Domain/Economy")
local Jobs = require("../src/server/Domain/Jobs")
local Profile = require("../src/server/Domain/Profile")
local Store = require("../src/server/Domain/ProfileStore")

for _, layout: Profile.AtelierLayout in { "Easel", "Supplies" } do
	local profile = Profile.new(34)
	assert(not Profile.startAtelier(profile), "Workshop opened before training")
	profile.onboarding = { step = "DONE", completed = true }
	assert(Jobs.accept(profile, "ordinary"), "Parallel painting fixture failed")
	assert(Profile.advanceRenovation(profile, "Materials"), "Parallel nook fixture failed")
	assert(
		Profile.startAtelier(profile) and not Profile.startAtelier(profile),
		"Project could not start once"
	)
	profile = Profile.copy(profile)
	local assembly: Assembly.State = { step = 1, kit = "cabinet", mistakes = 0 }
	assert(not Profile.stockAtelier(profile), "Supplies passed before assembly")
	for _ = 1, Assembly.checkStep("cabinet") do
		assert(not Profile.fitAtelier(profile, assembly, layout), "Accepted untested cabinet")
		assert(
			Assembly.advance(assembly, Assembly.action(assembly.step, assembly.kit)),
			"Cabinet step failed"
		)
	end
	assert(Profile.fitAtelier(profile, assembly, layout), "Completed cabinet was rejected")
	profile = Profile.copy(profile)
	assert(
		not Economy.completeAtelier(profile, 50)
			and profile.atelier
			and profile.atelier.layout == layout,
		"Mount was paid early or layout was lost"
	)
	assert(
		Profile.stockAtelier(profile) and not Profile.stockAtelier(profile),
		"Delivery could commit more than once"
	)
	profile = Profile.copy(profile)
	assert(
		profile.wallet.dollars == 0
			and profile.progression.xp == 0
			and profile.progression.reputation == 0,
		"Intermediate work paid"
	)
	local capped = Profile.copy(profile)
	capped.wallet.dollars = 1000000000
	assert(
		not Economy.completeAtelier(capped, 50)
			and capped.atelier
			and capped.atelier.stage == "Ready",
		"Capped payment changed the project"
	)
	local limit = Profile.copy(profile)
	limit.progression.reputation = 1000000000
	assert(
		not Economy.completeAtelier(limit, 50)
			and limit.atelier
			and limit.atelier.stage == "Ready"
			and not limit.atelier.receipt
			and limit.wallet.dollars == 0
			and limit.progression.xp == 0
			and #limit.recentOperations == 0
			and limit.revision == profile.revision,
		"Reputation limit partially settled the project"
	)
	limit.progression.reputation -= 1
	assert(
		Economy.completeAtelier(limit, 50) and limit.progression.reputation == 1000000000,
		"Last reputation point did not permit a valid project"
	)
	local saved: unknown = {
		recordVersion = 1,
		profile = profile,
		fence = 1,
		leaseOwner = "",
		leaseUntil = 0,
		commitId = "fixture",
	}
	local dropResponse = false
	local adapter: Store.Adapter = {
		update = function(_, transform)
			local updated = transform(saved)
			if updated then
				saved = updated
			end
			return not dropResponse, updated
		end,
	}
	local function pay(candidate: Profile.Profile): boolean
		return Economy.completeAtelier(candidate, 50)
	end
	local session = Store.new(adapter, 34, "first", function()
		return 100
	end, 60)
	assert(session.load(), "Ready cabinet could not reopen")
	dropResponse = true
	assert(not session.transact(pay) and session.read() == nil, "Unknown payout was acknowledged")
	dropResponse = false
	assert(session.retry() and session.close(), "Could not reconcile payout")
	local rejoin = Store.new(adapter, 34, "second", function()
		return 101
	end, 60)
	assert(rejoin.load() and not rejoin.transact(pay), "Payment was missing or repeated on rejoin")
	local confirmed = rejoin.read()
	assert(confirmed, "Confirmed payout was hidden")
	profile = confirmed
	assert(
		profile.schemaVersion == 21
			and profile.wallet.dollars == 325
			and profile.progression.xp == 75
			and profile.progression.reputation == 1
			and profile.progression.paintingXP == 0
			and profile.cabinetsBuilt == nil
			and profile.jobs.active
			and profile.jobs.active.id == "ordinary"
			and profile.renovationStage == "Materials",
		"Project changed other work or independent accounting"
	)
	local proof = profile.atelier and profile.atelier.receipt
	assert(
		proof and proof.at == 50 and proof.subjectId == "lev-studio-v1",
		"Invalid permanent receipt"
	)
	profile.recentOperations[1].dollarsDelta += 1
	assert(not Profile.decode(profile, 34), "Corrupt recent receipt overrode permanent receipt")
	table.clear(profile.recentOperations)
	profile = Profile.copy(profile)
	assert(
		not Economy.completeAtelier(profile, 52)
			and profile.wallet.dollars == 325
			and profile.progression.reputation == 1,
		"Evicted receipt reopened payment"
	)
	if profile.atelier then
		profile.atelier.receipt = nil
	end
	assert(not Profile.decode(profile, 34), "Completed project loaded without proof")
end

local returning = Profile.new(36)
returning.onboarding = { step = "DONE", completed = true }
returning.renovationStage, returning.renovationMask = "Painted", string.rep("1", 96)
assert(
	Profile.installNookShelf(returning, { step = 13, mistakes = 0, kit = "shelf" }, "Warm"),
	"Nook fixture failed"
)
assert(
	returning.schemaVersion == 20 and Profile.startAtelier(returning),
	"Existing v20 could not open the studio project"
)
returning = Profile.copy(returning)
assert(
	returning.readingLight == "Warm"
		and returning.nookLightTested == false
		and not Economy.completeNook(returning, 60),
	"v21 lost the reading nook light gate"
)

returning.nookLightTested = true
local limit = Profile.copy(returning)
limit.progression.reputation = 1000000000
assert(
	not Economy.completeNook(limit, 60)
		and limit.renovationStage == "Furnished"
		and not limit.renovationReceipt
		and limit.wallet.dollars == 0
		and limit.progression.xp == 0
		and #limit.recentOperations == 0
		and limit.revision == returning.revision,
	"Reputation limit partially settled the reading nook"
)
limit.progression.reputation -= 1
assert(
	Economy.completeNook(limit, 60) and limit.progression.reputation == 1000000000,
	"Last reputation point did not permit the valid reading nook"
)

print(
	"PASS atelier project: both layouts, ordered checkpoints, independent jobs, and one permanent payout"
)
