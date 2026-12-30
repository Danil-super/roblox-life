--!strict
local Profile = require("../src/server/Domain/Profile")
local Codec = require("../src/server/Domain/OwnWorkshopCodec")
local Catalog = require("../src/server/Domain/WorkwearCatalog")
local Config = require("../src/server/Domain/EconomyConfig")
local Jobs = require("../src/server/Domain/Jobs")
local Rental = require("../src/server/Domain/Rental")

-- All terms are deliberately synthetic, not a workshop product or live price.
local quote = {
	quoteId = "fixture-q1",
	catalogId = "fixture-shop",
	templateId = "fixture-room",
	templateVersion = 2,
	dollars = 17,
}
local oldModel = {
	templateId = "fixture-room",
	templateVersion = 2,
	catalogItemId = "retired-fixture-plant",
	modelVersion = 7,
}
local currentModel = {
	templateId = "fixture-room",
	templateVersion = 2,
	catalogItemId = "floor-plant-v1",
	modelVersion = Config.catalog["floor-plant-v1"].modelVersion,
}
local history = assert(
	Codec.history({ quote }, { oldModel, currentModel }),
	"Synthetic historical registry was refused"
)
quote.dollars = 99
oldModel.modelVersion = 8
assert(
	history.quotes["fixture-q1"].dollars == 17 and history.decorations[1].modelVersion == 7,
	"History must detach from its source"
)
assert(
	table.isfrozen(history)
		and table.isfrozen(history.quotes)
		and table.isfrozen(history.quotes["fixture-q1"])
		and table.isfrozen(history.decorations)
		and table.isfrozen(history.decorations[1]),
	"All historical registry layers must be immutable"
)
assert(not Codec.history({ quote, quote }, {}), "Duplicate quote IDs be rejected")
assert(
	not Codec.history({}, { currentModel, currentModel }),
	"Repeated historical model proof is not canonical"
)
assert(not Codec.history({ [2] = quote }, {}), "Sparse historical array accepted")
assert(not Codec.history(setmetatable({}, {}), {}), "Meta-derived historical registry accepted")
assert(
	not Codec.history({ setmetatable(table.clone(quote), {}) }, {}),
	"Meta-derived historical quote accepted"
)
assert(not Codec.history({}, {
	{
		templateId = "fixture-room",
		templateVersion = 2,
		catalogItemId = "fixture",
		modelVersion = -1,
	},
}), "Malformed historical model accepted")
local empty = assert(Codec.history({}, {}), "Empty unavailable registry must be safe")

local function make(): Profile.Profile
	local p = Profile.new(311)
	p.schemaVersion = 29
	p.revision = 8
	p.onboarding = { step = "DONE", completed = true }
	p.wallet.dollars = 0 -- Existing owner need not still have the purchase price.
	p.inventory.retired = {
		catalogItemId = "retired-fixture-plant",
		modelVersion = 7,
		acquiredAt = 19,
		purchaseOperationId = "purchase:retired",
		paidDollars = 13,
	}
	p.inventory.home = {
		catalogItemId = "floor-plant-v1",
		modelVersion = currentModel.modelVersion,
		acquiredAt = 20,
		purchaseOperationId = "purchase:home",
		paidDollars = 5,
	}
	p.recentOperations[1] = {
		operationId = "purchase:retired",
		kind = "Purchase",
		subjectId = "retired-fixture-plant",
		dollarsDelta = -13,
		xpDelta = 0,
		itemInstanceId = "retired",
		at = 19,
	}
	p.ownWorkshop = {
		deed = {
			ownerUserId = 311,
			operationId = "personal-workshop:311",
			requestId = "fixture-buy",
			quoteId = "fixture-q1",
			catalogId = "fixture-shop",
			templateId = "fixture-room",
			templateVersion = 2,
			paidDollars = 17,
			acquiredAt = 9,
		},
		revision = 3,
		placements = {
			retired = {
				x = 1.2345,
				y = 0.125,
				z = -3.7,
				rotationY = 12.345,
				workshopTemplateVersion = 2,
			},
		},
	}
	return p
end
local function workshop(p: Profile.Profile): Codec.Workshop
	return assert(p.ownWorkshop, "Fixture has no own-workshop field")
end
local function decode(p: Profile.Profile): Profile.Profile
	return assert(Profile.decode(p, 311, history), "Valid v29 synthetic profile did not decode")
end
local function reject(change: (Profile.Profile) -> (), name: string)
	local p = make()
	change(p)
	assert(not Profile.decode(p, 311, history), "Accepted invalid workshop: " .. name)
end

