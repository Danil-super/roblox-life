--!strict
local Painting = require("../src/server/Domain/Painting")
local Jobs = require("../src/server/Domain/Jobs")
local Profile = require("../src/server/Domain/Profile")
local Config = require("../src/shared/PaintConfig")
local Geometry = require("../src/shared/PaintGeometry")
local Zones = require("../src/shared/PrimerZones")
local target = assert(Zones.target(Config.columns, Config.rows), "Actual primer target missing")
assert(
	target.count == 32 and #target.mask == 96,
	"Three actual scraped areas did not produce 32 cells"
)
for row = 1, Config.rows do
	for col = 1, Config.columns do
		local expected = row >= 3
			and row <= 6
			and table.find({ 2, 3, 4, 6, 7, 9, 10, 11 }, col) ~= nil
		local index = (row - 1) * Config.columns + col
		assert((target.mask:sub(index, index) == "1") == expected, "Wrong repaired-area cell")
	end
end
local id = "paint-atelier-v1"
local p = Profile.new(13)
p.progression.paintingXP = 470
for _, offer in Jobs.offers(p, true, true) do
	assert(offer.primerRequired == nil, "Pre-DONE player gained primer")
end
p.onboarding = { step = "DONE", completed = true }
local found = 0
for _, offer in Jobs.offers(p, true, true) do
	assert((offer.primerRequired == true) == (offer.id == id), "Wrong primer offer")
	if offer.primerRequired then
		found += 1
		assert(offer.reward == 650 and offer.xp == 160, "Primer changed quote")
	end
end
assert(found == 1, "Exactly one high-qualified offer expected")
for _, offer in Jobs.offers(p, true, false) do
	assert(offer.primerRequired == nil, "OFF exposes primer")
end
assert(Jobs.accept(p, "job", id), "Atelier ordinary offer unavailable")
local function work(name: string, cover: boolean?, primer: boolean?): Painting.State
	return Painting.new(
		"job",
		name,
		0,
		Config,
		{ primary = "rose", secondary = "warm-white" },
		Geometry.layout(id),
		true,
		cover,
		if primer then target.mask else nil
	)
end
local function prep(w: Painting.State): ()
	assert(Painting.step(w, "inspect", nil, 0, true), "Inspect failed")
	for i = 1, 3 do
		assert(Painting.beginPreparation(w, i, 2 * i, true), "Scrape begin")
		assert(Painting.finishPreparation(w, i, 2 * i + 1, true), "Scrape end")
	end
end
local off = work("off", false, false)
prep(off)
assert(
	Painting.step(off, "prepare", nil, 8, true)
		and off.phase == "ChooseMaterial"
		and Painting.primerProgress(off) == nil,
	"OFF default changed"
)
local combined = work("both", true, true)
prep(combined)
assert(not Painting.beginPrimer(combined, "prime", 8, true), "Skipped required chair cover")
assert(
	Painting.takeCloth(combined, 8, true) and Painting.coverFurniture(combined, 9, true),
	"Cover side failed"
)
assert(Painting.beginPrimer(combined, "prime", 10, true), "Combined prep failed")
local w = work("before-primer", false, true)
prep(w)
assert(not Painting.step(w, "prepare", nil, 8, true), "Generic prepare skipped primer")
assert(not Painting.beginPrimer(w, "before-primer", 8, true), "Reused work ID")
assert(
	not Painting.beginPrimer(w, "prime", 8, false) and Painting.beginPrimer(w, "prime", 8, true),
	"Actual primer start guard failed"
)
assert(
	w.phase == "Painting" and w.workId == "prime" and w.config.colorId == "rose",
	"Primer changed final color"
)
assert(not Painting.step(w, "choose", "rose", 9, true), "Primer skipped to final material")
assert(not Painting.verifyPrimer(w, "finish", 9, true), "Empty primer verified")
local at = 10
-- Real stroke outside target must be valid physical ink but not target progress.
assert(Painting.batch(w, 1, { { u = 0.02, v = 0.02 } }, true, at, true), "Outside stroke rejected")
local prog = assert(Painting.primerProgress(w), "Primer progress missing")
assert(prog.covered == 0 and w.count > 0, "Outside repaired areas credited or fake visual")
assert(not Jobs.checkpoint(p, w, at), "Primer wrote a final checkpoint")
for row = 3, 6 do
	for col = 1, Config.columns do
		local index = (row - 1) * Config.columns + col
		if target.mask:sub(index, index) == "1" and index ~= 71 then
			at += 2
			assert(
				Painting.batch(
					w,
					w.seq + 1,
					{ { u = (col - 0.5) / Config.columns, v = (row - 0.5) / Config.rows } },
					true,
					at,
					true
				),
				"Real primer stroke failed"
			)
		end
	end
