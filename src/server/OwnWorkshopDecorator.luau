--!strict
-- Detached synthetic renderer only. No World, store, remotes, allocation, or entry.
local RS = game:GetService("ReplicatedStorage")
local Models = require(RS.Assets.FurnitureModels)
local Profile = require("./Domain/Profile")
local Codec = require("./Domain/OwnWorkshopCodec")
local Geometry = require("./Domain/OwnWorkshopGeometry")
local Plan = require("./Domain/OwnWorkshopDecorPlan")
local Scene = require("./OwnWorkshopScene")
local Shape = require("./OwnWorkshopShape")
local Decorator = {}
export type Scope = {
	owner: number,
	history: Codec.History,
	templateId: string,
	layout: Geometry.Layout,
	slot: number,
	home: Model,
	furniture: Folder,
}
export type Handle = {}
type Stage = {
	folder: Folder,
	archivable: boolean,
	models: { [Instance]: Shape.Signature },
	loose: Model?,
}
type Binding = {
	scope: Scope,
	view: Scene.View,
	model: Model,
	observed: Plan.Snapshot,
	rendered: Plan.Snapshot?,
	current: Stage?,
	staging: Stage?,
	retired: Stage?,
	busy: boolean,
	quarantined: boolean,
	closed: boolean,
}
local scopes = setmetatable({} :: { [Scope]: boolean }, { __mode = "k" })
local handles = setmetatable({} :: { [Handle]: Binding }, { __mode = "k" })
local bound = setmetatable({} :: { [Scene.View]: boolean }, { __mode = "k" })
local EPS = 0.002 -- measured model geometry only, not a clearance relaxation.

-- Only an actual trusted server fixture/caller may construct a scope and supply
-- its confirmed snapshots. The registry does not assert a DataStore lease.
function Decorator.scope(
	owner: number,
	history: Codec.History,
	templateId: string,
	layout: Geometry.Layout,
	slot: number,
	home: Model,
	furniture: Folder
): Scope?
	if
		not Codec.operationId(owner)
		or not Profile.identifier(templateId)
		or not Geometry.plan(slot, layout)
		or not home:IsA("Model")
		or not furniture:IsA("Folder")
		or furniture.Parent ~= home
		or home:GetAttribute("OwnerUserId") ~= owner
	then
		return nil
	end
	local s: Scope = Codec.immutable({
		owner = owner,
		history = history,
		templateId = templateId,
		layout = layout,
		slot = slot,
		home = home,
		furniture = furniture,
	})
	scopes[s] = true
	return s
end
local function homeMatches(scope: Scope, p: Profile.Profile): boolean
	local home, folder = scope.home, scope.furniture
	if
		home:GetAttribute("OwnerUserId") ~= scope.owner
		or folder.Parent ~= home
		or folder.Name ~= "Furniture"
	then
		return false
	end
	local named = 0
	for _, child in home:GetChildren() do
		if child.Name == "Furniture" then
			if child ~= folder or not child:IsA("Folder") then
				return false
			end
			named += 1
		end
	end
	if named ~= 1 then
		return false
	end
	local seen: { [string]: boolean } = {}
	for _, child in folder:GetChildren() do
		local id = child.Name
		local item = p.inventory[id]
		if
			not child:IsA("Model")
			or seen[id]
			or not Profile.identifier(id)
			or not item
			or p.housing.placements[id] == nil
			or child:GetAttribute("OwnerUserId") ~= scope.owner
			or child:GetAttribute("CatalogId") ~= item.catalogItemId
			or (p.ownWorkshop and p.ownWorkshop.placements[id] ~= nil)
		then
			return false
		end
		seen[id] = true
	end
	for id in p.housing.placements do
		if not seen[id] then
			return false
		end
	end
	return true
end
local function stageMatches(stage: Stage, parent: Instance?, strict: boolean): boolean
	if stage.loose or stage.folder.Parent ~= parent then
		return false
	end
	if
		strict
		and (
			stage.folder.Name ~= "OwnedWorkshopFurniture"
			or stage.folder.Archivable ~= stage.archivable
			or next(stage.folder:GetAttributes()) ~= nil
		)
	then
		return false
	end
	local count = 0
	for _, node in stage.folder:GetChildren() do
		local signature = stage.models[node]
		if not signature or not Shape.matches(signature, stage.folder, strict, nil) then
			return false
		end
		count += 1
	end
	local expected = 0
	for _ in stage.models do
		expected += 1
	end
	return count == expected
