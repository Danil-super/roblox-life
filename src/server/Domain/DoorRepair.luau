--!strict
local Config = require("./EconomyConfig")
local Plan = require("./DistrictPlan")
local Repair = {}
export type State = {
	phase: string,
	hinge: boolean,
	paired: boolean,
	position: number,
	target: number,
	notches: number,
	novice: boolean,
}
function Repair.paired(sequence: number): boolean
	return sequence % 3 == 0
end
function Repair.pay(sequence: number, precision: boolean?): typeof(Config.doorPay)
	return if Repair.paired(sequence)
		then Config.pairedDoorPay
		elseif precision then Config.precisionDoorPay
		else Config.doorPay
end
function Repair.new(sequence: number): State
	local paired = Repair.paired(sequence)
	local hinge = paired or sequence % 2 == 1
	return {
		phase = "Offer",
		hinge = hinge,
		paired = paired,
		position = 1,
		target = if hinge then 3 else 2,
		notches = 3,
		novice = sequence == 1,
	}
end

function Repair.generated(userId: number, sequence: number): State
	local work = Repair.new(sequence)
	local seed = Plan.seed(userId, sequence)
	if not work.paired and (sequence == 4 or (sequence > 4 and seed % 2 == 0)) then
		work.notches, work.target = 4, 2 + seed % 3
	end
	return work
end

local hingePlan = Plan.chain(
	{ "Inspect", "Pin", "Align", "Swing", "Handover" },
	{ "Stand", "Hinge", "Guide", "Stand", "Stand" }
)
local latchPlan = Plan.chain(
	{ "Inspect", "Plate", "Align", "Swing", "Handover" },
	{ "Stand", "Latch", "Guide", "Stand", "Stand" }
)
local pairedPlan = Plan.chain(
	{ "Inspect", "Pin", "AlignPin", "SwingPin", "Plate", "AlignPlate", "SwingPlate", "Handover" },
	{ "Stand", "Hinge", "Guide", "Stand", "Latch", "Guide", "Stand", "Stand" }
)

function Repair.valid(work: State, assets: Plan.Assets): boolean
	return (work.notches ~= 4 or assets.Scale == true)
		and Plan.valid(
			if work.paired then pairedPlan elseif work.hinge then hingePlan else latchPlan,
			assets
		)
end

function Repair.template(work: State): string
	return if work.paired
		then "door-paired-v1"
		elseif work.notches == 4 then "door-precision-v1"
		elseif work.hinge then "door-hinge-v1"
		else "door-latch-v1"
end
local choices: { [string]: { string } } = {
	Offer = { "doorAccept" },
	Inspect = { "doorInspect" },
	Diagnose = { "doorHinge", "doorLatch" },
	Parts = { "doorPin", "doorPlate" },
	Align = { "doorAdjust", "doorFasten" },
	Open = { "doorOpen" },
	Close = { "doorClose" },
	Submit = { "doorSubmit" },
	Paid = { "doorAccept" },
}
Repair.choices = choices
local nextPhase = {
	Offer = "Inspect",
	Inspect = "Diagnose",
	Diagnose = "Parts",
	Parts = "Align",
	Open = "Close",
	Close = "Submit",
}
function Repair.advance(s: State, action: string): string?
	if not table.find(choices[s.phase], action) then
		return nil
	end
	if s.phase == "Diagnose" and action ~= (if s.hinge then "doorHinge" else "doorLatch") then
		return "doorOtherCause"
	end
	if s.phase == "Parts" and action ~= (if s.hinge then "doorPin" else "doorPlate") then
		return "doorOtherPart"
	end
	if s.phase == "Align" then
		if action == "doorAdjust" then
			s.position = s.position % s.notches + 1
		elseif s.position == s.target then
			s.phase = "Open"
		else
			return "doorMiss"
		end
	elseif s.phase == "Close" and s.paired and s.hinge then
		s.hinge = false
		s.position, s.target = 1, 2
		s.phase = "Diagnose"
		return "doorStillSticks"
	elseif nextPhase[s.phase] then
		s.phase = nextPhase[s.phase]
	end
	return nil
end
return Repair
