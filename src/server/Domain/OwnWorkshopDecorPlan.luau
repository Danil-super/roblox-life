--!strict
-- Pure validated snapshot and conservative geometry. No scene, writer or live history.
local Profile = require("./Profile")
local Codec = require("./OwnWorkshopCodec")
local Policy = require("./OwnWorkshopPolicy")
local Config = require("./EconomyConfig")
local Geometry = require("./OwnWorkshopGeometry")
local Plan = {}
type Data = { [any]: any }
export type Box = { x: number, z: number, w: number, d: number, angle: number }
export type Decor = {
	id: string,
	catalogId: string,
	modelVersion: number,
	box: Box,
	height: number,
	parts: number,
}
export type Snapshot = {
	profile: Profile.Profile,
	workshop: Codec.Workshop,
	items: { [string]: Profile.Item },
}
local parts: { [string]: number } = {
	["floor-plant-v1"] = 7,
	["floor-plant-coral-v1"] = 7,
	["floor-plant-lagoon-v1"] = 7,
	["side-table-v1"] = 6,
	["bookcase-v1"] = 25,
}
table.freeze(parts)
Plan.MAX_PARTS = 99 -- Detached renderer safety budget only, not a product capacity.

-- Input is normalized by the existing bounded decoder before recursive comparison.
function Plan.equal(a: unknown, b: unknown): boolean
	if a == b then
		return true
	end
	if type(a) ~= "table" or type(b) ~= "table" then
		return false
	end
	local left, right = a :: Data, b :: Data
	for k, v in next, left do
		if not Plan.equal(v, right[k]) then
			return false
		end
	end
	for k in next, right do
		if left[k] == nil then
			return false
		end
	end
	return true
end
local function seal(t: Data)
	if table.isfrozen(t) then
		return
	end
	for _, v in next, t do
		if type(v) == "table" then
			seal(v)
		end
	end
	table.freeze(t)
end
function Plan.snapshot(raw: unknown, owner: number, history: Codec.History): Snapshot?
	if not Codec.operationId(owner) then
		return nil
	end
	local p = Profile.decode(raw, owner, history)
	if
		not p
		or p.userId ~= owner
		or p.schemaVersion ~= Profile.OWN_WORKSHOP_SCHEMA_VERSION
		or not p.onboarding.completed
		or p.onboarding.step ~= "DONE"
	then
		return nil
	end
	local workshop = p.ownWorkshop
	if not workshop then
		return nil
	end
	local items: { [string]: Profile.Item } = {}
	for id in workshop.placements do
		local item = p.inventory[id]
		if not item then
			return nil
		end
		items[id] = item
	end
	seal(p :: any)
	seal(items :: any)
	local snap: Snapshot = { profile = p, workshop = workshop, items = items }
	return Codec.immutable(snap)
end
-- All accepted observations are fenced independently from renderer success.
function Plan.order(old: Snapshot, new: Snapshot): string
	if not Plan.equal(old.workshop.deed, new.workshop.deed) then
		return "NotOwner"
	end
	local p, w = old.profile.revision, old.workshop.revision
	local n, m = new.profile.revision, new.workshop.revision
	if n < p or m < w then
		return "Stale"
	end
	if n == p then
		return if m == w and Plan.equal(old.profile, new.profile) then "Same" else "Conflict"
	end
	if
		m == w
		and (
			not Plan.equal(old.workshop.placements, new.workshop.placements)
			or not Plan.equal(old.items, new.items)
		)
	then
		return "Conflict"
	end
	return "New"
end
local function radius(box: Box, x: number, z: number): number
	local a = math.rad(box.angle)
	local c, s = math.cos(a), math.sin(a)
	return math.abs(x * c - z * s) * box.w / 2 + math.abs(x * s + z * c) * box.d / 2
end
-- Same yaw convention and separation margin as the existing home SAT.
function Plan.overlaps(a: Box, b: Box): boolean
	for _, angle in { a.angle, a.angle + 90, b.angle, b.angle + 90 } do
		local rad = math.rad(angle)
		local x, z = math.cos(rad), -math.sin(rad)
		if
			math.abs((a.x - b.x) * x + (a.z - b.z) * z)
			>= radius(a, x, z) + radius(b, x, z) + 0.15
		then
			return false
		end
	end
	return true
