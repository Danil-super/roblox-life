--!strict
local Profile = require("../src/server/Domain/Profile")
local Codec = require("../src/server/Domain/OwnWorkshopCodec")
local Economy = require("../src/server/Domain/Economy")
local Held = require("../src/server/Domain/HeldPurchaseProof")
local Store = require("../src/server/Domain/ProfileStore")
local Config = require("../src/server/Domain/EconomyConfig")

local function make(): (Profile.Profile, Codec.History)
	local p = Profile.new(311)
	p.wallet.dollars = 1000
	p.onboarding = { step = "DONE", completed = true }
	assert(
		Economy.purchase(p, "prior-buy", "floor-plant-v1", "held", 42),
		"Existing paid acquisition fixture failed"
	)
	local version = Config.catalog["floor-plant-v1"].modelVersion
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
				modelVersion = version,
			},
			{
				templateId = "test-room",
				templateVersion = 2,
				catalogItemId = "floor-plant-v1",
				modelVersion = 99,
			},
		}),
		"Synthetic registry unavailable"
	)
	p.schemaVersion = 29
	p.ownWorkshop = {
		deed = {
			ownerUserId = 311,
			operationId = "personal-workshop:311",
			requestId = "test-own",
			quoteId = "test-q",
			catalogId = "test-w",
			templateId = "test-room",
			templateVersion = 2,
			paidDollars = 1,
			acquiredAt = 9,
		},
		revision = 3,
		placements = { held = { x = 5, y = 0, z = 3, rotationY = 0, workshopTemplateVersion = 2 } },
	}
	return assert(Profile.decode(p, 311, history), "Exact v29 fixture invalid"), history
end

local function canonical(raw: unknown): string
	if type(raw) == "string" then
		return string.format("%q", raw)
	end
	if type(raw) ~= "table" then
		return tostring(raw)
	end
	local entries: { string } = {}
	for k, v in next, raw :: { [unknown]: unknown } do
		table.insert(entries, canonical(k) .. "=" .. canonical(v))
	end
	table.sort(entries)
	return "{" .. table.concat(entries, ";") .. "}"
end
local p, history = make()
local before = canonical(p)
local intent = assert(
	Held.intent(p, 311, "prior-buy", "floor-plant-v1"),
	"Exact previous held receipt not recognized"
)
local replay = assert(
	Economy.purchase(p, "prior-buy", "floor-plant-v1", "do-not-mint", 999),
	"Actual old paid replay no longer works"
)
assert(
	canonical(intent.receipt) == canonical(replay)
		and intent.receipt.itemInstanceId == "held"
		and intent.receipt.at == 42,
	"Status proof differs from actual Economy replay"
)
assert(
	intent.profileRevision == p.revision
		and intent.workshopRevision == 3
		and intent.ownerUserId == 311
		and intent.location == "Workshop",
	"Missing exact owner/location/revision proof"
)
local fresh, sameHome = Held.recheck(p, 311, intent)
assert(
	fresh and not sameHome and canonical(fresh) == canonical(intent),
	"Fresh confirmed proof mismatch"
)
assert(
	canonical(p) == before and not p.inventory["do-not-mint"],
	"Historical status/replay mutated profile or charged"
)
assert(not Held.intent(p, 8, "prior-buy", "floor-plant-v1"), "Foreign actor accepted")
assert(not Held.intent(p, -1, "prior-buy", "floor-plant-v1"), "Nonpositive Studio owner accepted")
assert(
	not Held.intent(p, 311, "prior-buy", "floor-lamp-v1"),
	"Same request changed SKU must not confirm"
)
assert(
	not Held.intent(p, 311, "new-request", "floor-plant-v1"),
	"New purchase mistaken for prior status"
)
assert(not Held.intent(p, 311, "bad request", "floor-plant-v1"), "Malformed request accepted")
assert(not Held.intent(p, 311, "prior-buy", "invalid sku"), "Malformed SKU accepted")
local old = Profile.copy(p, history)
old.schemaVersion = 28
assert(
	not Held.intent(old, 311, "prior-buy", "floor-plant-v1"),
	"Old version must not emit new proof"
)
old.schemaVersion = 30
assert(
	not Held.intent(old, 311, "prior-buy", "floor-plant-v1"),
	"Future unsupported format implicitly accepted"
)

local retired = Profile.copy(p, history)
retired.inventory.held.modelVersion = 99
retired.inventory.held.paidDollars = 0
retired.inventory.held.acquiredAt = 0
retired.wallet.dollars = 0
retired.recentOperations = {} -- Natural old receipt retention window need not contain it.
retired =
	assert(Profile.decode(retired, 311, history), "Valid old zero historical/retired model refused")
