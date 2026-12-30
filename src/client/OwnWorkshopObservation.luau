--!strict
-- Detached presentation observation. Server registry/hold remains authority.
local RS = game:GetService("ReplicatedStorage")
local Access = require(RS.Shared.OwnWorkshopAccessGeometry)
local Portal = require(RS.Shared.HomePortalGeometry)
local Observation = {}
export type Live = { character: Model, humanoid: Humanoid, root: BasePart }
export type Door = {
	branch: Instance,
	marker: BasePart,
	prompt: ProximityPrompt,
	slot: number,
	epoch: number,
	origin: Vector3,
}
export type Snapshot = {
	player: Player,
	screen: ScreenGui,
	observedAt: number,
	active: (() -> boolean)?,
	districtActive: (() -> boolean)?,
	live: Live?,
	entry: Door?,
	exit: Door?,
	interior: boolean,
	entrySafe: boolean,
	exitSafe: boolean,
	entryNear: boolean,
	exitNear: boolean,
	ready: boolean,
}
local function vec(a: { number }): Vector3
	return Vector3.new(a[1], a[2], a[3])
end
local function finite(n: number): boolean
	return n == n and math.abs(n) < 1000000
end
local function finiteVector(v: Vector3): boolean
	return finite(v.X) and finite(v.Y) and finite(v.Z)
end
local function ownerId(id: unknown): boolean
	return type(id) == "number" and id % 1 == 0 and id > 0 and id <= 9007199254740991
end
-- Narrow direct-name lookup (duplicates fail closed, no descendants scan).
local function unique(parent: Instance?, name: string): (Instance?, boolean)
	if not parent then
		return nil, false
	end
	local found: Instance? = nil
	for _, child in parent:GetChildren() do
		if child.Name == name then
			if found then
				return nil, true
			end
			found = child
		end
	end
	return found, false
end
function Observation.live(player: Player): Live?
	local character = player.Character
	local hum = if character then character:FindFirstChildOfClass("Humanoid") else nil
	local root = unique(character, "HumanoidRootPart")
	if
		not character
		or not character:IsDescendantOf(workspace)
		or not hum
		or not (hum.Health > 0)
		or not root
		or not root:IsA("BasePart")
		or not finiteVector(root.Position)
	then
		return nil
	end
	return { character = character, humanoid = hum, root = root }
end
function Observation.sameLive(a: Live?, b: Live?): boolean
	return a ~= nil
		and b ~= nil
		and a.character == b.character
		and a.humanoid == b.humanoid
		and a.root == b.root
end
local function home(player: Player): (Model?, Vector3?, number?)
	local homes = unique(workspace, "Homes")
	if not homes or not homes:IsA("Folder") or not ownerId(player.UserId) then
		return nil, nil, nil
	end
	local room = unique(homes, "Home_" .. player.UserId)
	local volume = unique(room, "NavigationVolume")
	local spawn = unique(room, "HomeSpawn")
	local position = player:GetAttribute("HomePosition")
	if
		not room
		or not room:IsA("Model")
		or room:GetAttribute("OwnerUserId") ~= player.UserId
		or room:GetAttribute("TemplateVersion") ~= 1
		or not volume
		or not volume:IsA("BasePart")
		or not volume.Anchored
		or volume.CanCollide
		or volume.CanQuery
		or volume.CanTouch
		or volume.Size ~= Vector3.new(32, 10, 24)
		or not spawn
		or not spawn:IsA("SpawnLocation")
		or not spawn.Anchored
		or typeof(position) ~= "Vector3"
		or not finiteVector(position)
		or spawn.Position ~= position
	then
		return nil, nil, nil
	end
	local origin = volume.Position - Vector3.new(0, 4.5, 0)
	local slot = Access.homeSlot(origin.X, origin.Y, origin.Z)
	if
		not slot
		or volume.CFrame ~= CFrame.new(origin + Vector3.new(0, 4.5, 0))
		or math.abs(spawn.Position.X - origin.X) > 16
		or math.abs(spawn.Position.Z - origin.Z) > 12
	then
		return nil, nil, nil
	end
	return room, origin, slot
end
local function marker(part: Instance?, position: Vector3): BasePart?
	return if part
			and part:IsA("BasePart")
			and part.Anchored
			and not part.CanCollide
			and not part.CanQuery
			and not part.CanTouch
			and part.Transparency == 1
			and (part.Position - position).Magnitude < 0.1
			and (part.Size - Vector3.one * 0.2).Magnitude < 0.1
		then part
		else nil
