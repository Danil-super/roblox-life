--!strict
local Assembly = require("../src/server/Domain/StoolAssembly")
local Profile = require("../src/server/Domain/Profile")
local Economy = require("../src/server/Domain/Economy")
local Jobs = require("../src/server/Domain/Jobs")
local function assemble(wrong: boolean)
	local work: Assembly.State = { step = 0, mistakes = 0 }
	assert(not Assembly.advance(work, "kitHandover"), "Early handover accepted")
	for _, action in { "kitAccept", "kitUnpack", "kitPlan" } do
		assert(Assembly.advance(work, action), "Kit step failed")
	end
	for leg = 1, 4 do
		if wrong and leg == 2 then
			local step = work.step
			assert(
				Assembly.advance(work, "kitOffcut") and work.step == step and work.mistakes == 1,
				"Wrong part changed assembly"
			)
		end
		assert(not Assembly.advance(work, "kitHex"), "Fastened missing leg")
		for _, action in { "kitLeg", "kitFit", "kitHex" } do
			assert(Assembly.advance(work, action), "Leg sequence failed")
		end
	end
	assert(
		Assembly.action(work.step) == "kitCheck" and Assembly.advance(work, "kitCheck"),
		"Stability check missing"
	)
	assert(
		Assembly.action(work.step) == "kitHandover" and not Assembly.advance(work, "kitHandover"),
		"Delivery bypassed transaction"
	)
	return work
end
local p = Profile.new(33)
assert(Jobs.accept(p, "old-job", "paint-tutorial-v1"), "Paint order setup failed")
local first = assemble(false)
assert(not Economy.deliverAssembly(p, "stool", 2, 0, 10), "Skipped assembly number")
assert(Economy.deliverAssembly(p, "stool", 1, first.mistakes, 10), "Clean delivery failed")
assert(
	p.wallet.dollars == 75
		and p.progression.xp == 15
		and p.progression.paintingXP == 0
		and p.jobs.completedCount == 0,
	"Assembly changed painting progression"
)
local saved = Profile.copy(p)
assert(
	saved.stoolsBuilt == 1 and saved.jobs.active and saved.jobs.active.id == "old-job",
	"Migration lost active paint job"
)
assert(not Economy.deliverAssembly(saved, "stool", 1, 0, 11), "Repeated delivery paid")
local corrupt = Profile.copy(saved)
corrupt.recentOperations[1].operationId = "stool:2"
assert(Profile.decode(corrupt, 33) == nil, "Receipt beyond the completed counter was accepted")
local second = assemble(true)
assert(Economy.deliverAssembly(saved, "stool", 2, second.mistakes, 12), "Corrected build failed")
assert(
	saved.wallet.dollars == 135 and saved.recentOperations[2].dollarsDelta == 60,
	"Wrong part did not affect clean bonus"
)
for seq = 3, 70 do
	assert(Economy.deliverAssembly(saved, "stool", seq, 0, seq + 10), "Repeated work failed")
end
assert(
	not Economy.deliverAssembly(Profile.copy(saved), "stool", 1, 0, 100),
	"Eviction permitted duplicate payout"
)
local invalid = Profile.copy(saved)
invalid.stoolsBuilt = nil
assert(Profile.decode(invalid, 33) == nil, "Corrupt counter accepted")
print(
	"PASS stool assembly: four joints, wrong part recovery, isolated progression, stable payment across reload and receipt eviction"
)

local shelfOnly = Profile.new(84)
assert(Economy.deliverAssembly(shelfOnly, "shelf", 1, 0, 1), "Shelf delivery failed")
local reloaded = Profile.copy(shelfOnly)
assert(
	reloaded.schemaVersion == 5 and reloaded.stoolsBuilt == nil and reloaded.shelvesBuilt == 1,
	"Reload changed shelf-only counters"
)
assert(
	reloaded.wallet.dollars == 70
		and reloaded.progression.xp == 12
		and reloaded.progression.paintingXP == 0,
	"Shelf payout or XP incorrect"
)
local invalidShelf = Profile.copy(reloaded)
invalidShelf.shelvesBuilt = nil
assert(Profile.decode(invalidShelf, 84) == nil, "Missing shelf count permits old payment")
invalidShelf.shelvesBuilt, invalidShelf.schemaVersion = 1, 3
assert(Profile.decode(invalidShelf, 84) == nil, "Legacy profile carried a shelf counter")
assert(not Economy.deliverAssembly(reloaded, "shelf", 1, 0, 2), "Duplicate shelf paid")
assert(Economy.deliverAssembly(reloaded, "stool", 1, 0, 3), "First stool after shelf failed")
local mixed = Profile.copy(reloaded)
assert(
	mixed.schemaVersion == 5 and mixed.shelvesBuilt == 1 and mixed.stoolsBuilt == 1,
	"Paying stool downgraded shelf profile"
)
mixed.recentOperations[1].subjectId = "assembly-stool-v1"
assert(Profile.decode(mixed, 84) == nil, "Cross-kit receipt accepted")
assert(Economy.deliverAssembly(saved, "shelf", 1, 1, 150), "Legacy stool profile rejected shelf")
assert(
	Profile.copy(saved).stoolsBuilt == 70 and saved.shelvesBuilt == 1,
	"Shelf migration changed stool count"
)
for n = 2, 70 do
	assert(Economy.deliverAssembly(saved, "shelf", n, 0, 150 + n), "New shelf missing payment")
