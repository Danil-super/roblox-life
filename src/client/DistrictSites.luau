--!strict
local Sites = {}
export type Kind = "Workshop" | "Courier" | "Repair" | "Lamp" | "Moving" | "Renovation" | "Atelier"
type Step = { group: string, part: string, label: string, action: string }
local courierSteps: { [string]: Step } = {
	Sort = { group = "Pickup", part = "Plate", label = "districtCourier", action = "courierSort" },
	Pack = { group = "Pickup", part = "Plate", label = "districtCourier", action = "courierPack" },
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
courierSteps.OwnCarry =
	{ group = "PersonalRide", part = "Rack", label = "personalRack", action = "courierStrap" }
courierSteps.OwnMount =
	{ group = "PersonalRide", part = "Saddle", label = "personalRide", action = "courierOwnMount" }
local movingSteps: { [string]: Step } = {
	Tilt = { group = "CargoVan", part = "Bay", label = "moveBay", action = "moveTilt" },
	Rent = { group = "Pickup", part = "Plate", label = "districtMoving", action = "moveSelect" },
	Pickup = { group = "Pickup", part = "Plate", label = "districtMoving", action = "movePickup" },
	Carry = { group = "CargoVan", part = "Bay", label = "moveBay", action = "moveLoad" },
	Secure = { group = "CargoVan", part = "Bay", label = "moveBay", action = "moveSecure" },
	Mount = { group = "CargoVan", part = "Driver", label = "moveVan", action = "moveDrive" },
	OwnTilt = { group = "CompactVan", part = "Bay", label = "moveBay", action = "moveTilt" },
	OwnCarry = { group = "CompactVan", part = "Bay", label = "moveBay", action = "moveLoad" },
	OwnMount = {
		group = "CompactVan",
		part = "Driver",
		label = "moveOwnVan",
		action = "garageDrive",
	},
	Ride = { group = "Recipient", part = "Plate", label = "parcelRecipient", action = "moveRide" },
	Unload = {
		group = "Recipient",
		part = "Plate",
		label = "parcelRecipient",
		action = "moveUnload",
	},
	Handover = {
		group = "Recipient",
		part = "Plate",
		label = "parcelRecipient",
		action = "moveSubmit",
	},
}
local nookSteps = {
	Busy = { group = "Delivery", part = "", label = "nookRoom", action = "nookBusy" },
	Painting = { group = "Delivery", part = "", label = "nookRoom", action = "nookPainting" },
	Painted = { group = "ShelfPoint", part = "", label = "nookRoom", action = "kitUnpack" },
	LightTest = { group = "ShelfPoint", part = "", label = "nookRoom", action = "lampInspect" },
	Furnished = { group = "Brief", part = "", label = "nookRoom", action = "nookSubmit" },
	Completed = { group = "Brief", part = "", label = "nookRoom", action = "nookReviewResult" },
	Offer = { group = "Brief", part = "", label = "nookRoom", action = "nookAccept" },
	Collect = { group = "Depot", part = "Plate", label = "nookDepot", action = "nookLift" },
	Carry = { group = "Delivery", part = "", label = "nookRoom", action = "nookDeliver" },
	Delivered = { group = "Delivery", part = "", label = "nookRoom", action = "nookStartPaint" },
}
local atelierSteps: { [string]: Step } = {
	Offer = { group = "Brief", part = "", label = "atelierRoom", action = "atelierAccept" },
	Assemble = { group = "WorkPoint", part = "", label = "atelierRoom", action = "kitUnpack" },
	Pack = { group = "Depot", part = "Plate", label = "atelierDepot", action = "atelierPack" },
	Pickup = { group = "Depot", part = "Plate", label = "atelierDepot", action = "atelierLift" },
	Carry = { group = "Delivery", part = "", label = "atelierRoom", action = "atelierStock" },
	Ready = { group = "Brief", part = "", label = "atelierRoom", action = "atelierSubmit" },
	Completed = { group = "Brief", part = "", label = "atelierRoom", action = "atelierReview" },
}
function Sites.deliveryStep(kind: string, stage: unknown, station: BasePart?): Step?
	if type(stage) ~= "string" then
		return nil
	end
	if kind == "Renovation" and (stage == "Painted" or stage == "LightTest") and station then
		local action = station:GetAttribute("ActionKey")
		if type(action) == "string" then
			return { group = "ShelfPoint", part = "", label = "nookRoom", action = action }
		end
	end
	if kind == "Atelier" then
		local action = if stage == "Assemble" and station
			then station:GetAttribute("ActionKey")
			else nil
		return if type(action) == "string"
			then { group = "WorkPoint", part = "", label = "atelierRoom", action = action }
			else atelierSteps[stage]
	end
	return if kind == "Moving"
		then movingSteps[stage]
		elseif kind == "Renovation" then nookSteps[stage]
		elseif kind == "Courier" then courierSteps[stage]
		else nil
end
function Sites.station(room: Instance, kind: string): (BasePart?, (number | string)?, Vector3?)
	local part: Instance?, step: unknown, offset: Vector3?
	if kind == "Workshop" then
		local bench = room:FindFirstChild("StoolBench")
		step = if bench then bench:GetAttribute("Step") else nil
		part = room:FindFirstChild("Desk")
		offset = Vector3.new(-2.7, 0, 2.4)
	elseif kind == "Repair" or kind == "Lamp" then
		local door = room:FindFirstChild(if kind == "Lamp" then "LampBench" else "RepairDoor")
		step = if door then door:GetAttribute("Phase") else nil
		part = if door then door:FindFirstChild("WorkPoint") else nil
		offset = Vector3.new(0, 0, 2)
	elseif kind == "Courier" or kind == "Moving" or kind == "Renovation" or kind == "Atelier" then
		local depot = room:FindFirstChild(kind)
		if depot then
			step = depot:GetAttribute(
				if kind == "Renovation" or kind == "Atelier" then "Phase" else "RouteStage"
			)
			local info = Sites.deliveryStep(kind, step)
			if info or step == "Offer" or step == "Paid" then
				local parent = if info and info.group == "PersonalRide"
					then room:FindFirstChild("PersonalTransport")
					elseif info and info.group == "CompactVan" then room:FindFirstChild(
						"PersonalGarage"
					)
					else depot
				local groupName = if info then info.group else "Pickup"
				local destination = depot:GetAttribute("AcrossStreet")
				-- During replication nil does not mean the nearer recipient.
				if
					kind == "Courier"
					and groupName == "Recipient"
					and type(destination) ~= "boolean"
				then
					return nil, if type(step) == "string" then step else nil, nil
				end
				local across = kind == "Courier"
					and groupName == "Recipient"
					and destination == true
				local group = if parent
					then parent:FindFirstChild(if across then "AcrossRecipient" else groupName)
					else nil
				part = if info and info.part == ""
					then group
					elseif group then group:FindFirstChild(if info then info.part else "Plate")
					else nil
				offset = Vector3.new(
					0,
					0,
					if across
						then (if info and info.action == "courierPedal" then -6 else -2)
						elseif info and info.action == "moveRide" then -4
						elseif info and info.action == "courierPedal" then 4
						elseif kind == "Moving" and info and info.group == "Recipient" then -2
						elseif kind == "Atelier" and groupName ~= "WorkPoint" then -2
						else 2
				)
			end
		end
	end
	return if part and part:IsA("BasePart") then part else nil,
		if type(step) == "number" or type(step) == "string" then step else nil,
		offset
end
local repairActions: { [string]: string } = {
	Inspect = "doorInspect",
	Diagnose = "doorFindFault",
	Parts = "doorSelectPart",
	Align = "doorAlignMarks",
	Open = "doorOpen",
	Close = "doorClose",
	Submit = "doorSubmit",
}
function Sites.workAction(room: Instance, kind: string, stage: unknown): string?
	if kind == "Repair" and type(stage) == "string" then
		return repairActions[stage]
	elseif kind == "Lamp" then
		local device = room:FindFirstChild("LampBench")
		local action = if device then device:GetAttribute("RouteAction") else nil
		return if type(action) == "string" then action else nil
	elseif kind == "Workshop" and type(stage) == "number" and stage > 0 then
		local bench = room:FindFirstChild("StoolBench")
		local action = if bench then bench:GetAttribute("RouteAction") else nil
		return if type(action) == "string" then action else nil
	end
	return nil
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
