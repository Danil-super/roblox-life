--!strict
local Plan = require("../src/shared/RouteWorkPlan")
local function courier(
	sorted: boolean,
	fragile: boolean,
	phase: string,
	stage: string
): Plan.Observation
	return {
		raw = nil,
		token = "post-1",
		kind = "Courier",
		phase = phase,
		stage = stage,
		address = 104,
		quote = if fragile then 65 else 45,
		rent = nil,
		across = false,
		sortRequired = sorted,
		fragile = fragile,
		tall = nil,
		strapsRequired = nil,
		template = nil,
	}
end
local function moving(
	tall: boolean,
	straps: boolean,
	own: boolean,
	phase: string,
	stage: string
): Plan.Observation
	return {
		raw = nil,
		token = "move-1",
		kind = "Moving",
		phase = phase,
		stage = stage,
		address = 201,
		quote = if own then 185 elseif tall then 155 elseif straps then 145 else 120,
		rent = if own then 0 else 30,
		across = nil,
		sortRequired = nil,
		fragile = nil,
		tall = tall,
		strapsRequired = straps,
		template = if tall
			then "move-wardrobe-v1"
			elseif straps then "move-secured-v1"
			else "move-cabinet-v1",
	}
end
local function expect(
	observation: Plan.Observation,
	label: string,
	total: number,
	current: number
): Plan.Progress
	observation.raw = assert(Plan.encode(observation), "A valid server state did not encode")
	local plan = assert(Plan.evaluate(observation), "An exact snapshot was rejected")
	assert(
		#plan.keys == total and #plan.states == total,
		"Optional milestones did not reflect the public variant"
	)
	assert(
		plan.current == current and plan.keys[current] == label,
		"Wrong current milestone: " .. label
	)
	for index, state in plan.states do
		assert(
			state
				== (
					if index < current then "Done" elseif index == current then "Current" else "Next"
				),
			"Incorrect milestone status at " .. index
		)
	end
	return plan
end
local function reject(observation: Plan.Observation, message: string)
	assert(not Plan.encode(observation), message)
	observation.raw = "1|untrusted|Courier|Sort|Sort|sorted|104|45|-|0"
	assert(not Plan.evaluate(observation), "Invalid public state accepted: " .. message)
end
local sorted = courier(true, false, "Sort", "Sort")
assert(
	Plan.encode(sorted) == "1|post-1|Courier|Sort|Sort|sorted|104|45|-|0",
	"Atomic format changed"
)
expect(sorted, "courierPlanSortLift", 5, 1)
expect(courier(true, false, "Carry", "Carry"), "courierStrap", 5, 2)
expect(courier(true, false, "Pickup", "Pickup"), "courierPlanSortLift", 5, 1)
expect(courier(true, true, "Sort", "Sort"), "courierSort", 7, 1)
expect(courier(true, true, "Pack", "Pack"), "courierPack", 7, 2)
expect(courier(true, true, "Pickup", "Pickup"), "courierPickup", 7, 3)
expect(courier(false, true, "Pack", "Pack"), "courierPack", 6, 1)
expect(courier(false, true, "Pickup", "Pickup"), "courierPickup", 6, 2)
expect(courier(false, false, "Pickup", "Pickup"), "courierPickup", 5, 1)
for _, flags in { { false, false }, { true, false }, { false, true }, { true, true } } do
	local a, b = flags[1], flags[2]
	local total = if b then (if a then 7 else 6) else 5
	for _, stage in { "Carry", "OwnCarry" } do
		expect(courier(a, b, "Carry", stage), "courierStrap", total, total - 3)
	end
	for _, stage in { "Mount", "OwnMount", "Ride" } do
		expect(courier(a, b, "Loaded", stage), "courierPedal", total, total - 2)
	end
	expect(courier(a, b, "Loaded", "Unload"), "courierUnload", total, total - 1)
	expect(courier(a, b, "Handover", "Handover"), "courierSubmit", total, total)
	-- Driving away or respawning replaces the old DONE with the current milestone.
	expect(courier(a, b, "Loaded", "Ride"), "courierPedal", total, total - 2)
end
for _, flags in
	{
		{ false, false, false },
		{ false, false, true },
		{ true, false, false },
		{ true, false, true },
		{ false, true, false },
	}
do
	local tall, straps, own = flags[1], flags[2], flags[3]
	local total = if tall or straps then 7 else 6
	-- Before a vehicle is selected, Rent still has the regular quote.
	expect(moving(tall, straps, false, "Rent", "Rent"), "moveSelect", total, 1)
	expect(moving(tall, straps, own, "Pickup", "Pickup"), "movePickup", total, 2)
	if tall then
		expect(
			moving(tall, straps, own, "Carry", if own then "OwnTilt" else "Tilt"),
			"moveTilt",
			total,
			3
		)
	end
	expect(
		moving(tall, straps, own, "Carry", if own then "OwnCarry" else "Carry"),
		"moveLoad",
		total,
		if tall then 4 else 3
	)
	if straps then
		expect(moving(tall, straps, own, "Secure", "Secure"), "moveSecure", total, 4)
	end
	expect(
		moving(tall, straps, own, "Loaded", if own then "OwnMount" else "Mount"),
		"moveRide",
		total,
		total - 2
	)
	expect(moving(tall, straps, own, "Loaded", "Ride"), "moveRide", total, total - 2)
	expect(moving(tall, straps, own, "Loaded", "Unload"), "moveUnload", total, total - 1)
	expect(moving(tall, straps, own, "Handover", "Handover"), "moveSubmit", total, total)
	expect(moving(tall, straps, own, "Loaded", "Unload"), "moveUnload", total, total - 1)
	expect(moving(tall, straps, own, "Pickup", "Pickup"), "movePickup", total, 2)
