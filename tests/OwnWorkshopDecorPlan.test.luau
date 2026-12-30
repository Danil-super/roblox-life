--!strict
local F = require("./fixtures/OwnWorkshopDecorFixture")
local Plan = require("../src/server/Domain/OwnWorkshopDecorPlan")
local Profile = require("../src/server/Domain/Profile")
local Codec = require("../src/server/Domain/OwnWorkshopCodec")
local function snapshot(p: Profile.Profile): Plan.Snapshot
	return assert(Plan.snapshot(p, p.userId, F.history), "Reader-valid fixture refused")
end
local p = F.make()
F.place(p, "a", "side-table-v1", 8, 3.5)
F.place(p, "b", "bookcase-v1", 12, 8.5)
F.place(p, "c", "floor-plant-v1", 5.5, 8.5)
F.housing(p, "home")
local snap = snapshot(p)
assert(
	not table.isfrozen(p)
		and not table.isfrozen(p.inventory)
		and not table.isfrozen(F.workshop(p).placements),
	"Decoder froze caller-owned data"
)
assert(
	table.isfrozen(snap.profile)
		and table.isfrozen(snap.workshop.placements)
		and table.isfrozen(snap.items.a),
	"Accepted snapshot not detached/immutable"
)
for slot = 1, 16 do
	local plan = assert(Plan.render(snap, slot, "Assembly"), "Open assembly placement rejected")
	assert(
		#plan == 3
			and plan[1].id == "a"
			and plan[1].parts == 6
			and plan[2].parts == 25
			and plan[3].parts == 7,
		"Wrong sorted real asset weights"
	)
end
local mirror = Profile.copy(p, F.history)
for _, pose in F.workshop(mirror).placements do
	pose.x = -pose.x
end
for slot = 1, 16 do
	assert(Plan.render(snapshot(mirror), slot, "Supplies"), "Mirrored open space rejected")
end
for _, catalogId in F.catalog do
	local q = F.make()
	F.place(q, "a", catalogId, 8, 7.5, -26.125)
	local render = Plan.render(snapshot(q), 1, "Assembly")
	if catalogId == "retired-fixture" or catalogId == "reading-chair-v1" then
		assert(not render, "Unapproved historical/interactive SKU rendered")
	else
		assert(
			render and render[1].box.angle == -26.125 and render[1].box.x == 8,
			"Exact non-grid angle or allowed SKU lost"
		)
	end
end
for _, position in
	{
		{ 0, 6 },
		{ -1.9, 10 },
		{ 8.5, -6.5 },
		{ 8.5, -10.7 },
		{ 5, -2.5 },
		{ -10, -8 },
		{ -10, -5.5 },
		{ -5, -5.65 },
		{ -11, 4.5 },
		{ -11, 7.15 },
		{ -5, 7.15 },
		{ 15, 5 },
		{ 8, 10.8 },
	}
do
	local q = F.make()
	F.place(q, "a", "floor-plant-v1", position[1], position[2], 33)
	assert(
		not Plan.render(snapshot(q), 1, "Assembly"),
		"Protected place or rotated extent accepted"
	)
end
local floating = F.make()
F.place(floating, "a", "floor-plant-v1", 8, 5, 0, 0.01)
assert(not Plan.render(snapshot(floating), 1, "Assembly"), "Floating item allowed")
local overlap = F.make()
F.place(overlap, "a", "side-table-v1", 8, 5, 45)
F.place(overlap, "b", "floor-plant-v1", 8.1, 5.1, -15)
assert(not Plan.render(snapshot(overlap), 1, "Assembly"), "Rotated pair intersection accepted")
assert(
	Plan.overlaps(
		{ x = 0, z = 0, w = 2, d = 2, angle = 0 },
		{ x = 2.1, z = 0, w = 2, d = 2, angle = 0 }
	),
	"Separation margin lost"
)
assert(
	not Plan.overlaps(
		{ x = 0, z = 0, w = 2, d = 2, angle = 0 },
		{ x = 2.2, z = 0, w = 2, d = 2, angle = 0 }
	),
	"Separated boxes rejected"
)
local large = F.make()
for i, pos in { { 6, 1 }, { 11, 1 }, { 6, 5 }, { 11, 5 } } do
	F.place(large, "book" .. i, "bookcase-v1", pos[1], pos[2])
