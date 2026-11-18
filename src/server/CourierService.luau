--!strict
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Profiles = require("./ProfileService")
local Economy = require("./Domain/Economy")
local Config = require("./Domain/EconomyConfig")
local Scene = require("./CourierScene")
local Service = {}
function Service.start(profiles: Profiles.API)
	local function attach(owner: Player)
		local home = profiles.home(owner)
		if not home or home.model:FindFirstChild("Courier") then
			return
		end
		local profile = profiles.read(owner)
		if not profile or not profile.onboarding.completed then
			return
		end
		local base = home.origin
		local address = 101 + math.round(base.X / 64) + 4 * math.round(base.Z / 128)
		local folder = Instance.new("Folder")
		folder:SetAttribute("Address", address)
		folder.Name, folder.Parent = "Courier", home.model
		local depot = Scene.post(folder, "Pickup", base + Vector3.new(5, 0, 18), "POST")
		local destination =
			Scene.post(folder, "Recipient", base + Vector3.new(51, 0, 30), "№" .. address)
		local start = CFrame.new(base + Vector3.new(5, 2.02, 35))
			* CFrame.Angles(0, -math.pi / 2, 0)
		local seat, rack = Scene.bike(folder, start)
		seat:SetAttribute("CourierOwner", owner.UserId)
		local input = Instance.new("RemoteEvent")
		input.Name, input.Parent = "RideInput", seat
		local phase = "Offer"
		local sequence, epoch = 0, 0
		local parcel: Model? = nil
		local driven, busy = false, false
		local prompts: { ProximityPrompt } = {}
		local throttle, steer, lastInput, angle = 0, 0, 0, -math.pi / 2
		local ride: RBXScriptConnection? = nil
		local function rider(): Humanoid?
			local hum = seat.Occupant
			return if hum and hum.Health > 0 and hum.Parent == owner.Character then hum else nil
		end
		local function cargo(parent: Instance?, frame: CFrame?, weld: BasePart?)
			if parcel then
				parcel:Destroy()
				parcel = nil
			end
			if parent and frame then
				parcel = Scene.parcel(parent, frame, weld)
			end
		end
		local function canReach(actor: Player, target: BasePart): BasePart?
			local char = actor.Character
			if
				actor ~= owner
				or owner.Parent ~= Players
				or profiles.home(actor) ~= home
				or folder.Parent ~= home.model
				or not char
				or not char:IsDescendantOf(workspace)
			then
				return nil
			end
			local root, hum =
				char:FindFirstChild("HumanoidRootPart"), char:FindFirstChildOfClass("Humanoid")
			if not root or not root:IsA("BasePart") or not hum or hum.Health <= 0 then
				return nil
			end
			local delta = target.Position - root.Position
			if not (delta.Magnitude <= 8) then
				return nil
			end
			local ray = RaycastParams.new()
			ray.FilterType, ray.FilterDescendantsInstances =
				Enum.RaycastFilterType.Exclude, { char, folder }
			if workspace:Raycast(root.Position, delta, ray) then
				return nil
			end
			return root
		end
		local function docked(): boolean
			return driven and (seat.Position - destination.Position).Magnitude <= 7
		end
		local draw: () -> ()
		local lastStage: string? = nil
		local function publishStage()
			local stage = if phase ~= "Loaded"
				then phase
				elseif docked() then "Unload"
				elseif rider() then "Ride"
				else "Mount"
			if stage ~= lastStage then
				lastStage = stage
				folder:SetAttribute("RouteStage", stage)
			end
		end
		local function prompt(
			target: BasePart,
			key: string,
			hint: string,
			callback: (BasePart) -> ()
		)
			local stamp = epoch
			local heldAt, heldBy = -math.huge, nil :: Model?
			local p = Instance.new("ProximityPrompt")
			p.Name, p.ActionText, p.ObjectText = "CourierAction", key, hint
			p:SetAttribute("Owner", owner.UserId)
			p:SetAttribute("ActionKey", key)
			p:SetAttribute("CaptionKey", hint)
			p:SetAttribute("Number", address)
			p:SetAttribute("Extra", Config.parcelPay.dollars)
			p.HoldDuration, p.MaxActivationDistance, p.RequiresLineOfSight, p.AutoLocalize =
				0.25, 7.5, false, false
			p.PromptButtonHoldBegan:Connect(function(actor)
				if
					not busy
					and stamp == epoch
					and actor:GetAttribute("ProfileStatus") == "Ready"
					and canReach(actor, target)
				then
					heldAt, heldBy = os.clock(), actor.Character
				end
			end)
			p.Triggered:Connect(function(actor)
				if
					actor ~= owner
					or busy
					or stamp ~= epoch
					or heldBy ~= actor.Character
					or os.clock() - heldAt < 0.17
					or os.clock() - heldAt > 3
				then
					return
				end
				heldBy = nil
				local root = canReach(actor, target)
				if root and profiles.read(actor) then
					callback(root)
				end
			end)
			table.insert(prompts, p)
			p.Parent = target
		end
		draw = function()
			epoch += 1
			for _, p in prompts do
				p:Destroy()
			end
			table.clear(prompts)
			folder:SetAttribute("Phase", phase)
			publishStage()
			if phase == "Offer" or phase == "Paid" then
				prompt(
					depot,
					"courierAccept",
					if phase == "Paid" then "courierPaid" else "courierOffer",
					function()
						local current = profiles.read(owner)
						if not current or seat.Occupant then
							return
						end
						sequence = (current.parcelsDelivered or 0) + 1
						seat.CFrame, angle = start, -math.pi / 2
						phase, driven = "Pickup", false
						cargo(folder, depot.CFrame * CFrame.new(0, -2.55, 1.1), nil)
						draw()
					end
				)
			elseif phase == "Pickup" then
				prompt(depot, "courierPickup", "courierToRack", function(root)
					phase = "Carry"
					cargo(folder, root.CFrame * CFrame.new(0, -0.45, -1.35), root)
					draw()
				end)
			elseif phase == "Carry" then
				prompt(rack, "courierStrap", "courierToRack", function()
					phase = "Loaded"
					cargo(folder, rack.CFrame * CFrame.new(0, 0.47, 0), rack)
					draw()
				end)
			elseif phase == "Loaded" then
				if not seat.Occupant then
					prompt(seat, "courierMount", "courierRideHint", function(root)
						local hum = if root.Parent
							then root.Parent:FindFirstChildOfClass("Humanoid")
							else nil
						if hum and not hum.SeatPart and not seat.Occupant then
							seat:Sit(hum)
						end
					end)
				end
				prompt(destination, "courierUnload", "courierDock", function(root)
					if not docked() then
						return
					end
					phase = "Handover"
					local hum = rider()
					if hum then
						hum.Sit = false
					end
					cargo(folder, root.CFrame * CFrame.new(0, -0.45, -1.35), root)
					draw()
				end)
			elseif phase == "Handover" then
				prompt(destination, "courierSubmit", "courierOffer", function(root)
					if not docked() then
						return
					end
					local character = owner.Character
					local function valid(): boolean
						return phase == "Handover"
							and owner.Character == character
							and canReach(owner, destination) == root
							and docked()
					end
					busy = true
					local before = profiles.read(owner)
					if before and (before.parcelsDelivered or 0) < sequence then
						profiles.change(owner, function(candidate)
							return Economy.deliverParcel(candidate, sequence, os.time())
						end, valid)
					end
					busy = false
					if not folder.Parent then
						return
					end
					local saved = profiles.read(owner)
					if saved and saved.parcelsDelivered == sequence then
						phase = "Paid"
						cargo(folder, destination.CFrame * CFrame.new(0, -2.55, 1.1), nil)
					end
					draw()
				end)
			end
		end
		input.OnServerEvent:Connect(function(actor, forward, turn)
			if
				actor ~= owner
				or phase ~= "Loaded"
				or not rider()
				or os.clock() - lastInput < 0.045
			then
				return
			end
			if
				typeof(forward) ~= "number"
				or typeof(turn) ~= "number"
				or not (math.abs(forward) <= 1 and math.abs(turn) <= 1)
			then
				return
			end
			throttle, steer, lastInput = forward, turn, os.clock()
		end)
		seat:GetPropertyChangedSignal("Occupant"):Connect(function()
			if ride then
				ride:Disconnect()
				ride = nil
			end
			throttle, steer = 0, 0
			if rider() and phase == "Loaded" then
				local elapsed = 0
				ride = RunService.Heartbeat:Connect(function(dt)
					elapsed += dt
					if elapsed < 0.04 then
						return
					end
					local step = math.min(elapsed, 0.1)
					elapsed = 0
					if
						phase ~= "Loaded"
						or not rider()
						or owner:GetAttribute("ProfileStatus") ~= "Ready"
						or os.clock() - lastInput > 0.5
						or throttle == 0
					then
						return
					end
					angle -= steer * throttle * 2.2 * step
					local direction = CFrame.Angles(0, angle, 0)
					local pos = seat.Position - base + direction.LookVector * (14 * throttle * step)
					pos = Vector3.new(math.clamp(pos.X, 1, 54), 2.02, math.clamp(pos.Z, 33, 43))
					seat.CFrame = CFrame.new(base + pos) * direction
					if (seat.Position - start.Position).Magnitude >= 32 then
						driven = true
					end
					publishStage()
				end)
			elseif seat.Occupant then
				seat.Occupant.Sit = false
			end
			if folder.Parent then
				draw()
			end
		end)
		local leaving = owner.CharacterRemoving:Connect(function()
			if phase == "Carry" then
				phase = "Pickup"
				cargo(folder, depot.CFrame * CFrame.new(0, -2.55, 1.1), nil)
			elseif phase == "Handover" then
				phase = "Loaded"
				cargo(folder, rack.CFrame * CFrame.new(0, 0.47, 0), rack)
			end
			if folder.Parent then
				draw()
			end
		end)
		folder.Destroying:Once(function()
			epoch += 1
			leaving:Disconnect()
			if ride then
				ride:Disconnect()
			end
		end)
		draw()
	end
	profiles.changed:Connect(attach)
	for _, player in Players:GetPlayers() do
		attach(player)
	end
end
return Service
