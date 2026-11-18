--!strict
local Sites = {}
export type Kind = "Workshop" | "Courier" | "Repair"
local courierSteps: { [string]: { group: string, part: string, label: string, action: string } } = {
	Pickup = {
		group = "Pickup",
		part = "Plate",
		label = "districtCourier",
		action = "courierPickup",
	},
	Carry = { group = "CargoBike", part = "Rack", label = "cargoRack", action = "courierStrap" },
	Mount = { group = "CargoBike", part = "Saddle", label = "cargoBike", action = "courierMount" },
	Ride = {
		group = "Recipient",
		part = "Plate",
		label = "parcelRecipient",
		action = "courierPedal",
	},
	Unload = {
		group = "Recipient",
		part = "Plate",
		label = "parcelRecipient",
		action = "courierUnload",
	},
	Handover = {
		group = "Recipient",
		part = "Plate",
		label = "parcelRecipient",
		action = "courierSubmit",
	},
}
Sites.courierSteps = courierSteps
function Sites.station(room: Instance, kind: string): (BasePart?, (number | string)?, Vector3?)
	local part: Instance?, step: unknown, offset: Vector3?
	if kind == "Workshop" then
		local bench = room:FindFirstChild("StoolBench")
		step = if bench then bench:GetAttribute("Step") else nil
		part = room:FindFirstChild("Desk")
		offset = Vector3.new(-2.7, 0, 2.4)
	elseif kind == "Repair" then
		local door = room:FindFirstChild("RepairDoor")
		step = if door then door:GetAttribute("Phase") else nil
		part = if door then door:FindFirstChild("WorkPoint") else nil
		offset = Vector3.new(0, 0, 2)
	elseif kind == "Courier" then
		local depot = room:FindFirstChild("Courier")
		if depot then
			step = depot:GetAttribute("RouteStage")
			local info = if type(step) == "string" then courierSteps[step] else nil
			if info or step == "Offer" or step == "Paid" then
				local group = depot:FindFirstChild(if info then info.group else "Pickup")
				part = if group
					then group:FindFirstChild(if info then info.part else "Plate")
					else nil
				offset = Vector3.new(0, 0, if info and info.action == "courierPedal" then 4 else 2)
			end
		end
	end
	return if part and part:IsA("BasePart") then part else nil,
		if type(step) == "number" or type(step) == "string" then step else nil,
		offset
end
function Sites.canStart(room: Instance, kind: string): boolean
	local part, stage = Sites.station(room, kind)
	if not part then
		return false
	end
	if kind ~= "Workshop" then
		return stage == "Offer" or stage == "Paid"
	end
	if stage == 0 then
		return true
	end
	local point = part:FindFirstChild("WorkPoint")
	if point then
		for _, child in point:GetChildren() do
			if child:IsA("ProximityPrompt") and child:GetAttribute("ActionKey") == "kitAccept" then
				return true
			end
		end
	end
	return false
end
return Sites