end
local function door(
	id: number,
	branch: Instance,
	part: BasePart?,
	slot: number,
	origin: Vector3,
	entering: boolean
): Door?
	if not part then
		return nil
	end
	local role = if entering then "Entry" else "Exit"
	local prompt = unique(part, "OwnWorkshop" .. role)
	local stamp = branch:GetAttribute("AccessStamp")
	local epoch = Access.openEpoch(stamp, role, slot)
	if
		not epoch
		or not prompt
		or not prompt:IsA("ProximityPrompt")
		or prompt:GetAttribute("AccessStamp") ~= stamp
		or prompt:GetAttribute("Owner") ~= id
		or prompt:GetAttribute("ActionKey") ~= (if entering
			then "ownWorkshopEnter"
			else "ownWorkshopExit")
		or prompt:GetAttribute("CaptionKey") ~= "ownWorkshopDoor"
		or prompt:GetAttribute("Number") ~= 0
		or prompt.AutoLocalize
		or not (math.abs(prompt.HoldDuration - 0.35) < 0.00001)
		or prompt.MaxActivationDistance ~= 7.5
		or not prompt.RequiresLineOfSight
	then
		return nil
	end
	return {
		branch = branch,
		marker = part,
		prompt = prompt,
		slot = slot,
		epoch = epoch,
		origin = origin,
	}
end
local function entryDoor(player: Player, room: Model, origin: Vector3, slot: number): Door?
	local branch = unique(room, "OwnWorkshopGate")
	if not branch or not branch:IsA("Folder") then
		return nil
	end
	return door(
		player.UserId,
		branch,
		marker(unique(branch, "Entry"), origin + vec(Access.facade)),
		slot,
		origin,
		true
	)
end
local function exitDoor(player: Player, slot: number): Door?
	local cells = unique(workspace, "OwnWorkshops")
	if not cells or not cells:IsA("Folder") then
		return nil
	end
	local branch = unique(cells, "WorkshopCell" .. slot)
	local x, z = Access.cellOrigin(slot)
	if x == nil or z == nil then
		return nil
	end
	local origin = Vector3.new(x, 0, z)
	if
		not branch
		or not branch:IsA("Model")
		or branch:GetAttribute("OwnerUserId") ~= player.UserId
		or branch:GetAttribute("AdmittedOwnerId") ~= player.UserId
		or branch:GetAttribute("Origin") ~= origin
		or branch:GetAttribute("TemplateVersion") ~= 1
	then
		return nil
	end
	local layout = branch:GetAttribute("WorkshopLayout")
	if layout ~= "Assembly" and layout ~= "Supplies" then
		return nil
	end
	local leaf = unique(branch, "OpaqueLeaf")
	local floor = unique(branch, "Floor")
	local markers = unique(branch, "WorkshopMarkers")
	if
		not leaf
		or not leaf:IsA("BasePart")
		or not leaf.Anchored
		or not leaf.CanCollide
		or not leaf.CanQuery
		or leaf.Transparency ~= 0
		or leaf.CFrame ~= CFrame.new(origin + vec(Portal.leafCenter))
		or (leaf.Size - vec(Portal.leafSize)).Magnitude >= 0.1
		or not floor
		or not floor:IsA("BasePart")
		or not floor.Anchored
		or not floor.CanCollide
		or floor.CFrame ~= CFrame.new(origin + Vector3.new(0, -0.5, 0))
		or floor.Size ~= Vector3.new(32, 1, 24)
		or not markers
		or not markers:IsA("Folder")
		or not marker(unique(markers, "InsideLanding"), origin + vec(Portal.insideLanding))
	then
		return nil
	end
	local result = door(
		player.UserId,
		branch,
		marker(unique(markers, "Exit"), origin + vec(Portal.exitMarker)),
		slot,
		origin,
		false
	)
	return if result and branch:GetAttribute("AccessEpoch") == result.epoch then result else nil
end
local phases = table.freeze({
	Offer = true,
	Paid = true,
	Rent = true,
	Pickup = true,
	Sort = true,
	Pack = true,
	Carry = true,
	Secure = true,
	Loaded = true,
	Handover = true,
})
local function phaseSafety(room: Model): (boolean, boolean)
	local strict = true
	for _, name in { "Courier", "Moving", "Renovation", "Atelier" } do
		local site, ambiguous = unique(room, name)
		if ambiguous then
			return false, false
		end
		local required = name == "Courier" or name == "Moving"
		if required or site then
			local phase = if site then site:GetAttribute("Phase") else nil
			if
				type(phase) ~= "string"
				or phase == "Carry"
				or phase == "Handover"
				or (
					required
					and (
						not site
						or not site:IsA("Folder")
						or (phases :: { [string]: boolean })[phase] ~= true
					)
				)
			then
				return false, false
			end
			if required and phase ~= "Offer" and phase ~= "Paid" then
				strict = false
			end
		end
	end
	return true, strict
