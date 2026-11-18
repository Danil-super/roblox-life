--!strict
local Sites = {}
export type Kind = "Workshop" | "Courier" | "Repair"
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
			step = depot:GetAttribute("Phase")
			local post = depot:FindFirstChild("Pickup")
			part = if post then post:FindFirstChild("Plate") else nil
			offset = Vector3.new(0, 0, 2)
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