end
assert(
	not Plan.render(snapshot(large), 1, "Assembly"),
	"100-Part fitting arrangement exceeded detached budget"
)
local three = Profile.copy(large, F.history)
F.workshop(three).placements.book4 = nil
assert(
	Plan.render(snapshot(three), 1, "Assembly"),
	"75-Part matching arrangement rejected (fixture must isolate budget)"
)
local moved = F.advance(p)
F.workshop(moved).placements.a.x = 0
local unsupported = snapshot(moved)
assert(
	Plan.order(snap, unsupported) == "New" and not Plan.render(unsupported, 1, "Assembly"),
	"Renderability incorrectly affects revision order"
)
assert(Plan.order(unsupported, snap) == "Stale", "High-water failed after unsupported")
local same = Profile.copy(moved, F.history)
assert(Plan.order(unsupported, snapshot(same)) == "Same", "Equal canonical retry rejected")
same.wallet.dollars = 1
assert(Plan.order(unsupported, snapshot(same)) == "Conflict", "Equal revision conflict accepted")
local ordinary = Profile.copy(p, F.history)
ordinary.revision += 1
ordinary.wallet.dollars = 1
assert(Plan.order(snap, snapshot(ordinary)) == "New", "Ordinary unrelated revision rejected")
F.workshop(ordinary).placements.a.x = 9
assert(
	Plan.order(snap, snapshot(ordinary)) == "Conflict",
	"Same workshop revision changed actual pose"
)
local foreign = F.make(312)
foreign.revision = 999
assert(not Plan.snapshot(foreign, 311, F.history), "Foreign profile observed")
local legacy = Profile.new(311)
legacy.revision = 999
assert(not Plan.snapshot(legacy, 311, F.history), "Old schema observed")
assert(
	not Plan.snapshot(p, 311, assert(Codec.history({}, {}), "Empty history failed")),
	"Untrusted missing history observed"
)
local invalid = Profile.copy(p, F.history)
invalid.housing.placements.a = { x = 6, y = 0, z = 5, rotationY = 0, roomTemplateVersion = 1 }
assert(not Plan.snapshot(invalid, 311, F.history), "Simultaneous home/workshop overlap accepted")
for _, remaining in { 0, 100 } do
	local archive = Profile.copy(p, F.history)
	archive.housing.wallFinish, archive.housing.floorFinish = "wallLinen", "floorOak"
	archive.housing.lease = {
		remaining = remaining,
		archive = {
			wallFinish = "wallLinen",
			floorFinish = "floorOak",
			placements = { home = { x = -7, y = 0, z = 5, rotationY = 0, roomTemplateVersion = 1 } },
		},
	}
	assert(
		Plan.render(snapshot(archive), 1, "Assembly"),
		"Alternate home layouts sharing ordinary ID rejected"
	)
	assert(archive.housing.lease, "Fixture archive missing").archive.placements.a =
		{ x = 6, y = 0, z = 5, rotationY = 0, roomTemplateVersion = 1 }
	assert(not Plan.snapshot(archive, 311, F.history), "Archived held item overlap observed")
end
assert(
	Profile.MAX_WRITABLE_SCHEMA_VERSION == 28 and Profile.new(311).schemaVersion == 3,
	"Writer or starter format widened"
)
assert(Plan.equal(p, Profile.copy(p, F.history)), "Read-only plan mutated captured profile")
print(
	"PASS OwnWorkshopDecorPlan: actual reader, immutable snapshot/order, whitelist and exact geometry, protected zones, budget and no write28 change"
)
