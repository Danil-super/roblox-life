--!strict
-- Closed R3a server access, not wired to Main. No production scope/terms,
-- profile writes, shop, guest permission, decor, job, or new spawn.
local Profile = require("./Domain/Profile")
local Codec = require("./Domain/OwnWorkshopCodec")
local Geometry = require("./Domain/OwnWorkshopGeometry")
local Rules = require("./Domain/RoomRules")
local Service = {}
type Layout = Geometry.Layout
export type Scope = { history: Codec.History, layouts: { [string]: Layout } }
local scopes = setmetatable({} :: { [Scope]: boolean }, { __mode = "k" })

-- Trusted server construction only; no request caller. There are deliberately
-- no production terms or layout records in this module.
function Service.scope(quotes: unknown, decorations: unknown, templates: unknown): Scope?
	local history = Codec.history(quotes, decorations)
	if
		not history
		or next(history.quotes) == nil
		or type(templates) ~= "table"
		or getmetatable(templates :: any) ~= nil
	then
		return nil
	end
	local layouts: { [string]: Layout } = {}
	local count = 0
	for key, raw in next, templates :: { [any]: unknown } do
		count += 1
		local data = Codec.fields(raw, { templateId = true, templateVersion = true, layout = true })
		if
			not Profile.integer(key, 1, 256)
			or count > 256
			or not data
			or not Profile.identifier(data.templateId)
			or data.templateVersion ~= 1
			or (data.layout ~= "Assembly" and data.layout ~= "Supplies")
		then
			return nil
		end
		local id = data.templateId :: string
		local known = false
		for _, quote in history.quotes do
			if quote.templateId == id and quote.templateVersion == 1 then
				known = true
				break
			end
		end
		if not known or layouts[id] then
			return nil
		end
		layouts[id] = data.layout :: Layout
	end
	if count == 0 then
		return nil
	end
	for index = 1, count do
		if (templates :: { [number]: unknown })[index] == nil then
			return nil
		end
	end
	local scope: Scope = Codec.immutable({ history = history, layouts = Codec.immutable(layouts) })
	scopes[scope] = true
	return scope
end

type Home = {
	model: Model,
	origin: Vector3,
	spawn: SpawnLocation,
	ownerId: number,
	acceptsVisits: boolean,
	portal: { folder: Folder, leaf: BasePart, entry: BasePart, exit: BasePart }?,
}
type ReadAPI = {
	read: (Player) -> Profile.Profile?,
	home: (Player) -> Home?,
	changed: RBXScriptSignal,
}
type Live = { character: Model, humanoid: Humanoid, root: BasePart }
type Deed = Codec.Deed
type Ownership = { home: Home, slot: number, layout: Layout, deed: Deed, revision: number }
type View = {
	model: Model,
	origin: Vector3,
	desk: Part,
	leaf: Part,
	entry: Part,
	exit: Part,
	insideLanding: Part,
	outsideLanding: Part,
	deskApproach: Part,
}
type Hold = { live: Live, since: number, ended: number?, epoch: number, prompt: ProximityPrompt }
type Phase = "Exterior" | "Entering" | "Inside" | "Quarantine"
type Entry = {
	owner: Player,
	owned: Ownership,
	facade: Folder,
	marker: Part,
	prompt: ProximityPrompt,
	view: View?,
	exitPrompt: ProximityPrompt?,
	member: Live?,
	observed: { [Model]: boolean },
	held: Hold?,
	epoch: number,
	phase: Phase,
	retire: boolean,
	unavailableSince: number?,
	connections: { RBXScriptConnection },
	cellConnections: { RBXScriptConnection },
}
local running = false
local function vec(a: { number }): Vector3
	return Vector3.new(a[1], a[2], a[3])
end
local function vector(p: Geometry.Point): Vector3
	return Vector3.new(p.x, p.y, p.z)
end
local function sameOwnership(a: Ownership, b: Ownership): boolean
	local x, y = a.deed, b.deed
	return a.home == b.home
		and a.slot == b.slot
		and a.layout == b.layout
		and a.revision == b.revision
		and x.ownerUserId == y.ownerUserId
		and x.operationId == y.operationId
		and x.requestId == y.requestId
		and x.quoteId == y.quoteId
		and x.catalogId == y.catalogId
		and x.templateId == y.templateId
		and x.templateVersion == y.templateVersion
		and x.paidDollars == y.paidDollars
		and x.acquiredAt == y.acquiredAt
