--!strict
local Players = game:GetService("Players")
local Painting = require("./Domain/Painting")
local Rules = require("./Domain/RoomRules")
local Styles = require("./Domain/ClientRoomConfig")
local Scene = {}
export type API = { update: (Painting.State?, string, boolean) -> boolean }
function Scene.validConfiguration(): boolean
	for _, style in { "sunroom", "atelier" } do
		local item = Styles[style] and Styles[style].furniture[2]
		if not item or item.id ~= "reading-chair-v1" then
			return false
		end
	end
	return true
end
local function chairIn(room: Model): Model?
	local style = room:GetAttribute("ClientStyle")
	if style ~= "sunroom" and style ~= "atelier" then
		return nil
	end
	local decor = room:FindFirstChild("ClientDecor")
	local chair = if decor then decor:FindFirstChild("Decor2") else nil
	local seat = if chair then chair:FindFirstChild("Seat") else nil
	return if chair
			and chair:IsA("Model")
			and seat
			and seat:IsA("Seat")
			and seat.Disabled
		then chair
		else nil
end
function Scene.attach(
	room: Model,
	owner: Player,
	read: () -> Painting.State?,
	changed: () -> ()
): API
	local folder: Folder? = nil
	local current: Painting.State? = nil
	local currentChair: Model? = nil
	local pack: Part? = nil
	local marker: Part? = nil
	local pickup: ProximityPrompt? = nil
	local cover: ProximityPrompt? = nil
	local fabric: { Part } = {}
	local function clear(): ()
		if folder then
			folder:Destroy()
		end
		folder, current, currentChair, pack, marker, pickup, cover =
			nil, nil, nil, nil, nil, nil, nil
		fabric = {}
	end
	local function makePart(container: Folder, name: string, size: Vector3, frame: CFrame): Part
		local part = Instance.new("Part")
		part.Name, part.Size, part.CFrame = name, size, frame
		part.Material, part.Color = Enum.Material.Fabric, Color3.fromRGB(228, 223, 201)
		part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery, part.CastShadow =
			true, false, false, false, false
		part.Transparency = 1
		part.Parent = container
		return part
	end
	local function allowed(
		actor: Player,
		work: Painting.State,
		target: Part,
		stage: string
	): Humanoid?
		local character, container = actor.Character, folder
		local floor = room:FindFirstChild("Floor")
		if
			actor ~= owner
			or owner.Parent ~= Players
			or owner:GetAttribute("ProfileStatus") ~= "Ready"
			or character == nil
			or not character:IsDescendantOf(workspace)
			or not room:IsDescendantOf(workspace)
			or room:GetAttribute("OwnerUserId") ~= owner.UserId
			or read() ~= work
			or current ~= work
			or not currentChair
			or chairIn(room) ~= currentChair
			or work.phase ~= "Prepare"
			or Painting.coverStage(work) ~= stage
			or not container
			or container.Parent ~= room
			or target.Parent ~= container
			or not floor
			or not floor:IsA("BasePart")
		then
			return nil
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local root = character:FindFirstChild("HumanoidRootPart")
		if humanoid == nil or humanoid.Health <= 0 or root == nil or not root:IsA("BasePart") then
			return nil
		end
		local relative = floor.CFrame:PointToObjectSpace(root.Position)
		if not Rules.contains(relative.X, relative.Y, relative.Z) then
			return nil
		end
		local delta = target.Position - root.Position
		if not (delta.Magnitude <= 8) then
			return nil
		end
		local filter = RaycastParams.new()
		filter.FilterType, filter.FilterDescendantsInstances =
			Enum.RaycastFilterType.Exclude, { character, container }
		return if workspace:Raycast(root.Position, delta, filter) == nil then humanoid else nil
	end
	local function bind(
		target: Part,
		work: Painting.State,
		stage: string,
		action: string,
		advance: (Painting.State, number, boolean) -> boolean
	): ProximityPrompt
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name, prompt.ActionText, prompt.ObjectText =
			action,
			if stage == "Pickup" then "Collect protective cloth" else "Cover the chair",
			if stage == "Pickup" then "Protective cloth" else "Client’s chair"
		prompt.HoldDuration, prompt.MaxActivationDistance, prompt.RequiresLineOfSight, prompt.AutoLocalize =
			0.8, 8, true, false
		prompt.Enabled, prompt.Parent = false, target
		local held: Humanoid? = nil
		local heldWorkId, started = "", 0
		prompt.PromptButtonHoldBegan:Connect(function(actor: Player)
			if actor == owner and prompt.Parent == target and prompt.Enabled then
				held, heldWorkId, started =
					allowed(actor, work, target, stage), work.workId, os.clock()
			end
		end)
		-- An early release invalidates the hold. A completed hold can emit End
		-- before Triggered, so retain it only after the existing minimum time.
		prompt.PromptButtonHoldEnded:Connect(function(actor: Player)
			if actor == owner and held and os.clock() - started < 0.6 then
				held, heldWorkId = nil, ""
			end
		end)
		prompt.Triggered:Connect(function(actor: Player)
			if actor ~= owner then
				return
			end
			local prior, id, elapsed = held, heldWorkId, os.clock() - started
			held, heldWorkId = nil, ""
			if
				prior
				and id == work.workId
				and prompt.Parent == target
				and prompt.Enabled
				and elapsed >= 0.6
				and elapsed <= 4
				and allowed(actor, work, target, stage) == prior
				and advance(work, os.clock(), true)
			then
				changed()
			end
		end)
		return prompt
	end
	return {
		update = function(work: Painting.State?, phase: string, available: boolean): boolean
			local stage = if work then Painting.coverStage(work) else nil
			local chair = chairIn(room)
			local floor = room:FindFirstChild("Floor")
			if
				not available
				or not work
				or not stage
				or phase == "Offer"
				or phase == "Completed"
				or not chair
				or not floor
				or not floor:IsA("BasePart")
			then
				clear()
				return false
			end
			if current ~= work or currentChair ~= chair then
				clear()
				local container = Instance.new("Folder")
				container.Name, container.Parent = "FurnitureProtection", room
				folder, current, currentChair = container, work, chair
				local floorFrame = floor.CFrame * CFrame.new(0, floor.Size.Y / 2, 0)
				local chairFrame = chair:GetPivot()
				local roll = makePart(
					container,
					"ClothPack",
					Vector3.new(1.3, 0.45, 0.8),
					floorFrame * CFrame.new(-5, 0.35, 4)
				)
				local aim = makePart(
					container,
					"ChairCoverPoint",
					Vector3.new(0.5, 0.5, 0.5),
					chairFrame * CFrame.new(2.6, 2.6, 0)
				)
				pack, marker = roll, aim
				for _, part in { roll, aim } do
					part:SetAttribute("OwnerUserId", owner.UserId)
				end
				pickup = bind(roll, work, "Pickup", "PickupCoverCloth", Painting.takeCloth)
				cover = bind(aim, work, "Cover", "CoverClientChair", Painting.coverFurniture)
				-- Lay visible cloth on the actual back, cushion and both arms, not a floating block.
				local function drape(name: string, size: Vector3, x: number, y: number, z: number)
					table.insert(
						fabric,
						makePart(container, name, size, chairFrame * CFrame.new(x, y, z))
					)
				end
				drape("ClothBackTop", Vector3.new(3.9, 0.12, 0.65), 0, 3.86, -1.65)
				drape("ClothBack", Vector3.new(3.9, 2.72, 0.08), 0, 2.45, -1.36)
				drape("ClothSeat", Vector3.new(2.9, 0.12, 2.9), 0, 1.61, 0)
				drape("ClothArmLeft", Vector3.new(0.65, 0.12, 3.9), -1.65, 2.56, 0)
				drape("ClothArmRight", Vector3.new(0.65, 0.12, 3.9), 1.65, 2.56, 0)
			end
			local taking = phase == "Prepare" and stage == "Pickup"
			local covering = phase == "Prepare" and stage == "Cover"
			local roll, aim, takePrompt, coverPrompt = pack, marker, pickup, cover
			assert(roll and aim and takePrompt and coverPrompt, "Cover scene missing targets")
			roll.Transparency, aim.Transparency =
				if taking then 0 else 1, if covering then 0.5 else 1
			for _, part in { roll, aim } do
				part:SetAttribute("WorkId", work.workId)
				part:SetAttribute("JobId", work.jobId)
			end
			roll:SetAttribute("Available", taking)
			aim:SetAttribute("Available", covering)
			takePrompt.Enabled, coverPrompt.Enabled = taking, covering
			for _, part in fabric do
				part.Transparency = if stage == "Covered" then 0 else 1
			end
			return true
		end,
	}
end
return Scene