local source = make()
local saved = decode(source)
local proof = workshop(saved)
assert(
	saved.schemaVersion == 29 and Profile.new(311).schemaVersion == 3 and not saved.workwear,
	"Reader must not create outfit or alter initial format"
)
assert(
	saved.wallet.dollars == 0 and not saved.housing.wallFinish and not saved.housing.floorFinish,
	"Reading ownership changed money or ordinary interior"
)
assert(
	proof.deed.paidDollars == 17
		and proof.deed.acquiredAt == 9
		and proof.deed.requestId == "fixture-buy",
	"Reader must preserve old exact quote and deed"
)
assert(table.isfrozen(proof.deed), "Decoded permanent proof must be immutable")
assert(
	Config.catalog["retired-fixture-plant"] == nil
		and proof.placements.retired.x == 1.2345
		and proof.placements.retired.y == 0.125
		and proof.placements.retired.z == -3.7
		and proof.placements.retired.rotationY == 12.345,
	"Known historical retired asset or exact pose was dropped, rounded, or clamped"
)
assert(
	saved.inventory.retired.modelVersion == 7
		and saved.recentOperations[1].operationId == "purchase:retired"
		and saved.recentOperations[1].dollarsDelta == -13,
	"Legacy inventory/receipt was altered"
)
local copy = Profile.copy(saved, history)
assert(
	workshop(copy) ~= proof
		and workshop(copy).deed ~= proof.deed
		and workshop(copy).placements ~= proof.placements
		and workshop(copy).placements.retired ~= proof.placements.retired,
	"v29 Profile.copy must detach all saved structures"
)
workshop(copy).placements.retired.x = 5
workshop(source).placements.retired.x = 6
assert(
	proof.placements.retired.x == 1.2345,
	"Mutation of original input or copy changed checked historical pose"
)
assert(not Profile.decode(saved, 311), "No production history was approved")
assert(
	not Profile.decode(saved, 311, empty),
	"Missing trusted quote must not derive terms from stored record"
)
assert(not pcall(function()
	Profile.copy(saved)
end), "Missing registry must not silently copy/drop own-workshop")
local fabricated: Codec.History = { quotes = history.quotes, decorations = history.decorations }
assert(
	not Profile.decode(saved, 311, fabricated),
	"A manually assembled context is not a constructed historical registry"
)
assert(
	not Profile.decode(saved, 311, Codec.immutable(fabricated)),
	"A frozen fabricated context is not historical registry provenance"
)
assert(
	not Profile.decode(saved, 311, Codec.immutable(table.clone(history))),
	"History clone must not inherit constructor provenance"
)
assert(not Profile.decode(saved, 311, {} :: any), "Malformed structural context must fail closed")
local wrongTerms = assert(
	Codec.history({ quote }, { currentModel, oldModel }),
	"Alternate synthetic quote invalid"
)
assert(not Profile.decode(saved, 311, wrongTerms), "Same quote ID with changed terms accepted")
local wrongDecor = assert(
	Codec.history({ history.quotes["fixture-q1"] }, { currentModel }),
	"Synthetic no-retired-assets registry invalid"
)
assert(
	not Profile.decode(saved, 311, wrongDecor),
	"Unknown historical model was inferred from saved item"
)
local validWithOutfit = make()
validWithOutfit.workwear =
	{ catalogId = Catalog.id, acquiredAt = 77, paidDollars = Catalog.price, equipped = true }
assert(
	assert(decode(validWithOutfit).workwear, "Valid v29 outfit missing").equipped,
	"Valid optional outfit must survive exactly"
)

reject(function(p)
	p.ownWorkshop = nil
end, "missing ownWorkshop")
reject(function(p)
	p.schemaVersion = 28
end, "v28 extension")
reject(function(p)
	p.schemaVersion = 27
end, "v27 extension")
reject(function(p)
	p.schemaVersion = 30
end, "v30 unsupported")
reject(function(p)
	(p :: any).ownership = {}
end, "unapproved v30 extension")
reject(function(p)
	(p :: any).workshop = workshop(p)
end, "alternative field alias")
reject(function(p)
	p.onboarding = { step = "INTRO", completed = false }
end, "not completed")
reject(function(p)
	(workshop(p) :: any).deed = nil
end, "missing ownership")
reject(function(p)
	workshop(p).deed.ownerUserId = 999
end, "foreign owner")
reject(function(p)
	workshop(p).deed.operationId = "personal-workshop:0311"
end, "noncanonical owner operation")
reject(function(p)
	workshop(p).deed.requestId = string.rep("a", 81)
end, "request too long")
reject(function(p)
	workshop(p).deed.quoteId = "unknown"
end, "unknown quote")
reject(function(p)
	workshop(p).deed.catalogId = "wrong"
end, "changed catalog")
reject(function(p)
	workshop(p).deed.templateId = "other"
end, "changed template")
reject(function(p)
	workshop(p).deed.templateVersion = 3
end, "changed template version")
reject(function(p)
	workshop(p).deed.paidDollars += 1
end, "changed paid terms")
reject(function(p)
	workshop(p).deed.acquiredAt = 0
end, "zero deed time")
reject(function(p)
	workshop(p).deed.acquiredAt = 9007199254740992
end, "overflow deed time")
reject(function(p)
	(workshop(p).deed :: any).extra = true
end, "unexpected deed field")
reject(function(p)
	workshop(p).revision = -1
end, "negative revision")
reject(function(p)
	workshop(p).revision = 0.25
end, "fractional revision")
reject(function(p)
	workshop(p).revision = math.huge
end, "nonfinite revision")
reject(function(p)
	(workshop(p) :: any).extra = true
end, "unexpected workshop field")
reject(function(p)
	setmetatable(p :: any, {})
end, "v29 root metatable")
reject(function(p)
	setmetatable(workshop(p) :: any, {})
end, "workshop metatable")
reject(function(p)
	setmetatable(workshop(p).deed :: any, {})
end, "deed metatable")
reject(function(p)
	setmetatable(workshop(p).placements :: any, {})
end, "placement map metatable")
reject(function(p)
	setmetatable(workshop(p).placements.retired :: any, {})
end, "pose metatable")
reject(function(p)
	(workshop(p).placements :: any)[1] = workshop(p).placements.retired
end, "numeric placement key")
reject(function(p)
	workshop(p).placements.missing = workshop(p).placements.retired
end, "not owned")
reject(function(p)
	p.inventory.retired.modelVersion = 8
end, "wrong historical model")
reject(function(p)
	workshop(p).placements.retired.rotationY = 0 / 0
end, "NaN pose")
reject(function(p)
	workshop(p).placements.retired.y = math.huge
end, "infinite pose")
reject(function(p)
	workshop(p).placements.retired.x = -10001
end, "out-of-envelope pose")
reject(function(p)
	workshop(p).placements.retired.workshopTemplateVersion = 1
end, "inconsistent template")
reject(function(p)
	(workshop(p).placements.retired :: any).roomTemplateVersion = 2
end, "unexpected pose field")
reject(function(p)
	p.workwear =
		{ catalogId = Catalog.id, paidDollars = Catalog.price, acquiredAt = 0, equipped = false }
end, "invalid optional outfit")
reject(function(p)
	p.workwear =
		{ catalogId = "foreign", paidDollars = Catalog.price, acquiredAt = 10, equipped = false }
end, "wrong outfit SKU")

