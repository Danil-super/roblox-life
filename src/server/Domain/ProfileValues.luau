--!strict
-- Shared scalar validation; preserve historical profile semantics.
local Values = {}

function Values.integer(value: unknown, minimum: number, maximum: number): boolean
	return type(value) == "number"
		and value == value
		and value >= minimum
		and value <= maximum
		and value % 1 == 0
end

function Values.identifier(value: unknown): boolean
	return type(value) == "string"
		and #value > 0
		and #value <= 96
		and string.match(value, "^[%w_:%-]+$") ~= nil
end

return table.freeze(Values)
