--!strict
local Plan = require("../src/shared/AssemblyWorkPlan")
local Assembly = require("../src/server/Domain/StoolAssembly")

local accepts: { [Assembly.Kit]: string } =
	{ stool = "kitAccept", shelf = "shelfAccept", cabinet = "cabinetAccept" }
local function view(work: Assembly.State, token: string?): Plan.Progress
	local kit = assert(work.kit, "An accepted assembly must identify its kit")
	local check = Assembly.checkStep(kit)
	local verify = if kit == "cabinet" then check - 1 else check
	local attempt = token or "attempt-one"
	local raw = assert(
		Plan.encode(attempt, kit, work.step, check, verify, work.mistakes, 70),
		"Canonical active work must encode its plan"
	)
	return assert(
		Plan.evaluate({
			raw = raw,
			token = attempt,
			phase = "Active",
			kit = kit,
			step = work.step,
			mistakes = work.mistakes,
			quote = 70,
		}),
		"Coherent workshop attributes must decode the plan"
	)
end

for _, kit: Assembly.Kit in { "stool", "shelf", "cabinet" } do
	local work: Assembly.State = { step = 0, mistakes = 0 }
	assert(
		Assembly.advance(work, accepts[kit]),
		"The ordinary kit must accept its designated order"
	)
	local check = Assembly.checkStep(kit)
	local verify = if kit == "cabinet" then 12 else check
	local total = if kit == "stool" then 4 else 3
	for step = 1, check + 1 do
		assert(work.step == step, "Canonical assembly must reach every required step")
		local v = view(work)
		local current = if step == 1
			then 1
			elseif step == 2 then 2
			elseif step < verify then 3
			elseif step <= check then 4
			else 5
		assert(
			v.current == current and v.completed == current - 1 and v.totalUnits == total,
			"Milestone or unit total disagrees with canonical step"
		)
		for index, state in v.states do
			assert(
				state
					== (
						if index < current
							then "Done"
							elseif index == current then "Current"
							else "Next"
					),
				"Plan milestone status disagrees with the current step"
			)
		end
		-- The cabinet's checkpoints are body, runners, drawer, not three identical screws.
		local expected = if kit == "cabinet"
			then (if step >= 6 then 1 else 0) + (if step >= 9 then 1 else 0) + (if step >= 12
				then 1
				else 0)
			else math.clamp(math.floor((step - 3) / 3), 0, total)
		assert(v.units == expected, "Physical build progress disagrees with the canonical action")
		if kit == "cabinet" and (step == 12 or step == 13) then
			assert(
				v.states[4] == "Current" and v.states[5] == "Next",
				"Drawer opening was mistaken for complete verification"
			)
		end
		local action, wrong = Assembly.action(step, kit)
		if wrong then
			assert(
				Assembly.advance(work, wrong),
				"The wrong part/tool must be processed as a mistake"
			)
			local after = view(work)
			assert(
				after.current == v.current
					and after.units == v.units
					and after.mistakes == v.mistakes + 1,
				"A wrong action must count only a mistake, not advance work"
			)
		end
		if step < check + 1 then
			assert(
				Assembly.advance(work, action),
				"A correct canonical action must advance assembly"
			)
		end
	end
	-- An unlocked real press completes the first unit in one action, not two fictitious holds.
	local pressWork: Assembly.State = { step = 0, mistakes = 0, kit = nil }
	assert(Assembly.advance(pressWork, accepts[kit]), "The press exercise must accept its kit")
	for step = 1, 3 do
		assert(
			Assembly.advance(pressWork, Assembly.action(step, kit)),
			"Setup must reach the first press-compatible joint"
		)
	end
	assert(
		pressWork.step == 4 and view(pressWork).units == 0,
		"Picking a part alone must not secure a unit"
	)
	assert(
		not Assembly.press(pressWork, false) and view(pressWork).units == 0,
		"An unqualified press must not advance work"
	)
	assert(
		Assembly.press(pressWork, true) and pressWork.step == 6 and view(pressWork).units == 1,
		"The unlocked press must secure exactly one unit"
	)
end

local raw = assert(
	Plan.encode("new-token", "stool", 6, 15, 15, 1, 55),
	"Valid active stool snapshot must encode"
)
local good: Plan.Observation = {
	raw = raw,
	token = "new-token",
	phase = "Active",
	kit = "stool",
	step = 6,
	mistakes = 1,
	quote = 55,
}
assert(Plan.evaluate(good), "A coherent active projection must be visible")
for _, change in
	{
		{ "raw", "1|wrong-token|stool|6|15|15|1|55" },
		{ "raw", "1|new-token|stool|garbage|15|15|1|55" },
		{ "raw", raw .. "|extra" },
		{ "raw", string.rep("x", 161) },
		{ "token", "replacement" },
		{ "phase", "Offer" },
		{ "phase", "Paid" },
		{ "kit", "cabinet" },
		{ "step", 7 },
		{ "mistakes", 2 },
		{ "quote", 70 },
	}
do
	local mixed = table.clone(good) :: { [string]: unknown }
	mixed[change[1] :: string] = change[2]
	assert(
		not Plan.evaluate(mixed :: any),
		"A stale, partial, or invalid projection was treated as current"
	)
end
for _, field in { "raw", "token", "phase", "kit", "step", "mistakes", "quote" } do
	local partial = table.clone(good) :: { [string]: unknown }
	partial[field] = nil
	assert(
		not Plan.evaluate(partial :: any),
		"Missing replicated field must hide the assembly plan: " .. field
	)
end
assert(
	not Plan.encode("bad|token", "stool", 6, 15, 15, 1, 55),
	"A token containing the payload separator must be rejected"
)
assert(
	not Plan.encode("new-token", "shelf", 1, 15, 15, 0, 55),
	"Shelf cannot use stool checkpoints"
)
assert(
	not Plan.encode("new-token", "cabinet", 12, 13, 13, 0, 70),
	"Drawer verification must start before its close action"
)
assert(
	not Plan.encode("new-token", "stool", 17, 15, 15, 0, 55),
	"A paid step cannot encode an active plan"
)
assert(
	not Plan.encode("new-token", "stool", 6, 15, 15, 1000, 55),
	"An out-of-range mistake count must be rejected"
)
assert(
	not Plan.encode("new-token", "stool", 6, 15, 15, 0, 0 / 0),
	"A non-finite payout quote must be rejected"
)
print(
	"PASS AssemblyWorkPlan: actual kit steps, wrong choices, press, drawer verification, coherent partial/stale observation"
)
