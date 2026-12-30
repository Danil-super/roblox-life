--!strict
-- Same fixture is executable against the exact predecessor without v29 APIs.
local Profile = require("../src/server/Domain/Profile")
local Jobs = require("../src/server/Domain/Jobs")
local Store = require("../src/server/Domain/ProfileStore")
local Catalog = require("../src/server/Domain/WorkwearCatalog")
local Config = require("../src/server/Domain/EconomyConfig")

local function fixture(version: number): Profile.Profile
	local p = Profile.new(311)
	p.schemaVersion = version
	p.revision = 8
	p.wallet.dollars = 777
	p.progression.xp = 610
	p.progression.paintingXP = Config.proRoller.xp
	p.progression.reputation = 17
	p.onboarding = { step = "DONE", completed = true }
	p.inventory.item = {
		catalogItemId = "floor-plant-v1",
		modelVersion = 1,
		acquiredAt = 50,
		purchaseOperationId = "purchase:fixture",
		paidDollars = 180,
	}
	p.housing.placements.item = { x = 1, y = 0, z = -4, rotationY = 15, roomTemplateVersion = 1 }
	p.recentOperations[1] = {
		operationId = "purchase:fixture",
		kind = "Purchase",
		subjectId = "floor-plant-v1",
		dollarsDelta = -180,
		xpDelta = 0,
		itemInstanceId = "item",
		at = 50,
	}
	if version == 1 then
		(p :: any).onboarding = { firstPaintJobDone = true, firstFurniturePlaced = true }
	end
	if version >= 4 then
		p.stoolsBuilt = 1
	end
	if version >= 5 then
		p.shelvesBuilt = 1
	end
	if version >= 6 then
		p.cabinetsBuilt = 1
	end
	if version >= 7 then
		p.parcelsDelivered = 1
	end
	if version >= 8 then
		p.doorsRepaired = 1
	end
	if version >= 9 then
		p.movesCompleted = 1
	end
	if version >= 10 then
		p.starterVehicle = "Bike"
	end
	if version == 11 then
		p.renovationStage = "Delivered"
	end
	if version == 12 then
		p.renovationStage = "Painted"
	end
	if version >= 13 then
		p.renovationStage = "Furnished"
	end
	if version >= 12 then
		p.renovationMask = string.rep("1", 84) .. string.rep("0", 12)
	end
	if version == 14 then
		p.renovationStage = "Completed"
		p.renovationReceipt = {
			operationId = "project:reading-nook-v1",
			kind = "Reward",
			subjectId = "reading-nook-v1",
			dollarsDelta = 360,
			xpDelta = 90,
			at = 60,
		}
	end
	if version >= 15 then
		p.housing.wallFinish, p.housing.floorFinish = "wallLinen", "floorOak"
	end
	if version >= 16 then
		p.inventory.divider = {
			catalogItemId = "oak-divider-v1",
			modelVersion = 1,
			acquiredAt = 50,
			purchaseOperationId = "purchase:divider",
			paidDollars = 180,
			doorFitted = true,
		}
	end
	if version >= 17 then
		p.readingLight = "Warm"
	end
	if version >= 18 then
		p.housing.lease = {
			remaining = 61,
			archive = {
				wallFinish = "wallLinen",
				floorFinish = "floorOak",
				placements = {
					item = { x = 2, y = 0, z = -4, rotationY = 90, roomTemplateVersion = 1 },
				},
			},
		}
	end
	if version >= 19 then
		p.lampsRepaired = 1
	end
	if version >= 20 then
		p.nookLightTested = false
	end
	if version >= 21 then
		p.atelier = { stage = "Ready", layout = "Supplies" }
	end
	if version >= 22 then
		p.housing.access = "Private"
	end
	if version >= 23 then
		p.giftSequence = 1
		p.giftIncoming = {
			id = string.rep("a", 32),
			sender = 455,
			recipient = 311,
			item = "floor-plant-v1",
			dollars = 180,
			modelVersion = 1,
			expires = 2000,
		}
	end
	if version >= 24 then
		p.teamSequence = 1
	end
	if version >= 25 then
		p.ownsCompact = true
	end
	if version >= 26 then
		p.ownsProRoller = true
	end
	if version >= 27 then
		assert(
			Jobs.accept(p, "checked", "paint-duo-v1"),
			"Fixture cannot accept checked paint order"
		)
		assert(p.jobs.active, "Checked order missing").checkpoint =
			{ columns = 12, rows = 8, masks = { string.rep("1", 84) .. string.rep("0", 12) } }
	end
	if version >= 28 then
		p.workwear = {
			catalogId = Catalog.id,
			acquiredAt = 67,
			paidDollars = Catalog.price,
			equipped = true,
		}
	end
	return p
