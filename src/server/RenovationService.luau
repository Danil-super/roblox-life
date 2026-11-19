--!strict
local Profiles = require("./ProfileService")
local Profile = require("./Domain/Profile")
local Jobs = require("./Domain/Jobs")
local HttpService = game:GetService("HttpService")
local World = require("./World")
local Scene = require("./CourierScene")
local OwnerPrompt = require("./OwnerPrompt")
local Service = {}

function Service.attach(
	profiles: Profiles.API,
	owner: Player,
	home: World.Home,
	room: World.Home
): (Profile.Profile) -> ()
	local site = Instance.new("Folder")
	site.Name, site.Parent = "Renovation", home.model
	local near, prompt = OwnerPrompt.bind(profiles, owner, home, site, "RenovationAction")
	local function part(
		name: string,
		size: Vector3,
		pos: Vector3,
		color: Color3,
		material: Enum.Material
	)
		local obj = Instance.new("Part")
		obj.Name, obj.Size, obj.Position, obj.Color, obj.Material = name, size, pos, color, material
		obj.Anchored, obj.CanCollide, obj.CanQuery, obj.CanTouch = true, false, false, false
		obj.Parent = site
		return obj
	end
	local cream = Color3.fromRGB(218, 203, 167)
	local teal = Color3.fromRGB(53, 112, 107)
	local corner = room.origin + Vector3.new(11, 0, -3)
	local order = part(
		"Brief",
		Vector3.new(2.4, 2, 0.16),
		corner + Vector3.new(0, 2.9, -2),
		cream,
		Enum.Material.Wood
	)
	part(
		"DrawingStand",
		Vector3.new(0.22, 2.1, 0.28),
		order.Position + Vector3.new(0, -1.85, 0.1),
		teal,
		Enum.Material.Wood
	)
	part(
		"StandFoot",
		Vector3.new(1.4, 0.13, 0.95),
		order.Position + Vector3.new(0, -2.83, 0),
		teal,
		Enum.Material.Wood
	)
	local gui = Instance.new("SurfaceGui")
	gui.Face, gui.CanvasSize, gui.Parent = Enum.NormalId.Front, Vector2.new(200, 120), order
	local drawing = Instance.new("TextLabel")
	drawing.Size, drawing.BackgroundColor3, drawing.TextColor3, drawing.Font =
		UDim2.fromScale(1, 1), cream, teal, Enum.Font.GothamBold
	drawing.Text, drawing.TextSize, drawing.Parent =
		"▥   ▥   ▥\n━━━━━━━━", 28, gui
	local pickup = Scene.post(site, "Depot", home.origin + Vector3.new(-10, 0, 22), "KIT")
	local pad = part(
		"Delivery",
		Vector3.new(4, 0.12, 2.7),
		corner + Vector3.new(0, 0.1, 2),
		teal,
		Enum.Material.Fabric
	)
	local carry: Model? = nil
	local box: Model? = nil
	local action: ProximityPrompt? = nil
	local phase = ""
	local function cargo(frame: CFrame?, weld: BasePart?)
		if box then
			box:Destroy()
			box = nil
		end
		if frame then
			local kit = Scene.parcel(site, frame, weld)
			kit.Name = "MaterialKit"
			box = kit
		end
	end
	local function freeHands(): boolean
		for _, name in { "Courier", "Moving" } do
			local delivery = home.model:FindFirstChild(name)
			local step = if delivery then delivery:GetAttribute("Phase") else nil
			if step == "Carry" or step == "Handover" then
				return false
			end
		end
		return true
	end
	local sync: (Profile.Profile) -> ()
	local function advance(stage: "Materials" | "Delivered", hum: Humanoid, target: BasePart)
		profiles.change(owner, function(candidate)
			return Profile.advanceRenovation(candidate, stage)
		end, function()
			return near(target) == hum
				and (stage ~= "Delivered" or (carry ~= nil and carry == owner.Character))
		end)
		local saved = profiles.read(owner)
		if saved then
			sync(saved)
		end
	end
	sync = function(saved)
		local job = saved.jobs.active
		local busy = job ~= nil and job.status ~= "Completed" and job.status ~= "Abandoned"
		local nextPhase = if saved.renovationStage == "Painted"
			then "Painted"
			elseif saved.renovationStage == "Delivered" then (if busy and job
				then (if job.templateId == "paint-nook-v1" then "Painting" else "Busy")
				else "Delivered")
			elseif saved.renovationStage ~= "Materials" then "Offer"
			elseif carry and carry == owner.Character then "Carry"
			else "Collect"
		if phase == nextPhase or not site.Parent then
			return
		end
		phase = nextPhase
		site:SetAttribute("Phase", phase)
		if action then
			action:Destroy()
			action = nil
		end
		if phase == "Offer" then
			action = prompt(order, "nookAccept", "nookBrief", false, function(hum)
				advance("Materials", hum, order)
			end)
		elseif phase == "Collect" then
			carry = nil
			cargo(pickup.CFrame * CFrame.new(1.5, -2.55, 0), nil)
			action = prompt(pickup, "nookLift", "nookKit", false, function(hum)
				local char = owner.Character
				local root = if char then char:FindFirstChild("HumanoidRootPart") else nil
				local current = profiles.read(owner)
				if
					phase ~= "Collect"
					or not current
					or current.renovationStage ~= "Materials"
					or not root
					or not root:IsA("BasePart")
					or not freeHands()
					or hum.SeatPart
				then
					return
				end
				carry = char
				cargo(root.CFrame * CFrame.new(0, -0.5, -1.35), root)
				sync(current)
			end)
		elseif phase == "Carry" then
			action = prompt(pad, "nookDeliver", "nookDestination", false, function(hum)
				advance("Delivered", hum, pad)
			end)
		else
			carry = nil
			if not site:FindFirstChild("PaintTin") then
				cargo(pad.CFrame * CFrame.new(0, 0.46, 0), nil)
				-- Paint and mounting supplies become visible once the delivery is saved.
				for i = 1, 2 do
					local tin = part(
						"PaintTin",
						Vector3.new(0.58, 0.52, 0.52),
						pad.Position + Vector3.new(0.65 + i * 0.42, 0.35, 0.4),
						if i == 1 then cream else teal,
						Enum.Material.Metal
					)
					tin.Shape = Enum.PartType.Cylinder
					tin.Orientation = Vector3.new(0, 0, 90)
				end
			end
			if phase == "Delivered" then
				action = prompt(pad, "nookStartPaint", "nookRoom", false, function(hum)
					local id = HttpService:GenerateGUID(false)
					profiles.change(owner, function(candidate)
						return Jobs.startNook(candidate, id)
					end, function()
						return near(pad) == hum and phase == "Delivered"
					end)
				end)
			end
		end
	end
	local leaving = owner.CharacterRemoving:Connect(function(char)
		if carry ~= char then
			return
		end
		carry = nil
		cargo(nil, nil)
		local current = profiles.read(owner)
		if current then
			sync(current)
		end
	end)
	site.Destroying:Once(function()
		leaving:Disconnect()
	end)
	return sync
end
return Service
