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
assert(not Economy.deliverStool(p, 2, 0, 10), "Skipped assembly number")
assert(Economy.deliverStool(p, 1, first.mistakes, 10), "Clean delivery failed")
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
assert(not Economy.deliverStool(saved, 1, 0, 11), "Repeated delivery paid")
local corrupt = Profile.copy(saved)
corrupt.recentOperations[1].operationId = "stool:2"
assert(Profile.decode(corrupt, 33) == nil, "Receipt beyond the completed counter was accepted")
local second = assemble(true)
assert(Economy.deliverStool(saved, 2, second.mistakes, 12), "Corrected build failed")
assert(
	saved.wallet.dollars == 135 and saved.recentOperations[2].dollarsDelta == 60,
	"Wrong part did not affect clean bonus"
)
for seq = 3, 70 do
	assert(Economy.deliverStool(saved, seq, 0, seq + 10), "Repeated work failed")
end
assert(
	not Economy.deliverStool(Profile.copy(saved), 1, 0, 100),
	"Eviction permitted duplicate payout"
)
local invalid = Profile.copy(saved)
invalid.stoolsBuilt = nil
assert(Profile.decode(invalid, 33) == nil, "Corrupt counter accepted")
print(
	"PASS stool assembly: four joints, wrong part recovery, isolated progression, stable payment across reload and receipt eviction"
)
