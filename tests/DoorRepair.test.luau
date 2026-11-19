--!strict
local Repair = require("../src/server/Domain/DoorRepair")
local Economy = require("../src/server/Domain/Economy")
local Profile = require("../src/server/Domain/Profile")
local Config = require("../src/server/Domain/EconomyConfig")
local Changes = require("../src/server/Domain/ProfileChanges")
local Strings = require("../src/shared/Strings")
local p = Profile.new(110)
local function run(sequence: number)
	local s = Repair.new(sequence)
	local function act(key: string, phase: string)
		local msg = Repair.advance(s, key)
		assert(s.phase == phase, key .. " skipped a repair step")
		return msg
	end
	act("doorSubmit", "Offer")
	act("doorAccept", "Inspect")
	act("doorInspect", "Diagnose")
	assert(
		act(if s.hinge then "doorLatch" else "doorHinge", "Diagnose") == "doorOtherCause",
		"Incorrect diagnosis accepted"
	)
	act(if s.hinge then "doorHinge" else "doorLatch", "Parts")
	assert(
		act(if s.hinge then "doorPlate" else "doorPin", "Parts") == "doorOtherPart",
		"Incorrect part accepted"
	)
	act(if s.hinge then "doorPin" else "doorPlate", "Align")
	assert(act("doorFasten", "Align") == "doorMiss", "Misaligned fitting accepted")
	for _ = 2, s.target do
		act("doorAdjust", "Align")
	end
	act("doorFasten", "Open")
	act("doorSubmit", "Open")
	act("doorOpen", "Close")
	act("doorSubmit", "Close")
	act("doorClose", "Submit")
	local before = Changes.capture(p)
	assert(
		not Economy.repairDoor(p, sequence + 1, 80) and Economy.repairDoor(p, sequence, 80),
		"Invalid repair sequence handling"
	)
	local batch = Changes.diff(before, Changes.capture(p))
	assert(
		batch and batch.changes[1].subject == "door-repair-v1" and batch.dollarsDelta == 65,
		"Wrong repair reward event"
	)
	p = Profile.copy(p)
	assert(
		p.doorsRepaired == sequence
			and p.progression.paintingXP == 0
			and not Economy.repairDoor(p, sequence, 81),
		"Repair receipt failed replay or XP check"
	)
end
run(1)
assert(
	Economy.deliverParcel(p, 1, 81) and Economy.deliverAssembly(p, "shelf", 1, 0, 82),
	"Other professions lost after repair"
)
assert(Profile.copy(p).schemaVersion == 8, "Profile downgraded after repair")
run(2)
local full = Profile.copy(p)
full.wallet.dollars = Config.maxDollars
assert(
	not Economy.repairDoor(full, 3, 83) and full.doorsRepaired == 2,
	"Wallet cap advanced repair"
)
full.wallet.dollars = Config.maxDollars - Config.pairedDoorPay.dollars + 1
assert(
	not Economy.repairDoor(full, 3, 83) and full.doorsRepaired == 2,
	"Paired price bypassed wallet cap"
)
local sixth = Repair.new(6)
assert(
	sixth.paired and sixth.hinge and sixth.target == 3,
	"Even-numbered paired repair skipped the hinge"
)
local legacy = Profile.copy(p)
assert(Economy.repairDoor(legacy, 3, 83), "Could not prepare historical third receipt")
local receipt = legacy.recentOperations[#legacy.recentOperations]
legacy.wallet.dollars -= receipt.dollarsDelta - Config.doorPay.dollars
legacy.progression.xp -= receipt.xpDelta - Config.doorPay.xp
receipt.dollarsDelta, receipt.xpDelta = Config.doorPay.dollars, Config.doorPay.xp
legacy = Profile.copy(legacy)
assert(
	legacy.doorsRepaired == 3
		and not Economy.repairDoor(legacy, 3, 84)
		and Repair.pay(4).dollars == 65,
	"Legacy repair repriced or reopened"
)
for _, fault in { "version", "serial", "counter", "receipt" } do
	local invalid = Profile.copy(p)
	if fault == "counter" then
		invalid.doorsRepaired = nil
	elseif fault == "version" then
		invalid.schemaVersion = 7
	elseif fault == "receipt" then
		invalid.recentOperations[1].subjectId = "bike-parcel-v1"
	else
		invalid.recentOperations[1].operationId = "door:3"
	end
	assert(Profile.decode(invalid, 110) == nil, "Invalid repair profile accepted")
end
for _, keys in Repair.choices do
	for _, key in keys do
		assert(
			Strings.text("ru", key) ~= key and Strings.text("ru", key) ~= Strings.text("en", key),
			"Repair prompt lacks translation"
		)
	end
end
print(
	"PASS door repair: two faults, corrective feedback, alignment, functional check, migration and single payment"
)
