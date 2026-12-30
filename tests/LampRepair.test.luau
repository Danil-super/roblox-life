--!strict
local Profile = require("../src/server/Domain/Profile")
local Lamp = require("../src/server/Domain/LampRepair")
local Economy = require("../src/server/Domain/Economy")
local Rental = require("../src/server/Domain/Rental")

for sequence = 1, 2 do
	local work = Lamp.new(sequence)
	local emitter = sequence == 1
	local diagnosis = if emitter then "lampTraceEmitter" else "lampTraceControl"
	local badDiagnosis = if emitter then "lampTraceControl" else "lampTraceEmitter"
	local part = if emitter then "lampFitEmitter" else "lampFitControl"
	local badPart = if emitter then "lampFitControl" else "lampFitEmitter"
	Lamp.advance(work, "lampAccept")
	Lamp.advance(work, "lampInspect")
	assert(
		Lamp.advance(work, badDiagnosis) == "lampWrongSignal" and work.stage == "Diagnose",
		"Wrong signal passed"
	)
	Lamp.advance(work, diagnosis)
	assert(
		Lamp.advance(work, badPart) == "lampWrongPart" and work.stage == "Replace",
		"Wrong module passed"
	)
	Lamp.advance(work, part)
	Lamp.advance(work, "lampHigh")
	assert(work.stage == "Low", "High test skipped low")
	Lamp.advance(work, "lampLow")
	Lamp.advance(work, "lampSubmit")
	assert(work.stage == "High", "Hand-over skipped high")
	Lamp.advance(work, "lampHigh")
	assert(work.stage == "Submit", "Verified lamp cannot be handed over")
end
local profile = Profile.new(1)
assert(not Economy.repairLamp(profile, 1, 1), "Lamp paid before training or door")
profile.onboarding = { step = "DONE", completed = true }
assert(not Economy.repairLamp(profile, 1, 1), "Lamp paid before first door")
assert(Economy.repairDoor(profile, 1, 1), "First door failed")
assert(not Economy.repairLamp(profile, 2, 1), "Skipped a repair")
assert(Economy.repairLamp(profile, 1, 2), "First lamp failed")
profile = Profile.copy(profile)
assert(
	profile.lampsRepaired == 1 and profile.doorsRepaired == 1 and profile.wallet.dollars == 155,
	"Lamp changed wrong counter or paid incorrectly"
)
assert(not Economy.repairLamp(profile, 1, 3), "Lamp paid twice")
assert(
	profile.progression.paintingXP == 0 and profile.progression.xp == 37,
	"Lamp granted wrong XP"
)
local corrupt = Profile.copy(profile)
corrupt.lampsRepaired = nil
assert(not Profile.decode(corrupt, 1), "Lamp receipt loaded without its counter")
corrupt = Profile.copy(profile)
corrupt.doorsRepaired = nil
assert(not Profile.decode(corrupt, 1), "Lamp history loaded without its prerequisite")
profile.wallet.dollars = 400
assert(Rental.pay(profile, 0), "Rental could not coexist with lamp repair")
assert(Profile.copy(profile).housing.lease ~= nil, "Rental data lost after lamp repair")
assert(Economy.repairLamp(profile, 2, 4), "Second lamp failed")
assert(Profile.copy(profile).lampsRepaired == 2, "Rental downgraded lamp history")
assert(
	Profile.startAtelier(profile) and Economy.repairLamp(profile, 3, 5),
	"Lamp payout failed with a studio project"
)
local extended = Profile.copy(profile)
assert(
	extended.schemaVersion == 21
		and extended.lampsRepaired == 3
		and extended.atelier
		and extended.housing.lease,
	"Lamp payout downgraded a v21 profile"
)
print(
	"PASS lamp: both failures, corrected choices, two light tests, payout and rental compatibility"
)
