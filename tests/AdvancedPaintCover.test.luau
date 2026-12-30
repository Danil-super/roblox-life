--!strict
local Painting = require("../src/server/Domain/Painting")
local Jobs = require("../src/server/Domain/Jobs")
local Profile = require("../src/server/Domain/Profile")
local Config = require("../src/shared/PaintConfig")
local Econ = require("../src/server/Domain/EconomyConfig")
local Geometry = require("../src/shared/PaintGeometry")

local function make(id: string, work: string, required: boolean): Painting.State
	local contract = Econ.contracts[id]
	return Painting.new(
		"job",
		work,
		0,
		Config,
		{ primary = contract.colorId, secondary = contract.secondaryColorId },
		Geometry.layout(id),
		Jobs.needsCleaning(id),
		required
	)
end
local function scrub(w: Painting.State): ()
	assert(Painting.step(w, "inspect", nil, 0, true), "Inspect failed")
	for i = 1, 3 do
		assert(Painting.beginPreparation(w, i, 2 * i, true), "Scrape begin failed")
		assert(Painting.finishPreparation(w, i, 2 * i + 1, true), "Scrape finish failed")
	end
end
local function paint(w: Painting.State, color: string, at: number): number
	assert(Painting.step(w, "choose", color, at, true), "Colour choice failed")
	for row = 1, Config.rows do
		local points = {}
		for col = 1, Config.columns do
			table.insert(
				points,
				{ u = (col - 0.5) / Config.columns, v = (row - 0.5) / Config.rows }
			)
		end
		assert(
			Painting.batch(w, w.seq + 1, points, true, at + row * 2, true),
			"Painting stroke failed"
		)
	end
	return at + Config.rows * 2
end
local p = Profile.new(9)
p.progression.paintingXP = 470
for _, o in Jobs.offers(p, true) do
	assert(o.coverFurniture == nil, "Feature changed onboarding order")
end
p.onboarding = { completed = true, step = "DONE" }
local count = 0
for _, o in Jobs.offers(p, true) do
	local eligible = o.id == "paint-sunroom-v1" or o.id == "paint-atelier-v1"
	assert((o.coverFurniture == true) == eligible, "Wrong cover offer")
	assert(
		o.reward == Econ.rewards[o.id].dollars and o.xp == Econ.rewards[o.id].xp,
		"Cover changed quote"
	)
	if eligible then
		count += 1
	end
end
assert(count == 2, "Two actual advanced cover offers expected")
for _, o in Jobs.offers(p, false) do
	assert(o.coverFurniture == nil, "OFF feature adds cover metadata")
end
for _, templateId in { "paint-sunroom-v1", "paint-atelier-v1" } do
	assert(Jobs.needsFurnitureCover(p, templateId, true), "Valid high-skilled cover missing")
	local off = make(templateId, "off", false)
	scrub(off)
	assert(
		Painting.coverStage(off) == nil and Painting.step(off, "prepare", nil, 8, true),
		"OFF baseline changed"
	)

	local w = make(templateId, "first", true)
	assert(not Painting.takeCloth(w, 0, true), "Cloth taken before inspection")
	scrub(w)
	assert(
		Painting.preparedCount(w) == 3 and Painting.coverStage(w) == "Pickup",
		"Three patches did not lead to cloth"
	)
	assert(not Painting.step(w, "prepare", nil, 8, true), "Advanced work skipped furniture")
	assert(not Painting.coverFurniture(w, 8, true), "Cover without collected cloth")
	assert(not Painting.takeCloth(w, 8, false), "Unverified cloth pickup accepted")
	assert(Painting.takeCloth(w, 8, true), "Verified cloth pickup failed")
	assert(
		Painting.coverStage(w) == "Cover" and not Painting.takeCloth(w, 9, true),
		"Duplicate pickup"
	)
	assert(not Painting.step(w, "prepare", nil, 9, true), "Carry alone completed cover")
	assert(not Painting.coverFurniture(w, 9, false), "Unverified cover accepted")
	assert(
		Painting.coverFurniture(w, 9, true) and Painting.coverStage(w) == "Covered",
		"Valid cover failed"
	)
	assert(not Painting.coverFurniture(w, 10, true), "Repeated cover advanced")
	assert(
		Painting.step(w, "prepare", nil, 10, true),
		"Completed preparation did not unlock material"
	)

	local profile = Profile.new(9)
	profile.progression.paintingXP = 470
	profile.onboarding = { completed = true, step = "DONE" }
	assert(Jobs.accept(profile, "job", templateId), "Accept actual advanced order failed")
	local contract = Econ.contracts[templateId]
	local at = paint(w, contract.colorId, 10)
	assert(Jobs.checkpoint(profile, w, at), "First checked wall failed to persist")
	assert(
		profile.wallet.dollars == 0 and profile.schemaVersion == Profile.CHECKPOINT_SCHEMA_VERSION,
		"Cover changed checkpoint schema or money"
	)
	local saved =
		assert(Profile.decode(profile, 9), "Existing reader cannot decode advanced checked wall")
	local active = saved.jobs.active
	assert(active and active.checkpoint, "Missing saved checked wall")
	local resumed = make(templateId, "after-rejoin", true)
	assert(Painting.restore(resumed, active.checkpoint), "Checked wall did not restore")
	assert(
		Painting.coverStage(resumed) == "Covered" and Painting.preparedCount(resumed) == 3,
		"Checked work lost protection"
	)
	assert(not Jobs.submit(saved, resumed, at, true), "First wall paid")
	assert(Painting.nextSurface(resumed, "second", 1), "Second wall did not start")
	assert(
		resumed.phase == "ChooseMaterial" and Painting.coverStage(resumed) == "Covered",
		"Second wall repeated preparation"
	)
	at = paint(resumed, assert(contract.secondaryColorId, "Expected two walls"), 2)
	assert(Jobs.checkpoint(saved, resumed, at), "Checked second wall not stored")
	local finished = saved.jobs.active
	assert(finished and finished.checkpoint, "Missing second checked wall")
	assert(Painting.restore(resumed, finished.checkpoint), "Confirmed final wall restore failed")
	assert(Jobs.submit(saved, resumed, at + 1, true), "Whole advanced contract unpaid")
	local balance = saved.wallet.dollars
	assert(
		balance > 0
			and Jobs.submit(saved, resumed, at + 2, true)
			and saved.wallet.dollars == balance,
		"Duplicated payout"
	)

	-- A prior checked wall from the old feature-off version is valid evidence.
	local legacy = make(templateId, "legacy", false)
	scrub(legacy)
	assert(Painting.step(legacy, "prepare", nil, 8, true), "Legacy prepare failed")
	at = paint(legacy, contract.colorId, 8)
	local checkpoint = assert(Painting.checkpoint(legacy, at), "Legacy checkpoint failed")
	local grandfathered = make(templateId, "grandfathered", true)
	assert(
		Painting.restore(grandfathered, checkpoint)
			and Painting.coverStage(grandfathered) == "Covered",
		"Legacy checked wall required new action"
	)
	local disabled = make(templateId, "disabled", false)
	assert(
		Painting.restore(disabled, checkpoint) and Painting.coverStage(disabled) == nil,
		"OFF reader failed existing mask"
	)
	local unchecked = make(templateId, "unchecked-rejoin", true)
	assert(
		unchecked.phase == "Inspect" and Painting.coverStage(unchecked) ~= "Covered",
		"Unchecked work retained volatile cover"
	)
