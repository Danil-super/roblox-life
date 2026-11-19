--!strict
local Players = game:GetService("Players")
local Profiles = require("./ProfileService")
local Profile = require("./Domain/Profile")
local Scene = require("./CourierScene")
local Drive = require("./RoadDrive")
local Service = {}

function Service.start(profiles: Profiles.API)
	local function attach(owner: Player)
		local home, profile = profiles.home(owner), profiles.read(owner)
		if not home or not profile then
			return
		end
		local existing = home.model:FindFirstChild("PersonalTransport")
		local folder: Instance = existing or Instance.new("Folder")
		if not existing then
			folder.Name, folder.Parent = "PersonalTransport", home.model
		end
		local function near(target: BasePart): Humanoid?
			local char = owner.Character
			if
				not char
				or not char:IsDescendantOf(workspace)
				or owner.Parent ~= Players
				or profiles.home(owner) ~= home
				or not target:IsDescendantOf(folder)
			then
				return nil
			end
			local hum, root =
				char:FindFirstChildOfClass("Humanoid"), char:FindFirstChild("HumanoidRootPart")
			if not hum or hum.Health <= 0 or not root or not root:IsA("BasePart") then
				return nil
			end
			local delta = target.Position - root.Position
			if not (delta.Magnitude <= 8) then
				return nil
			end
			local ray = RaycastParams.new()
			ray.FilterType, ray.FilterDescendantsInstances =
				Enum.RaycastFilterType.Exclude, { char, folder }
			return if workspace:Raycast(root.Position, delta, ray) then nil else hum
		end
		local function prompt(
			target: BasePart,
			action: string,
			caption: string,
			alternate: boolean,
			perform: (Humanoid) -> ()
		)
			local p = Instance.new("ProximityPrompt")
			p.Name, p.ActionText, p.ObjectText = "TransportAction", action, caption
			p:SetAttribute("Owner", owner.UserId)
			p:SetAttribute("ActionKey", action)
			p:SetAttribute("CaptionKey", caption)
			p:SetAttribute("Number", 0)
			p.HoldDuration, p.MaxActivationDistance, p.RequiresLineOfSight, p.AutoLocalize =
				0.35, 7.5, false, false
			if alternate then
				p.KeyboardKeyCode, p.GamepadKeyCode, p.UIOffset =
					Enum.KeyCode.F, Enum.KeyCode.ButtonY, Vector2.new(0, 78)
			end
			local heldBy: Humanoid? = nil
			local began = 0
			p.PromptButtonHoldBegan:Connect(function(actor)
				if actor == owner and owner:GetAttribute("ProfileStatus") == "Ready" then
					heldBy, began = near(target), os.clock()
				end
			end)
			p.Triggered:Connect(function(actor)
				if actor ~= owner then
					return
				end
				local hum, elapsed = heldBy, os.clock() - began
				heldBy = nil
				if
					hum
					and elapsed >= 0.25
					and elapsed <= 3
					and hum == near(target)
					and profiles.read(owner)
				then
					perform(hum)
				end
			end)
			p.Parent = target
			return p
		end
		if not profile.starterVehicle then
			if existing then
				return
			end
			local desk =
				Scene.post(folder, "Pickup", home.spawn.Position + Vector3.new(-4, 0, 2), "P")
			for _, kind in { "Bike", "Scooter" } do
				prompt(desk, "pick" .. kind, "starterGift", kind == "Scooter", function(hum)
					profiles.change(owner, function(candidate)
						return Profile.chooseVehicle(candidate, kind)
					end, function()
						return near(desk) == hum
					end)
				end)
			end
			return
		end
		if folder:FindFirstChild("PersonalRide") then
			return
		end
		local pickup = folder:FindFirstChild("Pickup")
		if pickup then
			pickup:Destroy()
		end
		local parking = home.origin + Vector3.new(-6, 2.02, 35)
		local start = CFrame.new(parking) * CFrame.Angles(0, -math.pi / 2, 0)
		Scene.post(folder, "Parking", home.origin + Vector3.new(-6, 0, 30), "P")
		local seat = if profile.starterVehicle == "Bike"
			then Scene.bike(folder, start)
			else Scene.scooter(folder, start)
		local model = assert(seat.Parent, "Personal vehicle model missing")
		model.Name = "PersonalRide"
		model:SetAttribute("Kind", profile.starterVehicle)
		local mount = prompt(
			seat,
			"mount" .. profile.starterVehicle,
			"starterDrive",
			false,
			function(hum)
				if
					not hum.SeatPart
					and not seat.Occupant
					and not seat:GetAttribute("ParcelInHands")
				then
					seat:Sit(hum)
				end
			end
		)
		local function updateMount()
			mount.Parent = if seat.Occupant or seat:GetAttribute("ParcelInHands") then nil else seat
		end
		seat:GetAttributeChangedSignal("ParcelInHands"):Connect(updateMount)
		Drive.bind(owner, seat, Vector3.new(0, 0, home.origin.Z), -53, 245, 22, function()
			return true
		end, function(distance)
			local trip = seat:FindFirstChild("ParcelTravel")
			if trip and trip:IsA("BindableEvent") then
				trip:Fire(distance)
			end
		end, updateMount)
		home.model:SetAttribute("PersonalRideReady", true)
		local respawn = owner.CharacterAdded:Connect(function()
			seat.CFrame = start
		end)
		folder.Destroying:Once(function()
			respawn:Disconnect()
			mount:Destroy()
		end)
	end
	profiles.changed:Connect(attach)
	for _, player in Players:GetPlayers() do
		attach(player)
	end
end
return Service
