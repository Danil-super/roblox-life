--!strict
local Players = game:GetService("Players")
local Profiles = require("./ProfileService")
local World = require("./World")
local Scene = require("./CourierScene")
local Wash = {}
export type API = { moved: (number) -> () }
-- These cosmetic thresholds do not affect drive speed, cargo or rewards.
local STEP = 48
local MAX_DISTANCE = STEP * 3
local muddy = Color3.fromRGB(117, 89, 63)
local panels: { [string]: number } = { Hood = 1, CabDoor = 2, SideWall = 2, Stripe = 2 }

function Wash.attach(
	profiles: Profiles.API,
	owner: Player,
	home: World.Home,
	folder: Instance,
	model: Model,
	seat: VehicleSeat,
	parking: BasePart,
	start: CFrame,
	near: (BasePart) -> Humanoid?
): API?
	local post = parking.Parent
	local originals: { [BasePart]: Color3 } = {}
	local found: { [string]: number } = {}
	for _, child in model:GetChildren() do
		if panels[child.Name] and child:IsA("BasePart") then
			originals[child] = child.Color
			found[child.Name] = (found[child.Name] or 0) + 1
		end
	end
	for name, count in panels do
		if found[name] ~= count then
			return nil
		end
	end
	local disposed = false
	local function current(): boolean
		return not disposed
			and owner.Parent == Players
			and profiles.home(owner) == home
			and home.model:IsDescendantOf(workspace)
			and home.model:GetAttribute("OwnerUserId") == owner.UserId
			and folder.Parent == home.model
			and home.model:FindFirstChild("PersonalGarage") == folder
			and model.Parent == folder
			and folder:FindFirstChild("CompactVan") == model
			and model:GetAttribute("Kind") == "Compact"
			and seat.Parent == model
			and model:FindFirstChild("Driver") == seat
			and seat:GetAttribute("RoadVan") == true
			and seat:GetAttribute("CourierOwner") == owner.UserId
			and post ~= nil
			and post.Parent == folder
			and folder:FindFirstChild("Parking") == post
			and parking.Parent == post
			and post:FindFirstChild("Plate") == parking
	end
	local function partsPresent(): boolean
		for part in originals do
			if part.Parent ~= model then
				return false
			end
		end
		return true
	end
	local distance, level = 0, 0
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name, prompt.ActionText, prompt.ObjectText =
		"TransportAction", "Wash your van", "Empty parked van · free"
	prompt:SetAttribute("Owner", owner.UserId)
	prompt:SetAttribute("ActionKey", "garageWash")
	prompt:SetAttribute("CaptionKey", "garageWashCaption")
	prompt:SetAttribute("Number", 0)
	prompt.HoldDuration, prompt.MaxActivationDistance, prompt.RequiresLineOfSight, prompt.AutoLocalize =
		0.8, 7.5, true, false
	-- Keep the existing return-to-parking action on E. Wash is an optional F/touch prompt.
	prompt.KeyboardKeyCode, prompt.GamepadKeyCode, prompt.UIOffset =
		Enum.KeyCode.F, Enum.KeyCode.ButtonY, Vector2.new(0, 78)
	prompt.Enabled = false

	local function ready(): boolean
		if
			level == 0
			or disposed
			or seat.Occupant
			or seat:FindFirstChild("ParcelTravel")
			or seat:GetAttribute("ParcelInHands")
			or owner:GetAttribute("ProfileStatus") ~= "Ready"
			or not ((seat.Position - start.Position).Magnitude <= 3)
			or not current()
			or not partsPresent()
			or not Scene.handsFree(home.model, "")
		then
			return false
		end
		-- An unfinished moving job can still have cargo outside the van; do not
		-- interfere with it, even if its ride lease has just been removed.
		local moving = home.model:FindFirstChild("Moving")
		local phase = if moving then moving:GetAttribute("Phase") else nil
		if moving and phase ~= "Offer" and phase ~= "Paid" then
			return false
		end
		local profile = profiles.read(owner)
		return profile ~= nil and profile.onboarding.completed and profile.ownsCompact == true
	end
	local held: Humanoid? = nil
	local heldFrame: CFrame? = nil
	local began = 0
	local function resetHold(): ()
		held, heldFrame = nil, nil
	end
	local function refresh(): ()
		if disposed then
			return
		end
		local show = ready()
		if not show then
			resetHold()
		end
		if prompt.Enabled ~= show then
			prompt.Enabled = show
		end
		local target = if show then parking else nil
		if prompt.Parent ~= target then
			prompt.Parent = target
		end
	end
	local function repaint(nextLevel: number): ()
		level = nextLevel
		for part, color in originals do
			part.Color = if level == 0 then color else color:Lerp(muddy, level * 0.19)
		end
		model:SetAttribute("WashDirtLevel", level)
	end
	local function eligible(actor: Player): Humanoid?
		if actor ~= owner or prompt.Parent ~= parking or not prompt.Enabled or not ready() then
			return nil
		end
		local hum = near(parking)
		local character = owner.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if
			not hum
			or hum.SeatPart ~= nil
			or hum.Parent ~= character
			or not root
			or not root:IsA("BasePart")
			or not ((root.Position - seat.Position).Magnitude <= 12)
		then
			return nil
		end
		return hum
	end
	prompt.PromptButtonHoldBegan:Connect(function(actor: Player)
		if actor == owner then
			held = eligible(actor)
			heldFrame = if held then seat.CFrame else nil
			began = os.clock()
		end
	end)
	prompt.PromptButtonHoldEnded:Connect(function(actor: Player)
		if actor == owner and held and os.clock() - began < 0.6 then
			resetHold()
		end
	end)
	prompt.Triggered:Connect(function(actor: Player)
		if actor ~= owner then
			return
		end
		local prior, frame, elapsed = held, heldFrame, os.clock() - began
		resetHold()
		if
			prior
			and frame == seat.CFrame
			and elapsed >= 0.6
			and elapsed <= 4
			and eligible(actor) == prior
		then
			distance = 0
			repaint(0)
			refresh()
		end
	end)

	local connections: { RBXScriptConnection } = {}
	local phaseConnections: { [Instance]: RBXScriptConnection } = {}
	local function changed(): ()
		-- Even a leave-and-return to the exact parking transform invalidates a hold.
		resetHold()
		refresh()
	end
	local function add(connection: RBXScriptConnection): ()
		table.insert(connections, connection)
	end
	local function watch(job: Instance): ()
		if
			(
				job.Name == "Moving"
				or job.Name == "Courier"
				or job.Name == "Renovation"
				or job.Name == "Atelier"
			) and not phaseConnections[job]
		then
			phaseConnections[job] = job:GetAttributeChangedSignal("Phase"):Connect(changed)
		end
	end
	local function cleanup(): ()
		if disposed then
			return
		end
		disposed = true
		resetHold()
		prompt:Destroy()
		for _, connection in connections do
			connection:Disconnect()
		end
		for _, connection in phaseConnections do
			connection:Disconnect()
		end
		table.clear(connections)
		table.clear(phaseConnections)
	end
	add(seat:GetPropertyChangedSignal("CFrame"):Connect(changed))
	add(seat:GetPropertyChangedSignal("Occupant"):Connect(changed))
	add(seat:GetAttributeChangedSignal("ParcelInHands"):Connect(changed))
	add(seat.ChildAdded:Connect(function(child)
		if child.Name == "ParcelTravel" then
			changed()
		end
	end))
	add(seat.ChildRemoved:Connect(function(child)
		if child.Name == "ParcelTravel" then
			changed()
		end
	end))
	add(owner:GetAttributeChangedSignal("ProfileStatus"):Connect(changed))
	add(seat:GetAttributeChangedSignal("CourierOwner"):Connect(changed))
	add(model:GetAttributeChangedSignal("Kind"):Connect(changed))
	add(home.model:GetAttributeChangedSignal("OwnerUserId"):Connect(changed))
	local hierarchy: { Instance } = { owner, home.model, folder, model, seat, parking }
	for _, instance in hierarchy do
		add(instance:GetPropertyChangedSignal("Parent"):Connect(changed))
	end
	if post then
		add(post:GetPropertyChangedSignal("Parent"):Connect(changed))
	end
	add(model.ChildRemoved:Connect(function(child)
		if child:IsA("BasePart") and originals[child] then
			changed()
		end
	end))
	add(home.model.ChildAdded:Connect(function(job)
		watch(job)
		if phaseConnections[job] then
			changed()
		end
	end))
	add(home.model.ChildRemoved:Connect(function(job)
		local connection = phaseConnections[job]
		if connection then
			connection:Disconnect()
			phaseConnections[job] = nil
			changed()
		end
	end))
	for _, job in home.model:GetChildren() do
		watch(job)
	end
	for _, instance in { folder, model, seat, parking } do
		add(instance.Destroying:Connect(cleanup))
	end
	model:SetAttribute("WashDirtLevel", 0)
	refresh()
	return {
		moved = function(delta: number): ()
			local rider = seat.Occupant
			-- The existing RoadDrive callback supplies *actual clamped displacement*
			-- from at most 14 studs/sec and 0.1 s, never a client's mileage claim.
			if
				distance < MAX_DISTANCE
				and delta > 0
				and delta <= 1.5
				and current()
				and partsPresent()
				and owner:GetAttribute("ProfileStatus") == "Ready"
				and rider
				and rider.Health > 0
				and rider.Parent == owner.Character
			then
				distance = math.min(MAX_DISTANCE, distance + delta)
				local nextLevel = math.floor(distance / STEP)
				if nextLevel ~= level then
					repaint(nextLevel)
					refresh()
				end
			end
		end,
	}
end
return Wash
