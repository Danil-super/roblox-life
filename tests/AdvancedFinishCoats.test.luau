--!strict
local Painting = require("../src/server/Domain/Painting")
local Jobs = require("../src/server/Domain/Jobs")
local Profile = require("../src/server/Domain/Profile")
local Config = require("../src/shared/PaintConfig")
local Geometry = require("../src/shared/PaintGeometry")
local Coats = require("../src/shared/FinishCoats")
local id = "paint-sunroom-v1"
local p = Profile.new(7)
p.progression.paintingXP = 330
for _, offer in Jobs.offers(p, true, true, true) do
	assert(offer.secondCoatWall == nil, "Pre-DONE player gained two coats")
end
p.onboarding = { step = "DONE", completed = true }
local found = 0
for _, offer in Jobs.offers(p, true, true, true) do
	assert((offer.secondCoatWall == 2) == (offer.id == id), "New flag changed wrong offer")
	if offer.secondCoatWall == 2 then
		found += 1
		assert(
			offer.unlocked and offer.reward == 600 and offer.xp == 140,
			"Two coats changed quote"
		)
	end
end
assert(found == 1, "Exactly one high-qualified offer expected")
for _, offer in Jobs.offers(p, true, true, false) do
	assert(offer.secondCoatWall == nil, "Flag OFF exposes extra coat")
end
assert(Jobs.accept(p, "job", id), "Sunroom unavailable")
local function work(name: string, enabled: boolean, cover: boolean?): Painting.State
	return Painting.new(
		"job",
		name,
		0,
		Config,
		{ primary = "warm-white", secondary = "mint" },
		Geometry.layout(id),
		true,
		cover,
		nil,
		enabled
	)
end
local function prep(w: Painting.State): ()
	assert(Painting.step(w, "inspect", nil, 0, true), "Inspect failed")
	for i = 1, 3 do
		assert(Painting.beginPreparation(w, i, 2 * i, true), "Scrape begin")
		assert(Painting.finishPreparation(w, i, 2 * i + 1, true), "Scrape end")
	end
	if w.coverState then
		assert(
			Painting.takeCloth(w, 8, true) and Painting.coverFurniture(w, 9, true),
			"Cover failed"
		)
	end
	assert(Painting.step(w, "prepare", nil, 10, true), "Protect floor failed")
end
local function stroke(w: Painting.State, at: number, last: number): number
	for i = 1, last do
		at += 2
		assert(
			Painting.batch(
				w,
				w.seq + 1,
				{ { u = ((i - 1) % 12 + 0.5) / 12, v = (math.floor((i - 1) / 12) + 0.5) / 8 } },
				true,
				at,
				true
			),
			"Real stroke failed"
		)
	end
	return at