end
local function intact(b: Binding, snap: Plan.Snapshot): boolean
	local stage = b.current
	return b.model == b.view.model
		and Scene.verify(b.view, b.scope.slot, b.scope.layout, if stage then stage.folder else nil)
		and (stage == nil or stageMatches(stage, b.model, true))
		and homeMatches(b.scope, snap.profile)
end
-- Once contaminated, do not reparent or destroy an ancestor of an unknown node.
-- Keep the detached binding unusable, and don't allocate again on it.
local function retire(b: Binding, stage: Stage, parent: Instance?): boolean
	if not stageMatches(stage, parent, false) or (parent ~= nil and b.model.Parent ~= nil) then
		b.quarantined = true
		return false
	end
	if parent ~= nil then
		stage.folder.Parent = nil
	end
	if not stageMatches(stage, nil, false) then
		b.quarantined = true
		return false
	end
	stage.folder:Destroy()
	return true
end
local function invalidate(b: Binding): string
	b.rendered = nil
	if b.quarantined then
		return "Unavailable"
	end
	local stage = b.staging
	if stage then
		local parent = stage.folder.Parent
		if parent ~= nil and parent ~= b.model then
			b.quarantined = true
			return "Unavailable"
		end
		if not retire(b, stage, parent) then
			return "Unavailable"
		end
		b.staging = nil
	end
	local old = b.current
	if old then
		local parent = old.folder.Parent
		if parent ~= nil and parent ~= b.model then
			b.quarantined = true
			return "Unavailable"
		end
		if not retire(b, old, parent) then
			return "Unavailable"
		end
		b.current = nil
	end
	local retired = b.retired
	if retired then
		if not retire(b, retired, nil) then
			return "Unavailable"
		end
		b.retired = nil
	end
	return "Unavailable"
end
function Decorator.bind(view: Scene.View, scope: Scope, confirmed: unknown): Handle?
	if scopes[scope] ~= true or bound[view] then
		return nil
	end
	local inspected, canonical = pcall(Scene.verify, view, scope.slot, scope.layout, nil)
	if not inspected or not canonical then
		return nil
	end
	local ok, snapshot = pcall(Plan.snapshot, confirmed, scope.owner, scope.history)
	if
		not ok
		or not snapshot
		or snapshot.workshop.deed.templateId ~= scope.templateId
		or snapshot.workshop.deed.templateVersion ~= 1
	then
		return nil
	end
	-- Deliberately never re-bind this exact View to reset its high-water.
	local handle: Handle = Codec.immutable({})
	bound[view] = true
	handles[handle] = {
		scope = scope,
		view = view,
		model = view.model,
		observed = snapshot,
		rendered = nil,
		current = nil,
		staging = nil,
		retired = nil,
		busy = false,
		quarantined = false,
		closed = false,
	}
	return handle
end
local function bounds(part: Part, frame: CFrame): (Vector3, Vector3)
	local lo, hi =
		Vector3.new(math.huge, math.huge, math.huge),
		Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local q = frame:PointToObjectSpace(
					part.CFrame:PointToWorldSpace(
						Vector3.new(
							sx * part.Size.X / 2,
							sy * part.Size.Y / 2,
							sz * part.Size.Z / 2
						)
					)
				)
				lo = Vector3.new(math.min(lo.X, q.X), math.min(lo.Y, q.Y), math.min(lo.Z, q.Z))
				hi = Vector3.new(math.max(hi.X, q.X), math.max(hi.Y, q.Y), math.max(hi.Z, q.Z))
			end
		end
	end
	return lo, hi
end
local function finite(n: number): boolean
	return n == n and math.abs(n) < math.huge
end
local function closeFrame(actual: CFrame, wanted: CFrame): boolean
	for _, q in { Vector3.zero, Vector3.new(1, 0, 0), Vector3.new(0, 1, 0), Vector3.new(0, 0, 1) } do
		local a, b = actual:PointToWorldSpace(q), wanted:PointToWorldSpace(q)
		if
			not finite(a.X)
			or not finite(a.Y)
			or not finite(a.Z)
			or math.abs(a.X - b.X) > EPS
			or math.abs(a.Y - b.Y) > EPS
			or math.abs(a.Z - b.Z) > EPS
		then
			return false
		end
	end
	return true
