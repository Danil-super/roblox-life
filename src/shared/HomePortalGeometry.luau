--!strict
-- The closed entrance uses the existing starter/rental room shell, not a new layout.
local Geometry = {
	version = 1,
	leafSize = table.freeze({ 6.2, 8.2, 1.05 }),
	leafCenter = table.freeze({ 0, 4, 12 }),
	entryMarker = table.freeze({ -1.9, 3.2, 12.85 }),
	exitMarker = table.freeze({ -1.9, 3.2, 11.15 }),
	entryApproach = table.freeze({ 0, 3, 15 }),
	exitApproach = table.freeze({ 0, 3, 9.5 }),
	insideLanding = table.freeze({ 0, 3, 9.5 }),
	outsideLanding = table.freeze({ 0, 3, 16 }),
}
local function finite(value: number): boolean
	return value == value and math.abs(value) < math.huge
end
function Geometry.contains(x: number, y: number, z: number): boolean
	return finite(x)
		and finite(y)
		and finite(z)
		and math.abs(x) < 16
		and math.abs(z) < 12
		and y > -1
		and y < 11
end
function Geometry.approaches(enter: boolean, x: number, y: number, z: number): boolean
	return finite(x)
		and finite(y)
		and finite(z)
		and math.abs(x) <= 6
		and y > 0
		and y < 8
		and (if enter then z > 12.525 else z < 11.475 and z > 4)
end
return table.freeze(Geometry)
