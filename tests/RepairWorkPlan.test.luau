--!strict
local Plan = require("../src/shared/RepairWorkPlan")
local Door = require("../src/server/Domain/DoorRepair")
local Lamp = require("../src/server/Domain/LampRepair")

local function observeDoor(work: Door.State, sequence: number, token: string?): Plan.Observation
	local observation: Plan.Observation = {
		raw = nil,
		token = token or "door-attempt",
		kind = "Door",
		phase = work.phase,
		round = if work.paired and not work.hinge then 2 else 1,
		paired = work.paired,
		quote = Door.pay(sequence, work.notches == 4).dollars,
		action = nil,
	}
	observation.raw = Plan.encode(observation)
	return observation
end
local function doorView(work: Door.State, sequence: number): Plan.Progress
	return assert(
		Plan.evaluate(observeDoor(work, sequence)),
		"Active door must have a viable work plan"
	)
end
local function countsEqual(a: Plan.Progress, b: Plan.Progress): boolean
	if a.current ~= b.current or a.checked ~= b.checked then
		return false
	end
	for i, value in a.counts do
		if b.counts[i] ~= value or b.states[i] ~= a.states[i] then
			return false
		end
	end
	return true
end
for sequence = 1, 4 do
	local work = Door.generated(18, sequence)
	assert(not observeDoor(work, sequence).raw, "An offered door must not show an active plan")
	Door.advance(work, "doorAccept")
	local first = doorView(work, sequence)
	assert(first.current == 1 and first.checked == 0, "Inspection must be the first real milestone")
	local firstRaw =
		assert(observeDoor(work, sequence).raw, "Inspect state must publish a snapshot") :: string
	assert(
		not string.find(firstRaw, "hinge") and not string.find(firstRaw, "latch"),
		"Door inspection snapshot disclosed the correct fitting"
	)
	Door.advance(work, "doorInspect")
	local total = if work.paired then 2 else 1
	for round = 1, total do
		local prior = doorView(work, sequence)
		assert(
			prior.current == 2 and prior.counts[2] == round - 1,
			"Diagnostic progress must count actual completed rounds"
		)
		local wrongCause = if work.hinge then "doorLatch" else "doorHinge"
		assert(
			Door.advance(work, wrongCause) == "doorOtherCause",
			"Wrong diagnosis must return its actual clue"
		)
		assert(countsEqual(doorView(work, sequence), prior), "Wrong cause advanced work")
		Door.advance(work, if work.hinge then "doorHinge" else "doorLatch")
		local part = doorView(work, sequence)
		assert(part.current == 3 and part.counts[2] == round, "Diagnosis was not completed")
		assert(
			part.states[2] == (if round == total then "Done" else "Next"),
			"One of two diagnosed faults must not complete the entire diagnostic milestone"
		)
		local wrongPart = if work.hinge then "doorPlate" else "doorPin"
		assert(
			Door.advance(work, wrongPart) == "doorOtherPart",
			"Wrong spare must stay in part selection"
		)
		assert(countsEqual(doorView(work, sequence), part), "Wrong spare advanced work")
		Door.advance(work, if work.hinge then "doorPin" else "doorPlate")
		local align = doorView(work, sequence)
		assert(
			align.current == 4 and align.counts[3] == round,
			"Part must be confirmed before alignment"
		)
		assert(Door.advance(work, "doorFasten") == "doorMiss", "Wrong alignment must be refused")
		assert(countsEqual(doorView(work, sequence), align), "Misalignment advanced work")
		while work.position ~= work.target do
			Door.advance(work, "doorAdjust")
			assert(
				countsEqual(doorView(work, sequence), align),
				"Adjusting without fastening advanced work"
			)
		end
		Door.advance(work, "doorFasten")
		local opening = doorView(work, sequence)
		assert(opening.current == 5 and opening.counts[4] == round, "Opening must follow fastening")
		Door.advance(work, "doorOpen")
		local closing = doorView(work, sequence)
		assert(
			closing.current == 6 and closing.counts[5] == round,
			"Open and close must be separate tests"
		)
		assert(
			closing.checked == round - 1,
			"Opening alone must not count as a finished fault check"
		)
		Door.advance(work, "doorClose")
		local afterClosing = doorView(work, sequence)
		assert(
			afterClosing.checked == round and afterClosing.checkTotal == total,
			"Closing must confirm exactly one check"
		)
		if round < total then
			assert(
				afterClosing.current == 2 and afterClosing.states[7] == "Next",
				"First paired close cannot permit handover"
			)
			for i = 2, 6 do
				assert(
					afterClosing.counts[i] == 1 and afterClosing.totals[i] == 2,
					"Paired round lost completed work"
				)
				assert(afterClosing.states[i] ~= "Done", "Only one of two faults was checked")
			end
		else
			assert(
				afterClosing.current == 7 and afterClosing.states[7] == "Current",
				"Handover must still be a separate action"
			)
			for i = 1, 6 do
				assert(
					afterClosing.states[i] == "Done",
					"All actual repair steps should be confirmed before handover"
				)
			end
		end
	end
	work.phase = "Paid"
	assert(not observeDoor(work, sequence).raw, "A paid door must never encode an active plan")
