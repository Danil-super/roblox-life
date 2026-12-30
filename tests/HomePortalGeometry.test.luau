--!strict
local Geometry = require("../src/shared/HomePortalGeometry")
local Rules = require("../src/server/Domain/RoomRules")
local Profile = require("../src/server/Domain/Profile")
local Furniture = require("../src/server/Domain/Furniture")
local Economy = require("../src/server/Domain/Economy")
for _, x in { -16, -15.9, 0, 15.9, 16 } do
	for _, y in { -1, 0, 3, 10, 11 } do
		for _, z in { -12, -11.9, 0, 11.9, 12 } do
			assert(
				Geometry.contains(x, y, z) == Rules.contains(x, y, z),
				"Portal changed room boundary"
			)
		end
	end
end
assert(
	Geometry.leafSize[1] > 6 and Geometry.leafSize[2] > 8,
	"Gate must close side walls and lintel"
)
assert(
	Geometry.approaches(true, 0, 3, 14) and not Geometry.approaches(true, 0, 3, 11),
	"Wrong entry side"
)
assert(
	Geometry.approaches(false, 0, 3, 9.5) and not Geometry.approaches(false, 0, 3, 14),
	"Wrong exit side"
)
assert(not Geometry.approaches(true, 0 / 0, 3, 14), "Malformed position accepted")
local profile = Profile.new(1)
profile.wallet.dollars = 1000
assert(
	Economy.purchase(profile, "portal-fixture", "floor-plant-v1", "plant", 100),
	"Could not buy fixture furniture"
)
assert(
	Furniture.place(
		profile,
		"plant",
		{ x = 5, z = -5, rotationY = 0, mode = "Grid" },
		profile.housing.revision
	),
	"Gate fixture item violates actual layout"
)
assert(
	not Furniture.validate(
		profile,
		"plant",
		{ x = 0, z = 9.5, rotationY = 0, mode = "Free" },
		profile.housing.revision
	),
	"Door landing is not protected by actual Passage"
)
local loaded = assert(Profile.decode(profile, 1), "Furniture pose failed to persist")
assert(
	loaded.housing.placements.plant.x == 5 and loaded.housing.placements.plant.z == -5,
	"Portal changed saved furniture pose"
)
for i = 1, Rules.SLOTS do
	local x, z = Rules.origin(i)
	for j = i + 1, Rules.SLOTS do
		local u, v = Rules.origin(j)
		assert(math.abs(x - u) > 32 or math.abs(z - v) > 24, "Gate changed distinct room slots")
	end
end
print(
	"PASS HomePortalGeometry: existing room boundaries, protected placement/landing, all 16 slots and saved pose"
)
