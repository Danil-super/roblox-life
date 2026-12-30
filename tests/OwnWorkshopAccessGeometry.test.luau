--!strict
local Access = require("../src/shared/OwnWorkshopAccessGeometry")
local Cells = require("../src/server/Domain/OwnWorkshopGeometry")
local Rules = require("../src/server/Domain/RoomRules")

for slot = 1, Rules.SLOTS do
	local origin = assert(Cells.origin(slot), "Missing actual workshop slot")
	local x, z = Rules.origin(slot)
	assert(
		x == ((slot - 1) % 4) * 64 and z == math.floor((slot - 1) / 4) * 128,
		"Home row mismatch"
	)
	assert(Access.inReservedRegion(origin.x, 3, origin.z), "Actual cell interior not reserved")
	assert(
		Access.inReservedRegion(origin.x + 17, 3, origin.z + 18.5),
		"Occupied foundation omitted"
	)
	assert(Access.inReservedRegion(origin.x, 11, origin.z), "Roof occupancy omitted")
	assert(not Access.inReservedRegion(x, 3, z + 18.5), "Public home landing wrongly reserved")
	assert(
		not Access.inReservedRegion(origin.x + 22, 3, origin.z),
		"Void between cells counted as current cell envelope"
	)
end
assert(Access.facadeApproaches(14, 3, 18.5), "Facade landing is not reachable")
assert(
	Access.facadeApproaches(13.5, 2.5, 14.25) and Access.facadeApproaches(15.5, 3, 19),
	"Narrow clear corners denied"
)
assert(not Access.facadeApproaches(11.5, 3, 18), "Old competing courier overlap accepted")
assert(not Access.facadeApproaches(14, 3, 13.2), "Front wall avatar hull approach accepted")
assert(not Access.facadeApproaches(14, 3, 20.4), "Old moving depot overlap accepted")
assert(not Access.facadeApproaches(14, 3, 11), "Inside wall accepted")
assert(
	not Access.facadeApproaches(0 / 0, 3, 18.5) and not Access.inReservedRegion(math.huge, 3, 640),
	"Nonfinite coordinates accepted"
)
print(
	"PASS OwnWorkshopAccessGeometry: all 16 actual reserved cells, narrow physical facade, no city/void false membership"
)
