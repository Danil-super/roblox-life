--!strict
local Profile = require("../src/server/Domain/Profile")
local Codec = require("../src/server/Domain/OwnWorkshopCodec")
local Furniture = require("../src/server/Domain/Furniture")
local Economy = require("../src/server/Domain/Economy")
local Config = require("../src/server/Domain/EconomyConfig")
local Catalog = require("../src/server/Domain/WorkwearCatalog")
local Workwear = require("../src/server/Domain/Workwear")
local Store = require("../src/server/Domain/ProfileStore")

local modelVersion = Config.catalog["floor-plant-v1"].modelVersion
-- Synthetic history only; this does not authorize or create a workshop.
local history = assert(
	Codec.history({
		{
			quoteId = "test-q",
			catalogId = "test-w",
			templateId = "test-room",
			templateVersion = 2,
			dollars = 1,
		},
	}, {
		{
			templateId = "test-room",
			templateVersion = 2,
			catalogItemId = "floor-plant-v1",
			modelVersion = modelVersion,
		},
	}),
	"Synthetic registry is unavailable"
)
local pose = { x = 8, z = 6, rotationY = 0, mode = "Grid" }
local function make(): Profile.Profile
	local p = Profile.new(311)
	p.onboarding = { step = "DONE", completed = true }
	p.wallet.dollars = 1500
	p.progression.xp = 610
	p.progression.reputation = 7
	assert(
		Economy.purchase(p, "workshop-plant-fixture", "floor-plant-v1", "held", 10),
		"Could not purchase existing inventory item"
	)
	assert(
		Economy.purchase(p, "archive-plant-fixture", "floor-plant-v1", "alternate", 11),
		"Could not purchase alternate inventory item"
	)
	assert(
		Economy.purchase(p, "stored-plant-fixture", "floor-plant-v1", "ordinary", 12),
		"Could not purchase ordinary inventory item"
	)
	p.housing.wallFinish, p.housing.floorFinish = "wallLinen", "floorOak"
	p.housing.lease = {
		remaining = 0,
		archive = {
			wallFinish = "wallLinen",
			floorFinish = "floorOak",
			placements = {
				alternate = { x = -10, y = 0, z = -6, rotationY = 0, roomTemplateVersion = 1 },
			},
		},
	}
	p.schemaVersion = 29
	p.ownWorkshop = {
		deed = {
			ownerUserId = 311,
			operationId = "personal-workshop:311",
			requestId = "test-workshop",
			quoteId = "test-q",
			catalogId = "test-w",
			templateId = "test-room",
			templateVersion = 2,
			paidDollars = 1,
			acquiredAt = 9,
		},
		revision = 3,
		placements = {
			held = {
				x = pose.x,
				y = 0,
				z = pose.z,
				rotationY = pose.rotationY,
				workshopTemplateVersion = 2,
			},
		},
	}
	return assert(Profile.decode(p, 311, history), "Valid read-only v29 fixture failed")
end
local function canonical(raw: unknown): string
	if type(raw) == "string" then
		return string.format("%q", raw)
	end
	if type(raw) ~= "table" then
		return tostring(raw)
	end
	local entries: { string } = {}
	for key, val in next, raw :: { [unknown]: unknown } do
		table.insert(entries, canonical(key) .. "=" .. canonical(val))
	end
	table.sort(entries)
	return "{" .. table.concat(entries, ";") .. "}"
end
local function guard(p: Profile.Profile, id: string, revision: number)
	local before = canonical(p)
	local valid, why = Furniture.validate(p, id, pose, revision)
	assert(
		valid == nil and why == "NotOwned",
		"Home preview must deny nonselectable item before stale/same-pose paths"
	)
	local placed, placeWhy = Furniture.place(p, id, pose, revision)
	assert(not placed and placeWhy == "NotOwned", "Home place must deny nonselectable item")
	local stored, storeWhy = Furniture.store(p, id, revision)
	assert(
		not stored and storeWhy == "NotOwned",
		"Home store must not falsely confirm nonselectable item"
	)
	assert(
		canonical(p) == before,
		"Refusal changed profile, receipt, workshop, history, money, XP or revisions"
	)
end
local p = make()
-- The home-only projection cannot be treated as purchase history. The actual
-- economy still finds the permanent owned item and returns its exact old
-- receipt on replay. A future writable workshop needs separate client proof.
local beforePurchaseReplay = canonical(p)
local receipt = assert(
	Economy.purchase(p, "workshop-plant-fixture", "floor-plant-v1", "do-not-mint", 999),
	"Replay lost actual ownership proof"
)
assert(
	receipt.itemInstanceId == "held"
		and receipt.operationId == "purchase:workshop-plant-fixture"
		and receipt.at == 10
		and receipt.dollarsDelta == -p.inventory.held.paidDollars,
	"Old paid replay did not return exact original receipt"
)
assert(
	canonical(p) == beforePurchaseReplay and p.inventory["do-not-mint"] == nil,
	"Held-item old request replay minted or debited again"
)

assert(
	Furniture.inWorkshop(p, "held") and not Furniture.homeEligible(p, "held"),
	"Persisted workshop placement must reserve the exact ID"
)
assert(
	p.inventory.held
		and Furniture.homeEligible(p, "ordinary")
		and Furniture.homeEligible(p, "alternate"),
	"Other owned inventory, including alternate apartment pose, must remain home-eligible"
)
assert(not Furniture.homeEligible(p, "foreign"), "Foreign ID cannot become home eligible")
for _, revision in { p.housing.revision, p.housing.revision + 1, -1, 0 / 0 } do
	guard(p, "held", revision)
	guard(p, "foreign", revision)