end
local function handsFree(room: Model, av: Live): (boolean, boolean)
	if av.humanoid.Sit or av.humanoid.SeatPart ~= nil then
		return false, false
	end
	local ok, parts = pcall(function()
		return av.root:GetConnectedParts(true)
	end)
	if not ok then
		return false, false
	end
	for _, part in parts do
		if not part:IsDescendantOf(av.character) then
			return false, false
		end
	end
	return phaseSafety(room)
end
function Observation.near(av: Live, d: Door, entering: boolean): boolean
	local p = av.root.Position - d.origin
	local delta = d.marker.Position - av.root.Position
	if
		delta.Magnitude > 7.5
		or not (
			if entering
				then Access.facadeApproaches(p.X, p.Y, p.Z)
				else Portal.approaches(false, p.X, p.Y, p.Z)
		)
	then
		return false
	end
	local params = RaycastParams.new()
	params.FilterType, params.FilterDescendantsInstances =
		Enum.RaycastFilterType.Exclude, { av.character }
	local ok, hit = pcall(function()
		return workspace:Raycast(av.root.Position, delta, params)
	end)
	return ok and hit == nil
end
function Observation.read(player: Player, screen: ScreenGui): Snapshot
	local av = Observation.live(player)
	local status = player:GetAttribute("ProfileStatus")
	local ready = status == "Ready"
	local result: Snapshot = {
		player = player,
		screen = screen,
		observedAt = os.clock(),
		live = av,
		entry = nil,
		exit = nil,
		interior = false,
		entrySafe = false,
		exitSafe = false,
		entryNear = false,
		exitNear = false,
		ready = ready,
	}
	local room, origin, slot = home(player)
	if not av or not room or not origin or not slot then
		return result
	end
	local entry = entryDoor(player, room, origin, slot)
	local exit = exitDoor(player, slot)
	result.entry, result.exit = entry, exit
	if exit then
		local p = av.root.Position - exit.origin
		result.interior = Portal.contains(p.X, p.Y, p.Z)
	end
	local safe, strict = handsFree(room, av)
	if not Observation.sameLive(av, Observation.live(player)) then
		result.live = nil
		result.interior = false
		return result
	end
	result.entrySafe = ready
		and strict
		and safe
		and player:GetAttribute("OnboardingStep") == "DONE"
		and screen:GetAttribute("VisitingOwnerId") == nil
		and screen:GetAttribute("Building") ~= true
	result.exitSafe = (ready or status == "Saving")
		and safe
		and result.interior
		and screen:GetAttribute("Building") ~= true
	result.entryNear = entry ~= nil and result.entrySafe and Observation.near(av, entry, true)
	result.exitNear = exit ~= nil and result.exitSafe and Observation.near(av, exit, false)
	return result
