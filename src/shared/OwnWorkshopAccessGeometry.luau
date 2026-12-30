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
-- Presentation only: a vanishing cell or inter-cell/falling actor is not
-- evidence of return to the district. Ground: 304 x 576, center 96,224.
function G.district(x: number, y: number, z: number): boolean
	return finite(x)
		and finite(y)
		and finite(z)
		and x >= -56
		and x <= 248
		and z >= -64
		and z <= 512
		and y >= -4
		and y <= 32
end
function G.homeSlot(x: number, y: number, z: number): number?
	if
		not finite(x)
		or not finite(y)
		or not finite(z)
		or y ~= 0
		or x < 0
		or x > 192
		or x % 64 ~= 0
		or z < 0
		or z > 384
		or z % 128 ~= 0
	then
		return nil
	end
	return 1 + x / 64 + 4 * z / 128
end
function G.cellOrigin(slot: number): (number?, number?)
	if not finite(slot) or slot % 1 ~= 0 or slot < 1 or slot > 16 then
		return nil, nil
	end
	return ((slot - 1) % 4) * 48, 640 + math.floor((slot - 1) / 4) * 48
end
function G.stamp(role: string, slot: number, epoch: number, open: boolean): string?
	if
		(role ~= "Entry" and role ~= "Exit")
		or not G.cellOrigin(slot)
		or not finite(epoch)
		or epoch % 1 ~= 0
		or epoch < 1
		or epoch > 9007199254740991
	then
		return nil
	end
	return string.format("v1:%s:%d:%.0f:%s", role, slot, epoch, if open then "Open" else "Closed")
end
function G.openEpoch(value: unknown, role: string, slot: number): number?
	if type(value) ~= "string" or #value > 64 then
		return nil
	end
	local raw = string.match(value, "^v1:[A-Za-z]+:[0-9]+:([0-9]+):Open$")
	local epoch = raw and tonumber(raw) or nil
	return if epoch and G.stamp(role, slot, epoch, true) == value then epoch else nil
end
return table.freeze(G)
