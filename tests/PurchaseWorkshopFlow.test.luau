--!strict
local Flow = require("../src/shared/PurchaseFlow")
local Types = require("../src/shared/HomeTypes")

local function prior(): Flow.Pending
	local p = Flow.request(nil, "floor-plant-v1", "prior-buy", 0)
	return p
end
local function proof(revision: number): Types.HeldPurchaseProof
	return {
		requestId = "prior-buy",
		ownerUserId = 311,
		location = "Workshop",
		profileRevision = revision,
		workshopRevision = 3,
		modelVersion = 7,
		receipt = {
			operationId = "purchase:prior-buy",
			kind = "Purchase",
			subjectId = "floor-plant-v1",
			itemInstanceId = "held",
			dollarsDelta = -17,
			xpDelta = 0,
			at = 42,
		},
	}
end
local function snapshot(revision: number?): Types.Snapshot
	return {
		available = true,
		dollars = 0,
		revision = 6,
		profileRevision = revision,
		editorId = "editor",
		homeName = "Home",
		origin = { 0, 0, 0 },
		nearHome = true,
		nearShop = false,
		items = {},
		catalog = {},
		onboarding = "DONE",
		ack = "prior-buy",
	}
end
local function visible(s: Types.Snapshot)
	table.insert(
		s.items,
		{ id = "held", catalogId = "floor-plant-v1", purchaseOperationId = "purchase:prior-buy" }
	)
end
local function pending(
	s: Types.Snapshot,
	watermark: number?,
	ready: boolean?,
	owner: number?
): number?
	local p = prior()
	local left, result, id, latest =
		Flow.observeSnapshot(p, s, owner or 311, ready ~= false, watermark)
	assert(
		left == p and result == "Pending" and id == nil,
		"Invalid/stale response resolved pending purchase"
	)
	return latest
end

local good = snapshot(10)
good.heldPurchaseProof = proof(10)
local left, result, id, high = Flow.observeSnapshot(prior(), good, 311, true, nil)
assert(
	left == nil and result == "ConfirmedWorkshop" and id == nil and high == 10,
	"Exact held proof didn't resolve independently of home inventory"
)
local again, duplicate = Flow.observeSnapshot(left, good, 311, true, high)
assert(again == nil and duplicate == "Idle", "Duplicate proof reconfirmed settled purchase")
local zero = snapshot(11)
zero.heldPurchaseProof = proof(11)
assert(zero.heldPurchaseProof, "Missing synthetic proof").receipt.dollarsDelta = 0
assert(zero.heldPurchaseProof, "Missing synthetic proof").receipt.at = 0
assert(
	select(2, Flow.observeSnapshot(prior(), zero, 311, true, high)) == "ConfirmedWorkshop",
	"Historical zero paid/time wrongly coerced or refused"
)

local naked = snapshot(10)
assert(pending(naked, nil) == 10, "Naked ack should not confirm")
local newer = snapshot(15)
assert(
	pending(newer, 10, false) == 15,
	"A genuine newer confirmed header observed during Saving must raise watermark"
)
assert(pending(good, 15, true) == 15, "Older held proof bypassed newer Saving header")
local staleVisible = snapshot(14)
visible(staleVisible)
assert(pending(staleVisible, 15) == 15, "Older ordinary matching inventory bypassed watermark")
local staleError = snapshot(14)
staleError.error = "GoShop"
assert(pending(staleError, 15) == 15, "Older matching terminal error bypassed watermark")
local noVersion = snapshot(nil)
visible(noVersion)
assert(pending(noVersion, 15) == 15, "Unversioned ordinary confirmation bypassed watermark")
noVersion.items = {}
noVersion.error = "OperationConflict"
assert(pending(noVersion, 15) == 15, "Unversioned terminal rejection bypassed watermark")
local badHeader = snapshot(nil);
(badHeader :: any).profileRevision = "15"
visible(badHeader)
assert(
	pending(badHeader, 15) == 15 and pending(badHeader, nil) == nil,
	"Malformed header was treated as legacy"
)
badHeader.items = {}
badHeader.error = "GoShop"
assert(pending(badHeader, 15) == 15, "Malformed header terminal rejection accepted")
local busy = snapshot(16)
busy.available = false
assert(pending(busy, 15) == 16, "Confirmed busy header should be observation only")
local _, idle, _, noPendingHigh = Flow.observeSnapshot(nil, snapshot(20), 311, false, 16)
assert(idle == "Idle" and noPendingHigh == 20, "No-pending Saving header did not advance watermark")
local same = snapshot(20)
same.heldPurchaseProof = proof(20)
assert(
	select(2, Flow.observeSnapshot(prior(), same, 311, true, noPendingHigh)) == "ConfirmedWorkshop",
	"Equal fresh retry rejected"
)

