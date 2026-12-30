--!strict
local Plan = require("../src/shared/ProjectWorkPlan")

type Case = { phase: string, current: number, currentKey: string }
local nookCases: { Case } = {
	{ phase = "Collect", current = 1, currentKey = "nookPlanDeliver" },
	{ phase = "Carry", current = 1, currentKey = "nookPlanDeliver" },
	{ phase = "Delivered", current = 2, currentKey = "nookPlanPaint" },
	{ phase = "Busy", current = 2, currentKey = "nookBusy" },
	{ phase = "Painting", current = 2, currentKey = "nookPlanPaint" },
	{ phase = "Painted", current = 3, currentKey = "nookPlanShelf" },
	{ phase = "LightTest", current = 3, currentKey = "nookPlanLight" },
	{ phase = "Furnished", current = 4, currentKey = "nookSubmit" },
}
local atelierCases: { Case } = {
	{ phase = "Assemble", current = 1, currentKey = "atelierPlanCabinet" },
	{ phase = "Pack", current = 2, currentKey = "atelierPlanSupplies" },
	{ phase = "Pickup", current = 2, currentKey = "atelierPlanSupplies" },
	{ phase = "Carry", current = 2, currentKey = "atelierPlanSupplies" },
	{ phase = "Ready", current = 3, currentKey = "atelierSubmit" },
}
local nookKeys = { "nookPlanDeliver", "nookPlanPaint", "nookPlanFurnish", "nookSubmit" }
local atelierKeys = { "atelierPlanCabinet", "atelierPlanSupplies", "atelierSubmit" }
local function evaluate(kind: string, phase: string): Plan.Progress
	local p = Plan.evaluate({ kind = kind, phase = phase, quote = 360, available = true })
	assert(p, "Missing active milestone: " .. kind .. "/" .. phase)
	return p
end
local function checkCases(kind: string, cases: { Case }, keys: { string })
	for _, case in cases do
		local p = evaluate(kind, case.phase)
		assert(
			p.current == case.current and #p.keys == #keys and #p.states == #keys,
			"Incorrect milestone count or current row: " .. case.phase
		)
		for i, key in keys do
			local state = if i < case.current
				then "Done"
				elseif i == case.current then "Current"
				else "Next"
			assert(p.states[i] == state, "Incorrect stage status: " .. case.phase .. "/" .. i)
			assert(
				p.keys[i] == (if i == case.current then case.currentKey else key),
				"Unexpected or misleading label: " .. case.phase .. "/" .. i
			)
		end
	end
end

checkCases("Renovation", nookCases, nookKeys)
checkCases("Atelier", atelierCases, atelierKeys)

-- Volatile actions, paint review and alternate work do not imply a saved checkpoint.
for _, phase in { "Collect", "Carry", "Collect" } do
	assert(evaluate("Renovation", phase).current == 1, "Respawn falsely completed delivery")
end
for _, phase in
	{ "Delivered", "Busy", "Delivered", "Painting", "Painting", "Delivered", "Painting" }
do
	local p = evaluate("Renovation", phase)
	assert(
		p.current == 2 and p.states[3] == "Next",
		"Paint review or cancel claimed wall was handed over"
	)
end
for _, phase in { "Painted", "Painted", "LightTest", "LightTest" } do
	local p = evaluate("Renovation", phase)
	assert(
		p.current == 3 and p.states[4] == "Next",
		"Assembly or partial light check claimed final handover"
	)
end

-- Some old Furnished profiles have no light test. The completed group is deliberately neutral.
local furnished = evaluate("Renovation", "Furnished")
assert(
	furnished.keys[3] == "nookPlanFurnish"
		and furnished.states[3] == "Done"
		and furnished.states[4] == "Current",
	"Legacy furnishing asserted a light check or final payout"
)
for _, phase in { "Assemble", "Assemble" } do
	assert(
		evaluate("Atelier", phase).current == 1,
		"Cabinet layout preview counted as persisted fitting"
	)
