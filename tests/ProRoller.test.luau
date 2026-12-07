--!strict
local Profile = require("../src/server/Domain/Profile")
local Economy = require("../src/server/Domain/Economy")
local Jobs = require("../src/server/Domain/Jobs")
local Painting = require("../src/server/Domain/Painting")
local Store = require("../src/server/Domain/ProfileStore")
local Config = require("../src/shared/PaintConfig")

local record: unknown = nil
local loseReply = false
local adapter: Store.Adapter = {
	update = function(_, transform)
		local saved = transform(record)
		if saved then
			record = saved
		end
		if loseReply then
			loseReply = false
			return false, "Lost response"
		end
		return true, saved
	end,
}
local session = Store.new(adapter, 16, "roller", function()
	return 100
end, 120)
assert(session.load(), "Profile did not load")
assert(
	session.transact(function(profile)
		profile.wallet.dollars = 900
		profile.progression.paintingXP = 210
		assert(Jobs.accept(profile, "duo", "paint-duo-v1"), "Duo fixture failed")
		assert(not Economy.acquireRoller(profile, "duo", false), "Roller bypassed onboarding")
		profile.onboarding = { step = "DONE", completed = true }
		profile.progression.paintingXP = 209
		assert(not Economy.acquireRoller(profile, "duo", false), "Rental bypassed paint XP")
		profile.progression.paintingXP = 210
		assert(not Economy.acquireRoller(profile, "stale", true), "Old job ID charged player")
		return true
	end),
	"Prepared profile did not save"
)
local function rent(profile: Profile.Profile): boolean
	return Economy.acquireRoller(profile, "duo", false)
end
loseReply = true
assert(not session.transact(rent) and not session.read(), "Unknown save exposed rental")
assert(session.retry() and not session.transact(rent), "Rent retried with a second charge")
local profile = assert(session.read(), "Confirmed profile missing")
local job = assert(profile.jobs.active, "Active job missing")
assert(
	job.proRental and profile.wallet.dollars == 855 and profile.schemaVersion == 26,
	"Rental did not debit exactly $45"
)
assert(not Economy.acquireRoller(profile, "duo", true), "Rental allowed a second charge")
local reloaded = assert(Profile.decode(profile, 16), "Could not decode v26 profile")
assert(assert(reloaded.jobs.active, "Reloaded job missing").proRental, "Reload lost job rental")

local function brush(id: string): Painting.State
	local work = Painting.new("duo", "wall-a", 0, Config, { primary = "mint", secondary = "rose" })
	assert(Painting.step(work, "inspect", nil, 1, true), "Could not inspect wall")
	assert(Painting.step(work, "prepare", nil, 2, true), "Could not protect floor")
	assert(not Painting.tool(work, "pro", 210), "XP alone granted the pro roller")
	assert(
		Painting.tool(work, id, 210, assert(reloaded.jobs.active, "Reloaded job missing").proRental)
	)
	assert(Painting.step(work, "choose", "mint", 3, true), "Could not choose mint")
	assert(Painting.batch(work, 1, { { u = 0.5, v = 0.5 } }, true, 4, true), "First stroke failed")
	return work
end
local wide, pro = brush("wide"), brush("pro")
assert(
	pro.count > wide.count and pro.config.rollerRadius == Config.proRollerRadius,
	"Professional roller did not widen stroke"
)
assert(not Painting.tool(pro, "basic", 210), "Active stroke allowed a tool change")
pro.phase, pro.count = "Ready", 96
for i = 1, 96 do
	pro.cells[i] = true
end
assert(
	Painting.nextSurface(pro, "wall-b", 10) and pro.toolId == "basic",
	"Second wall did not reset the roller"
)
assert(Painting.tool(pro, "pro", 210, job.proRental), "Second surface lost the rental")
assert(Jobs.cancel(profile, "duo") and not job.proRental, "Cancellation retained rental")
assert(Profile.decode(profile, 16), "Cancelled rental damaged the profile")

assert(Jobs.accept(profile, "mint", "paint-mint-v1"), "Could not accept mint job")
local mint = assert(profile.jobs.active, "Active job missing")
assert(
	not mint.proRental and not Economy.acquireRoller(profile, "duo", false),
	"Rental leaked into a different job"
)
assert(Economy.acquireRoller(profile, "mint", false), "Mint rental failed")
mint.status = "ReadyForInspection"
assert(Economy.completeJob(profile, "mint", 100) and not mint.proRental, "Handover kept a rental")
assert(Profile.decode(profile, 16), "Completed rental damaged the profile")
assert(Jobs.accept(profile, "next", "paint-mint-v1"), "Could not accept a job after handover")
local balance = profile.wallet.dollars
profile.wallet.dollars = 359
assert(
	not Economy.acquireRoller(profile, "next", true) and profile.wallet.dollars == 359,
	"Insufficient cash bought a roller"
)
profile.wallet.dollars = balance
assert(
	Economy.acquireRoller(profile, "next", true) and profile.wallet.dollars == balance - 360,
	"Purchase did not debit exactly $360"
)
assert(not Economy.acquireRoller(profile, "next", false), "Owner paid for a rental")
assert(
	Economy.completeMove(profile, 1, 100) and Economy.buyCompact(profile),
	"Van purchase after roller failed"
)
local owned = assert(Profile.decode(profile, 16), "Could not decode v26 profile")
assert(
	owned.ownsProRoller and owned.ownsCompact and owned.schemaVersion == 26,
	"Reload lost ownership or schema version"
)
assert(assert(owned.jobs.active, "Owner job missing").proRental == nil, "Purchase stored a rental")
print(
	"PASS pro roller: eligibility, once-only debit/retry, two surfaces, cancellation, handover and v26"
)