end
local function disconnect(list: { RBXScriptConnection })
	for _, connection in list do
		connection:Disconnect()
	end
	table.clear(list)
end

function Service.start(profiles: ReadAPI, enabled: boolean, scope: Scope?): (() -> ())?
	if enabled ~= true or not scope or scopes[scope] ~= true or running then
		return nil
	end
	-- No engine/service imports, listeners, instances or loops on denied start.
	local Players = game:GetService("Players")
	local RS = game:GetService("ReplicatedStorage")
	local Access = require(RS.Shared.OwnWorkshopAccessGeometry)
	local Portal = require(RS.Shared.HomePortalGeometry)
	local Scene = require("./OwnWorkshopScene")
	local Cargo = require("./CourierScene")
	local World = require("./World")
	if workspace:FindFirstChild("OwnWorkshops") then
		return nil
	end
	running = true
	local history, layouts = scope.history, scope.layouts
	local folder = Instance.new("Folder")
	folder.Name = "OwnWorkshops"
	folder.Parent = workspace
	local entries: { [Player]: Entry } = {}
	local slots: { [number]: Entry } = {}
	local connections: { RBXScriptConnection } = {}
	local stopped = false
	local GRACE, HOLD_MIN, HOLD_MAX, RELEASE_GRACE = 3, 0.28, 3, 0.35

	local function current(entry: Entry): boolean
		return entries[entry.owner] == entry and slots[entry.owned.slot] == entry
	end
	local function live(actor: Player): Live?
		local character = actor.Character
		local hum = if character then character:FindFirstChildOfClass("Humanoid") else nil
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if
			actor.Parent ~= Players
			or not character
			or not character:IsDescendantOf(workspace)
			or not hum
			or hum.Health <= 0
			or not root
			or not root:IsA("BasePart")
		then
			return nil
		end
		return { character = character, humanoid = hum, root = root }
	end
	local function sameLive(a: Live?, b: Live?): boolean
		return a ~= nil
			and b ~= nil
			and a.character == b.character
			and a.humanoid == b.humanoid
			and a.root == b.root
	end
	local function homeOf(actor: Player): Home?
		local ok, home = pcall(profiles.home, actor)
		return if ok
				and home
				and home.ownerId == actor.UserId
				and actor.Parent == Players
				and World.registered(home)
			then home
			else nil
	end
	local function slotFor(home: Home): number?
		for slot = 1, Rules.SLOTS do
			local x, z = Rules.origin(slot)
			if home.origin == Vector3.new(x, 0, z) then
				return slot
			end
		end
		return nil
	end
	local function ownership(actor: Player): (Ownership?, boolean)
		local home = homeOf(actor)
		if not home or not Profile.integer(actor.UserId, 1, 9007199254740991) then
			return nil, false
		end
		local status = actor:GetAttribute("ProfileStatus")
		if status ~= "Ready" and status ~= "Saving" then
			return nil, false
		end
		local ok, raw = pcall(profiles.read, actor)
		if not ok then
			return nil, false
		end
		if raw == nil or status == "Saving" then
			return nil, true
		end
		local decodedOK, saved = pcall(function(): Profile.Profile?
			local decoded = Profile.decode(raw, actor.UserId, history)
			return decoded
		end)
		if
			not decodedOK
			or not saved
			or saved.schemaVersion ~= Profile.OWN_WORKSHOP_SCHEMA_VERSION
			or saved.userId ~= actor.UserId
			or not saved.onboarding.completed
			or saved.onboarding.step ~= "DONE"
		then
			return nil, false
		end
		local workshop = saved.ownWorkshop
		if
			not workshop
			or next(workshop.placements) ~= nil
			or workshop.deed.templateVersion ~= 1
		then
			return nil, false
		end
		local layout, slot = layouts[workshop.deed.templateId], slotFor(home)
		if not layout or not slot then
			return nil, false
		end
		return {
			home = home,
			slot = slot,
			layout = layout :: Layout,
			deed = workshop.deed,
			revision = workshop.revision,
		},
			false
	end
	local function handsFree(actor: Player, av: Live, strictTransport: boolean): boolean
		local home = homeOf(actor)
		if
			not home
			or av.humanoid.Sit
			or av.humanoid.SeatPart ~= nil
			or not Cargo.handsFree(home.model, "")
		then
			return false
		end
		-- An actual external weld/assembly connection is unsafe even if a phase
		-- is missing or stale. Never dismount/drop cargo as an access probe.
		local ok, connected = pcall(function()
			return av.root:GetConnectedParts(true)
		end)
		if not ok then
			return false
		end
		for _, part in connected do
			if not part:IsDescendantOf(av.character) then
				return false
			end
		end
		for _, name in { "Courier", "Moving" } do
			local site = home.model:FindFirstChild(name)
			local phase = if site then site:GetAttribute("Phase") else nil
			if
				not site
				or not site:IsA("Folder")
				or type(phase) ~= "string"
				or not table.find({
					"Offer",
					"Paid",
					"Rent",
					"Pickup",
					"Sort",
					"Pack",
					"Carry",
					"Secure",
					"Loaded",
					"Handover",
				}, phase)
				or (strictTransport and phase ~= "Offer" and phase ~= "Paid")
			then
				return false
			end
		end
		for _, name in { "Renovation", "Atelier" } do
			local site = home.model:FindFirstChild(name)
			if site and type(site:GetAttribute("Phase")) ~= "string" then
				return false
			end
		end
		return true
	end
	local function inFootprint(position: Vector3, origin: Vector3): boolean
		local p = position - origin
		return Access.footprint(p.X, p.Y, p.Z)
	end
	local function interior(position: Vector3, origin: Vector3): boolean
		local p = position - origin
		return Portal.contains(p.X, p.Y, p.Z)
	end
	local function finitePosition(position: Vector3): boolean
		return position.X == position.X
			and position.Y == position.Y
			and position.Z == position.Z
			and math.abs(position.X) < math.huge
			and math.abs(position.Y) < math.huge
			and math.abs(position.Z) < math.huge
	end
	-- A live partial character without a valid root is still an occupant.
	-- A missing pivot is uncertainty, never empty space.
	local function livingPosition(character: Model?): (Vector3?, boolean)
		if not character or not character:IsDescendantOf(workspace) then
			return nil, false
		end
		local hum = character:FindFirstChildOfClass("Humanoid")
		if hum and hum.Health <= 0 then
			return nil, false
		end
		local root = character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") and finitePosition(root.Position) then
			return root.Position, true
		end
		local ok, pivot = pcall(function()
			return character:GetPivot()
		end)
		return if ok and finitePosition(pivot.Position) then pivot.Position else nil, true
	end
	local function characterFromPart(part: BasePart): Model?
		local parent = part.Parent
		while parent and parent ~= workspace do
			if parent:IsA("Model") and parent:FindFirstChildOfClass("Humanoid") then
				return parent
			end
			parent = parent.Parent
		end
		return nil
	end
	-- Never truncate GetPlayers to 16. Keep observed live bodies even if
	-- PlayerRemoving already removed the actor from that list. A local
	-- noncollidable overlap also detects lingering/queryable orphan bodies.
	local function occupants(origin: Vector3, entry: Entry?): ({ Player }, boolean)
		local result: { Player } = {}
		local present: { [Model]: boolean } = {}
		local bodies: { [Model]: boolean } = if entry then entry.observed else {}
		local uncertain = false
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local pos, alive = livingPosition(character)
			if alive and character then
				if not pos then
					uncertain = true
				elseif inFootprint(pos, origin) then
					bodies[character] = true
					if player.Parent == Players then
						table.insert(result, player)
						present[character] = true
					else
						uncertain = true
					end
				end
			end
		end
		if entry and entry.member then
			bodies[entry.member.character] = true
		end
		local localBodies: { [Model]: boolean } = {}
		local query = OverlapParams.new()
		query.RespectCanCollide = false
		local queryOK, parts = pcall(function()
			return workspace:GetPartBoundsInBox(
				CFrame.new(origin + Vector3.new(0, 4.5, 2.5)),
				Vector3.new(36, 17, 33),
				query
			)
		end)
		if not queryOK then
			uncertain = true
		else
			for _, part in parts do
				local char = characterFromPart(part)
				if char then
					local _, alive = livingPosition(char)
					if alive then
						localBodies[char] = true
						bodies[char] = true
					end
				end
			end
		end
		for character in table.clone(bodies) do
			local pos, alive = livingPosition(character)
			if
				not alive
				or (queryOK and pos and not inFootprint(pos, origin) and not localBodies[character])
			then
				bodies[character] = nil
			elseif not present[character] then
				-- No current actor to move, or character partly overlaps the
				-- landing. Keep floor until it actually leaves/dies.
				uncertain = true
			end
		end
		return result, uncertain
	end
	local function sideFloor(home: Home, slot: number): BasePart?
		local neighborhood = workspace:FindFirstChild("Neighborhood")
		local row = math.floor((slot - 1) / 4)
		local sidewalk = if neighborhood
			then neighborhood:FindFirstChild("Sidewalk" .. row)
			else nil
		if
			not sidewalk
			or not sidewalk:IsA("BasePart")
			or not sidewalk.Anchored
			or not sidewalk.CanCollide
			or sidewalk.Position ~= Vector3.new(96, -0.15, 23 + row * 128)
			or sidewalk.Size ~= Vector3.new(304, 0.3, 12)
			or home.origin.Z ~= row * 128
		then
			return nil
		end
		return sidewalk
	end
	local function floorClear(av: Live, position: Vector3, floor: BasePart?): boolean
		if
			not floor
			or not floor:IsDescendantOf(workspace)
			or not floor.Anchored
			or not floor.CanCollide
		then
			return false
		end
		local ray = RaycastParams.new()
		ray.FilterType, ray.FilterDescendantsInstances, ray.RespectCanCollide =
			Enum.RaycastFilterType.Exclude, { av.character }, true
		local rayOK, hit = pcall(function()
			return workspace:Raycast(position, Vector3.new(0, -5, 0), ray)
		end)
		if
			not rayOK
			or not hit
			or hit.Instance ~= floor
			or math.abs(position.Y - hit.Position.Y - 3) > 0.25
		then
			return false
		end
		local overlap = OverlapParams.new()
		overlap.FilterType, overlap.FilterDescendantsInstances, overlap.RespectCanCollide =
			Enum.RaycastFilterType.Exclude, { av.character }, false
		local queryOK, parts = pcall(function()
			return workspace:GetPartBoundsInBox(
				CFrame.new(position),
				Vector3.new(3, 5.5, 3),
				overlap
			)
		end)
		if not queryOK then
			return false
		end
		for _, part in parts do
			if part.CanCollide then
				return false
			end
			local _, alive = livingPosition(characterFromPart(part))
			if alive then
				return false
			end
		end
		for _, player in Players:GetPlayers() do
			if player.Character ~= av.character then
				local pos, alive = livingPosition(player.Character)
				if alive then
					if not pos then
						return false
					end
					local d = pos - position
					if math.abs(d.X) < 3 and math.abs(d.Y) < 5 and math.abs(d.Z) < 3 then
						return false
					end
				end
			end
		end
		return true
	end
	local function moved(
		actor: Player,
		av: Live,
		position: Vector3,
		expectedHome: Home,
		strictTransport: boolean,
		guard: () -> boolean,
		operation: () -> boolean
	): boolean
		-- Revalidate immediately AFTER clearance; World mover can dismount.
		if
			not guard()
			or not sameLive(av, live(actor))
			or homeOf(actor) ~= expectedHome
			or not handsFree(actor, av, strictTransport)
		then
			return false
		end
		local ok, result = pcall(operation)
		return ok
			and result == true
			and sameLive(av, live(actor))
			and (av.root.Position - position).Magnitude < 1
	end
	local function toHomeOrFacade(
		actor: Player,
		av: Live,
		preferFacade: boolean,
		guard: () -> boolean
	): boolean
		local home = homeOf(actor)
		if not home or not sameLive(av, live(actor)) or not handsFree(actor, av, false) then
			return false
		end
		local slot = slotFor(home)
		if preferFacade and slot then
			local pos = home.origin + vec(Access.landing)
			if floorClear(av, pos, sideFloor(home, slot)) then
				return moved(actor, av, pos, home, false, guard, function()
					return World.moveCharacter(actor, CFrame.new(pos))
				end)
			end
		end
		local floor = home.model:FindFirstChild("Floor")
		local destination = home.spawn.Position + Vector3.new(0, 3, 0)
		if not floor or not floor:IsA("BasePart") or not floorClear(av, destination, floor) then
			return false
		end
		-- Existing safe return, only after verified unseated/hands-free and floor.
		return moved(actor, av, destination, home, false, guard, function()
			return World.returnHome(actor, home)
		end)
	end
	local function markerOK(marker: Part, parent: Instance, expected: Vector3): boolean
		return marker.Parent == parent
			and marker.Anchored
			and not marker.CanCollide
			and not marker.CanQuery
			and not marker.CanTouch
			and (marker.Position - expected).Magnitude < 0.1
	end
	local function validCell(entry: Entry): boolean
		local view = entry.view
		if not view or folder.Parent ~= workspace or view.model.Parent ~= folder then
			return false
		end
		local markerFolder = view.model:FindFirstChild("WorkshopMarkers")
		local expected = Geometry.origin(entry.owned.slot)
		return expected ~= nil
			and view.origin == vector(expected)
			and view.leaf.Parent == view.model
			and view.leaf.Anchored
			and view.leaf.CanCollide
			and view.leaf.CanQuery
			and view.leaf.Transparency == 0
			and view.leaf.CFrame == CFrame.new(view.origin + vec(Portal.leafCenter))
			and (view.leaf.Position - (view.origin + vec(Portal.leafCenter))).Magnitude < 0.1
			and (view.leaf.Size - vec(Portal.leafSize)).Magnitude < 0.1
			and markerFolder ~= nil
			and markerOK(view.exit, markerFolder, view.origin + vec(Portal.exitMarker))
			and markerOK(view.insideLanding, markerFolder, view.origin + vec(Portal.insideLanding))
	end
	-- A separate replicated UI stamp survives local stock-prompt visibility
	-- writes. Never read these presentation attributes for server admission.
	local function present(
		entry: Entry,
		prompt: ProximityPrompt,
		entering: boolean,
		displayEnabled: boolean
	)
		local branch = if entering
			then entry.facade
			else if entry.view then entry.view.model else nil
		local role = if entering then "Entry" else "Exit"
		local stamp = Access.stamp(role, entry.owned.slot, entry.epoch, displayEnabled)
		prompt:SetAttribute("AccessStamp", stamp)
		if branch then
			branch:SetAttribute("AccessStamp", stamp)
		end
		prompt.Enabled = displayEnabled
	end
	local function markReclaim(entry: Entry, retire: boolean)
		entry.phase, entry.retire, entry.held = "Quarantine", entry.retire or retire, nil
		present(entry, entry.prompt, true, false)
		if entry.view then
			entry.view.model:SetAttribute("AdmittedOwnerId", nil)
		end
		if entry.exitPrompt then
			present(entry, entry.exitPrompt, false, false)
		end
	end
	local function removeEntry(entry: Entry)
		if not current(entry) then
			return
		end
		entries[entry.owner], slots[entry.owned.slot] = nil, nil
		disconnect(entry.connections)
		entry.facade:Destroy()
	end
	local function emptyCell(entry: Entry): boolean
		local view = entry.view
		if view then
			local actors, uncertain = occupants(view.origin, entry)
			if #actors > 0 or uncertain then
				return false
			end
			entry.view, entry.exitPrompt, entry.member = nil, nil, nil
			table.clear(entry.observed)
			disconnect(entry.cellConnections)
			view.model:Destroy()
		end
		entry.epoch += 1
		entry.held = nil
		if entry.retire or stopped then
			removeEntry(entry)
		else
			entry.phase = "Exterior"
			present(entry, entry.prompt, true, false) -- refresh checks live eligibility
		end
		return true
	end
	local function cleanup(entry: Entry)
		local view = entry.view
		if view then
			local actors = occupants(view.origin, entry)
			for _, actor in actors do
				local av = live(actor)
				if av then
					toHomeOrFacade(actor, av, actor == entry.owner, function()
						return current(entry)
							and entry.view == view
							and inFootprint(av.root.Position, view.origin)
					end)
				end
			end
		end
		emptyCell(entry)
	end
	local function entryAvailable(entry: Entry): boolean
		if
			stopped
			or folder.Parent ~= workspace
			or entry.retire
			or not current(entry)
			or #Players:GetPlayers() > Rules.SLOTS
		then
			return false
		end
		local owned = ownership(entry.owner)
		return owned ~= nil and sameOwnership(owned, entry.owned)
	end
	local function unobstructed(av: Live, marker: Part): boolean
		local delta = marker.Position - av.root.Position
		if not (delta.Magnitude <= 7.5) then
			return false
		end
		local ray = RaycastParams.new()
		ray.FilterType, ray.FilterDescendantsInstances =
			Enum.RaycastFilterType.Exclude, { av.character }
		local ok, hit = pcall(function()
			return workspace:Raycast(av.root.Position, delta, ray)
		end)
		return ok and hit == nil
	end
	local function eligibleHold(
		entry: Entry,
		actor: Player,
		prompt: ProximityPrompt,
		entering: boolean
	): Live?
		if
			actor ~= entry.owner
			or not current(entry)
			or entry.retire
			or stopped
			or not prompt.Enabled
		then
			return nil
		end
		local av = live(actor)
		if not av or not handsFree(actor, av, entering) then
			return nil
		end
		local marker: Part
		if entering then
			if
				entry.phase ~= "Exterior"
				or entry.view ~= nil
				or prompt ~= entry.prompt
				or not entryAvailable(entry)
				or World.guestHome(actor.UserId) ~= nil
				or entry.facade.Parent ~= entry.owned.home.model
				or not markerOK(
					entry.marker,
					entry.facade,
					entry.owned.home.origin + vec(Access.facade)
				)
			then
				return nil
			end
			marker = entry.marker
			local p = av.root.Position - entry.owned.home.origin
			if not Access.facadeApproaches(p.X, p.Y, p.Z) then
				return nil
			end
		else
			local view = entry.view
			if
				entry.phase ~= "Inside"
				or prompt ~= entry.exitPrompt
				or not view
				or not validCell(entry)
				or not sameLive(av, entry.member)
			then
				return nil
			end
			marker = view.exit
			local p = av.root.Position - view.origin
			if not Portal.approaches(false, p.X, p.Y, p.Z) then
				return nil
			end
		end
		return if prompt.Parent == marker and unobstructed(av, marker) then av else nil
	end
	local function exit(entry: Entry, av: Live)
		local view = entry.view
		if not view or not sameLive(av, entry.member) then
			return
		end
		if
			toHomeOrFacade(entry.owner, av, true, function()
				local prompt = entry.exitPrompt
				return prompt ~= nil
					and sameLive(av, eligibleHold(entry, entry.owner, prompt, false))
			end) and not inFootprint(av.root.Position, view.origin)
		then
			markReclaim(entry, false)
			cleanup(entry)
		end
	end
	local bind: (Entry, Part, boolean, ProximityPrompt?) -> ProximityPrompt
	local function enter(entry: Entry, av: Live)
		local origin = Geometry.origin(entry.owned.slot)
		if not origin or not entryAvailable(entry) or not sameLive(av, live(entry.owner)) then
			return
		end
		local actors, uncertain = occupants(vector(origin), nil)
		if #actors ~= 0 or uncertain then
			return
		end
		entry.phase, entry.epoch = "Entering", entry.epoch + 1
		present(entry, entry.prompt, true, false)
		local created, view = pcall(function()
			return Scene.create(entry.owned.slot, entry.owned.layout)
		end)
		if not created or not view then
			markReclaim(entry, false)
			emptyCell(entry)
			return
		end
		entry.view = view
		view.model:SetAttribute("OwnerUserId", entry.owner.UserId)
		view.model:SetAttribute("AccessEpoch", entry.epoch)
		view.model:SetAttribute("Origin", view.origin)
		view.model:SetAttribute(
			"AccessStamp",
			Access.stamp("Exit", entry.owned.slot, entry.epoch, false)
		)
		view.model.Parent = folder
		table.insert(
			entry.cellConnections,
			view.model.Destroying:Connect(function()
				if current(entry) and entry.view == view then
					markReclaim(entry, true)
				end
			end)
		)
		local exitPrompt = bind(entry, view.exit, false, nil)
		entry.exitPrompt = exitPrompt
		local floor = view.model:FindFirstChild("Floor")
		local position = view.insideLanding.Position
		if
			not validCell(entry)
			or not entryAvailable(entry)
			or not sameLive(av, live(entry.owner))
			or not handsFree(entry.owner, av, true)
			or not floor
			or not floor:IsA("BasePart")
			or not floorClear(av, position, floor)
		then
			markReclaim(entry, false)
			cleanup(entry)
			return
		end
		-- Pivot may partially move then fail while the actor disconnects.
		-- Track the attempted character before calling it, even before member
		-- admission; retain the floor until the body is verified outside/gone.
		entry.observed[av.character] = true
		if
			entryAvailable(entry)
			and moved(entry.owner, av, position, entry.owned.home, true, function()
				local p = av.root.Position - entry.owned.home.origin
				return entry.phase == "Entering"
					and entryAvailable(entry)
					and validCell(entry)
					and World.guestHome(entry.owner.UserId) == nil
					and entry.facade.Parent == entry.owned.home.model
					and entry.prompt.Parent == entry.marker
					and markerOK(
						entry.marker,
						entry.facade,
						entry.owned.home.origin + vec(Access.facade)
					)
					and Access.facadeApproaches(p.X, p.Y, p.Z)
					and unobstructed(av, entry.marker)
			end, function()
				return World.moveCharacter(entry.owner, CFrame.new(position))
			end)
			and interior(av.root.Position, view.origin)
		then
			entry.member, entry.phase = av, "Inside"
			view.model:SetAttribute("AdmittedOwnerId", entry.owner.UserId) -- presentation only
			present(entry, exitPrompt, false, true)
		else
			markReclaim(entry, false)
			cleanup(entry)
		end
	end
	bind = function(entry, marker, entering, existing)
		local list = if entering then entry.connections else entry.cellConnections
		local prompt = existing or Instance.new("ProximityPrompt")
		prompt.Name = if entering then "OwnWorkshopEntry" else "OwnWorkshopExit"
		local action = if entering then "ownWorkshopEnter" else "ownWorkshopExit"
		prompt.ActionText, prompt.ObjectText = action, "ownWorkshopDoor"
		prompt:SetAttribute("Owner", entry.owner.UserId)
		prompt:SetAttribute("ActionKey", action)
		prompt:SetAttribute("CaptionKey", "ownWorkshopDoor")
		prompt:SetAttribute("Number", 0)
		prompt.AutoLocalize, prompt.HoldDuration, prompt.MaxActivationDistance, prompt.RequiresLineOfSight =
			false, 0.35, 7.5, true
		present(entry, prompt, entering, entering)
		prompt.Parent = marker
		table.insert(
			list,
			prompt.PromptButtonHoldBegan:Connect(function(actor)
				if actor ~= entry.owner then
					return
				end
				local av = eligibleHold(entry, actor, prompt, entering)
				entry.held = if av
					then {
						live = av,
						since = os.clock(),
						ended = nil,
						epoch = entry.epoch,
						prompt = prompt,
					}
					else nil
			end)
		)
		table.insert(
			list,
			prompt.PromptButtonHoldEnded:Connect(function(actor)
				local hold = entry.held
				if
					actor ~= entry.owner
					or not hold
					or hold.prompt ~= prompt
					or hold.ended ~= nil
				then
					return
				end
				local now = os.clock()
				if now - hold.since < HOLD_MIN then
					entry.held = nil
				else
					hold.ended = now
				end
			end)
		)
		table.insert(
			list,
			prompt.Triggered:Connect(function(actor)
				local hold = entry.held
				if actor ~= entry.owner or not hold or hold.prompt ~= prompt then
					return
				end
				entry.held = nil
				local now = os.clock()
				if
					hold.epoch ~= entry.epoch
					or now - hold.since < HOLD_MIN
					or now - hold.since > HOLD_MAX
					or (hold.ended and now - hold.ended > RELEASE_GRACE)
				then
					return
				end
				local av = eligibleHold(entry, actor, prompt, entering)
				if not av or not sameLive(av, hold.live) then
					return
				end
				if entering then
					enter(entry, av)
				else
					exit(entry, av)
				end
			end)
		)
		return prompt
	end
	local function refresh(actor: Player)
		if stopped then
			return
		end
		local entry = entries[actor]
		local owned, transient = ownership(actor)
		if entry then
			if entry.retire then
				return
			end
			if not owned then
				if entry.held and entry.held.prompt == entry.prompt then
					entry.held = nil
				end
				present(entry, entry.prompt, true, false)
				if transient and homeOf(actor) == entry.owned.home then
					local since = entry.unavailableSince or os.clock()
					entry.unavailableSince = since
					if os.clock() - since < GRACE then
						return
					end
				end
				markReclaim(entry, true)
			elseif not sameOwnership(owned, entry.owned) then
				markReclaim(entry, true)
			else
				entry.unavailableSince = nil
				present(
					entry,
					entry.prompt,
					true,
					entry.phase == "Exterior" and #Players:GetPlayers() <= Rules.SLOTS
				)
			end
			return
		end
		if
			not owned
			or slots[owned.slot]
			or #Players:GetPlayers() > Rules.SLOTS
			or owned.home.model:FindFirstChild("OwnWorkshopGate")
		then
			return
		end
		local facade = Instance.new("Folder")
		facade.Name = "OwnWorkshopGate"
		local function plate(
			name: string,
			size: Vector3,
			position: Vector3,
			transparency: number
		): Part
			local part = Instance.new("Part")
			part.Name, part.Size, part.CFrame = name, size, CFrame.new(position)
			part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery, part.Transparency =
				true, false, false, false, transparency
			part.Color = Color3.fromRGB(53, 117, 105)
			part.Parent = facade
			return part
		end
		plate(
			"Sign",
			Vector3.new(1.7, 1.0, 0.12),
			owned.home.origin + Vector3.new(14, 3.8, 12.62),
			0
		)
		local marker = plate("Entry", Vector3.one * 0.2, owned.home.origin + vec(Access.facade), 1)
		-- Create the entry prompt before binding the exact tracked registry.
		local instance: Entry = {
			owner = actor,
			owned = owned,
			facade = facade,
			marker = marker,
			prompt = Instance.new("ProximityPrompt"),
			view = nil,
			exitPrompt = nil,
			member = nil,
			observed = {},
			held = nil,
			epoch = 1,
			phase = "Exterior",
			retire = false,
			unavailableSince = nil,
			connections = {},
			cellConnections = {},
		}
		entries[actor], slots[owned.slot] = instance, instance
		bind(instance, marker, true, instance.prompt)
		table.insert(
			instance.connections,
			owned.home.model.Destroying:Connect(function()
				if current(instance) then
					markReclaim(instance, true)
				end
			end)
		)
		table.insert(
			instance.connections,
			facade.Destroying:Connect(function()
				if current(instance) then
					markReclaim(instance, true)
				end
			end)
		)
		table.insert(
			instance.connections,
			actor.CharacterAdded:Connect(function()
				instance.held = nil
				if instance.view and current(instance) then
					markReclaim(instance, false)
				end
			end)
		)
		facade.Parent = owned.home.model
	end
	local function guard(entry: Entry)
		if not current(entry) then
			return
		end
		local view = entry.view
		if entry.phase == "Quarantine" then
			cleanup(entry)
			return
		end
		if not view then
			return
		end
		if not validCell(entry) then
			markReclaim(entry, true)
			cleanup(entry)
			return
		end
		local av = live(entry.owner)
		if
			not sameLive(av, entry.member)
			or not av
			or not interior(av.root.Position, view.origin)
			or not handsFree(entry.owner, av, false)
		then
			markReclaim(entry, false)
			cleanup(entry)
			return
		end
		local actors, uncertain = occupants(view.origin, entry)
		if uncertain then
			markReclaim(entry, false)
			cleanup(entry)
			return
		end
		for _, actor in actors do
			if actor ~= entry.owner then
				local other = live(actor)
				if
					not other
					or not toHomeOrFacade(actor, other, false, function()
						return current(entry)
							and entry.view == view
							and inFootprint(other.root.Position, view.origin)
					end)
				then
					markReclaim(entry, false)
					cleanup(entry)
					return
				end
			end
		end
	end
	table.insert(connections, profiles.changed:Connect(refresh))
	table.insert(
		connections,
		Players.PlayerRemoving:Connect(function(actor)
			local entry = entries[actor]
			if entry then
				markReclaim(entry, true)
			end
		end)
	)
	for _, actor in Players:GetPlayers() do
		refresh(actor)
	end
	task.spawn(function()
		local tick, overflow = 0, #Players:GetPlayers() > Rules.SLOTS
		while not stopped or next(entries) ~= nil do
			task.wait(0.1)
			if not stopped and folder.Parent ~= workspace then
				stopped = true
				disconnect(connections)
				for _, entry in entries do
					markReclaim(entry, true)
				end
			end
			local now = os.clock()
			for _, entry in entries do
				local hold = entry.held
				if
					hold
					and (
						hold.epoch ~= entry.epoch
						or now - hold.since > HOLD_MAX
						or (hold.ended and now - hold.ended > RELEASE_GRACE)
						or not sameLive(
							hold.live,
							eligibleHold(
								entry,
								entry.owner,
								hold.prompt,
								hold.prompt == entry.prompt
							)
						)
					)
				then
					entry.held = nil
				end
			end
			tick += 1
			if tick == 5 then
				tick = 0
				local crowded = #Players:GetPlayers() > Rules.SLOTS
				for _, entry in table.clone(entries) do
					if not stopped and entry.phase ~= "Quarantine" then
						refresh(entry.owner)
					end
					guard(entry)
				end
				if overflow and not crowded and not stopped then
					for _, actor in Players:GetPlayers() do
						refresh(actor)
					end
				end
				overflow = crowded
			end
		end
		folder:Destroy()
		running = false
	end)
	return function()
		if stopped then
			return
		end
		stopped = true
		disconnect(connections)
		for _, entry in table.clone(entries) do
			markReclaim(entry, true)
			cleanup(entry)
		end
	end
end
return Service