end
assert(
	not Economy.deliverAssembly(Profile.copy(saved), "shelf", 1, 0, 250),
	"Evicted shelf receipt allowed replay"
)
print("PASS shelf payment, quality, schema 3/4/5, per-kit replay and receipt eviction")

-- Cabinet-only profiles and previously furnished workshops take different upgrade paths.
for _, previous in { "none", "stool", "shelf" } do
	local workshop = Profile.new(85)
	if previous ~= "none" then
		assert(Economy.deliverAssembly(workshop, previous, 1, 0, 2), "Previous kit failed")
	end
	assert(Economy.deliverAssembly(workshop, "cabinet", 1, 0, 3), "Cabinet settlement failed")
	local after = Profile.copy(workshop)
	local proof = after.recentOperations[#after.recentOperations]
	assert(
		after.schemaVersion == 6
			and after.cabinetsBuilt == 1
			and proof.subjectId == "assembly-cabinet-v1"
			and proof.dollarsDelta == 85
			and proof.xpDelta == 16,
		"Clean cabinet reward changed on reload"
	)
	assert(not Economy.deliverAssembly(after, "cabinet", 1, 0, 4), "Cabinet paid twice")
	for _, other in { "stool", "shelf" } do
		assert(
			Economy.deliverAssembly(after, other, Economy.assemblyCount(after, other) + 1, 0, 5),
			"Unable to switch kits after cabinet"
		)
	end
	assert(
		Profile.copy(after).cabinetsBuilt == 1 and after.schemaVersion == 6,
		"Earlier kit downgraded cabinet profile"
	)
	for _, bad in { "missing", "older", "crossed" } do
		local damaged = Profile.copy(after)
		if bad == "missing" then
			damaged.cabinetsBuilt = nil
		elseif bad == "older" then
			damaged.schemaVersion = 5
		else
			damaged.recentOperations[#workshop.recentOperations].subjectId = "assembly-shelf-v1"
		end
		assert(Profile.decode(damaged, 85) == nil, "Accepted damaged cabinet snapshot: " .. bad)
	end
end
print("PASS cabinet migration and receipts across all three kits")

local cabinetWork: Assembly.State = { step = 12, mistakes = 0, kit = "cabinet" }
assert(
	not Assembly.advance(cabinetWork, "cabinetHandover")
		and not Assembly.advance(cabinetWork, "cabinetClose"),
	"Unchecked drawer accepted closing or delivery"
)
assert(
	Assembly.advance(cabinetWork, "cabinetOpen")
		and not Assembly.advance(cabinetWork, "cabinetHandover"),
	"An open drawer was ready for handover"
)
assert(
	Assembly.advance(cabinetWork, "cabinetClose")
		and Assembly.action(cabinetWork.step, cabinetWork.kit) == "cabinetHandover",
	"Closing did not unlock delivery"
)
assert(not Assembly.advance(cabinetWork, "cabinetHandover"), "Cabinet bypassed payment transaction")

for _, kit in { "stool" :: Assembly.Kit, "shelf" :: Assembly.Kit, "cabinet" :: Assembly.Kit } do
	local last = Assembly.checkStep(kit)
	for step = 0, last + 2 do
		local work: Assembly.State = { kit = kit, step = step, mistakes = 1 }
		local expected = Assembly.action(step, kit)
		local manual = table.find(
			{ "kitFit", "shelfSeat", "shelfSlide", "cabinetCase", "cabinetAlign" },
			expected
		) ~= nil
		assert(not Assembly.press(work, false) and work.step == step, "Locked press changed joint")
		assert(
			Assembly.press(work, true) == manual
				and work.step == step + (if manual then 2 else 0)
				and work.mistakes == 1,
			"Press skipped inspection or changed quality"
		)
	end
end

local specialist = Profile.new(81)
specialist.stoolsBuilt = 20
assert(Economy.assemblyKinds(specialist) == 1, "Repeated stool orders counted as distinct kits")
specialist.shelvesBuilt = 2
assert(Economy.assemblyKinds(specialist) == 2, "Missing cabinet was credited")
specialist.cabinetsBuilt = 1
assert(Economy.assemblyKinds(specialist) == 3, "All three kits failed to qualify")