end
local function safeModel(model: Model, item: Plan.Decor, frame: CFrame): boolean
	local pivot = model.PrimaryPart
	if
		not pivot
		or not pivot:IsA("Part")
		or pivot.Parent ~= model
		or pivot.Name ~= "Pivot"
		or not closeFrame(pivot.CFrame, frame)
		or pivot.Transparency ~= 1
		or pivot.CanCollide
		or pivot.CanQuery
		or math.abs(pivot.Size.X - 0.1) > EPS
		or math.abs(pivot.Size.Y - 0.1) > EPS
		or math.abs(pivot.Size.Z - 0.1) > EPS
	then
		return false
	end
	local all = model:GetDescendants()
	if #all ~= item.parts then
		return false
	end
	local supports = false
	for _, part in all do
		if
			not part:IsA("Part")
			or part.Parent ~= model
			or not part.Anchored
			or not finite(part.Size.X)
			or not finite(part.Size.Y)
			or not finite(part.Size.Z)
			or part.Size.X <= 0
			or part.Size.Y <= 0
			or part.Size.Z <= 0
		then
			return false
		end
		if part ~= pivot then
			if part.Transparency >= 1 and not part.CanCollide then
				return false
			end
			local lo, hi = bounds(part, frame)
			if
				not finite(lo.X)
				or not finite(lo.Y)
				or not finite(lo.Z)
				or not finite(hi.X)
				or not finite(hi.Y)
				or not finite(hi.Z)
				or lo.X < -item.box.w / 2 - EPS
				or hi.X > item.box.w / 2 + EPS
				or lo.Y < -EPS
				or hi.Y > item.height + EPS
				or lo.Z < -item.box.d / 2 - EPS
				or hi.Z > item.box.d / 2 + EPS
			then
				return false
			end
			if part.CanCollide and math.abs(lo.Y) <= EPS then
				supports = true
			end
		end
	end
	return supports
end
-- Defensive test against the actual non-solid authored props as well as solid
-- fixtures. Canonical verification ensures these boxes cannot move silently.
local function baseClear(b: Binding, plan: { Plan.Decor }): boolean
	local frame = CFrame.new(b.view.origin)
	local old = b.current
	for _, node in b.model:GetDescendants() do
		if
			node:IsA("Part")
			and (node.CanCollide or node.Transparency < 1)
			and not (old and node:IsDescendantOf(old.folder))
		then
			local lo, hi = bounds(node, frame)
			if hi.Y > EPS then
				local box = Plan.rect(lo.X, hi.X, lo.Z, hi.Z)
				for _, item in plan do
					if lo.Y < item.height and Plan.overlaps(item.box, box) then
						return false
					end
				end
			end
		end
	end
	return true
end
local function stageAll(b: Binding, plan: { Plan.Decor }): Stage?
	local folder = Instance.new("Folder")
	folder.Name = "OwnedWorkshopFurniture"
	local stage: Stage =
		{ folder = folder, archivable = folder.Archivable, models = {}, loose = nil }
	b.staging = stage
	for _, item in plan do
		local model = Models.create(item.catalogId)
		if not model then
			return nil
		end
		stage.loose = model -- ownership not assumed until exact returned shape validated.
		if
			model.Parent ~= nil
			or model.Name ~= item.catalogId
			or next(model:GetAttributes()) ~= nil
			or not safeModel(model, item, CFrame.identity)
		then
			b.quarantined = true
			return nil
		end
		local before = Shape.capture(model)
		if not before then
			b.quarantined = true
			return nil
		end
		local frame = CFrame.new(b.view.origin + Vector3.new(item.box.x, 0, item.box.z))
			* CFrame.Angles(0, math.rad(item.box.angle), 0)
		for _, part in model:GetDescendants() do
			if part:IsA("Part") then
				part.CanTouch = false
			end
		end
		model.Name = item.id
		model:SetAttribute("OwnerUserId", b.scope.owner)
		model:SetAttribute("CatalogId", item.catalogId)
		model:SetAttribute("ModelVersion", item.modelVersion)
		model:PivotTo(frame)
		if
			not Shape.transformed(before, frame, item.id, {
				OwnerUserId = b.scope.owner,
				CatalogId = item.catalogId,
				ModelVersion = item.modelVersion,
			}) or not safeModel(model, item, frame)
		then
			b.quarantined = true
			return nil
		end
		local sig = Shape.capture(model)
		if not sig then
			b.quarantined = true
			return nil
		end
		stage.models[model] = sig
		model.Parent = folder
		stage.loose = nil
		if not stageMatches(stage, nil, true) then
			b.quarantined = true
			return nil
		end
	end
	return stage
