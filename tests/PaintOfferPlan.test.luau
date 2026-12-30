--!strict
local Plan = require("../src/shared/PaintOfferPlan")
local Jobs = require("../src/server/Domain/Jobs")
local Profile = require("../src/server/Domain/Profile")
local Strings = require("../src/shared/Strings")
local Config = require("../src/server/Domain/EconomyConfig")
local Mapping: { [string]: { number | boolean } } = {
	["paint-tutorial-v1"] = { 6, false },
	["paint-mint-v1"] = { 6, false },
	["paint-rose-v1"] = { 6, true },
	["paint-duo-v1"] = { 9, true },
	["paint-sunroom-v1"] = { 9, true },
	["paint-atelier-v1"] = { 9, true },
	["paint-local-mila-v1"] = { 6, false },
	["paint-local-lev-v1"] = { 6, false },
	["paint-local-nina-v1"] = { 6, false },
}
local seen: { [string]: boolean } = {}
local profile = Profile.new(1)
local function verify(offer: Jobs.Offer)
	local expected = Mapping[offer.id]
	assert(expected, "Unknown actual offer in test")
	local rows = Plan.steps(offer)
	assert(rows ~= nil, "Actual offer lost plan: " .. offer.id)
	assert(#rows == expected[1], "Wrong wall-count plan: " .. offer.id)
	assert(rows[1].key == "offerPaintInspect", "Inspect must start")
	assert(
		rows[2].key == (if expected[2] then "offerPaintClean" else "offerPaintProtect"),
		"Wrong preparation"
	)
	assert(rows[#rows].key == "offerPaintHandover", "One final handover required")
	if #rows == 9 then
		local keys = { "offerPaintChooseWall", "offerPaintRollWall", "offerPaintCheckWall" }
		for i, key in keys do
			assert(rows[i + 2].key == key and rows[i + 2].wall == 1, "First wall phase mismatch")
			assert(
				rows[i + 5].key == key and rows[i + 5].wall == 2,
				"Second wall repeated preparation or skipped check"
			)
		end
	else
		assert(rows[3].key == "offerPaintChoose", "Missing material choice")
		assert(rows[4].key == "offerPaintRoll", "Missing paint action")
		assert(rows[5].key == "offerPaintCheck", "Missing independent check")
	end
	for _, row in rows do
		assert(row.wall == nil or row.wall == 1 or row.wall == 2, "Wrong wall index")
		for _, locale in { "en", "ru" } do
			local translated = Strings.text(locale, row.key)
			assert(
				translated ~= row.key and #translated > 0,
				"Stage key not translated: " .. row.key
			)
		end
	end
	assert(
		offer.unlocked == (profile.progression.paintingXP >= offer.requiredXP),
		"Plan changed eligibility"
	)
	assert(
		offer.reward == Config.rewards[offer.id].dollars and offer.xp == Config.rewards[offer.id].xp,
		"Plan changed quote"
	)
	assert(offer.needsCleaning == expected[2], "Plan mutated prep")
	seen[offer.id] = true
end
for _, xp in { 0, 50, 120, 210, 330, 470 } do
	profile.progression.paintingXP = xp
	for _, offer in Jobs.offers(profile) do
		verify(offer)
	end
end
profile.onboarding.completed = true
for count = 0, 2 do
	profile.jobs.completedCount = count
	for _, offer in Jobs.offers(profile) do
		verify(offer)
	end
end
for id in Mapping do
	assert(seen[id], "Did not exercise real rotated/permanent offer: " .. id)
end
local one = Jobs.offers(Profile.new(2))[1]
local two: Jobs.Offer? = nil
for _, offer in Jobs.offers(profile) do
	if offer.id == "paint-duo-v1" then
		two = offer
	end
end
assert(two, "Duo offer missing")
local function bad(original: Jobs.Offer, changes: { [string]: any })
	local copy: { [string]: any } = table.clone(original) :: any
	for key, value in changes do
		copy[key] = value
	end
	assert(Plan.steps(copy) == nil, "Malformed offer claimed planned stages")
end
assert(Plan.steps(nil) == nil and Plan.steps(false) == nil, "Missing offer showed a plan")
bad(one, { id = "unknown" })
bad(one, { id = 14 })
bad(one, { colorId = "not-a-color" })
bad(one, { secondaryColorId = "mint" })
bad(one, { needsCleaning = "yes" })
bad(two, { secondaryColorId = "not-a-color" })
bad(two, { secondaryColorId = false })
local legacy: { [string]: any } = table.clone(one) :: any
legacy.needsCleaning = nil
assert(Plan.steps(legacy) == nil, "Legacy uncertain preparation invented steps")
local missing: { [string]: any } = table.clone(two) :: any
missing.secondaryColorId = nil
assert(Plan.steps(missing) == nil, "Two walls missing second color claimed a plan")
bad(one, { secondCoatWall = 2 })
bad(two, { secondCoatWall = 2 })
local sun: Jobs.Offer? = nil
for _, offer in Jobs.offers(profile, true, true, true) do
	if offer.id == "paint-sunroom-v1" then
		sun = offer
	end
end
assert(sun, "Real Sunroom offer missing")
local layers = assert(Plan.steps(sun), "Sunroom coat stages missing")
assert(
	#layers == 11
		and layers[6].key == "offerPaintChooseWall"
		and layers[7].key == "offerCoatOne"
		and layers[8].key == "offerCoatOneCheck"
		and layers[9].key == "offerCoatTwo"
		and layers[10].key == "offerPaintCheckWall"
		and layers[11].key == "offerPaintHandover",
	"Wrong ordered coat preview"
)
bad(sun, { secondCoatWall = 1 })
bad(sun, { secondCoatWall = "2" })
print(
	"PASS PaintOfferPlan: all actual ordinary and rotating offers, valid neutral steps, malformed rejected"
)
