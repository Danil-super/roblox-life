--!strict
local Policy = require("../src/server/Domain/OwnWorkshopPolicy")
local Profile = require("../src/server/Domain/Profile")
local Economy = require("../src/server/Domain/Economy")
local Furniture = require("../src/server/Domain/Furniture")
local Rental = require("../src/server/Domain/Rental")
local Config = require("../src/server/Domain/EconomyConfig")
local MAX = 9007199254740991

-- Explicit test fixtures, not a production quote, unlock rule or workshop capacity.
local quote = {
	quoteId = "test-quote-a",
	catalogId = "test-workshop",
	templateId = "test-template",
	templateVersion = 2,
	dollars = 137,
}
local request = {
	requestId = "fixture-request",
	quoteId = quote.quoteId,
	catalogId = quote.catalogId,
	expectedDollars = quote.dollars,
}
local owner = Profile.new(71)
owner.onboarding = { step = "DONE", completed = true }
owner.wallet.dollars = quote.dollars
local context: Policy.AcquisitionContext = { currentQuote = quote, qualified = true, now = 123 }
local function deepEqual(a: unknown, b: unknown): boolean
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	local left, right = a :: { [string]: unknown }, b :: { [string]: unknown }
	for k, v in next, left do
		if not deepEqual(v, right[k]) then
			return false
		end
	end
	for k in next, right do
		if left[k] == nil then
			return false
		end
	end
	return true
end
local before = Profile.copy(owner)
local function rejected(result: Policy.Acquisition, reason: string): ()
	assert(result.kind == "Rejected" and result.reason == reason, "Unexpected acquisition refusal")
end

rejected(Policy.acquisition(owner, 99, request, context), "NotOwner")
rejected(Policy.acquisition(owner, "71", request, context), "NotOwner")
rejected(Policy.acquisition(owner, 71, { requestId = "x" }, context), "InvalidRequest")
local foreignRequest = table.clone(request) :: { [string]: unknown }
foreignRequest.ownerUserId = 71
rejected(Policy.acquisition(owner, 71, foreignRequest, context), "InvalidRequest")
local spoofed = setmetatable({}, { __index = request })
rejected(Policy.acquisition(owner, 71, spoofed, context), "InvalidRequest")
local oversize = table.clone(request)
oversize.requestId = string.rep("a", 81)
rejected(Policy.acquisition(owner, 71, oversize, context), "InvalidRequest")
assert(Policy.quote(nil) == nil, "A production quote appeared without supplied terms")
for _, invalid in { -1, 0, 0.1, math.huge, 0 / 0, Config.maxDollars + 1 } do
	local malformed = table.clone(quote)
	malformed.dollars = invalid
	assert(Policy.quote(malformed) == nil, "Invalid quote price admitted")
end
local extraQuote = table.clone(quote) :: { [string]: unknown }
extraQuote.discount = 1
assert(Policy.quote(extraQuote) == nil, "Unexpected quote fields admitted")
assert(Policy.quote(setmetatable({}, { __index = quote })) == nil, "Synthetic quote admitted")
local invalidVersion = table.clone(quote)
invalidVersion.templateVersion = 0
assert(Policy.quote(invalidVersion) == nil, "Unversioned template admitted")
local confirmedQuote = assert(Policy.quote(quote), "Valid explicit terms lost")
assert(table.isfrozen(confirmedQuote), "Validated quote is mutable")
local alteredQuote = table.clone(quote)
alteredQuote.dollars += 1
rejected(
	Policy.acquisition(
		owner,
		71,
		request,
		{ currentQuote = alteredQuote, qualified = true, now = 123 }
	),
	"StaleQuote"
)
rejected(Policy.acquisition(owner, 71, request, { qualified = true, now = 123 }), "Unavailable")
rejected(
	Policy.acquisition(owner, 71, request, { currentQuote = quote, now = 123 }),
	"NotQualified"
)
local novice = Profile.new(71)
novice.wallet.dollars = quote.dollars
rejected(Policy.acquisition(novice, 71, request, context), "NotQualified")
rejected(
	Policy.acquisition(owner, 71, request, { currentQuote = quote, qualified = true, now = 0 }),
	"InvalidProfileState"
)
local short = Profile.copy(owner)
short.wallet.dollars -= 1
rejected(Policy.acquisition(short, 71, request, context), "InsufficientFunds")
local capped = Profile.copy(owner)
capped.revision = MAX
rejected(Policy.acquisition(capped, 71, request, context), "InvalidProfileState")

