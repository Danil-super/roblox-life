--!strict
local Players = game:GetService("Players")
local Geometry = require(game:GetService("ReplicatedStorage").Shared.HomePortalGeometry)
local Profiles = require("./ProfileService")
local PortalScene = require("./HomePortalScene")
local World = require("./World")
local Service = {}
type Held = { character: Model, since: number }
type Entry = {
	home: World.Home,
	portal: PortalScene.Portal,
	entryHeld: { [Player]: Held },
	exitHeld: { [Player]: Held },
}
function Service.start(profiles: Profiles.API): ()
	local homes = workspace:FindFirstChild("Homes")
	if not homes or homes:GetAttribute("PersonalHomeGateEnabled") ~= true then
		return
	end
	local entries: { [Player]: Entry } = {}
	local function attach(owner: Player)
		local home = profiles.home(owner)
		local portal = if home then home.portal else nil
		if not home or not portal or not World.registered(home) or entries[owner] then
			return
		end
		local entry: Entry = { home = home, portal = portal, entryHeld = {}, exitHeld = {} }
		entries[owner] = entry
		local function valid(
			actor: Player,
			enter: boolean,
			marker: BasePart,
			prompt: ProximityPrompt
		): Model?
			if
				entries[owner] ~= entry
				or not World.registered(home)
				or profiles.home(owner) ~= home
				or portal.folder.Parent ~= home.model
				or portal.leaf.Parent ~= portal.folder
				or not portal.leaf.Anchored
				or not portal.leaf.CanCollide
				or not portal.leaf.CanQuery
				or portal.leaf.Transparency ~= 0
				or (portal.leaf.Position - (home.origin + Vector3.new(
					Geometry.leafCenter[1],
					Geometry.leafCenter[2],
					Geometry.leafCenter[3]
				))).Magnitude > 0.1
				or (portal.leaf.Size - Vector3.new(
					Geometry.leafSize[1],
					Geometry.leafSize[2],
					Geometry.leafSize[3]
				)).Magnitude > 0.1
				or marker.Parent ~= portal.folder
				or prompt.Parent ~= marker
				or actor.Parent ~= Players
				or actor:GetAttribute("ProfileStatus") ~= "Ready"
				or profiles.read(actor) == nil
			then
				return nil
			end
			if actor == owner then
				if profiles.home(actor) ~= home then
					return nil
				end
			elseif enter or World.guestHome(actor.UserId) ~= home then
				return nil
			end
			local character = actor.Character
			local hum = if character then character:FindFirstChildOfClass("Humanoid") else nil
			local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
			if
				not character
				or not character:IsDescendantOf(workspace)
				or not hum
				or hum.Health <= 0
				or hum.SeatPart ~= nil
				or not root
				or not root:IsA("BasePart")
			then
				return nil
			end
			local p = root.Position - home.origin
			local delta = marker.Position - root.Position
			if not Geometry.approaches(enter, p.X, p.Y, p.Z) or not (delta.Magnitude <= 7.5) then
				return nil
			end
			local ray = RaycastParams.new()
			ray.FilterType, ray.FilterDescendantsInstances =
				Enum.RaycastFilterType.Exclude, { character }
			return if workspace:Raycast(root.Position, delta, ray) == nil then character else nil
		end
		local function bind(marker: BasePart, enter: boolean, held: { [Player]: Held })
			local prompt = Instance.new("ProximityPrompt")
			local action = if enter then "homePortalEnter" else "homePortalExit"
			prompt.Name = if enter then "HomePortalEntry" else "HomePortalExit"
			prompt.ActionText, prompt.ObjectText = action, "homePortalDoor"
			prompt:SetAttribute("Owner", owner.UserId)
			prompt:SetAttribute("ActionKey", action)
			prompt:SetAttribute("CaptionKey", "homePortalDoor")
			prompt:SetAttribute("Number", 0)
			prompt.AutoLocalize, prompt.HoldDuration, prompt.MaxActivationDistance, prompt.RequiresLineOfSight =
				false, 0.35, 7.5, true
			prompt.Parent = marker
			prompt.PromptButtonHoldBegan:Connect(function(actor)
				local character = valid(actor, enter, marker, prompt)
				if character then
					held[actor] = { character = character, since = os.clock() }
				else
					held[actor] = nil
				end
			end)
			prompt.PromptButtonHoldEnded:Connect(function(actor)
				local claim = held[actor]
				-- A completed hold may release the input as Triggered arrives. Only early releases cancel.
				if claim and os.clock() - claim.since < 0.28 then
					held[actor] = nil
				end
			end)
			prompt.Triggered:Connect(function(actor)
				local claim = held[actor]
				held[actor] = nil
				if not claim then
					return
				end
				local elapsed = os.clock() - claim.since
				if
					elapsed < 0.28
					or elapsed > 3
					or valid(actor, enter, marker, prompt) ~= claim.character
				then
					return
				end
				if actor ~= owner then
					World.exitVisit(actor)
					return
				end
				local position = if enter then Geometry.insideLanding else Geometry.outsideLanding
				if
					World.moveCharacter(
						actor,
						CFrame.new(home.origin + Vector3.new(position[1], position[2], position[3]))
					)
				then
					World.forgetVisit(actor.UserId)
				end
			end)
		end
		bind(portal.entry, true, entry.entryHeld)
		bind(portal.exit, false, entry.exitHeld)
		portal.folder.Destroying:Once(function()
			if entries[owner] == entry then
				entries[owner] = nil
			end
			table.clear(entry.entryHeld)
			table.clear(entry.exitHeld)
		end)
	end
	Players.PlayerRemoving:Connect(function(actor)
		entries[actor] = nil
		for _, entry in entries do
			entry.entryHeld[actor], entry.exitHeld[actor] = nil, nil
		end
	end)
	profiles.changed:Connect(attach)
	for _, player in Players:GetPlayers() do
		attach(player)
	end
end
return Service
