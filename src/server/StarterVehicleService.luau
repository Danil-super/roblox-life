--!strict
local Players = game:GetService("Players")
local Profiles = require("./ProfileService")
local Profile = require("./Domain/Profile")
local Scene = require("./CourierScene")
local OwnerPrompt = require("./OwnerPrompt")
local Drive = require("./RoadDrive")
local Wash = require("./CompactWash")
local Move = require("./Domain/MovingJob")
local Economy = require("./Domain/Economy")
local World = require("./World")
local Service = {}

function Service.start(profiles: Profiles.API, washEnabled: boolean?)
	local function garage(owner: Player, home: World.Home, profile: Profile.Profile)
		if
			not profile.onboarding.completed
			or (profile.movesCompleted or 0) < Move.compactUnlock
		then
			return
		end
		local existing = home.model:FindFirstChild("PersonalGarage")
		local folder: Instance = existing or Instance.new("Folder")
		if not existing then
			folder.Name, folder.Parent = "PersonalGarage", home.model
		end
		local near, prompt = OwnerPrompt.bind(profiles, owner, home, folder, "TransportAction")
		if not profile.ownsCompact then
			if not existing then
				local post = Scene.post(folder, "Sale", home.origin + Vector3.new(10, 0, 27), "VAN")
				prompt(post, "garageBuy", "garagePrice", false, function(hum)
					profiles.change(owner, Economy.buyCompact, function()
						return near(post) == hum
					end)
				end, Move.compactPrice)
			end
			return
		end
		if folder:FindFirstChild("CompactVan") then
			return
		end
		local post = folder:FindFirstChild("Sale")
		if post then
			post:Destroy()
		end
		local start = CFrame.new(home.origin + Vector3.new(-16, 2.02, 40))
			* CFrame.Angles(0, -math.pi / 2, 0)
		local parking = Scene.post(folder, "Parking", home.origin + Vector3.new(-17, 0, 30), "VAN")
		local seat = Scene.van(folder, start, true)
		local model = assert(seat.Parent, "Personal van model missing")
		model.Name = "CompactVan"
		model:SetAttribute("Kind", "Compact")
		local function free(): boolean
			return not seat:GetAttribute("ParcelInHands") and Scene.handsFree(home.model, "")
		end
		local mount = prompt(seat, "garageDrive", "garageOwn", false, function(hum)
			if not hum.SeatPart and not seat.Occupant and free() then
				seat:Sit(hum)
			end
		end)
		local function updateMount()
			mount.Parent = if seat.Occupant or seat:GetAttribute("ParcelInHands") then nil else seat
		end
		local function recall()
			if not seat.Occupant and not seat:FindFirstChild("ParcelTravel") then
				seat.CFrame = start
			end
		end
		prompt(parking, "garageRecall", "garageOwn", false, recall)
		seat:GetAttributeChangedSignal("ParcelInHands"):Connect(updateMount)
		local wash: Wash.API? = nil
		Drive.bind(
			owner,
			seat,
			Vector3.new(0, 0, home.origin.Z),
			-53,
			245,
			14,
			free,
			function(distance)
				local trip = seat:FindFirstChild("ParcelTravel")
				if trip and trip:IsA("BindableEvent") then
					trip:Fire(distance)
				end
				if wash then
					wash.moved(distance)
				end
			end,
			updateMount
		)
		if washEnabled == true and model:IsA("Model") then
			wash = Wash.attach(profiles, owner, home, folder, model, seat, parking, start, near)
		end
		local respawn = owner.CharacterAdded:Connect(recall)
		folder.Destroying:Once(function()
			respawn:Disconnect()
			mount:Destroy()
		end)
		home.model:SetAttribute("CompactVanReady", true)
	end

	local function attach(owner: Player)
		local home, profile = profiles.home(owner), profiles.read(owner)
		if not home or not profile then
			return
		end
		garage(owner, home, profile)
		local existing = home.model:FindFirstChild("PersonalTransport")
		local folder: Instance = existing or Instance.new("Folder")
		if not existing then
			folder.Name, folder.Parent = "PersonalTransport", home.model
		end
		local near, prompt = OwnerPrompt.bind(profiles, owner, home, folder, "TransportAction")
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
			-- Like the compact van, a private ride leased to a delivery stays
			-- where it was parked. Recalling it would silently move the loaded
			-- rack away from the server-verified recipient/docking state.
			if
				owner.Parent == Players
				and profiles.home(owner) == home
				and seat.Parent == model
				and model.Parent == folder
				and folder.Parent == home.model
				and seat:GetAttribute("CourierOwner") == owner.UserId
				and not seat.Occupant
				and not seat:FindFirstChild("ParcelTravel")
			then
				seat.CFrame = start
			end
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