end
local function canonical(raw: unknown): string
	local kind = type(raw)
	if type(raw) == "string" then
		return string.format("%q", raw)
	end
	if kind ~= "table" then
		return tostring(raw)
	end
	local entries: { string } = {}
	for k, v in next, raw :: { [unknown]: unknown } do
		table.insert(entries, canonical(k) .. "=" .. canonical(v))
	end
	table.sort(entries)
	return "{" .. table.concat(entries, ";") .. "}"
end
local corpus = {}
for v = 1, 28 do
	local raw = fixture(v)
	local decoded, why = Profile.decode(raw, 311)
	assert(decoded, "Legacy version " .. v .. " failed: " .. tostring(why))
	assert(
		decoded.schemaVersion == math.max(3, v)
			and decoded.wallet.dollars == 777
			and decoded.inventory.item.paidDollars == 180,
		"Legacy version changed core facts"
	)
	assert(
		canonical(decoded) == canonical(Profile.copy(decoded)),
		"Legacy normalized profile did not round-trip"
	)
	table.insert(corpus, canonical(decoded))
	-- Unknown old fields must remain invalid rather than normalized away.
	local malformed = raw :: any
	malformed.unknownLegacyField = true
	local invalid, invalidReason = Profile.decode(raw, 311)
	assert(invalid == nil and invalidReason == "Corrupt", "Unknown old field accepted")
end
local github = Profile.new(311)
github.schemaVersion = 4
assert(Jobs.accept(github, "github-legacy"), "Could not prepare other v4 fixture")
assert(github.jobs.active, "GitHub checkpoint missing").checkpoint =
	{ columns = 12, rows = 8, masks = { string.rep("1", 84) .. string.rep("0", 12) } }
local imported = assert(Profile.decode(github, 311), "Other v4 history failed")
assert(
	imported.schemaVersion == 27
		and assert(
				assert(imported.jobs.active, "Imported job missing").checkpoint,
				"Imported checkpoint missing"
			).masks[1]
			== string.rep("1", 84) .. string.rep("0", 12),
	"Other v4 checkpoint changed"
)
table.insert(corpus, canonical(imported))
local canonicalCorpus = table.concat(corpus, "\n")
local hash = 5381
for i = 1, #canonicalCorpus do
	hash = (hash * 33 + string.byte(canonicalCorpus, i)) % 4294967296
end
assert(
	#canonicalCorpus == 34284 and hash == 1469112369,
	"Legacy profile corpus changed from the exact predecessor"
)
print(
	"PASS legacy 1–28 corpus (both v4 histories): normalized length/hash",
	#canonicalCorpus,
	hash
)

-- Exact newer-shaped nonnil record, compatible codec not required here.
-- This fixture runs on the prior v28 reader as well as the new reader.
local future = Profile.new(311)
future.schemaVersion = 29
future.onboarding = { step = "DONE", completed = true }
local rawFuture = future :: any
rawFuture.ownWorkshop = {
	deed = {
		ownerUserId = 311,
		operationId = "personal-workshop:311",
		requestId = "fixture",
		quoteId = "fixture-quote",
		catalogId = "fixture-shop",
		templateId = "fixture-room",
		templateVersion = 1,
		paidDollars = 1,
		acquiredAt = 100,
	},
	revision = 0,
	placements = {},
}
local persisted: unknown = {
	recordVersion = 1,
	profile = rawFuture,
	fence = 3,
	leaseOwner = "same",
	leaseUntil = 2000,
	commitId = "same:1",
}
local before = canonical(persisted)
local commits = 0
local adapter: Store.Adapter = {
	update = function(_key, transform)
		local result = transform(persisted)
		if result ~= nil then
			persisted = result
			commits += 1
		end
		return true, result
	end,
}
local session = Store.new(adapter, 311, "same", function()
	return 1000
end, 60)
assert(
	not session.load() and not session.read() and commits == 0 and canonical(persisted) == before,
	"Newer nonnil record was overwritten or replaced by an old default"
)
print("PASS old/default reader rejects newer nonnil record without lease or profile write")