local acquire = Policy.acquisition(owner, 71, request, context)
assert(acquire.kind == "Eligible", "Exact-balance authorised fixture was not eligible")
local deed = acquire.proposal
assert(table.isfrozen(deed), "Proposed deed must be immutable")
assert(
	deed.ownerUserId == owner.userId and deed.operationId == Policy.operationId(owner.userId),
	"Wrong singleton identity"
)
assert(
	deed.paidDollars == quote.dollars
		and deed.acquiredAt == 123
		and deed.requestId == request.requestId,
	"Quote proof drift"
)
assert(deepEqual(owner, before), "Eligibility debited or wrote the live profile")
assert(
	owner.schemaVersion == before.schemaVersion
		and owner.housing.lease == nil
		and owner.wallet.dollars == quote.dollars
		and #owner.recentOperations == 0,
	"Proposal changed schema, debt, balance or receipt"
)
assert(
	Policy.operationId(0) == nil
		and Policy.operationId(0 / 0) == nil
		and Policy.operationId(MAX + 1) == nil,
	"Invalid owner identity admitted"
)
assert(Policy.operationId(71) ~= Policy.operationId(72), "Two owners share an operation")
assert(
	Policy.operationId(MAX) == "personal-workshop:9007199254740991",
	"Maximum owner ID was rounded"
)
local validated = assert(Policy.deed(deed, 71, quote), "Valid deed cannot be read")
assert(
	validated ~= deed and deepEqual(validated, deed) and table.isfrozen(validated),
	"Read did not detach immutable proof"
)

-- The persistent proof is a separate supplied fixture. Even with a changed or
-- absent live quote, a replay reads its own old terms; it never becomes a new proposal.
local changedCurrent = table.clone(quote)
changedCurrent.quoteId = "test-quote-b"
changedCurrent.dollars = 204
local replayContext: Policy.AcquisitionContext = {
	currentQuote = changedCurrent,
	historicalQuote = quote,
	existingDeed = deed,
	qualified = false,
}
local zeroBalance = Profile.copy(owner)
zeroBalance.wallet.dollars = 0
local replay = Policy.acquisition(zeroBalance, 71, request, replayContext)
assert(
	replay.kind == "Replay" and deepEqual(replay.proof, deed),
	"Lost reply did not resolve historical proof"
)
local another = table.clone(request)
another.requestId = "fixture-new-request"
local owned = Policy.acquisition(zeroBalance, 71, another, replayContext)
assert(
	owned.kind == "AlreadyOwned" and deepEqual(owned.proof, deed),
	"New request could allocate a second deed"
)
local conflict = table.clone(request)
conflict.expectedDollars += 1
rejected(Policy.acquisition(zeroBalance, 71, conflict, replayContext), "OperationConflict")
conflict.expectedDollars = quote.dollars
conflict.quoteId = changedCurrent.quoteId
rejected(Policy.acquisition(zeroBalance, 71, conflict, replayContext), "OperationConflict")
rejected(Policy.acquisition(zeroBalance, 99, request, replayContext), "NotOwner")
rejected(Policy.acquisition(zeroBalance, 71, request, { existingDeed = deed }), "InvalidOwnership")
assert(
	Policy.deed(deed, 72, quote) == nil and Policy.deed(deed, 71, changedCurrent) == nil,
	"Foreign or incorrect historical deed admitted"
)
local changedDeed = table.clone(deed)
changedDeed.operationId = "personal-workshop:72"
assert(Policy.deed(changedDeed, 71, quote) == nil, "Foreign singleton operation accepted")
changedDeed = table.clone(deed)
changedDeed.paidDollars = 0
assert(Policy.deed(changedDeed, 71, quote) == nil, "Tampered paid amount admitted")
changedDeed = table.clone(deed)
changedDeed.acquiredAt = 0
assert(Policy.deed(changedDeed, 71, quote) == nil, "Malformed acquisition time admitted")
local extraDeed = table.clone(deed) :: { [string]: unknown }
extraDeed.rentRemaining = 60
assert(Policy.deed(extraDeed, 71, quote) == nil, "Unapproved debt/lease data entered deed")
rejected(
	Policy.acquisition(owner, 71, request, {
		existingDeed = changedDeed,
		historicalQuote = quote,
		currentQuote = quote,
		qualified = true,
		now = 123,
	}),
	"InvalidOwnership"
)
assert(
	zeroBalance.wallet.dollars == 0 and deepEqual(owner, before),
	"Replay charged or changed profile"
)