end

-- Corrupt overlaps never decode. If a stale direct caller nevertheless has
-- such a table, the exact held ID is still denied BEFORE same-pose/no-op checks.
local badCurrent = Profile.copy(p, history)
badCurrent.housing.placements.held =
	{ x = pose.x, y = 0, z = pose.z, rotationY = pose.rotationY, roomTemplateVersion = 1 }
assert(
	not Profile.decode(badCurrent, 311, history),
	"Reader must reject simultaneous current home and workshop placement"
)
guard(badCurrent, "held", badCurrent.housing.revision)
guard(badCurrent, "held", badCurrent.housing.revision + 1)
local badArchive = Profile.copy(p, history)
assert(badArchive.housing.lease, "Archive fixture missing").archive.placements.held =
	{ x = pose.x, y = 0, z = pose.z, rotationY = pose.rotationY, roomTemplateVersion = 1 }
assert(
	not Profile.decode(badArchive, 311, history),
	"Reader must reject overlap with an inactive rental archive"
)
guard(badArchive, "held", badArchive.housing.revision)

-- Ordinary alternative layouts are still legitimate, not simultaneous workshop
-- placement. These are isolated pure calls; actual Store remains non-writable.
local money, xp, schema = p.wallet.dollars, p.progression.xp, p.schemaVersion
local extension = canonical(assert(p.ownWorkshop, "Missing workshop"))
local archive = assert(p.housing.lease, "Missing archive").archive
local archivePose = canonical(archive.placements.alternate)
assert(
	Furniture.place(p, "alternate", pose, p.housing.revision),
	"Archived ordinary item no longer placeable in dorm"
)
local rev = p.housing.revision
assert(
	Furniture.place(p, "alternate", pose, rev - 1) and p.housing.revision == rev,
	"Ordinary exact-placement replay rewrote room"
)
assert(Profile.decode(p, 311, history), "Alternate home layouts sharing an ordinary ID must decode")
assert(
	canonical(archive.placements.alternate) == archivePose,
	"Ordinary placement rewrote archived pose"
)
assert(Furniture.store(p, "alternate", rev), "Ordinary active store failed")
local storedRev = p.housing.revision
assert(
	Furniture.store(p, "alternate", rev) and p.housing.revision == storedRev,
	"Ordinary stored replay should stay no-op"
)
assert(
	p.housing.placements.alternate == nil and canonical(archive.placements.alternate) == archivePose,
	"Ordinary store changed alternate archive"
)
assert(
	p.wallet.dollars == money
		and p.progression.xp == xp
		and p.schemaVersion == schema
		and canonical(p.ownWorkshop) == extension,
	"Home eligibility changed workshop or economy"
)
assert(
	p.inventory.held and #p.recentOperations == 3,
	"Workshop-held property or historical purchases disappeared"
)

-- Pure Workwear purchase can only raise a schema. This does not open a
-- v29 persistence capability; test the old acquisition and a synthetic v29.
local old = Profile.new(311)
old.onboarding = { step = "DONE", completed = true }
old.schemaVersion = 27
old.wallet.dollars = Catalog.price
assert(
	Workwear.buy(old, 50) and old.schemaVersion == 28 and old.wallet.dollars == 0,
	"Existing v27 -> v28 workwear behavior changed"
)
local before = p.wallet.dollars
assert(
	Workwear.buy(p, 50) and p.schemaVersion == 29 and p.wallet.dollars == before - Catalog.price,
	"Workwear must not downgrade synthetic v29"
)
assert(
	not Workwear.buy(p, 51) and p.wallet.dollars == before - Catalog.price,
	"Workwear replay debited again"
)
assert(
	canonical(p.ownWorkshop) == extension and p.progression.xp == xp and #p.recentOperations == 3,
	"Workwear changed workshop, old receipts or XP"
)
assert(Workwear.setEquipped(p, true), "Existing outfit equip failed")
p = assert(
	Profile.decode(p, 311, history),
	"v29 with actual pure Workwear mutation must remain readable"
)
assert(
	assert(p.workwear, "Missing owned outfit").equipped and p.schemaVersion == 29,
	"Optional v29 outfit or version lost"
)

local raw: unknown = {
	recordVersion = 1,
	profile = p,
	fence = 2,
	leaseOwner = "same",
	leaseUntil = 2000,
	commitId = "same:1",
}
local savedRaw = canonical(raw)
local commits, callbacks = 0, 0
local adapter: Store.Adapter = {
	update = function(_key, transform)
		local result = transform(raw)
		if result ~= nil then
			commits += 1
			raw = result
		end
		return true, result
	end,
}
local session = Store.new(adapter, 311, "same", function()
	return 1000
end, 60, history)
local loaded, reason = session.load()
assert(
	not loaded and reason == "UnsupportedWritableVersion" and not session.read(),
	"Monotonic pure writer cannot open v29 gameplay session"
)
assert(
	not session.transact(function()
			callbacks += 1
			return true
		end)
		and callbacks == 0
		and commits == 0
		and canonical(raw) == savedRaw,
	"R2a accidentally enabled actual v29 profile/lease writes"
)
print(
	"PASS R2a: persisted workshop-held ID guarded before home preview/place/store retries, alternate layouts and old economy preserved, Workwear monotonic, v29 Store fenced"
)