local home = snapshot(21)
visible(home)
local _, normal, normalId = Flow.observeSnapshot(prior(), home, 311, true, 20)
assert(
	normal == "Confirmed" and normalId == "held",
	"Fresh legitimate home item confirmation changed"
)
local rejected = snapshot(21)
rejected.error = "OperationConflict"
assert(
	select(2, Flow.observeSnapshot(prior(), rejected, 311, true, 20)) == "Rejected",
	"Fresh eligible terminal error did not resolve"
)
local legacy = snapshot(nil)
visible(legacy)
assert(
	select(2, Flow.observeSnapshot(prior(), legacy, 311, false, nil)) == "Confirmed",
	"No-watermark legacy path must preserve ordinary behavior"
)
legacy.items = {}
legacy.error = "GoShop"
assert(
	select(2, Flow.observeSnapshot(prior(), legacy, 311, false, nil)) == "Rejected",
	"No-watermark legacy rejection changed"
)

local function bad(change: (Types.HeldPurchaseProof, Types.Snapshot) -> ())
	local s = snapshot(22)
	local pp = proof(22)
	s.heldPurchaseProof = pp
	change(pp, s)
	assert(pending(s, 21) == 22, "Malformed proof must not settle or lose valid observed header")
end
bad(function(p)
	p.requestId = "wrong"
end)
bad(function(p)
	p.ownerUserId = 8
end)
bad(function(p)
	(p :: any).location = "Home"
end)
bad(function(p)
	p.profileRevision = 21
end)
bad(function(p)
	p.workshopRevision = -1
end)
bad(function(p)
	p.modelVersion = math.huge
end)
bad(function(p)
	p.receipt.operationId = "gift:prior-buy"
end)
bad(function(p)
	(p.receipt :: any).kind = "Reward"
end)
bad(function(p)
	p.receipt.subjectId = "different"
end)
bad(function(p)
	p.receipt.itemInstanceId = "bad id"
end)
bad(function(p)
	p.receipt.dollarsDelta = 7
end)
bad(function(p)
	p.receipt.dollarsDelta = -1000000001
end)
bad(function(p)
	p.receipt.xpDelta = 1
end)
bad(function(p)
	p.receipt.at = 0 / 0
end)
bad(function(p)
	p.receipt.at = 9007199254740992
end)
bad(function(p)
	(p.receipt :: any).extra = true
end)
bad(function(p)
	setmetatable(p :: any, {})
end)
bad(function(_, s)
	s.ack = "other"
end)
bad(function(_, s)
	s.error = "GoShop"
end)
bad(function(_, s)
	visible(s)
end)
bad(function(_, s)
	table.insert(s.items, {
		id = "different",
		catalogId = "floor-plant-v1",
		purchaseOperationId = "purchase:prior-buy",
	})
end)
bad(function(_, s)
	table.insert(
		s.items,
		{ id = "held", catalogId = "floor-plant-v1", purchaseOperationId = "purchase:other" }
	)
end)
local corruptVisible = snapshot(23);
(corruptVisible.items :: any)[1] = {
	id = "held",
	catalogId = "floor-plant-v1",
	purchaseOperationId = "purchase:prior-buy",
	unexpected = true,
}
assert(pending(corruptVisible, 22) == 23, "Malformed version-aware ordinary evidence accepted")
assert(pending(good, 9, false) == 10, "Saving status should not settle even exact proof")
assert(pending(good, 9, true, 8) == 10, "Wrong local actor accepted")

local retry = prior()
local eligible = snapshot(24)
assert(
	Flow.canRetryPrior(retry, eligible, 311, true, 24, retry.requestId, retry.catalogId, 8),
	"Existing exact v29 retry unavailable away"
)
assert(
	not Flow.canRetryPrior(retry, eligible, 311, true, 25, retry.requestId, retry.catalogId, 8),
	"Stale profile header enabled retry"
)
assert(
	not Flow.canRetryPrior(retry, eligible, 311, true, nil, retry.requestId, retry.catalogId, 8),
	"No observed watermark enabled retry"
)
assert(
	not Flow.canRetryPrior(retry, eligible, 311, true, 24, "different", retry.catalogId, 8),
	"Stale same-SKU rendered request enabled retry"
)
assert(
	not Flow.canRetryPrior(retry, eligible, 311, true, 24, retry.requestId, "other-sku", 8),
	"Different SKU enabled retry"
)
assert(
	not Flow.canRetryPrior(nil, eligible, 311, true, 24, retry.requestId, retry.catalogId, 8),
	"No pending intent enabled away purchase"
)
assert(
	not Flow.canRetryPrior(retry, eligible, 311, false, 24, retry.requestId, retry.catalogId, 8),
	"Saving client enabled retry"
)
assert(
	not Flow.canRetryPrior(retry, eligible, 311, true, 24, retry.requestId, retry.catalogId, 7),
	"Retry delay bypassed"
)
eligible.available = false
assert(
	not Flow.canRetryPrior(retry, eligible, 311, true, 24, retry.requestId, retry.catalogId, 8),
	"Unavailable snapshot enabled retry"
)
print(
	"PASS v29 purchase flow: exact held receipt, global all-path watermark before Ready, malformed/contradictory/legacy/error cases and existing retry"
)