end
local function reconcile(b: Binding, snap: Plan.Snapshot): string
	local order = Plan.order(b.observed, snap)
	if order == "Stale" or order == "NotOwner" then
		return order
	end
	if order == "Conflict" then
		return invalidate(b)
	end
	if order == "New" then
		b.observed = snap
	end -- before any renderability check
	if b.quarantined then
		return "Unavailable"
	end
	local previous = b.rendered
	b.rendered = nil
	local plan = Plan.render(snap, b.scope.slot, b.scope.layout)
	if not plan or not intact(b, snap) or not baseClear(b, plan) then
		return invalidate(b)
	end
	if
		previous
		and Plan.equal(previous.workshop.placements, snap.workshop.placements)
		and Plan.equal(previous.items, snap.items)
	then
		b.rendered = snap
		return "Rendered"
	end
	local stage = stageAll(b, plan)
	if not stage then
		return invalidate(b)
	end
	if not intact(b, snap) or not baseClear(b, plan) or not stageMatches(stage, nil, true) then
		return invalidate(b)
	end
	local old = b.current
	if old then
		if not stageMatches(old, b.model, false) then
			b.quarantined = true
			return invalidate(b)
		end
		old.folder.Parent = nil
		b.current = nil
		b.retired = old
		if not stageMatches(old, nil, false) then
			b.quarantined = true
			return invalidate(b)
		end
	end
	-- Parent callbacks can execute synchronously; still detached and all exact
	-- witnesses must be current at the commit boundary. No yields or callbacks
	-- supplied by an outside caller; busy remains set until completion.
	if not intact(b, snap) or not baseClear(b, plan) or not stageMatches(stage, nil, true) then
		return invalidate(b)
	end
	stage.folder.Parent = b.model
	b.current = stage
	b.staging = nil
	if not intact(b, snap) or not baseClear(b, plan) then
		return invalidate(b)
	end
	if old then
		if not retire(b, old, nil) then
			return invalidate(b)
		end
		b.retired = nil
	end
	if not intact(b, snap) then
		return invalidate(b)
	end
	b.rendered = snap
	return "Rendered"
end
function Decorator.reconcile(handle: Handle, scope: Scope, confirmed: unknown): string
	local b = handles[handle]
	if not b or b.scope ~= scope or b.closed then
		return "Unavailable"
	end
	if b.busy then
		return "Busy"
	end
	b.busy = true
	local valid, snap = pcall(Plan.snapshot, confirmed, b.scope.owner, b.scope.history)
	if not valid or not snap then
		b.busy = false
		return "Unavailable"
	end
	local ok, result = pcall(reconcile, b, snap)
	if not ok then
		-- Engine/factory exception: no usable render. Never cascade unknowns.
		b.rendered = nil
		local cleaned = pcall(invalidate, b)
		if not cleaned then
			b.quarantined = true
		end
	end
	b.busy = false
	return if ok then result :: string else "Unavailable"
end
function Decorator.close(handle: Handle, scope: Scope): string
	local b = handles[handle]
	if not b or b.scope ~= scope then
		return "Unavailable"
	end
	if b.busy then
		return "Busy"
	end
	if b.closed then
		return "Closed"
	end
	if b.model.Parent ~= nil or b.quarantined then
		return "Unavailable"
	end
	b.busy = true
	local ok = pcall(invalidate, b)
	if not ok then
		b.quarantined = true
	end
	b.busy = false
	if b.quarantined then
		return "Unavailable"
	end
	b.closed = true
	return "Closed"
end
return table.freeze(Decorator)