end
-- Exercise release/reload through the actual profile store adapter. Only checked masks
-- survive; ordinary unchecked pickup belongs to a discarded runtime work object.
local Store = require("../src/server/Domain/ProfileStore")
local records: { [string]: unknown } = {}
local adapter: Store.Adapter = {
	update = function(key, transform)
		local value = transform(records[key])
		if value ~= nil then
			records[key] = value
		end
		return true, value
	end,
}
local function open(token: string): Store.Session
	local session = Store.new(adapter, 33, token, function()
		return 100
	end, 120)
	assert(session.load(), "Memory profile failed to load")
	return session
end
local first = open("cover-unchecked")
assert(
	first.transact(function(profile)
		profile.progression.paintingXP = 470
		profile.onboarding = { completed = true, step = "DONE" }
		return Jobs.accept(profile, "job", "paint-sunroom-v1")
	end),
	"Actual source profile accept failed"
)
local unfinished = make("paint-sunroom-v1", "open-first", true)
scrub(unfinished)
assert(Painting.takeCloth(unfinished, 8, true), "Actual unchecked pickup failed")
assert(first.close(), "First profile release failed")
local second = open("cover-checked")
local stillAccepted = assert(second.read(), "Accepted work lost at reload")
assert(
	stillAccepted.jobs.active
		and stillAccepted.jobs.active.checkpoint == nil
		and stillAccepted.wallet.dollars == 0,
	"Unchecked cloth became permanent completion"
)
local nextWork = make("paint-sunroom-v1", "open-second", true)
assert(
	nextWork.phase == "Inspect" and Painting.coverStage(nextWork) == "Scrape",
	"Unchecked rejoin restored held cloth"
)
scrub(nextWork)
assert(
	Painting.takeCloth(nextWork, 8, true) and Painting.coverFurniture(nextWork, 9, true),
	"Reopened cover failed"
)
assert(Painting.step(nextWork, "prepare", nil, 10, true), "Reopened preparation failed")
local at = paint(nextWork, "warm-white", 10)
assert(
	second.transact(function(profile)
		return Jobs.checkpoint(profile, nextWork, at)
	end),
	"Checked mask did not reach actual store"
)
assert(second.close(), "Second profile release failed")
local third = open("cover-restored")
local loaded = assert(third.read(), "Checked profile did not reload")
local loadedJob = loaded.jobs.active
assert(loadedJob and loadedJob.checkpoint, "Saved first wall missing")
local fresh = make("paint-sunroom-v1", "open-third", true)
assert(
	Painting.restore(fresh, loadedJob.checkpoint) and Painting.coverStage(fresh) == "Covered",
	"Checked preparation not restored through store"
)
assert(
	loaded.wallet.dollars == 0 and not Jobs.submit(loaded, fresh, at + 1, true),
	"Checked first wall became a payout"
)
assert(third.close(), "Third profile release failed")
print(
	"PASS AdvancedPaintCover: OFF parity, exact high-qualified offers, physical prep gate, old/new checkpoints and one payout"
)