end
function Plan.rect(x1: number, x2: number, z1: number, z2: number): Box
	return { x = (x1 + x2) / 2, z = (z1 + z2) / 2, w = x2 - x1, d = z2 - z1, angle = 0 }
end
local function reserved(g: Geometry.Plan): { Box }
	local result: { Box } = {}
	local function add(x1: number, x2: number, z1: number, z2: number)
		table.insert(result, Plan.rect(x1, x2, z1, z2))
	end
	local desk, rack, cabinet = g.desk, g.rack, g.cabinet
	add(-3.3, 3.3, -4, 11.3)
	add(desk.x - 3.7, desk.x + 3.7, -11.3, -4.85)
	add(math.min(0, desk.x) - 1.5, math.max(0, desk.x) + 1.5, -4, -0.75)
	add(rack.x - 2.7, rack.x + 2.7, rack.z - 1.2, rack.z + 3.6)
	add(math.min(0, rack.x) - 1.5, math.max(0, rack.x) + 1.5, rack.z + 0.85, rack.z + 3.85)
	add(cabinet.x - 2.25, cabinet.x + 2.25, cabinet.z - 1.3, cabinet.z + 4)
	add(
		math.min(0, cabinet.x) - 1.5,
		math.max(0, cabinet.x) + 1.5,
		cabinet.z + 1.15,
		cabinet.z + 4.15
	)
	for _, box in g.boxes do
		if
			box.role ~= "Foundation"
			and box.role ~= "Floor"
			and box.role ~= "Roof"
			and box.role ~= "Wall"
			and box.role ~= "Door"
		then
			add(
				box.center.x - box.size.x / 2,
				box.center.x + box.size.x / 2,
				box.center.z - box.size.z / 2,
				box.center.z + box.size.z / 2
			)
		end
	end
	return result
end
function Plan.render(snapshot: Snapshot, slot: number, layout: Geometry.Layout): { Decor }?
	local p, w = snapshot.profile, snapshot.workshop
	local g = Geometry.plan(slot, layout)
	if not g or w.deed.templateVersion ~= 1 then
		return nil
	end
	local protected = reserved(g)
	local ids: { string } = {}
	for id in w.placements do
		table.insert(ids, id)
	end
	table.sort(ids)
	local result: { Decor } = {}
	local count = 0
	for _, id in ids do
		local pose, item = w.placements[id], p.inventory[id]
		local lease = p.housing.lease
		if
			not item
			or item.doorFitted == true
			or p.housing.placements[id] ~= nil
			or (lease and lease.archive.placements[id] ~= nil)
			or not Policy.allowedDecoration(item)
			or item.modelVersion ~= 1
			or pose.workshopTemplateVersion ~= 1
			or pose.y ~= 0
		then
			return nil
		end
		local spec, weight = Config.catalog[item.catalogItemId], parts[item.catalogItemId]
		if not spec or not weight then
			return nil
		end
		count += weight
		if count > Plan.MAX_PARTS then
			return nil
		end
		local box: Box =
			{ x = pose.x, z = pose.z, w = spec.width, d = spec.depth, angle = pose.rotationY }
		if
			math.abs(box.x) + radius(box, 1, 0) > 15.3
			or math.abs(box.z) + radius(box, 0, 1) > 11.3
		then
			return nil
		end
		for _, other in protected do
			if Plan.overlaps(box, other) then
				return nil
			end
		end
		for _, other in result do
			if Plan.overlaps(box, other.box) then
				return nil
			end
		end
		table.insert(result, {
			id = id,
			catalogId = item.catalogItemId,
			modelVersion = item.modelVersion,
			box = Codec.immutable(box),
			height = spec.height,
			parts = weight,
		})
	end
	for _, item in result do
		Codec.immutable(item)
	end
	return Codec.immutable(result)
end
return table.freeze(Plan)
