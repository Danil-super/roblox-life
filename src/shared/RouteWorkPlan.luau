--!strict
-- A coherent, passive projection of the current logistics attempt, not a save,
-- reward calculation, or instruction to move/confirm anything.
export type Observation = {
	raw: unknown,
	token: unknown,
	kind: unknown,
	phase: unknown,
	stage: unknown,
	address: unknown,
	quote: unknown,
	rent: unknown,
	across: unknown,
	sortRequired: unknown,
	fragile: unknown,
	tall: unknown,
	strapsRequired: unknown,
	template: unknown,
}
export type Status = "Done" | "Current" | "Next"
export type Progress = {
	keys: { string },
	states: { Status },
	current: number,
}
type Projection = { raw: string, keys: { string }, current: number }
local Plan = {}
local MAX = 9007199254740991
local courierRows: { [string]: { string } } = {
	parcel = { "courierPickup", "courierStrap", "courierPedal", "courierUnload", "courierSubmit" },
	ceramic = {
		"courierPack",
		"courierPickup",
		"courierStrap",
		"courierPedal",
		"courierUnload",
		"courierSubmit",
	},
	sorted = {
		"courierPlanSortLift",
		"courierStrap",
		"courierPedal",
		"courierUnload",
		"courierSubmit",
	},
	sortedCeramic = {
		"courierSort",
		"courierPack",
		"courierPickup",
		"courierStrap",
		"courierPedal",
		"courierUnload",
		"courierSubmit",
	},
}
local movingRows: { [string]: { string } } = {
	cabinet = { "moveSelect", "movePickup", "moveLoad", "moveRide", "moveUnload", "moveSubmit" },
	wardrobe = {
		"moveSelect",
		"movePickup",
		"moveTilt",
		"moveLoad",
		"moveRide",
		"moveUnload",
		"moveSubmit",
	},
	securedCabinet = {
		"moveSelect",
		"movePickup",
		"moveLoad",
		"moveSecure",
		"moveRide",
		"moveUnload",
		"moveSubmit",
	},
}
local function integer(value: number, minimum: number): boolean
	return value >= minimum and value <= MAX and value % 1 == 0
end
local function projection(observation: Observation): Projection?
	local token, kind, phase, stage =
		observation.token, observation.kind, observation.phase, observation.stage
	local address, quote = observation.address, observation.quote
	if
		type(token) ~= "string"
		or #token == 0
		or #token > 36
		or not string.match(token, "^[%w_%-]+$")
		or (kind ~= "Courier" and kind ~= "Moving")
		or type(phase) ~= "string"
		or type(stage) ~= "string"
		or type(address) ~= "number"
		or not integer(address, 1)
		or type(quote) ~= "number"
		or not integer(quote, 1)
	then
		return nil
	end
	local variant: string, keys: { string }
	local currentKey = ""
	local rentField, acrossField = "-", "-"
	if kind == "Courier" then
		local sorted, fragile, across =
			observation.sortRequired, observation.fragile, observation.across
		if type(sorted) ~= "boolean" or type(fragile) ~= "boolean" or type(across) ~= "boolean" then
			return nil
		end
		variant = if sorted
			then (if fragile then "sortedCeramic" else "sorted")
			else (if fragile then "ceramic" else "parcel")
		keys = courierRows[variant]
		acrossField = if across then "1" else "0"
		if phase == "Sort" and stage == "Sort" and sorted then
			currentKey = if fragile then "courierSort" else "courierPlanSortLift"
		elseif phase == "Pack" and stage == "Pack" and fragile then
			currentKey = "courierPack"
		elseif phase == "Pickup" and stage == "Pickup" then
			-- A correct ordinary sort lifts the parcel in the same action.
			-- A respawn can return it to pickup; that same milestone is current again.
			currentKey = if sorted and not fragile then "courierPlanSortLift" else "courierPickup"
		elseif phase == "Carry" and (stage == "Carry" or stage == "OwnCarry") then
			currentKey = "courierStrap"
		elseif
			phase == "Loaded" and (stage == "Mount" or stage == "OwnMount" or stage == "Ride")
		then
			currentKey = "courierPedal"
		elseif phase == "Loaded" and stage == "Unload" then
			currentKey = "courierUnload"
		elseif phase == "Handover" and stage == "Handover" then
			currentKey = "courierSubmit"
		end
	else
		local tall, straps, rent = observation.tall, observation.strapsRequired, observation.rent
		if
			type(tall) ~= "boolean"
			or type(straps) ~= "boolean"
			or (tall and straps)
			or type(rent) ~= "number"
			or not integer(rent, 0)
			or (straps and rent == 0)
			or (phase == "Rent" and rent == 0)
			or ((stage == "OwnTilt" or stage == "OwnCarry" or stage == "OwnMount") and rent ~= 0)
			or ((stage == "Tilt" or stage == "Carry" or stage == "Mount") and rent == 0)
		then
			return nil
		end
		local template = if tall
			then "move-wardrobe-v1"
			elseif straps then "move-secured-v1"
			else "move-cabinet-v1"
		if observation.template ~= template then
			return nil
		end
		variant = if tall then "wardrobe" elseif straps then "securedCabinet" else "cabinet"
		keys = movingRows[variant]
		rentField = string.format("%d", rent)
		if phase == "Rent" and stage == "Rent" then
			currentKey = "moveSelect"
		elseif phase == "Pickup" and stage == "Pickup" then
			currentKey = "movePickup"
		elseif phase == "Carry" and (stage == "Tilt" or stage == "OwnTilt") and tall then
			currentKey = "moveTilt"
		elseif phase == "Carry" and (stage == "Carry" or stage == "OwnCarry") then
			currentKey = "moveLoad"
		elseif phase == "Secure" and stage == "Secure" and straps then
			currentKey = "moveSecure"
		elseif
			phase == "Loaded" and (stage == "Mount" or stage == "OwnMount" or stage == "Ride")
		then
			currentKey = "moveRide"
		elseif phase == "Loaded" and stage == "Unload" then
			currentKey = "moveUnload"
		elseif phase == "Handover" and stage == "Handover" then
			currentKey = "moveSubmit"
		end
	end
	if currentKey == "" then
		return nil
	end
	local current = 0
	for index, key in keys do
		if key == currentKey then
			current = index
			break
		end
	end
	if current == 0 then
		return nil
	end
	return {
		raw = string.format(
			"1|%s|%s|%s|%s|%s|%d|%d|%s|%s",
			token,
			kind,
			phase,
			stage,
			variant,
			address,
			quote,
			rentField,
			acrossField
		),
		keys = keys,
		current = current,
	}
end
function Plan.encode(observation: Observation): string?
	local plan = projection(observation)
	return if plan then plan.raw else nil
end
function Plan.evaluate(observation: Observation): Progress?
	local raw = observation.raw
	if type(raw) ~= "string" or #raw > 180 then
		return nil
	end
	local plan = projection(observation)
	-- Re-encode the current public facts. An atomic payload from another attempt,
	-- a previous stage, or partially replicated quote/variant cannot match.
	if not plan or raw ~= plan.raw then
		return nil
	end
	local states: { Status } = {}
	for index = 1, #plan.keys do
		states[index] = if index < plan.current
			then "Done"
			elseif index == plan.current then "Current"
			else "Next"
	end
	return { keys = table.clone(plan.keys), states = states, current = plan.current }
end
return table.freeze(Plan)
