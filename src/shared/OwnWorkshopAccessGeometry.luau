--!strict
-- Shared physical access predicates, not authorization or saved coordinates.
local G = {
	facade = table.freeze({ 14, 3.2, 12.85 }),
	landing = table.freeze({ 14, 3, 18.5 }),
}
local function finite(n: number): boolean
	return n == n and math.abs(n) < math.huge
end
function G.facadeApproaches(x: number, y: number, z: number): boolean
	if not finite(x) or not finite(y) or not finite(z) then
		return false
	end
	return x >= 13.5
		and x <= 15.5
		and y > 0
		and y < 8
		and z >= 14.25
		and z <= 19
		and (x - G.facade[1]) ^ 2 + (y - G.facade[2]) ^ 2 + (z - G.facade[3]) ^ 2 <= 7.5 ^ 2
end
function G.footprint(x: number, y: number, z: number): boolean
	return finite(x)
		and finite(y)
		and finite(z)
		and math.abs(x) <= 18
		and y >= -4
		and y <= 13
		and z >= -14
		and z <= 19
end
-- Presentation may suppress a city path even before a cell replicates.
-- This fixed region is not membership; tests compare the real terrain plan.
function G.inReservedRegion(x: number, y: number, z: number): boolean
	for row = 0, 3 do
		for col = 0, 3 do
			if G.footprint(x - col * 48, y, z - (640 + row * 48)) then
				return true
			end
		end
	end
	return false
end
return table.freeze(G)
