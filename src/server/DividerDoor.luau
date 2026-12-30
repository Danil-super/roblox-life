--!strict
local Players = game:GetService("Players")
local Profiles = require("./ProfileService")
local Profile = require("./Domain/Profile")
local OwnerPrompt = require("./OwnerPrompt")
local World = require("./World")
local Door = {}

local function occupied(frame: CFrame): boolean
	local characters: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(characters, player.Character)
		end
	end
	local query = OverlapParams.new()
	query.FilterType, query.FilterDescendantsInstances, query.MaxParts =
		Enum.RaycastFilterType.Include, characters, 1
	return #workspace:GetPartBoundsInBox(
		frame * CFrame.new(1.25, 3.7, 0.28),
		Vector3.new(4.7, 7.5, 1.4),
		query
	) > 0
end

function Door.apply(
	model: Model,
	owner: Player,
	home: World.Home,
	profiles: Profiles.API,
	fitted: boolean,
	pose: Vector3
)
	local jamb = model:FindFirstChild("NarrowPanel")
	if not jamb or not jamb:IsA("BasePart") then
		return
	end
	if model:GetAttribute("DoorFitted") == fitted and model:GetAttribute("DoorPose") == pose then
		return
	end
	local old = model:FindFirstChild("SlidingDoor")
	if old then
		old:Destroy()
	end
	for _, child in jamb:GetChildren() do
		if child:IsA("ProximityPrompt") and child.Name == "DividerAction" then
			child:Destroy()
		end
	end
	model:SetAttribute("DoorFitted", fitted)
	model:SetAttribute("DoorPose", pose)
	local near, prompt = OwnerPrompt.bind(profiles, owner, home, model, "DividerAction")
	local function current(): boolean
		return model.Parent ~= nil
			and model.Parent == home.model:FindFirstChild("Furniture")
			and model:GetAttribute("OwnerUserId") == owner.UserId
			and home.model:GetAttribute("OwnerUserId") == owner.UserId
			and model:GetAttribute("DoorFitted") == fitted
			and model:GetAttribute("DoorPose") == pose
	end
	prompt(
		jamb,
		if fitted then "removeDividerDoor" else "fitDividerDoor",
		"oak-divider-v1",
		true,
		function(hum)
			local p = profiles.read(owner)
			if not p or not current() then
				return
			end
			local revision = p.housing.revision
			profiles.change(owner, function(candidate)
				return Profile.fitDividerDoor(candidate, model.Name, not fitted, revision)
			end, function()
				return current() and near(jamb) == hum
			end)
		end
	)
	if not fitted then
		return
	end
	local group = Instance.new("Folder")
	group.Name, group.Parent = "SlidingDoor", model
	local panels: { Part } = {}
	for i = 1, 2 do
		local leaf = Instance.new("Part")
		leaf.Name, leaf.Size = "Leaf" .. i, Vector3.new(2.25, 7.34, 0.18)
		leaf.Color, leaf.Material =
			if i == 1 then Color3.fromRGB(185, 142, 99) else Color3.fromRGB(172, 128, 87),
			Enum.Material.WoodPlanks
		leaf.Anchored, leaf.CanTouch, leaf.CanCollide = true, false, false
		leaf.Parent = group
		table.insert(panels, leaf)
	end
	local action: ProximityPrompt? = nil
	local function draw(closed: boolean, blocked: boolean)
		if action then
			action:Destroy()
		end
		local frame = model:GetPivot()
		for i, leaf in panels do
			leaf.CanCollide = false
			leaf.CFrame = frame
				* CFrame.new(
					if closed then 0.125 + (i - 1) * 2.25 else -2.25,
					3.7,
					0.34 + (i - 1) * 0.2
				)
			leaf.CanCollide = closed
		end
		group:SetAttribute("Closed", closed)
		action = prompt(
			jamb,
			if closed then "openDividerDoor" else "closeDividerDoor",
			if blocked then "dividerOccupied" else "oak-divider-v1",
			false,
			function()
				if not current() or group.Parent ~= model then
					return
				end
				if not closed and occupied(model:GetPivot()) then
					draw(false, true)
				else
					draw(not closed, false)
				end
			end
		)
	end
	draw(false, false)
end
return Door