end
for _, phase in { "Pack", "Pickup", "Carry", "Pack", "Pickup" } do
	local p = evaluate("Atelier", phase)
	assert(
		p.current == 2 and p.states[3] == "Next",
		"Packing or carrying claimed supplies were stocked"
	)
end
assert(evaluate("Atelier", "Ready").states[3] == "Current", "Stocking implied final acceptance")

-- Noncanonical persisted stages, other professions, incomplete data and paid state all fail closed.
for _, kind in { "Renovation", "Atelier" } do
	for _, phase in { "Offer", "Completed", "Paid", "Materials", "Paused", "Collecting", "" } do
		assert(
			Plan.evaluate({ kind = kind, phase = phase, quote = 325, available = true }) == nil,
			"Inactive or noncanonical phase exposed a plan: " .. kind .. "/" .. phase
		)
	end
end
for _, phase in { "Assemble", "Pack", "Pickup", "Ready" } do
	assert(
		Plan.evaluate({ kind = "Renovation", phase = phase, quote = 360, available = true }) == nil,
		"Atelier phase leaked into Nina plan"
	)
end
for _, phase in { "Collect", "Delivered", "Busy", "Painting", "Painted", "LightTest", "Furnished" } do
	assert(
		Plan.evaluate({ kind = "Atelier", phase = phase, quote = 325, available = true }) == nil,
		"Nina phase leaked into Atelier plan"
	)
end
local valid: Plan.Observation =
	{ kind = "Renovation", phase = "Painted", quote = 360, available = true }
local invalidValues: { { value: unknown } } = {
	{ value = nil },
	{ value = false },
	{ value = {} },
	{ value = 0 },
	{ value = -1 },
	{ value = 0.5 },
	{ value = math.huge },
	{ value = -math.huge },
	{ value = 0 / 0 },
	{ value = 9007199254740992 },
	{ value = "360" },
}
for _, invalid in invalidValues do
	local p: Plan.Observation = table.clone(valid)
	p.quote = invalid.value
	assert(Plan.evaluate(p) == nil, "Invalid quote exposed a plan")
end
local malformed: { Plan.Observation } = {
	{ kind = nil, phase = "Carry", quote = 360, available = true },
	{ kind = false, phase = "Carry", quote = 360, available = true },
	{ kind = "Courier", phase = "Carry", quote = 360, available = true },
	{ kind = "Team", phase = "Assemble", quote = 325, available = true },
	{ kind = "Renovation", phase = nil, quote = 360, available = true },
	{ kind = "Renovation", phase = 2, quote = 360, available = true },
	{ kind = "Atelier", phase = {}, quote = 325, available = true },
	{ kind = "Renovation", phase = "Painted", quote = 360, available = false },
	{ kind = "Renovation", phase = "Painted", quote = 360, available = nil },
	{ kind = "Renovation", phase = "Painted", quote = 360, available = "true" },
}
for _, p in malformed do
	assert(Plan.evaluate(p) == nil, "Malformed or unavailable observation produced a plan")
end

-- Projections have no mutable history across simultaneous projects or newly restored sites.
local first = evaluate("Renovation", "Painted")
local second = evaluate("Atelier", "Carry")
first.keys[3] = "mutated"
first.states[1] = "Next"
local reread = evaluate("Renovation", "Painted")
assert(
	reread.keys[3] == "nookPlanShelf"
		and reread.states[1] == "Done"
		and second.keys[2] == "atelierPlanSupplies"
		and second.states[1] == "Done",
	"Independent milestone snapshots shared mutable state"
)
assert(
	Plan.evaluate(valid) ~= nil and valid.phase == "Painted" and valid.quote == 360,
	"Projection modified the input"
)
print(
	"PASS solo project plans: actual phase groups, legacy furnishing, resume/retry, and malformed observations"
)