end
local off = work("off", false)
prep(off)
assert(Painting.step(off, "choose", "warm-white", 10, true), "OFF first wall")
local legacyAt = stroke(off, 10, 96)
local legacyFirst = assert(Painting.checkpoint(off, legacyAt), "Legacy first wall failed")
assert(
	Painting.restore(off, legacyFirst) and Painting.nextSurface(off, "legacy-second", legacyAt + 1),
	"Legacy next failed"
)
assert(
	Painting.step(off, "choose", "mint", legacyAt + 2, true) and Painting.coatPass(off) == nil,
	"OFF final coat changed"
)
local w = work("start", true, true)
prep(w)
assert(
	Painting.step(w, "choose", "warm-white", 10, true) and Painting.coatPass(w) == nil,
	"First wall changed"
)
local at = stroke(w, 10, 96)
assert(Jobs.checkpoint(p, w, at), "First wall checkpoint failed")
local active = assert(p.jobs.active, "Missing job")
local first = assert(active.checkpoint, "Missing checked wall")
assert(#first.masks == 1 and p.wallet.dollars == 0, "Partial job paid")
assert(
	Painting.restore(w, first) and Painting.nextSurface(w, "coat-one", at + 1),
	"Next wall failed"
)
assert(not Painting.step(w, "choose", "rose", at + 2, true), "Wrong first-coat color accepted")
assert(
	Painting.step(w, "choose", "mint", at + 2, true) and Painting.coatPass(w) == "Coat1",
	"First coat absent"
)
assert(not Painting.verifyFirstCoat(w, "second", at + 20, true), "Timer-only check advanced")
at = stroke(w, at + 2, 95)
assert(w.count == 95 and not Painting.verifyFirstCoat(w, "second", at, true), "95/96 accepted")
assert(
	not Jobs.checkpoint(p, w, at) and not Painting.finish(w),
	"First coat wrote final checkpoint"
)
at += 2
assert(
	Painting.batch(w, w.seq + 1, { { u = 11.5 / 12, v = 7.5 / 8 } }, true, at, true),
	"Last first-coat stroke failed"
)
assert(w.count == 96 and not Jobs.checkpoint(p, w, at), "Full first coat reached storage")
assert(not Painting.verifyFirstCoat(w, w.workId, at, true), "Reused pass identity")
assert(not Painting.verifyFirstCoat(w, "second", at, false), "Distant first check")
local originalRadius, originalTool = w.config.rollerRadius, w.toolId
local mask = Painting.mask(w)
assert(Painting.verifyFirstCoat(w, "second", at, true), "First coat check failed")
assert(
	Painting.coatPass(w) == "Coat2"
		and w.workId == "second"
		and w.seq == 0
		and w.count == 0
		and w.firstCoatMask == mask
		and w.config.rollerRadius == originalRadius
		and w.toolId == originalTool,
	"First coat reused final coverage or tool"
)
assert(
	not Painting.verifyFirstCoat(w, "again", at, true) and not Painting.finish(w),
	"Repeat advanced or paid"
)
at = stroke(w, at, 76)
assert(not Jobs.checkpoint(p, w, at), "76 final cells accepted")
at += 2
assert(
	Painting.batch(w, w.seq + 1, { { u = 4.5 / 12, v = 6.5 / 8 } }, true, at, true),
	"77th second cell failed"
)
assert(Jobs.checkpoint(p, w, at), "Normal final threshold changed")
local second = assert(active.checkpoint, "Missing second checked wall")
assert(
	#second.masks == 2 and second.masks[1] == first.masks[1] and second.masks[2] ~= mask,
	"Wrong persisted masks"
)
assert(
	Painting.restore(w, second) and Painting.coatPass(w) == nil and w.secondCoatState == "Checked",
	"Final checkpoint failed"
)
assert(Jobs.submit(p, w, at + 1, true), "Final payout failed")
local balance = p.wallet.dollars
assert(
	balance == 600 and Jobs.submit(p, w, at + 2, true) and p.wallet.dollars == balance,
	"Duplicate or changed reward"
)
local grandfather = work("grandfather", true)
assert(
	Painting.restore(grandfather, second)
		and Painting.coatPass(grandfather) == nil
		and Painting.canTouchUp(grandfather, second),
	"Old checked two-wall mask replayed first coat"
)
assert(
	Painting.touchUp(grandfather, second, "refine", at + 3)
		and Painting.coatPass(grandfather) == nil,
	"Checked final touch-up acquired two coats"
)
local resume = work("resume", true)
assert(
	Painting.restore(resume, first)
		and resume.secondCoatState == "Pending"
		and Painting.nextSurface(resume, "resume-b", at + 3),
	"Old first checkpoint lost second-coat requirement"
)
assert(
	Painting.step(resume, "choose", "mint", at + 4, true) and Painting.coatPass(resume) == "Coat1",
	"Unchecked wall B resumed as second"
)
assert(Profile.decode(p, 7), "Existing reader failed")
assert(
	Coats.project("paint-sunroom-v1", 2, 2, string.rep("1", 96), 96),
	"Actual count projection failed"
)
assert(
	not Coats.project("paint-atelier-v1", 2, 2, string.rep("1", 96), 96),
	"Wrong contract projection accepted"
)
assert(
	not Coats.project(id, 2, 2, string.rep("1", 95) .. "0", 96),
	"False coverage projection accepted"
)
-- Same chosen wide roller persists across the work identity boundary.
local wide = work("wide", true)
assert(
	Painting.restore(wide, first) and Painting.nextSurface(wide, "wide-b", at + 1),
	"Wide fixture failed"
)
assert(
	Painting.tool(wide, "wide", 330) and Painting.step(wide, "choose", "mint", at + 2, true),
	"Wide selection failed"
)
local wideAt = stroke(wide, at + 2, 96)
assert(
	Painting.verifyFirstCoat(wide, "wide-final", wideAt, true)
		and wide.toolId == "wide"
		and wide.config.rollerRadius == Config.wideRollerRadius,
	"Second coat changed selected tool"
)
wide.firstCoatMask = nil
assert(
	Painting.reviewError(wide, wideAt + 20) == "Preparation",
	"Missing first-coat evidence allowed final check"
)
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
	assert(session.load(), "Memory profile load failed")
	return session
end
local s1 = open("one")
assert(
	s1.transact(function(profile)
		profile.progression.paintingXP = 330
		profile.onboarding = { step = "DONE", completed = true }
		return Jobs.accept(profile, "job", id)
	end),
	"Store acceptance failed"
)
local volatile = work("stored-first", true)
prep(volatile)
assert(Painting.step(volatile, "choose", "warm-white", 10, true), "Stored first wall choice")
local t = stroke(volatile, 10, 96)
assert(
	s1.transact(function(profile)
		return Jobs.checkpoint(profile, volatile, t)
	end),
	"Store first wall save failed"
)
local old = assert(s1.read(), "Memory read failed")
local oldJob = assert(old.jobs.active, "Accepted lost")
local oldSave = assert(oldJob.checkpoint, "First wall lost")
assert(
	Painting.restore(volatile, oldSave) and Painting.nextSurface(volatile, "before-coat", t + 1),
	"Store wall two"
)
assert(Painting.step(volatile, "choose", "mint", t + 2, true), "Store first coat")
t = stroke(volatile, t + 2, 96)
assert(Painting.verifyFirstCoat(volatile, "volatile-new", t, true), "Volatile first coat")
t = stroke(volatile, t, 10)
assert(s1.close(), "First release failed")
local s2 = open("two")
local loaded = assert(s2.read(), "Rejoin failed")
local loadedJob = assert(loaded.jobs.active, "Job lost")
local loadedSave = assert(loadedJob.checkpoint, "Saved wall lost")
assert(#loadedSave.masks == 1 and loaded.wallet.dollars == 0, "Volatile coats persisted or paid")
local fresh = work("fresh", true)
assert(
	Painting.restore(fresh, loadedSave)
		and fresh.secondCoatState == "Pending"
		and Painting.nextSurface(fresh, "fresh-b", t + 1),
	"Checked wall did not resume"
)
assert(
	Painting.step(fresh, "choose", "mint", t + 2, true) and Painting.coatPass(fresh) == "Coat1",
	"Unchecked second wall skipped first coat"
)
t = stroke(fresh, t + 2, 96)
assert(Painting.verifyFirstCoat(fresh, "fresh-final", t, true), "Rejoined first coat")
t = stroke(fresh, t, 96)
assert(
	s2.transact(function(profile)
		return Jobs.checkpoint(profile, fresh, t)
	end),
	"Final checked wall save"
)
assert(s2.close(), "Second release failed")
local s3 = open("three")
local finished = assert(s3.read(), "Checked reload failed")
local finishedJob = assert(finished.jobs.active, "Checked job lost")
local finishedSave = assert(finishedJob.checkpoint, "Checked final mask lost")
local final = work("final", true)
assert(
	Painting.restore(final, finishedSave)
		and final.secondCoatState == "Checked"
		and Painting.allReady(final),
	"Checked reload repeated coat"
)
local offReader = work("off-reader", false)
assert(
	Painting.restore(offReader, finishedSave) and Painting.allReady(offReader),
	"OFF reader refused ON checkpoint"
)
assert(finished.wallet.dollars == 0 and s3.transact(function(profile)
	return Jobs.submit(profile, final, t + 1, true)
end), "Final explicit handover failed")
local paid = assert(s3.read(), "Paid profile lost")
assert(
	paid.wallet.dollars == 720 and paid.progression.paintingXP == 470,
	"Perfect final reward changed"
)
assert(
	s3.transact(function(profile)
		return Jobs.submit(profile, final, t + 2, true)
	end),
	"Repeat receipt failed"
)
local repeated = assert(s3.read(), "Repeated receipt profile lost")
assert(
	repeated.wallet.dollars == 720 and repeated.progression.paintingXP == 470,
	"Duplicate final payout"
)
assert(s3.close(), "Third release failed")
print(
	"PASS AdvancedFinishCoats: exact offer, real 96-cell first coat and separate ordinary final pass/checkpoints/payout"
)
