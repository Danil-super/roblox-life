--!strict
local Geometry = require("../src/server/Domain/OwnWorkshopGeometry")
local Rules = require("../src/server/Domain/RoomRules")
local Portal = require("../src/shared/HomePortalGeometry")
type Point = Geometry.Point
type Box = Geometry.Box

local function bounds(box: Box, origin: Point): (Point, Point)
	return {
		x = origin.x + box.center.x - box.size.x / 2,
		y = origin.y + box.center.y - box.size.y / 2,
		z = origin.z + box.center.z - box.size.z / 2,
	}, {
		x = origin.x + box.center.x + box.size.x / 2,
		y = origin.y + box.center.y + box.size.y / 2,
		z = origin.z + box.center.z + box.size.z / 2,
	}
end
local zero = { x = 0, y = 0, z = 0 }
local function overlap(a: Point, b: Point, c: Point, d: Point): boolean
	return a.x < d.x and b.x > c.x and a.y < d.y and b.y > c.y and a.z < d.z and b.z > c.z
end

for _, invalid in { -1, 0, 1.5, 17, 0 / 0, math.huge, "1" } do
	assert(
		Geometry.origin(invalid) == nil and Geometry.plan(invalid, "Assembly") == nil,
		"Invalid cell slot accepted"
	)
end
assert(
	Geometry.plan(1, nil) == nil and Geometry.plan(1, "Other") == nil,
	"Unvetted layout accepted"
)
local envelopes: { { low: Point, high: Point } } = {}
for slot = 1, Rules.SLOTS do
	for _, layout in { "Assembly", "Supplies" } do
		local plan = assert(Geometry.plan(slot, layout), "Valid workshop plan unavailable")
		local parts: { [string]: Box } = {}
		local low = { x = math.huge, y = math.huge, z = math.huge }
		local high = { x = -math.huge, y = -math.huge, z = -math.huge }
		for _, box in plan.boxes do
			assert(
				parts[box.name] == nil and box.size.x > 0 and box.size.y > 0 and box.size.z > 0,
				"Invalid structural box"
			)
			parts[box.name] = box
			local a, b = bounds(box, plan.origin)
			low.x, low.y, low.z = math.min(low.x, a.x), math.min(low.y, a.y), math.min(low.z, a.z)
			high.x, high.y, high.z =
				math.max(high.x, b.x), math.max(high.y, b.y), math.max(high.z, b.z)
		end
		assert(
			low.z > 512 and low.y >= -3 and high.y <= 11,
			"Cell shares current map or unsafe vertical bounds"
		)
		assert(
			parts.Floor.size.x == Rules.WIDTH and parts.Floor.size.z == Rules.DEPTH,
			"Workroom changed shell dimensions"
		)
		assert(
			parts.Floor.center.y + parts.Floor.size.y / 2 == 0
				and parts.EntranceStep.center.y + parts.EntranceStep.size.y / 2 == 0,
			"Unsafe doorway floor elevation"
		)
		local stepBottom = parts.EntranceStep.center.y - parts.EntranceStep.size.y / 2
		local foundationTop = parts.Foundation.center.y + parts.Foundation.size.y / 2
		assert(stepBottom == foundationTop, "Entrance landing floats above the foundation")
		local leaf = parts.OpaqueLeaf
		assert(
			leaf.size.x == Portal.leafSize[1]
				and leaf.size.y == Portal.leafSize[2]
				and leaf.size.z == Portal.leafSize[3],
			"Leaf geometry deviates from closed portal overlap"
		)
		local a, b = bounds(leaf, zero)
		local _, left = bounds(parts.FrontLeft, zero)
		local right, _ = bounds(parts.FrontRight, zero)
		local lintel, _ = bounds(parts.DoorLintel, zero)
		assert(
			a.x < left.x and b.x > right.x and a.y < 0 and b.y > lintel.y and leaf.center.z == 12,
			"Unsealed jamb/sill/lintel"
		)
		assert(plan.entry.z > b.z and plan.exit.z < a.z, "Markers inside opaque leaf")
		assert(
			plan.outsideLanding.z > b.z + 1 and plan.insideLanding.z < a.z - 1,
			"Landing intersects door"
		)
		-- Conservative avatar clearance: 2.4x5.2x2.4 at every step of the explicit
		-- walk from interior landing to the workbench, no structural collision.
		local function clear(p: Point)
			for _, box in plan.boxes do
				local c, d = bounds(box, zero)
				assert(
					not overlap(
						{ x = p.x - 1.2, y = 0.25, z = p.z - 1.2 },
						{ x = p.x + 1.2, y = 5.45, z = p.z + 1.2 },
						c,
						d
					),
					"Blocked circulation: " .. box.name
				)
			end
		end
		for i = 1, #plan.passage - 1 do
			local from, to = plan.passage[i], plan.passage[i + 1]
			for k = 0, 32 do
				clear({
					x = from.x + (to.x - from.x) * k / 32,
					y = 3,
					z = from.z + (to.z - from.z) * k / 32,
				})
			end
		end
		clear(plan.outsideLanding)
		assert(
			Rules.contains(plan.deskApproach.x, plan.deskApproach.y, plan.deskApproach.z),
			"Desk approach escaped room"
		)
		local dx, dy, dz =
			plan.desk.x - plan.deskApproach.x,
			plan.desk.y + 1 - plan.deskApproach.y,
			plan.desk.z - plan.deskApproach.z
		local deskSize = parts.Desk.size
		local sx, sy, sz = deskSize.x, deskSize.y, deskSize.z
		assert(
			math.sqrt(dx * dx + dy * dy + dz * dz) < 8 and sx == 6 and sy == 0.4 and sz == 3,
			"Actual free-desk compatibility changed"
		)
		if layout == "Assembly" then
			envelopes[slot] = { low = low, high = high }
		else
			local prior = envelopes[slot]
			assert(
				low.x == prior.low.x
					and high.x == prior.high.x
					and low.z == prior.low.z
					and high.z == prior.high.z,
				"Alternate layout changed cell envelope"
			)
		end
	end
end
for i, a in envelopes do
	for j = i + 1, #envelopes do
		local b = envelopes[j]
		assert(
			not overlap(a.low, a.high, b.low, b.high),
			"Two allocated workshop cell envelopes overlap"
		)
	end
end
local a = assert(Geometry.plan(1, "Assembly"), "Assembly unavailable")
local b = assert(Geometry.plan(1, "Supplies"), "Supplies unavailable")
assert(
	a.desk.x ~= b.desk.x and a.rack.x ~= b.rack.x and a.rack.z ~= b.rack.z,
	"Layout choice has no actual rearrangement"
)
a.boxes[1].center.x = 999
assert(
	assert(Geometry.plan(1, "Assembly"), "Second plan unavailable").boxes[1].center.x ~= 999,
	"Geometry plans share mutable coordinates"
)
print(
	"PASS OwnWorkshopGeometry: sealed 16-slot envelopes, two actual layouts, doorway floor and avatar-clear desk passage"
)
