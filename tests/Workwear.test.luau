--!strict
local Profile = require("../src/server/Domain/Profile")
local Jobs = require("../src/server/Domain/Jobs")
local Economy = require("../src/server/Domain/Economy")
local Catalog = require("../src/server/Domain/WorkwearCatalog")
local Workwear = require("../src/server/Domain/Workwear")
local Store = require("../src/server/Domain/ProfileStore")
local Config = require("../src/server/Domain/EconomyConfig")

local function player(): Profile.Profile
	local p = Profile.new(311)
	p.onboarding = { step = "DONE", completed = true }
	p.wallet.dollars = 600
	return p
end

local fresh = Profile.new(311)
assert(not Workwear.buy(fresh, 100), "Pre-onboarding profiles must not buy workwear")
local poor = player()
poor.wallet.dollars = Catalog.price - 1
assert(not Workwear.buy(poor, 100), "Insufficient balance paid for a cosmetic")
assert(
	poor.wallet.dollars == Catalog.price - 1 and poor.schemaVersion == 3,
	"Rejected purchase changed balance or schema"
)
assert(not Workwear.setEquipped(poor, true), "Cannot put on another player's/unowned cosmetic")

local combined = player()
combined.progression.xp = Config.proRoller.xp
combined.progression.paintingXP = Config.proRoller.xp
combined.stoolsBuilt = 2
assert(
	Jobs.accept(combined, "combined-work", "paint-duo-v1"),
	"Could not accept the saved painting fixture"
)
assert(
	Economy.acquireRoller(combined, "combined-work", false),
	"Could not rent the roller in the fixture"
)
combined.schemaVersion = Profile.CHECKPOINT_SCHEMA_VERSION
local mask = string.rep("1", 84) .. string.rep("0", 12)
assert(combined.jobs.active, "Accepted paint job is missing").checkpoint =
	{ columns = 12, rows = 8, masks = { mask } }
local old = Profile.copy(combined)
assert(
	Profile.CHECKPOINT_SCHEMA_VERSION == 27 and old.schemaVersion == 27 and not old.workwear,
	"Existing checked wall must remain v27 without workwear"
)
assert(not Workwear.buy(combined, 0), "Purchase without a valid server time")
assert(Workwear.buy(combined, 100), "Legitimate cosmetic purchase failed")
assert(
	combined.schemaVersion == 28 and combined.wallet.dollars == old.wallet.dollars - Catalog.price,
	"First purchase must write v28 and deduct exactly the server price"
)
local proof = assert(combined.workwear, "Purchase did not record its durable ownership proof")
assert(
	proof.catalogId == Catalog.id and proof.paidDollars == Catalog.price and proof.acquiredAt == 100,
	"Ownership must preserve the purchased SKU, server price and purchase time"
)
assert(not proof.equipped, "Buy and put on must remain separate choices")
assert(not Workwear.buy(combined, 101), "Repeat purchase charged an already owned item")
assert(
	Workwear.setEquipped(combined, true) and not Workwear.setEquipped(combined, true),
	"Equip must change state once and reject repeats"
)
local updated = Profile.copy(combined)
local job = assert(updated.jobs.active, "Purchasing workwear dropped the active paint job")
assert(
	assert(job.checkpoint, "Saved wall checkpoint went missing").masks[1] == mask and job.proRental,
	"Purchasing workwear changed wall coverage or roller rental"
)
assert(
	updated.stoolsBuilt == 2 and updated.progression.xp == old.progression.xp,
	"Workwear changed job counters or XP"
)
assert(
	updated.housing.floorFinish == old.housing.floorFinish
		and #updated.recentOperations == #old.recentOperations,
	"Workwear changed the floor finish or the existing receipts list"
)
assert(
	assert(updated.workwear, "Reload dropped the owned outfit").equipped,
	"Reload dropped the equipped state"
)
assert(
	Workwear.setEquipped(updated, false) and not Workwear.setEquipped(updated, false),
	"Unequip must change state once and reject repeats"
)
assert(
	not assert(Profile.copy(updated).workwear, "Unequip removed the owned outfit").equipped,
	"Removing the visual must retain ownership"
)
assert(
	updated.wallet.dollars == old.wallet.dollars - Catalog.price,
	"Unequip must not charge or refund anything"
)

local malformed = Profile.copy(combined)
assert(malformed.workwear, "Malformed-profile fixture needs a purchase proof").catalogId =
	"foreign-item"
assert(not Profile.decode(malformed, 311), "Malformed SKU was accepted")
malformed.workwear = nil
assert(not Profile.decode(malformed, 311), "v28 without its ownership proof was accepted")
malformed.workwear = proof
malformed.schemaVersion = 27
assert(not Profile.decode(malformed, 311), "Outfit was silently accepted in v27")
malformed.schemaVersion = 29
assert(not Profile.decode(malformed, 311), "Unknown version was accepted")

local record: unknown
local loseReply = false
local adapter: Store.Adapter = {
	update = function(key, apply)
		assert(key == "player:311", "Workwear transaction targeted the wrong player key")
		local nextRecord = apply(record)
		if nextRecord ~= nil then
			record = nextRecord
		end
		if loseReply then
			loseReply = false
			return false, nil
		end
		return true, nextRecord
	end,
}
local now = 111
local a = Store.new(adapter, 311, "one", function()
	return now
end, 120)
assert(a.load(), "Could not acquire the initial profile lease")
assert(
	a.transact(function(profile)
		profile.onboarding = { step = "DONE", completed = true }
		profile.wallet.dollars = 300
		profile.schemaVersion = 27
		return true
	end),
	"Could not save an eligible v27 fixture"
)
loseReply = true
assert(not a.transact(function(profile)
	return Workwear.buy(profile, now)
end) and a.status() == "Uncertain", "A lost reply must leave the purchase pending confirmation")
assert(not a.read(), "Unconfirmed outfit was exposed to the UI")
assert(
	a.retry()
		and assert(a.read(), "Could not read the confirmed purchase").wallet.dollars
			== 300 - Catalog.price,
	"Purchase retry duplicated debit"
)
assert(
	a.transact(function(profile)
		return Workwear.setEquipped(profile, true)
	end),
	"Could not save the selected outfit before closing"
)
assert(a.close(), "Could not release the first profile lease cleanly")
now = 113
local b = Store.new(adapter, 311, "two", function()
	return now
end, 120)
assert(b.load(), "Could not acquire the profile again after reconnecting")
assert(
	assert(
		assert(b.read(), "Rejoined profile is unreadable").workwear,
		"Rejoin dropped workwear ownership"
	).equipped
		and assert(b.read(), "Rejoined wallet is unreadable").wallet.dollars
			== 300 - Catalog.price,
	"Rejoin changed the equipped state or the single-debit balance"
)
assert(not b.transact(function(profile)
	return Workwear.buy(profile, now)
end), "Rejoin replay charged a second time")
print(
	"PASS Workwear: single cosmetic purchase, strict v28 reader, v27 checkpoint, lost reply and rejoin"
)
