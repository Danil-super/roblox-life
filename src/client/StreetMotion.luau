--!strict
type Point = { at: number, x: number }
local Motion = {}
Motion.period = 40
Motion.busStopX = 44
Motion.busLane = 4.15
Motion.carLane = -4.25
local bus: { Point } = {
	{ at = 0, x = -54 },
	{ at = 6.5, x = -19 },
	{ at = 9, x = -13 },
	{ at = 18, x = -13 },
	{ at = 22, x = 25 },
	{ at = 24, x = Motion.busStopX },
	{ at = 28, x = Motion.busStopX },
	{ at = 36, x = 187 },
	{ at = 40, x = 246 },
}
local car: { Point } = {
	{ at = 0, x = 246 },
	{ at = 6, x = 120 },
	{ at = 10, x = 14 },
	{ at = 18, x = 14 },
	{ at = 23.8, x = -54 },
}

function Motion.phase(time: number, row: number): number
	return (time + row * 6) % Motion.period
end

function Motion.signal(t: number): string
	if t >= 10 and t < 18 then
		return "Red"
	end
	return if t >= 8 and t < 10 then "Amber" else "Green"
end

local function keyframe(path: { Point }, t: number): number
	for i = 2, #path do
		local last, nextPoint = path[i - 1], path[i]
		if t < nextPoint.at then
			local a = math.clamp((t - last.at) / (nextPoint.at - last.at), 0, 1)
			return last.x + (nextPoint.x - last.x) * a
		end
	end
	return path[#path].x
end

local function roadVisibility(x: number): number
	return math.clamp(math.min(x + 49, 241 - x) / 8, 0, 1)
end

function Motion.bus(t: number): (number, number)
	local x = keyframe(bus, t)
	return x, roadVisibility(x)
end

function Motion.car(t: number): (number, number)
	local x = keyframe(car, t)
	return x, roadVisibility(x)
end

local function visibility(t: number, enter: number, leave: number): number
	return math.clamp(math.min(t - enter, leave - t) / 0.8, 0, 1)
end

function Motion.crossing(t: number): (number, number, boolean)
	local alpha = math.clamp((t - 10.2) / 7.3, 0, 1)
	return -15 + 28 * alpha, visibility(t, 6, 22), alpha > 0 and alpha < 1
end

function Motion.sidewalk(t: number): (number, number)
	local alpha = math.clamp((t - 20) / 18, 0, 1)
	return -50 + 125 * alpha, visibility(t, 20, 38)
end

return table.freeze(Motion)
