--!strict
local Profile = require("../src/server/Domain/Profile")
local Economy = require("../src/server/Domain/Economy")
local Config = require("../src/server/Domain/EconomyConfig")
local Jobs = require("../src/server/Domain/Jobs")
local Geometry = require("../src/shared/PaintGeometry")
local Mastery = require("../src/shared/PaintingMastery")
local Paint = require("../src/shared/PaintConfig")
local Strings = require("../src/shared/Strings")
local Types = require("../src/shared/JobTypes")
local Rooms = require("../src/server/Domain/ClientRoomConfig")

local function rotating(p: Profile.Profile): Jobs.Offer?
	for _, offer in Jobs.offers(p) do
		if offer.rotating then
			return offer
		end
	end
	return nil
end

local visited: { [string]: boolean } = {}
for owner = 1, 256 do
	local p = Profile.new(owner)
	p.progression.paintingXP = 50
	assert(not rotating(p), "Local job bypassed training")
	p.onboarding = { step = "DONE", completed = true }
	p.progression.paintingXP = 49
	assert(not rotating(p), "Local job bypassed painting experience")
	p.progression.paintingXP = 50
	local offer = assert(rotating(p), "Missing neighborhood offer")
	visited[offer.id] = true
	local clientOffers: { Types.Offer } = {}
	for _, item in Jobs.offers(p) do
		local public: Types.Offer = {
			id = item.id,
			titleKey = item.titleKey,
			briefKey = item.briefKey,
			colorId = item.colorId,
			requiredXP = item.requiredXP,
			unlocked = item.unlocked,
			reward = item.reward,
			xp = item.xp,
			rotating = item.rotating,
		}
		table.insert(clientOffers, public)
	end
	local projected = Mastery.evaluate(50, clientOffers, true, 0)
	assert(
		projected.total == 6 and projected.recommendedId == "paint-mint-v1",
		"Rotating task replaced a career milestone"
	)
	local contract = Config.contracts[offer.id]
	assert(
		Paint.palette[offer.colorId] and Rooms[contract.roomStyle],
		"Offer used an unknown material or layout"
	)
	assert(
		#assert(Geometry.layout(offer.id), "Missing layout") == 1,
		"Local offers need a single reachable wall"
	)
	for _, language in { "ru", "en" } do
		assert(
			Strings.text(language, offer.titleKey) ~= offer.titleKey
				and Strings.text(language, offer.briefKey) ~= offer.briefKey,
			"Missing localized brief"
		)
	end
	for _, id in Config.neighborhood do
		if id ~= offer.id then
			assert(not Jobs.accept(p, "fake-neighbor", id), "Unlisted neighborhood offer accepted")
		end
	end
	assert(Jobs.accept(p, "first-neighbor", offer.id), "Visible neighborhood offer rejected")
	assert(
		Jobs.cancel(p, "first-neighbor") and assert(rotating(p), "Offer lost").id == offer.id,
		"Cancellation rotated the offer"
	)
	assert(Jobs.accept(p, "paid-neighbor", offer.id), "Visible offer could not be resumed")
	p = Profile.copy(p)
	local job = assert(p.jobs.active, "Active job lost on reload")
	assert(job.templateId == offer.id, "Reload substituted another template")
	job.status = "ReadyForInspection"
	assert(Economy.completeJob(p, job.id, 1) ~= nil, "Neighborhood commission could not pay")
	assert(Economy.completeJob(p, job.id, 2) ~= nil, "Settled receipt could not be replayed")
	assert(
		p.wallet.dollars == offer.reward and p.progression.paintingXP == 50 + offer.xp,
		"Advertised reward changed or paid twice"
	)
	assert(
		assert(rotating(p), "Next offer lost").id ~= offer.id,
		"Payment did not rotate the offer"
	)
	assert(
		assert(rotating(Profile.copy(p)), "Offer lost on reload").id
			== assert(rotating(p), "Offer lost").id,
		"Rotation changed on reload"
	)
end
for _, id in Config.neighborhood do
	assert(visited[id], "A configured variant never appeared")
end
print(
	"PASS neighborhood: 256 deterministic seeds, eligibility, template validation, reload, cancellation and one paid rotation"
)
