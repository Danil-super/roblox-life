--!strict
-- Future cells are separated from the present neighbourhood; no slot is
-- allocated and no character moves by calling this pure geometry function.
local RoomRules = require("./RoomRules")
local Geometry = {}
export type Layout = "Assembly" | "Supplies"
export type Point = { x: number, y: number, z: number }
export type Box = { name: string, role: string, center: Point, size: Point }
export type Plan = {
	slot: number,
	layout: Layout,
	origin: Point,
	boxes: { Box },
	desk: Point,
	rack: Point,
	cabinet: Point,
	entry: Point,
	exit: Point,
	outsideLanding: Point,
	insideLanding: Point,
	deskApproach: Point,
	passage: { Point },
}

local function point(x: number, y: number, z: number): Point
	return { x = x, y = y, z = z }
end

-- Existing map's Ground ends at z=512. Reserve genuinely separate, sealed
-- cells beyond its edge, with independent floors; no shared walking bridge.
local FIRST_Z = 640
local SPACING = 48
function Geometry.origin(slot: unknown): Point?
	if type(slot) ~= "number" or slot % 1 ~= 0 or slot < 1 or slot > RoomRules.SLOTS then
		return nil
	end
	return point(((slot - 1) % 4) * SPACING, 0, FIRST_Z + math.floor((slot - 1) / 4) * SPACING)
end

function Geometry.plan(slot: unknown, layout: unknown): Plan?
	local origin = Geometry.origin(slot)
	if not origin or (layout ~= "Assembly" and layout ~= "Supplies") then
		return nil
	end
	local deskX = if layout == "Assembly" then 8.5 else -8.5
	local rackX = if layout == "Assembly" then -10 else 9.5
	local rackZ = if layout == "Assembly" then -8 else -7
	local cabinetX, cabinetZ = if layout == "Assembly" then -11 else 11, 4.5
	local desk, rack, cabinet =
		point(deskX, 3, -6.5), point(rackX, 0, rackZ), point(cabinetX, 0, cabinetZ)
	local boxes: { Box } = {}
	local function box(
		name: string,
		role: string,
		x: number,
		y: number,
		z: number,
		sx: number,
		sy: number,
		sz: number
	)
		table.insert(
			boxes,
			{ name = name, role = role, center = point(x, y, z), size = point(sx, sy, sz) }
		)
	end
	-- Same shell dimensions as the existing home, but no bedroom, spawn, or
	-- automatic door behavior. Leaf overlaps jamb, lintel and floor.
	box("Foundation", "Foundation", 0, -1.25, 2.5, 34, 1.5, 32)
	box("Floor", "Floor", 0, -0.5, 0, 32, 1, 24)
	box("EntranceStep", "Foundation", 0, -0.25, 15, 8, 0.5, 6)
	box("BackWall", "Wall", 0, 5, -12, 32, 10, 1)
	box("LeftWall", "Wall", -16, 5, 0, 1, 10, 24)
	box("RightWall", "Wall", 16, 5, 0, 1, 10, 24)
	box("FrontLeft", "Wall", -9.5, 5, 12, 13, 10, 1)
	box("FrontRight", "Wall", 9.5, 5, 12, 13, 10, 1)
	box("DoorLintel", "Wall", 0, 9, 12, 6, 2, 1)
	box("Roof", "Roof", 0, 10.25, 0, 33, 0.5, 25)
	box("OpaqueLeaf", "Door", 0, 4, 12, 6.2, 8.2, 1.05)
	-- The clear, centered work surface deliberately matches the real StoolBench
	-- desk dimensions and top height. All material props stay BEHIND the worktop.
	box("Desk", "BenchTop", desk.x, desk.y, desk.z, 6, 0.4, 3)
	for i, dx in { -2.5, 2.5 } do
		for j, dz in { -1, 1 } do
			box("DeskLeg" .. i .. j, "Steel", desk.x + dx, 1.4, desk.z + dz, 0.34, 2.8, 0.34)
		end
	end
	box("BenchBrace", "Steel", desk.x, 0.8, desk.z - 1.16, 5.2, 0.24, 0.28)
	for i, dx in { -2.35, 2.35 } do
		for j, dz in { -0.85, 0.85 } do
			box("RackPost" .. i .. j, "Steel", rack.x + dx, 3, rack.z + dz, 0.24, 6, 0.24)
		end
	end
	for i, y in { 0.45, 2.25, 4.05, 5.85 } do
		box("RackShelf" .. i, "Shelf", rack.x, y, rack.z, 5, 0.20, 2)
	end
	box("SupplyCabinet", "Cabinet", cabinet.x, 1.25, cabinet.z, 4.0, 2.5, 2)
	local approach = point(desk.x, 3, -2.5)
	return {
		slot = slot :: number,
		layout = layout,
		origin = origin,
		boxes = boxes,
		desk = desk,
		rack = rack,
		cabinet = cabinet,
		entry = point(-1.9, 3.2, 12.85),
		exit = point(-1.9, 3.2, 11.15),
		outsideLanding = point(0, 3, 16),
		insideLanding = point(0, 3, 9.5),
		deskApproach = approach,
		passage = { point(0, 3, 9.5), point(0, 3, -2.5), approach },
	}
end

return table.freeze(Geometry)
