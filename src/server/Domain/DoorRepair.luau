--!strict
local Config = require("./EconomyConfig")
local Repair = {}
export type State = {
	phase: string,
	hinge: boolean,
	paired: boolean,
	position: number,
	target: number,
	novice: boolean,
}
function Repair.paired(sequence: number): boolean
	return sequence % 3 == 0
end
function Repair.pay(sequence: number): typeof(Config.doorPay)
	return if Repair.paired(sequence) then Config.pairedDoorPay else Config.doorPay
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
		novice = sequence == 1,
	}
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
			s.position = s.position % 3 + 1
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
