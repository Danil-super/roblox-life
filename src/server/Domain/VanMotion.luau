--!strict
local Motion = {}

function Motion.step(
	speed: number,
	throttle: number,
	steer: number,
	limit: number,
	dt: number
): (number, number, number)
	local reversing = speed * throttle < 0
	local target = if reversing then 0 else throttle * limit * (if throttle < 0 then 0.45 else 1)
	local acceleration = if reversing then 38 elseif throttle == 0 then 28 else 17
	local delta = math.clamp(target - speed, -acceleration * dt, acceleration * dt)
	local nextSpeed = speed + delta
	local distance = (speed + nextSpeed) * 0.5 * dt
	local grip = 1 - math.min(1, math.abs(nextSpeed) / limit) * 0.4
	return nextSpeed, distance, steer * distance * 0.12 * grip
end

return table.freeze(Motion)
