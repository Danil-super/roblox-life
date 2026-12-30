--!strict
-- A coherent read-only projection of the current, server-owned assembly attempt.
-- This is not a profile field or an instruction to advance/pay a job.
export type Status = "Done" | "Current" | "Next"
export type Observation = {
	raw: unknown,
	token: unknown,
	phase: unknown,
	kit: unknown,
	step: unknown,
	mistakes: unknown,
	quote: unknown,
}
export type Progress = {
	kit: string,
	current: number,
	completed: number,
	states: { Status },
	units: number,
	totalUnits: number,
	mistakes: number,
	quote: number,
}
type Spec = { check: number, verify: number, units: number }
local specs: { [string]: Spec? } = {
	stool = { check = 15, verify = 15, units = 4 },
	shelf = { check = 12, verify = 12, units = 3 },
	cabinet = { check = 13, verify = 12, units = 3 },
}
local Plan = {}
local MAX_QUOTE = 9007199254740991
local function integer(value: number, minimum: number, maximum: number): boolean
	return value >= minimum and value <= maximum and value % 1 == 0
end
local function valid(
	token: string,
	kit: string,
	step: number,
	check: number,
	verify: number,
	mistakes: number,
	quote: number
): Spec?
	local spec = specs[kit]
	if
		not spec
		or #token == 0
		or #token > 36
		or not string.match(token, "^[%w_%-]+$")
		or check ~= spec.check
		or verify ~= spec.verify
		or not integer(step, 1, check + 1)
		or not integer(mistakes, 0, 999)
		or not integer(quote, 0, MAX_QUOTE)
	then
		return nil
	end
	return spec
end
function Plan.encode(
	token: string,
	kit: string,
	step: number,
	check: number,
	verify: number,
	mistakes: number,
	quote: number
): string?
	if not valid(token, kit, step, check, verify, mistakes, quote) then
		return nil
	end
	return string.format("1|%s|%s|%d|%d|%d|%d|%d", token, kit, step, check, verify, mistakes, quote)
end
local function numberField(value: string): number?
	return if string.match(value, "^%d+$") then tonumber(value) else nil
end
function Plan.evaluate(observation: Observation): Progress?
	local raw = observation.raw
	if observation.phase ~= "Active" or type(raw) ~= "string" or #raw > 160 then
		return nil
	end
	local fields = string.split(raw, "|")
	if #fields ~= 8 or fields[1] ~= "1" then
		return nil
	end
	local token, kit = fields[2], fields[3]
	local step, check, verify =
		numberField(fields[4]), numberField(fields[5]), numberField(fields[6])
	local mistakes, quote = numberField(fields[7]), numberField(fields[8])
	if
		not step
		or not check
		or not verify
		or not mistakes
		or not quote
		or observation.token ~= token
		or observation.kit ~= kit
		or observation.step ~= step
		or observation.mistakes ~= mistakes
		or observation.quote ~= quote
	then
		return nil
	end
	local spec = valid(token, kit, step, check, verify, mistakes, quote)
	if not spec then
		return nil
	end
	local current = if step == 1
		then 1
		elseif step == 2 then 2
		elseif step < verify then 3
		elseif step <= check then 4
		else 5
	local states: { Status } = {}
	for index = 1, 5 do
		states[index] = if index < current
			then "Done"
			elseif index == current then "Current"
			else "Next"
	end
	local units = if kit == "cabinet"
		then (if step >= 6 then 1 else 0) + (if step >= 9 then 1 else 0) + (if step >= 12
			then 1
			else 0)
		else math.clamp(math.floor((step - 3) / 3), 0, spec.units)
	return {
		kit = kit,
		current = current,
		completed = current - 1,
		states = states,
		units = units,
		totalUnits = spec.units,
		mistakes = mistakes,
		quote = quote,
	}
end
return table.freeze(Plan)