-- Use existing real inventory SKUs and actual Economy purchase, in memory only.
local fixture = Profile.copy(owner)
fixture.wallet.dollars = 5000
for i, catalogId in
	{
		"floor-plant-v1",
		"side-table-v1",
		"bookcase-v1",
		"floor-plant-coral-v1",
		"reading-chair-v1",
	}
do
	local receipt = Economy.purchase(fixture, "fixture-item-" .. i, catalogId, "item-" .. i, 234)
	assert(receipt ~= nil, "Existing inventory fixture purchase failed")
end
-- Exercise the existing genuine rental swap, not an invalid synthetic schema.
local plantPose = { x = 5, z = -5, rotationY = 0, mode = "Grid" }
local tablePose = { x = -5, z = -5, rotationY = 0, mode = "Grid" }
assert(
	Furniture.place(fixture, "item-1", plantPose, fixture.housing.revision),
	"Valid dormant home pose refused"
)
assert(Rental.pay(fixture, fixture.housing.revision), "Fixture rent activation failed")
assert(
	Furniture.place(fixture, "item-1", plantPose, fixture.housing.revision),
	"Existing alternate home pose refused"
)
assert(
	Furniture.place(fixture, "item-2", tablePose, fixture.housing.revision),
	"Fixture rental pose refused"
)
local lease = assert(fixture.housing.lease, "Missing fixture lease")
assert(Rental.consume(fixture, lease.remaining), "Fixture rental expiry failed")
assert(Profile.decode(fixture, 71), "Housing/archived fixture is not a valid existing profile")
local fixtureBefore = Profile.copy(fixture)
local baseline = fixture.wallet.dollars
local baselineSchema = fixture.schemaVersion
local baselineRevision = fixture.revision
local noWorkshop: Policy.PlacementContext = {}
local published: Policy.PlacementContext = {
	deed = deed,
	historicalQuote = quote,
	placementIds = {},
	capacity = 2, -- test-only capacity, not a shipped limit
}
local function denied(result: Policy.PlacementResult, reason: string): ()
	assert(not result.allowed and result.reason == reason, "Unexpected placement refusal")
end
denied(Policy.placement(fixture, 72, "item-3", "Workshop", published), "NotOwner")
denied(Policy.placement(fixture, 71, "missing", "Workshop", published), "NotOwned")
denied(Policy.placement(fixture, 71, "item-3", "Other", published), "UnknownContext")
denied(Policy.placement(fixture, 71, "item-3", "Workshop", noWorkshop), "WorkshopNotOwned")
assert(
	Policy.placement(fixture, 71, "item-1", "Housing", noWorkshop).allowed,
	"Legacy alternate layouts changed"
)
assert(
	Policy.placement(fixture, 71, "item-2", "HousingArchive", noWorkshop).allowed,
	"Archived layout changed"
)
denied(Policy.placement(fixture, 71, "item-1", "Workshop", published), "InHousing")
denied(Policy.placement(fixture, 71, "item-2", "Workshop", published), "InHousing")
denied(Policy.placement(fixture, 71, "item-5", "Workshop", published), "UnsupportedDecoration")
assert(
	Policy.placement(fixture, 71, "item-5", "Housing", published).allowed,
	"Workshop whitelist restricted ordinary home"
)
assert(
	Policy.placement(fixture, 71, "item-3", "Workshop", published).allowed,
	"Stored known decor not eligible"
)
local noCapacity = table.clone(published)
noCapacity.capacity = nil
denied(Policy.placement(fixture, 71, "item-3", "Workshop", noCapacity), "CapacityUnavailable")
for _, invalidCapacity in { 0, 0.1, 0 / 0, Config.maxItems + 1 } do
	noCapacity.capacity = invalidCapacity
	denied(Policy.placement(fixture, 71, "item-3", "Workshop", noCapacity), "CapacityUnavailable")
