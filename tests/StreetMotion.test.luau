--!strict
local Motion = require("../src/client/StreetMotion")

assert(Motion.phase(40, 0) == 0 and Motion.phase(40, 1) == 6, "Rows were not staggered")
assert(Motion.signal(7.99) == "Green" and Motion.signal(8) == "Amber", "Missing warning signal")
assert(Motion.signal(10) == "Red" and Motion.signal(18) == "Green", "Signal phase boundary moved")
for step = 0, 4000 do
	local t = step / 100
	local bus, busVisible = Motion.bus(t)
	local car, carVisible = Motion.car(t)
	local cross, walkerVisible = Motion.crossing(t)
	if Motion.signal(t) == "Red" then
		assert(bus + 5.7 < -4 and car - 3.2 > 4, "Vehicle nose entered crosswalk on red")
	end
	if walkerVisible > 0 and math.abs(cross) < 8 then
		assert(Motion.signal(t) == "Red", "Walking pedestrian crosses against the signal")
	end
	if busVisible > 0 or carVisible > 0 then
		assert(
			busVisible == 0 or (bus - 5.7 > -56 and bus + 5.7 < 248),
			"Visible bus left the roadway"
		)
		assert(
			carVisible == 0 or (car - 3.2 > -56 and car + 3.2 < 248),
			"Visible car left the roadway"
		)
	end
	if t >= 24 and t <= 28 then
		assert(bus == Motion.busStopX and busVisible == 1, "Bus missed its scheduled stop")
	end
end
local _, busFade = Motion.bus(0)
local _, carFade = Motion.car(40)
assert(busFade == 0 and carFade == 0, "Loop exposes a teleport")
assert(
	math.abs(Motion.busLane) + 1.7 < 8 and math.abs(Motion.carLane) + 1.6 < 8,
	"Traffic leaves its lane"
)
print("PASS street motion: per-row timing, red crossing, bus stop, lane bounds and hidden loop")
