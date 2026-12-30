--!strict
-- A coherent read-only plan from the public facts of an ordinary repair.
-- Never encode the fault, replacement answer, target notch or diagnostic cue.
export type Observation = {
	raw: unknown,
	token: unknown,
	kind: unknown,
	phase: unknown,
	round: unknown,
	paired: unknown,
	quote: unknown,
	action: unknown,
}
export type Status = "Done" | "Current" | "Next"
export type Progress = {
	keys: { string },
	states: { Status },
	current: number,
	counts: { number },
	totals: { number },
	checked: number,
	checkTotal: number,
	quote: number,
	titleKey: string,
	summaryKey: string,
}
type Projection = {
	raw: string,
	keys: { string },
	current: number,
	round: number,
	rounds: number,
	quote: number,
	door: boolean,
}
local Plan = {}
local MAX_QUOTE = 9007199254740991
local doorRows = {
	"doorPlanInspect",
	"doorPlanDiagnose",
	"doorPlanPart",
	"doorPlanFasten",
	"doorPlanOpen",
	"doorPlanClose",
	"doorPlanSubmit",
}
local lampRows = {
	"lampPlanInspect",
	"lampPlanDiagnose",
	"lampPlanReplace",
	"lampPlanLow",
	"lampPlanHigh",
	"lampPlanSubmit",
}
local doorPhases: { [string]: number? } = {
	Inspect = 1,
	Diagnose = 2,
	Parts = 3,
	Align = 4,
	Open = 5,
	Close = 6,
	Submit = 7,
}
local lampPhases: { [string]: number? } = {
	Inspect = 1,
	Diagnose = 2,
	Replace = 3,
	Low = 4,
	High = 5,
	Submit = 6,
}
local lampActions: { [string]: string? } = {
	Inspect = "lampInspect",
	Diagnose = "lampDiagnose",
	Replace = "lampReplace",
	Low = "lampLow",
	High = "lampHigh",
	Submit = "lampSubmit",
}
local function project(observation: Observation): Projection?
	local token, kind, phase = observation.token, observation.kind, observation.phase
	local round, quote = observation.round, observation.quote
	if
		type(token) ~= "string"
		or #token == 0
		or #token > 36
		or not string.match(token, "^[%w_%-]+$")
		or (kind ~= "Door" and kind ~= "Lamp")
		or type(phase) ~= "string"
		or type(round) ~= "number"
		or (round ~= 1 and round ~= 2)
		or type(quote) ~= "number"
		or not (quote >= 1 and quote <= MAX_QUOTE and quote % 1 == 0)
	then
		return nil
	end
	local door = kind == "Door"
	local rounds, current, keys
	if door then
		if type(observation.paired) ~= "boolean" or observation.action ~= nil then
			return nil
		end
		rounds = if observation.paired then 2 else 1
		current, keys = doorPhases[phase], doorRows
		if (round == 2 and phase == "Inspect") or (round < rounds and phase == "Submit") then
			return nil
		end
	else
		if observation.paired ~= nil or observation.action ~= lampActions[phase] then
			return nil
		end
		rounds, current, keys = 1, lampPhases[phase], lampRows
	end
	if not current or round > rounds then
		return nil
	end
	return {
		raw = string.format("1|%s|%s|%s|%d|%d|%d", token, kind, phase, round, rounds, quote),
		keys = keys,
		current = current,
		round = round,
		rounds = rounds,
		quote = quote,
		door = door,
	}
end
function Plan.encode(observation: Observation): string?
	local plan = project(observation)
	return if plan then plan.raw else nil
end
function Plan.evaluate(observation: Observation): Progress?
	local raw = observation.raw
	if type(raw) ~= "string" or #raw > 160 then
		return nil
	end
	local plan = project(observation)
	if not plan or raw ~= plan.raw then
		return nil
	end
	local states: { Status }, counts: { number }, totals: { number } = {}, {}, {}
	for i = 1, #plan.keys do
		local repeated = plan.door and i >= 2 and i <= 6
		local total = if repeated then plan.rounds else 1
		local done = (if repeated then plan.round - 1 else 0) + (if i < plan.current then 1 else 0)
		totals[i], counts[i] = total, done
		states[i] = if i == plan.current then "Current" elseif done == total then "Done" else "Next"
	end
	return {
		keys = table.clone(plan.keys),
		states = states,
		current = plan.current,
		counts = counts,
		totals = totals,
		checked = if plan.door then counts[6] else counts[4] + counts[5],
		checkTotal = if plan.door then plan.rounds else 2,
		quote = plan.quote,
		titleKey = if plan.door then "doorRepairPlanTitle" else "lampRepairPlanTitle",
		summaryKey = if plan.door then "doorRepairPlanSummary" else "lampRepairPlanSummary",
	}
end
return table.freeze(Plan)