end
prog = assert(Painting.primerProgress(w), "Primer progress missing")
assert(prog.covered == 31 and not Painting.verifyPrimer(w, "finish", at, true), "31/32 accepted")
at += 2
assert(
	Painting.batch(w, w.seq + 1, { { u = 10.5 / 12, v = 5.5 / 8 } }, true, at, true),
	"Last repaired cell rejected"
)
prog = assert(Painting.primerProgress(w), "Primer progress after last cell missing")
assert(
	prog.covered == 32 and prog.targetCount == 32 and w.count >= 32,
	"Real primer did not cover all repairs"
)
assert(
	not Jobs.checkpoint(p, w, at) and not Painting.finish(w),
	"Primer completion saved or paid as final"
)
assert(not Painting.verifyPrimer(w, "prime", at, true), "Same work token verified primer")
assert(not Painting.verifyPrimer(w, "finish", at, false), "Unverified actor completed primer")
local primerMask = Painting.mask(w)
assert(Painting.verifyPrimer(w, "finish", at, true), "Real confirmed primer did not advance")
assert(
	w.phase == "ChooseMaterial"
		and w.workId == "finish"
		and w.count == 0
		and w.seq == 0
		and w.primerMask == primerMask
		and Painting.primerProgress(w) == nil,
	"Primer reused final coverage or lost real undercoat"
)
assert(not Painting.verifyPrimer(w, "again", at, true), "Primer repeat advanced")
assert(
	p.wallet.dollars == 0 and p.jobs.active and p.jobs.active.checkpoint == nil,
	"Primer paid or saved"
)
local function coat(s: Painting.State, color: string, now: number, rows: number?): number
	assert(Painting.step(s, "choose", color, now, true), "Final material failed")
	for row = 1, rows or Config.rows do
		local points = {}
		for col = 1, Config.columns do
			table.insert(
				points,
				{ u = (col - 0.5) / Config.columns, v = (row - 0.5) / Config.rows }
			)
		end
		assert(
			Painting.batch(s, s.seq + 1, points, true, now + row * 2, true),
			"Final stroke failed"
		)
	end
	return now + (rows or Config.rows) * 2