end
local mismatch = Profile.copy(fixture)
mismatch.inventory["item-3"].modelVersion += 1
denied(Policy.placement(mismatch, 71, "item-3", "Workshop", published), "UnsupportedDecoration")
local full = table.clone(published)
full.placementIds = { ["item-3"] = true, ["item-4"] = true }
full.capacity = 1
assert(
	Policy.placement(fixture, 71, "item-3", "Workshop", full).alreadyPlaced == true,
	"Existing property cannot be repositioned after quota change"
)
denied(Policy.placement(fixture, 71, "item-3", "Housing", full), "InWorkshop")
denied(Policy.placement(fixture, 71, "item-4", "HousingArchive", full), "InWorkshop")
-- One slot, already occupied by item-3. item-4 still belongs to the player but
-- has not been placed, so no additional instance can be proposed.
full.placementIds = { ["item-3"] = true }
denied(Policy.placement(fixture, 71, "item-4", "Workshop", full), "Capacity")
full.capacity = 2
assert(Policy.placement(fixture, 71, "item-4", "Workshop", full).allowed, "Free slot denied")
local invalid = table.clone(published)
invalid.placementIds = { ["item-1"] = true }
denied(Policy.placement(fixture, 71, "item-4", "Workshop", invalid), "InvalidPlacements")
invalid.placementIds = { ["item-2"] = true }
denied(Policy.placement(fixture, 71, "item-4", "Housing", invalid), "InvalidPlacements")
invalid.placementIds = { ["missing"] = true }
denied(Policy.placement(fixture, 71, "item-4", "Workshop", invalid), "InvalidPlacements")
invalid.placementIds = { ["item-3"] = false }
denied(Policy.placement(fixture, 71, "item-4", "Workshop", invalid), "InvalidPlacements")
invalid.placementIds = { "item-3" }
denied(Policy.placement(fixture, 71, "item-4", "Workshop", invalid), "InvalidPlacements")
invalid.placementIds = setmetatable({}, { __index = { ["item-3"] = true } })
denied(Policy.placement(fixture, 71, "item-4", "Workshop", invalid), "InvalidPlacements")
invalid.placementIds = { ["item-5"] = true }
denied(Policy.placement(fixture, 71, "item-4", "Workshop", invalid), "InvalidPlacements")
invalid.placementIds = {}
invalid.historicalQuote = nil
denied(Policy.placement(fixture, 71, "item-3", "Workshop", invalid), "InvalidOwnership")
local unownedPlacements: Policy.PlacementContext = { placementIds = { ["item-3"] = true } }
denied(Policy.placement(fixture, 71, "item-4", "Housing", unownedPlacements), "InvalidPlacements")
assert(
	Policy.placement(fixture, 71, "item-1", "Housing", full).allowed,
	"Workshop rejected two alternate home layouts"
)
assert(
	fixture.wallet.dollars == baseline
		and fixture.schemaVersion == baselineSchema
		and fixture.revision == baselineRevision
		and fixture.housing.lease
		and fixture.housing.lease.remaining == 0,
	"Placement imposed rent, mutation or schema migration"
)
assert(
	fixture.housing.placements["item-1"] ~= nil
		and fixture.housing.lease.archive.placements["item-2"] ~= nil
		and fixture.inventory["item-3"] ~= nil,
	"A policy erased placed or owned property"
)
assert(
	deepEqual(fixture, fixtureBefore),
	"Placement policy mutated the valid profile or rental archive"
)
print(
	"PASS OwnWorkshopPolicy: explicit quote, immutable singleton proof and replay, exclusive owned-item contexts, no writes/debt/schema change"
)
