--!strict
local Repair = {}
export type State = {
	phase: string,
	hinge: boolean,
	position: number,
	target: number,
	novice: boolean,
}
function Repair.new(sequence: number): State
	return {
		phase = "Offer",
		hinge = sequence % 2 == 1,
		position = 1,
		target = if sequence % 2 == 1 then 3 else 2,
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
	elseif nextPhase[s.phase] then
		s.phase = nextPhase[s.phase]
	end
	return nil
end
return Repair