end
at = coat(w, "rose", at + 1)
assert(Jobs.checkpoint(p, w, at), "Final first coat checkpoint failed")
local active = assert(p.jobs.active, "Missing job")
local first = assert(active.checkpoint, "Missing first mask")
assert(#first.masks == 1 and first.masks[1] ~= primerMask, "Persisted primer instead of final mask")
assert(Profile.decode(p, 13), "Existing schema failed")
local rejoined = work("rejoin", false, true)
assert(
	Painting.restore(rejoined, first)
		and rejoined.primerState == "Verified"
		and rejoined.primerMask == nil,
	"Checked final wall repeated primer"
)
assert(
	Painting.nextSurface(rejoined, "second", 1) and rejoined.phase == "ChooseMaterial",
	"Checked primer repeated on second"
)
at = coat(rejoined, "warm-white", 2)
assert(Jobs.checkpoint(p, rejoined, at), "Second ordinary wall checkpoint failed")
local finalJob = assert(p.jobs.active, "Second job missing")
local finalMask = assert(finalJob.checkpoint, "Second checked mask missing")
assert(Painting.restore(rejoined, finalMask), "Restore completed walls failed")
assert(Jobs.submit(p, rejoined, at + 1, true), "Whole ordinary job unpaid")
local balance = p.wallet.dollars
assert(Jobs.submit(p, rejoined, at + 2, true) and p.wallet.dollars == balance, "Duplicate payout")
local legacy = work("legacy", false, false)
prep(legacy)
assert(Painting.step(legacy, "prepare", nil, 8, true), "Legacy prepare")
at = coat(legacy, "rose", 8, 7)
local saved = assert(Painting.checkpoint(legacy, at), "Legacy checkpoint")
local old = work("old-rejoin", false, true)
assert(
	Painting.restore(old, saved) and old.primerState == "Verified",
	"Legacy final checkpoint not grandfathered"
)
assert(
	Painting.canTouchUp(old, saved) and Painting.touchUp(old, saved, "refine", at + 1),
	"Legacy final touch-up changed"
)
assert(Painting.primerProgress(old) == nil and old.count == 84, "Touch-up replayed primer")
for col = 1, Config.columns do
	at += 2
	assert(
		Painting.batch(
			old,
			old.seq + 1,
			{ { u = (col - 0.5) / 12, v = 7.5 / 8 } },
			true,
			at + 2,
			true
		),
		"Legacy touch-up stroke failed"
	)
end
assert(old.count == 96 and Painting.checkpoint(old, at + 3), "Legacy touch-up checkpoint failed")
for _, bad in { "bad", string.rep("0", 96), string.rep("1", 95) } do
	assert(not pcall(function()
		return Painting.new(
			"job",
			"bad",
			0,
			Config,
			{ primary = "rose", secondary = "warm-white" },
			Geometry.layout(id),
			true,
			false,
			bad
		)
	end), "Malformed target accepted")
end
assert(
	not Zones.project(12, 8, primerMask, target.mask, 32, 31),
	"False claimed target progress displayed"
)
assert(
	not Zones.project(12, 8, primerMask, string.rep("1", 96), 96, 96),
	"Fake target geometry accepted"
)
local unchecked = work("unchecked", false, true)
assert(
	unchecked.phase == "Inspect"
		and unchecked.primerState == "Pending"
		and unchecked.primerMask == nil,
	"Unchecked primer was persisted"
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
local function prime(s: Painting.State): number
	prep(s)
	assert(Painting.beginPrimer(s, "primed-pass", 8, true), "Primer start failed")
	local t = 8
	for row = 3, 6 do
		for col = 1, 12 do
			if target.mask:sub((row - 1) * 12 + col, (row - 1) * 12 + col) == "1" then
				t += 2
				assert(
					Painting.batch(
						s,
						s.seq + 1,
						{ { u = (col - 0.5) / 12, v = (row - 0.5) / 8 } },
						true,
						t,
						true
					),
					"Primer stroke failed"
				)
			end
		end
	end
	assert(Painting.verifyPrimer(s, "final-pass", t, true), "Primer check failed")
	return t
end
local firstSession = open("first")
assert(
	firstSession.transact(function(profile)
		profile.progression.paintingXP = 470
		profile.onboarding = { step = "DONE", completed = true }
		return Jobs.accept(profile, "job", id)
	end),
	"Store acceptance failed"
)
local prior = work("prior", false, true)
prime(prior)
assert(firstSession.close(), "First release failed")
local secondSession = open("second")
local reloaded = assert(secondSession.read(), "Reload failed")
assert(
	reloaded.jobs.active and not reloaded.jobs.active.checkpoint and reloaded.wallet.dollars == 0,
	"Transient primer survived rejoin"
)
local replay = work("replay", false, true)
assert(
	replay.primerState == "Pending" and replay.phase == "Inspect",
	"Unchecked primer replayed as complete"
)
local doneAt = coat(replay, "rose", prime(replay) + 1)
assert(
	secondSession.transact(function(profile)
		return Jobs.checkpoint(profile, replay, doneAt)
	end),
	"Final first coat save failed"
)
assert(secondSession.close(), "Second release failed")
local thirdSession = open("third")
local confirmed = assert(thirdSession.read(), "Checked reload failed")
local accepted = assert(confirmed.jobs.active, "Accepted job lost")
local mask = assert(accepted.checkpoint, "Final first coat mask lost")
local recovered = work("recovered", false, true)
assert(
	Painting.restore(recovered, mask)
		and recovered.primerState == "Verified"
		and recovered.primerMask == nil,
	"Checked first coat repeated primer"
)
assert(
	confirmed.wallet.dollars == 0 and not Jobs.submit(confirmed, recovered, doneAt + 1, true),
	"Partial job paid"
)
assert(thirdSession.close(), "Third release failed")
print(
	"PASS AdvancedPrimer: actual target and stroke coverage, qualified gates, fresh pass identity, v27 compatibility and final payout"
)