end
-- Cached safety lasts only one short observation interval. Read again for
-- asynchronous adoption; at each draw check exact actor/door/pose/status
-- without another connected-parts/LOS query.
function Observation.current(s: Snapshot): Vector3?
	local av, exit = s.live, s.exit
	if s.active and not s.active() then
		return nil
	end
	if
		not av
		or not exit
		or not s.interior
		or not Observation.sameLive(av, Observation.live(s.player))
		or os.clock() - s.observedAt > 0.15
		or s.player:GetAttribute("ProfileStatus") ~= (if s.ready then "Ready" else "Saving")
		or not s.screen.Enabled
		or s.screen:GetAttribute("Building") == true
		or av.humanoid.Sit
		or av.humanoid.SeatPart ~= nil
	then
		return nil
	end
	local room, _, slot = home(s.player)
	if not room or slot ~= exit.slot then
		return nil
	end
	local safe = phaseSafety(room)
	if s.exitSafe and not safe then
		return nil
	end
	local fresh = exitDoor(s.player, exit.slot)
	if
		not fresh
		or fresh.branch ~= exit.branch
		or fresh.marker ~= exit.marker
		or fresh.prompt ~= exit.prompt
		or fresh.epoch ~= exit.epoch
	then
		return nil
	end
	local expected = Access.stamp("Exit", exit.slot, exit.epoch, true)
	local markers = exit.marker.Parent
	local cells = exit.branch.Parent
	local p = av.root.Position - exit.origin
	if
		not Portal.contains(p.X, p.Y, p.Z)
		or not cells
		or cells.Name ~= "OwnWorkshops"
		or cells.Parent ~= workspace
		or exit.branch.Name ~= "WorkshopCell" .. exit.slot
		or exit.branch:GetAttribute("AdmittedOwnerId") ~= s.player.UserId
		or exit.branch:GetAttribute("OwnerUserId") ~= s.player.UserId
		or exit.branch:GetAttribute("Origin") ~= exit.origin
		or exit.branch:GetAttribute("AccessEpoch") ~= exit.epoch
		or exit.branch:GetAttribute("AccessStamp") ~= expected
		or not markers
		or markers.Name ~= "WorkshopMarkers"
		or markers.Parent ~= exit.branch
		or exit.marker.Name ~= "Exit"
		or marker(exit.marker, exit.origin + vec(Portal.exitMarker)) ~= exit.marker
		or exit.prompt.Parent ~= exit.marker
		or exit.prompt:GetAttribute("AccessStamp") ~= expected
		or exit.prompt:GetAttribute("Owner") ~= s.player.UserId
	then
		return nil
	end
	return av.root.Position
end
-- Exact structural path only, even before attrs replicate. Foreign/incomplete
-- R3a candidates can be hidden without touching any ordinary prompt.
function Observation.branch(prompt: ProximityPrompt): Instance?
	local part = prompt.Parent
	local parent = if part then part.Parent else nil
	if not part or not part:IsA("BasePart") or not parent or not parent:IsA("Folder") then
		return nil
	end
	if
		prompt.Name == "OwnWorkshopEntry"
		and part.Name == "Entry"
		and parent.Name == "OwnWorkshopGate"
	then
		local room = parent.Parent
		local homes = if room then room.Parent else nil
		if
			room
			and room:IsA("Model")
			and string.match(room.Name, "^Home_%d+$")
			and homes
			and homes:IsA("Folder")
			and homes.Name == "Homes"
			and homes.Parent == workspace
		then
			return parent
		end
	elseif
		prompt.Name == "OwnWorkshopExit"
		and part.Name == "Exit"
		and parent.Name == "WorkshopMarkers"
	then
		local cell = parent.Parent
		local cells = if cell then cell.Parent else nil
		if
			cell
			and cell:IsA("Model")
			and string.match(cell.Name, "^WorkshopCell%d+$")
			and cells
			and cells:IsA("Folder")
			and cells.Name == "OwnWorkshops"
			and cells.Parent == workspace
		then
			return cell
		end
	end
	return nil
end
function Observation.discover(): ({ ProximityPrompt }, boolean)
	local result: { ProximityPrompt } = {}
	local overflow = false
	local function scan(branch: Instance, plate: string, promptName: string)
		for _, part in branch:GetChildren() do
			if part.Name == plate and part:IsA("BasePart") then
				for _, item in part:GetChildren() do
					if
						item:IsA("ProximityPrompt")
						and item.Name == promptName
						and Observation.branch(item)
					then
						if #result >= 32 then
							overflow = true
							return
						end
						table.insert(result, item)
					end
				end
			end
		end
	end
	for _, pair in
		{
			{
				name = "Homes",
				branch = "OwnWorkshopGate",
				plate = "Entry",
				prompt = "OwnWorkshopEntry",
			},
			{
				name = "OwnWorkshops",
				branch = "WorkshopMarkers",
				plate = "Exit",
				prompt = "OwnWorkshopExit",
			},
		}
	do
		local container = unique(workspace, pair.name)
		if container then
			local count = 0
			for _, model in container:GetChildren() do
				if
					model:IsA("Model")
					and (
						if pair.name == "Homes"
							then string.match(model.Name, "^Home_%d+$")
							else string.match(model.Name, "^WorkshopCell%d+$")
					)
				then
					count += 1
					if count > 16 then
						overflow = true
						break
					end
					for _, b in model:GetChildren() do
						if b:IsA("Folder") and b.Name == pair.branch then
							scan(b, pair.plate, pair.prompt)
						end
						if overflow then
							break
						end
					end
				end
				if overflow then
					break
				end
			end
		end
		if overflow then
			break
		end
	end
	return result, overflow
end
return Observation