local function housePose(): Profile.Placement
	return { x = 1, y = 0, z = -3, rotationY = 0, roomTemplateVersion = 1 }
end
local function addArchive(p: Profile.Profile, remaining: number)
	p.housing.wallFinish, p.housing.floorFinish = "wallLinen", "floorOak"
	p.housing.lease = {
		remaining = remaining,
		archive = {
			wallFinish = "wallLinen",
			floorFinish = "floorOak",
			placements = { home = housePose() },
		},
	}
end
reject(function(p)
	p.housing.placements.retired = housePose()
end, "current home conflict")
for _, remaining in { 0, 100 } do
	reject(function(p)
		addArchive(p, remaining)
		assert(p.housing.lease, "Missing archive").archive.placements.retired = housePose()
	end, "archive conflict even when inactive")
end
local both = make()
addArchive(both, 0)
both.housing.placements.home = housePose()
assert(
	decode(both).housing.placements.home ~= nil
		and assert(decode(both).housing.lease, "Archive was lost").archive.placements.home
			~= nil,
	"Alternate home layouts may share same owned ID"
)
local occupied = workshop(both)
occupied.placements.home = { x = 1, y = 0, z = 2, rotationY = 0, workshopTemplateVersion = 2 }
assert(
	not Profile.decode(both, 311, history),
	"Simultaneous workspace and both home layouts were accepted"
)
occupied.placements.home = nil
both.wallet.dollars = 1000
assert(Rental.pay(both, both.housing.revision), "Existing pure rental fixture failed")
local swap = decode(both)
assert(
	Rental.consume(swap, assert(swap.housing.lease, "Rental missing").remaining),
	"Could not expire existing pure rental"
)
assert(
	workshop(decode(swap)).placements.retired.x == 1.2345,
	"Rental alternate-layout swap changed workshop pose"
)
local paint = make()
paint.progression.paintingXP = Config.contracts["paint-duo-v1"].minXP
assert(
	Jobs.accept(paint, "fixture-checked", "paint-duo-v1"),
	"Could not prepare ordinary job fixture"
)
assert(paint.jobs.active, "Paint fixture missing").checkpoint =
	{ columns = 12, rows = 8, masks = { string.rep("1", 84) .. string.rep("0", 12) } }
assert(
	assert(
		assert(decode(paint).jobs.active, "Job disappeared").checkpoint,
		"Checkpoint disappeared"
	).masks[1] == string.rep("1", 84) .. string.rep("0", 12),
	"Reader changed ordinary wall checkpoint"
)

local overflow = make()
for i = 1, Config.maxItems + 1 do
	workshop(overflow).placements["extra" .. i] =
		{ x = 0, y = 0, z = 0, rotationY = 0, workshopTemplateVersion = 2 }
end
assert(not Profile.decode(overflow, 311, history), "Over-limit workshop map accepted")
local boundary = make()
workshop(boundary).revision = 9007199254740991
workshop(boundary).placements.retired.x = -10000
assert(workshop(decode(boundary)).placements.retired.x == -10000, "Structural boundary was clamped")
print(
	"PASS v29 reader: immutable trusted history, precise old deed/pose, optional outfit, exclusive archives and unchanged ordinary fields"
)