end

local function observeLamp(work: Lamp.Work, token: string?): Plan.Observation
	local observation: Plan.Observation = {
		raw = nil,
		token = token or "lamp-attempt",
		kind = "Lamp",
		phase = work.stage,
		round = 1,
		paired = nil,
		quote = 90,
		action = Lamp.actions[work.stage],
	}
	observation.raw = Plan.encode(observation)
	return observation
end
local function lampView(work: Lamp.Work): Plan.Progress
	return assert(Plan.evaluate(observeLamp(work)), "Active lamp must have a viable plan")
end
for sequence = 1, 2 do
	local work = Lamp.new(sequence)
	assert(not observeLamp(work).raw, "Offered lamp must not show an active plan")
	Lamp.advance(work, "lampAccept")
	local first = lampView(work)
	assert(
		first.current == 1 and first.checked == 0,
		"Diagnostic must be current before indicator is read"
	)
	local raw = assert(observeLamp(work).raw, "Active lamp must publish a snapshot") :: string
	assert(
		not string.find(raw, "Emitter") and not string.find(raw, "Control"),
		"Inspect snapshot leaked a fault answer"
	)
	Lamp.advance(work, "lampInspect")
	local diagnosis = lampView(work)
	assert(diagnosis.current == 2, "Run diagnostic must lead to the signal check")
	assert(
		Lamp.advance(work, if work.emitter then "lampTraceControl" else "lampTraceEmitter")
			== "lampWrongSignal",
		"Wrong signal must be rejected"
	)
	assert(countsEqual(lampView(work), diagnosis), "Wrong signal advanced lamp work")
	Lamp.advance(work, if work.emitter then "lampTraceEmitter" else "lampTraceControl")
	local replacement = lampView(work)
	assert(replacement.current == 3, "Diagnosis must lead to module replacement")
	assert(
		Lamp.advance(work, if work.emitter then "lampFitControl" else "lampFitEmitter")
			== "lampWrongPart",
		"Wrong module must be rejected"
	)
	assert(countsEqual(lampView(work), replacement), "Wrong module advanced the plan")
	Lamp.advance(work, if work.emitter then "lampFitEmitter" else "lampFitControl")
	local low = lampView(work)
	assert(low.current == 4 and low.checked == 0, "Fitting a module is not a light test")
	Lamp.advance(work, "lampLow")
	local high = lampView(work)
	assert(
		high.current == 5 and high.checked == 1 and high.states[5] == "Current",
		"Entering High is not completing the second test"
	)
	Lamp.advance(work, "lampHigh")
	local handover = lampView(work)
	assert(
		handover.current == 6 and handover.checked == 2 and handover.states[6] == "Current",
		"Two tests must not imply actual handover"
	)
	work.stage = "Paid"
	assert(not observeLamp(work).raw, "Paid lamp must not show an active plan")
end

local door = Door.new(3)
door.phase = "Diagnose"
local oldRound = observeDoor(door, 3)
door.hinge = false
local newRound = observeDoor(door, 3)
assert(Plan.evaluate(newRound), "The second paired round must remain visible")
local mixed = table.clone(newRound)
mixed.raw = oldRound.raw
assert(not Plan.evaluate(mixed), "A stale same-phase previous round must be rejected")
for _, change in
	{
		{ "raw", "1|token|Door|Diagnose|2|2|100|extra" },
		{ "token", "new-token" },
		{ "kind", "Lamp" },
		{ "phase", "Parts" },
		{ "round", 1 },
		{ "paired", false },
		{ "quote", 65 },
		{ "action", "doorHinge" },
	}
do
	local partial = table.clone(newRound) :: { [string]: unknown }
	partial[change[1] :: string] = change[2]
	assert(not Plan.evaluate(partial :: any), "A mixed repair snapshot must not be displayed")
end
for _, field in { "raw", "token", "kind", "phase", "round", "paired", "quote" } do
	local absent = table.clone(newRound) :: { [string]: unknown }
	absent[field] = nil
	assert(
		not Plan.evaluate(absent :: any),
		"Missing public attribute must hide the repair plan: " .. field
	)
end
local impossible = table.clone(newRound)
impossible.round, impossible.phase = 1, "Submit"
assert(not Plan.encode(impossible), "First paired round must not permit Submit")
impossible.round, impossible.phase = 2, "Inspect"
assert(not Plan.encode(impossible), "The second round must not require another inspection")
impossible.round, impossible.phase, impossible.paired = 2, "Diagnose", false
assert(not Plan.encode(impossible), "Single-fault door cannot have a second round")
local lamp = Lamp.new(1)
lamp.stage = "High"
local lampObservation = observeLamp(lamp)
assert(Plan.evaluate(lampObservation), "Coherent second-light-test snapshot should resolve")
lampObservation.action = "lampLow"
assert(not Plan.evaluate(lampObservation), "Stale action must hide the lamp plan")
lampObservation.action, lampObservation.phase = "lampHigh", "Paid"
assert(not Plan.evaluate(lampObservation), "Terminal lamp attributes must hide its plan")
print("PASS RepairWorkPlan: paired rounds, two light tests, neutral cues, stale and partial state")
