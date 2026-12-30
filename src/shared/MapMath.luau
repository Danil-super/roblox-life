--!strict
export type Bounds = { left: number, right: number, back: number, front: number }
export type Layout = {
	width: number,
	height: number,
	legendY: number,
	hintY: number,
	contentHeight: number,
}
local Map = {}
function Map.layout(width: number, height: number): Layout
	local boardHeight = math.clamp(height - 64, 50, 212)
	return {
		width = math.max(40, width - 32),
		height = boardHeight,
		legendY = boardHeight + 10,
		hintY = boardHeight + 30,
		contentHeight = boardHeight + 58,
	}
end
function Map.bounds(homeX: number, homeZ: number, targetX: number?, targetZ: number?): Bounds
	local tx, tz = targetX or homeX, targetZ or (homeZ + 68)
	local xSpan, zSpan =
		math.max(72, math.abs(tx - homeX) + 24), math.max(96, math.abs(tz - homeZ) + 24)
	local cx, cz = (homeX + tx) / 2, (homeZ + tz) / 2
	return {
		left = cx - xSpan / 2,
		right = cx + xSpan / 2,
		back = cz - zSpan / 2,
		front = cz + zSpan / 2,
	}
end
-- Include detours without clipping the path against the original room bounds.
function Map.include(bounds: Bounds, x: number, z: number): Bounds
	return {
		left = math.min(bounds.left, x - 12),
		right = math.max(bounds.right, x + 12),
		back = math.min(bounds.back, z - 12),
		front = math.max(bounds.front, z + 12),
	}
end
function Map.pixel(
	x: number,
	z: number,
	bounds: Bounds,
	width: number,
	height: number
): (number, number)
	local u = math.clamp((x - bounds.left) / (bounds.right - bounds.left), 0, 1)
	local v = math.clamp((bounds.front - z) / (bounds.front - bounds.back), 0, 1)
	return 10 + u * (width - 20), 10 + v * (height - 20)
end
-- Fixed local workshop plot, equal pixels per stud even in landscape.
function Map.workshopLayout(panelWidth: number, panelHeight: number): Layout
	local height = math.max(44, panelHeight - 134)
	return {
		width = math.max(40, panelWidth - 32),
		height = height,
		legendY = height,
		hintY = height + 2,
		contentHeight = height + 30,
	}
end
function Map.workshopPixel(x: number, z: number, width: number, height: number): (number, number)
	local scale = math.min((width - 20) / 36, (height - 20) / 28)
	return width / 2 + x * scale, height / 2 - z * scale
end
return table.freeze(Map)
