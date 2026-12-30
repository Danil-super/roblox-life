--!strict
-- The public site phase describes checkpoints for a single solo project.
-- Do not infer completion from an action prompt, wall coverage, or local history.
export type Observation = {
	kind: unknown,
	phase: unknown,
	quote: unknown,
	available: unknown,
}
export type Status = "Done" | "Current" | "Next"
export type Progress = {
	keys: { string },
	states: { Status },
	current: number,
}
local Plan = {}
local MAX = 9007199254740991
local nookPhases: { [string]: number? } = {
	Collect = 1,
	Carry = 1,
	Delivered = 2,
	Busy = 2,
	Painting = 2,
	Painted = 3,
	LightTest = 3,
	Furnished = 4,
}
local atelierPhases: { [string]: number? } = {
	Assemble = 1,
	Pack = 2,
	Pickup = 2,
	Carry = 2,
	Ready = 3,
}
function Plan.evaluate(observation: Observation): Progress?
	local kind, phase, quote = observation.kind, observation.phase, observation.quote
	if
		observation.available ~= true
		or (kind ~= "Renovation" and kind ~= "Atelier")
		or type(phase) ~= "string"
		or type(quote) ~= "number"
		or not (quote >= 1 and quote <= MAX and quote % 1 == 0)
	then
		return nil
	end
	local phases = if kind == "Renovation" then nookPhases else atelierPhases
	local current = phases[phase]
	if not current then
		return nil
	end
	-- Keep the furnishing group neutral when complete: a legacy Furnished
	-- project may legitimately not have required a reading light check.
	local keys: { string } = if kind == "Renovation"
		then {
			"nookPlanDeliver",
			if phase == "Busy" then "nookBusy" else "nookPlanPaint",
			if phase == "Painted"
				then "nookPlanShelf"
				elseif phase == "LightTest" then "nookPlanLight"
				else "nookPlanFurnish",
			"nookSubmit",
		}
		else { "atelierPlanCabinet", "atelierPlanSupplies", "atelierSubmit" }
	local states: { Status } = {}
	for i in keys do
		states[i] = if i < current then "Done" elseif i == current then "Current" else "Next"
	end
	return { current = current, keys = keys, states = states }
end
return table.freeze(Plan)