local zero = assert(
	Held.intent(retired, 311, "prior-buy", "floor-plant-v1"),
	"Historical zero/obsolete model must remain readable"
)
assert(
	zero.modelVersion == 99
		and zero.receipt.dollarsDelta == 0
		and zero.receipt.at == 0
		and Config.catalog["floor-plant-v1"].modelVersion ~= zero.modelVersion,
	"Proof substituted current catalogue/positive payment"
)
assert(
	canonical(zero.receipt)
		== canonical(
			assert(
				Economy.purchase(retired, "prior-buy", "floor-plant-v1", "never-mint", 999),
				"Actual old zero replay refused"
			)
		),
	"Zero history proof differs from actual Economy"
)
assert(
	retired.wallet.dollars == 0
		and #retired.recentOperations == 0
		and not retired.inventory["never-mint"],
	"Zero/aged proof wrote new receipt, item or money"
)

local stale = Profile.copy(p, history)
stale.revision -= 1
assert(not Held.recheck(stale, 311, intent), "Older profile receipt accepted")
local newer = Profile.copy(p, history)
newer.revision += 1
assert(newer.ownWorkshop, "Missing workshop").revision += 1
local current =
	assert(Held.recheck(newer, 311, intent), "Current unchanged historical tuple should recheck")
assert(
	current.profileRevision == newer.revision and current.workshopRevision == 4,
	"Fresh metadata not sourced from current read"
)
newer.inventory.held.acquiredAt += 1
assert(not Held.recheck(newer, 311, intent), "Changed historical purchase time accepted")
local home = Profile.copy(p, history)
assert(home.ownWorkshop, "Missing workshop").placements.held = nil
home.revision += 1
assert(home.ownWorkshop, "Missing workshop").revision += 1
local noHeld, homeEligible = Held.recheck(home, 311, intent)
assert(
	not noHeld and homeEligible,
	"Exact item now genuinely home-eligible should use ordinary proof only"
)
local overlap = Profile.copy(p, history)
overlap.housing.placements.held = { x = 1, y = 0, z = 3, rotationY = 0, roomTemplateVersion = 1 }
local bad, reason = Held.intent(overlap, 311, "prior-buy", "floor-plant-v1")
assert(
	not bad and reason == "Unavailable",
	"Incoherent simultaneous home/workshop direct context accepted"
)
overlap.housing.placements.held = nil
overlap.housing.lease = {
	remaining = 0,
	archive = {
		wallFinish = "wallLinen",
		floorFinish = "floorOak",
		placements = { held = { x = 1, y = 0, z = 3, rotationY = 0, roomTemplateVersion = 1 } },
	},
}
assert(
	not Held.intent(overlap, 311, "prior-buy", "floor-plant-v1"),
	"Archived overlap direct fixture accepted"
)
local corrupt = Profile.copy(p, history)
corrupt.inventory.other = table.clone(corrupt.inventory.held)
assert(
	not Held.intent(corrupt, 311, "prior-buy", "floor-plant-v1"),
	"Duplicate operation should not choose an arbitrary item"
)
local gift = Profile.copy(p, history)
gift.inventory.held.purchaseOperationId = "gift:" .. string.rep("a", 32)
assert(
	not Held.intent(gift, 311, "prior-buy", "floor-plant-v1"),
	"Catalogue gift must not masquerade as original purchase"
)
local wrongOwner = Profile.copy(p, history)
wrongOwner.userId = 8
assert(
	not Held.profileRevision(wrongOwner, 311)
		and not Held.intent(wrongOwner, 311, "prior-buy", "floor-plant-v1"),
	"Header leaked malformed foreign profile"
)
local proofVersion = Profile.copy(p, history)
assert(proofVersion.ownWorkshop, "Missing workshop").placements.held.workshopTemplateVersion = 7
assert(
	not Held.intent(proofVersion, 311, "prior-buy", "floor-plant-v1"),
	"Wrong workshop placement version accepted"
)

local raw: unknown = {
	recordVersion = 1,
	profile = p,
	fence = 2,
	leaseOwner = "same",
	leaseUntil = 2000,
	commitId = "same:1",
}
local rawBefore = canonical(raw)
local writes = 0
local adapter: Store.Adapter = {
	update = function(_key, transform)
		local result = transform(raw)
		if result ~= nil then
			writes += 1
			raw = result
		end
		return true, result
	end,
}
local session = Store.new(adapter, 311, "same", function()
	return 1000
end, 60, history)
assert(
	not session.load() and not session.read() and writes == 0 and canonical(raw) == rawBefore,
	"R2b accidentally enabled v29 profile/lease writes"
)
print(
	"PASS held purchase domain: exact historical receipt (zero/aged/retired model), fresh same owner/location, conflict/overlap, no mutation or v29 lease"
)