end
reject(courier(false, false, "Sort", "Sort"), "Ordinary parcel must not invent sorting")
reject(courier(true, false, "Pack", "Pack"), "Nonfragile parcel must not invent packing")
reject(courier(false, false, "Carry", "OwnTilt"), "Courier must not invent wardrobe tilt")
reject(courier(false, false, "Unload", "Unload"), "Unload is a derived route stage, not a phase")
reject(courier(false, false, "Loaded", "Handover"), "Loaded cargo is not handed over")
reject(courier(false, false, "Offer", "Offer"), "Offer is not active work")
reject(courier(false, false, "Paid", "Paid"), "Paid fields describe the next offer")
reject(moving(true, true, false, "Carry", "Tilt"), "No simultaneous tall-straps variant")
reject(moving(false, false, false, "Secure", "Secure"), "Plain cabinet must not invent straps")
reject(moving(false, true, true, "Carry", "OwnCarry"), "Compact van cannot carry strapped template")
reject(moving(true, false, true, "Carry", "Tilt"), "Mixed own/fleet route")
reject(moving(true, false, false, "Carry", "OwnTilt"), "Mixed fleet/own route")
reject(moving(false, false, true, "Rent", "Rent"), "Vehicle chosen before actual Rent transition")
reject(moving(false, false, false, "Loaded", "Secure"), "Secure is an explicit canonical phase")
reject(moving(false, false, false, "Ride", "Ride"), "Ride is a route stage, not a canonical phase")
local mismatchedTemplate = moving(false, true, false, "Carry", "Carry")
mismatchedTemplate.template = "move-cabinet-v1"
reject(mismatchedTemplate, "Mixed Moving template flags")
local missing = courier(false, false, "Pickup", "Pickup")
missing.across = nil
reject(missing, "Missing destination flag must not default to near")
missing.across = false
missing.sortRequired = nil
reject(missing, "Missing sorting flag must not default to ordinary")
missing.sortRequired = false
missing.fragile = nil
reject(missing, "Missing fragility flag must not default to ordinary")
local partialMoving = moving(true, false, false, "Carry", "Tilt")
partialMoving.rent = nil
reject(partialMoving, "Missing vehicle quote component must not be inferred")
partialMoving.rent = 30
partialMoving.tall = nil
reject(partialMoving, "Missing wardrobe flag must not be inferred")
for _, badToken in { "", "wrong|field", "space here", string.rep("x", 37) } do
	local bad = courier(false, false, "Pickup", "Pickup")
	bad.token = badToken
	reject(bad, "Malformed attempt accepted")
end
for _, badNumber in { math.huge, 0 / 0, -1, 0, 1.5 } do
	local bad = courier(false, false, "Pickup", "Pickup")
	bad.quote = badNumber
	reject(bad, "Invalid quote accepted")
end
local observation = courier(true, true, "Loaded", "Ride")
local original = assert(Plan.encode(observation), "Missing initial payload")
observation.raw = original
assert(Plan.evaluate(observation), "Coherent payload rejected")
observation.token = "new-post"
assert(not Plan.evaluate(observation), "Old token accepted for new attempt")
observation.token = "post-1"
observation.stage = "Unload"
assert(not Plan.evaluate(observation), "Old driving payload accepted during unloading")
observation.stage = "Ride"
observation.across = true
assert(not Plan.evaluate(observation), "Old near payload accepted for across route")
observation.across = false
observation.address = 304
assert(not Plan.evaluate(observation), "Old address accepted")
observation.address = 104
observation.quote = 45
assert(not Plan.evaluate(observation), "Old quote accepted")
observation.quote = 65
observation.sortRequired = false
assert(not Plan.evaluate(observation), "Old sorting variant accepted")
observation.sortRequired = true
observation.phase = "Paid"
assert(not Plan.evaluate(observation), "Paid accepted stale active payload")
observation.phase = "Loaded"
observation.raw = "2" .. string.sub(original, 2)
assert(not Plan.evaluate(observation), "Unknown version accepted")
observation.raw = original .. "|extra"
assert(not Plan.evaluate(observation), "Extra snapshot field accepted")
observation.raw = string.rep("x", 181)
assert(not Plan.evaluate(observation), "Oversized snapshot accepted")
observation.raw = original
local savedView = assert(Plan.evaluate(observation), "Valid exact payload no longer readable")
savedView.keys[1] = "changed"
assert(
	assert(Plan.evaluate(observation), "Re-evaluation failed").keys[1] == "courierSort",
	"Consumer mutated static milestone spec"
)
local ownObservation = moving(true, false, true, "Carry", "OwnTilt")
ownObservation.raw = Plan.encode(ownObservation)
ownObservation.rent = 30
assert(not Plan.evaluate(ownObservation), "Old own quote/route accepted")
print(
	"PASS RouteWorkPlan: actual variants, legal phase/route pairs, backwards milestones, atomic mismatch and invalid state rejection"
)
