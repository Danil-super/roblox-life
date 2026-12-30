--!strict
local Inbox = require("../src/server/Domain/OfflineGiftInbox")
local Profile = require("../src/server/Domain/Profile")
local Config = require("../src/server/Domain/EconomyConfig")
local Gifts = require("../src/server/Domain/Gifts")
local MAX = 9007199254740991
local idA, idB, idC = string.rep("a", 32), string.rep("b", 32), string.rep("c", 32)

local function funding(offer: Inbox.Offer): Inbox.Funding
	return {
		offer = offer,
		operationId = Inbox.fundingOperation(offer),
		confirmationId = "fixture-reserve-confirmed",
	}
end

local function claim(candidate: Inbox.Claim): Inbox.ConfirmedClaim
	return { candidate = candidate, confirmationId = "fixture-prepare-confirmed" }
end

local invalidIds: { unknown } = { 0, -1, 1.5, 0 / 0, math.huge, MAX + 1, "2", {}, true }
for _, invalid in invalidIds do
	assert(
		Inbox.address(invalid) == nil and Inbox.empty(invalid) == nil,
		"Invalid logical address accepted"
	)
end
assert(Inbox.address(2) == "offline-inbox:2", "Recipient address is not canonical")
assert(Inbox.address(MAX) == "offline-inbox:9007199254740991", "Largest exact ID lost precision")
assert(Gifts.seconds == 90, "Existing online offer lifetime changed")

local empty = assert(Inbox.empty(20), "Valid recipient address refused")
assert(
	empty.recipient == 20 and empty.generation == 0 and not empty.slot,
	"New logical slot was not empty"
)
assert(table.isfrozen(empty), "Initial state is mutable")

for _, product in Gifts.catalog do
	local quoted = assert(
		Inbox.quote(empty, 10, 1, idA, product, 100, 200, 100),
		"Approved catalogue quote rejected"
	)
	assert(
		quoted.gift.dollars == Config.catalog[product].dollars
			and quoted.gift.modelVersion == Config.catalog[product].modelVersion,
		"Offline quote did not use the exact server catalogue"
	)
end
for _, item in { "robux", "workwear-teal-apron-v1", "oak-divider-v1", "gift:owned", "unlisted" } do
	assert(
		not Inbox.quote(empty, 10, 1, idA, item, 100, 200, 100),
		"Unsupported, owned or noncatalogue transfer admitted"
	)
end
for _, sender in { 20, 0, -1, MAX + 1, 1.25 } do
	assert(
		not Inbox.quote(empty, sender, 1, idA, "floor-plant-v1", 100, 200, 100),
		"Invalid sender or self gift"
	)
end
assert(not Inbox.quote(empty, 10, 0, idA, "floor-plant-v1", 100, 200, 100), "Invalid sequence")
assert(
	not Inbox.quote(empty, 10, 1000000001, idA, "floor-plant-v1", 100, 200, 100),
	"Sequence overflow"
)
assert(
	not Inbox.quote(empty, 10, 1, "bad", "floor-plant-v1", 100, 200, 100),
	"Malformed operation identity"
)
assert(not Inbox.quote(empty, 10, 1, idA, "floor-plant-v1", 100, 100, 100), "Zero lifetime")
assert(not Inbox.quote(empty, 10, 1, idA, "floor-plant-v1", 100, 99, 100), "Past expiry")
assert(
	not Inbox.quote(empty, 10, 1, idA, "floor-plant-v1", 100, 201, 100),
	"Policy lifetime exceeded"
)
assert(not Inbox.quote(empty, 10, 1, idA, "floor-plant-v1", 100, MAX + 1, MAX), "Expiry overflow")
assert(
	not Inbox.quote(empty, 10, 1, idA, "floor-plant-v1", 100, 200, 0),
	"No explicit lifetime policy"
)
assert(
	not Inbox.quote(empty, 10, 1, idA, "floor-plant-v1", 100, 200, 0 / 0),
	"Nonfinite policy accepted"
)

local a = assert(
	Inbox.quote(empty, 10, 7, idA, "floor-plant-v1", 100, 200, 100),
	"Valid new offer failed"
)
local b =
	assert(Inbox.quote(empty, 11, 1, idB, "side-table-v1", 100, 200, 100), "Competing quote failed")
local duplicateId = assert(
	Inbox.quote(empty, 10, 8, idA, "side-table-v1", 100, 200, 100),
	"Duplicate fixture failed"
)
local otherAddress = assert(Inbox.empty(21), "Second recipient failed")
local other = assert(
	Inbox.quote(otherAddress, 10, 7, idA, "floor-plant-v1", 100, 200, 100),
	"Second address fixture failed"
)
assert(
	Inbox.fundingOperation(a) ~= Inbox.fundingOperation(other),
	"Operation ID collided across recipients"
)
assert(
	a.generation == 1 and a.sequence == 7 and a.gift.sender == 10 and a.gift.recipient == 20,
	"Quote lost exact sender, recipient, sequence or generation"
)
assert(table.isfrozen(a) and table.isfrozen(a.gift), "Quote not immutable")

local fa = funding(a)
assert(not Inbox.publish(empty, 10, nil, 100), "Unfunded quote became visible")
assert(not Inbox.publish(empty, 10, a :: any, 100), "Quote alone was accepted as confirmed funding")
assert(not Inbox.publish(empty, 11, fa, 100), "Foreign sender published")
assert(not Inbox.publish(otherAddress, 10, fa, 100), "Funding was visible at a foreign recipient")
assert(not Inbox.publish(empty, 10, fa, 99), "Publication predates issuance")
assert(not Inbox.publish(empty, 10, fa, 200), "Expired unpublished funding opened a slot")
local bad = funding(a)
bad.confirmationId = ""
assert(not Inbox.publish(empty, 10, bad, 100), "Unknown reserve confirmation became visible")
bad.confirmationId, bad.operationId = "fixture", "gift:" .. idA
assert(not Inbox.publish(empty, 10, bad, 100), "Online journal key reused as offline reserve")
local forgedOffer = table.clone(a)
forgedOffer.gift = table.clone(a.gift)
forgedOffer.gift.dollars -= 1
assert(not Inbox.publish(empty, 10, funding(forgedOffer), 100), "Price modified after server quote")
forgedOffer.gift.dollars = a.gift.dollars
forgedOffer.gift.modelVersion += 1
assert(
	not Inbox.publish(empty, 10, funding(forgedOffer), 100),
	"Model version modified after server quote"
)

local unlisted = table.clone(a)
unlisted.gift = table.clone(a.gift)
unlisted.gift.item = "oak-divider-v1"
unlisted.gift.dollars = Config.catalog["oak-divider-v1"].dollars
unlisted.gift.modelVersion = Config.catalog["oak-divider-v1"].modelVersion
assert(
	not Inbox.publish(empty, 10, funding(unlisted), 100),
	"Unlisted existing catalogue asset admitted with otherwise exact price/model version"
)

local open = assert(Inbox.publish(empty, 10, fa, 100), "Confirmed funded offer not published")
assert(
	empty.slot == nil and empty.generation == 0 and open.generation == 1,
	"Publication mutated previous state"
)
assert(
	open.slot
		and table.isfrozen(open.slot)
		and table.isfrozen(open.slot.funding)
		and table.isfrozen(open),
	"Published state is mutable"
)
assert(
	Inbox.publish(open, 10, fa, 150) == open,
	"Lost publication acknowledgement created a second slot"
)
local differentConfirmation = funding(a)
differentConfirmation.confirmationId = "different"
assert(
	not Inbox.publish(open, 10, differentConfirmation, 150),
	"Changed funding confirmation replaced winner"
)
assert(not Inbox.publish(open, 11, funding(b), 110), "Competing sender exceeded one-slot capacity")
assert(
	not Inbox.publish(open, 10, funding(duplicateId), 110),
	"Different offer reused the winning ID"
)
assert(
	not Inbox.quote(open, 11, 2, idC, "bookcase-v1", 110, 150, 100),
	"Full inbox produced new quote"
)
local view = assert(Inbox.view(open, 20, 150), "Addressed funded recipient cannot see offer")
assert(
	view.id == idA
		and view.sender == 10
		and view.item == "floor-plant-v1"
		and view.generation == 1
		and table.isfrozen(view),
	"Visible offer changed"
)
local fields = 0
local rawView = (view :: unknown) :: { [string]: unknown }
for key in rawView do
	fields += 1
	assert(
		key == "id" or key == "sender" or key == "item" or key == "expires" or key == "generation",
		"Recipient view exposed private funding/sequence data"
	)
end
assert(fields == 5, "Recipient view is not minimal")
assert(
	not Inbox.view(open, 10, 150) and not Inbox.view(open, 21, 150),
	"Foreign actor received inbox contents"
)
assert(
	not Inbox.view(open, 20, 99) and not Inbox.view(open, 20, 200),
	"Unissued or expired offer visible"
)
assert(not Inbox.expire(open, 199), "Expiry happened early")
assert(
	not Inbox.pending(open, 10) and not Inbox.pending(open, 20),
	"Unresolved offer issued settlement intent"
)

local function prepareAt(
	actor: number,
	id: string,
	generation: number,
	at: number,
	count: number,
	free: boolean,
	duplicate: boolean
)
	return Inbox.prepare(open, actor, id, generation, at, count, free, duplicate)
end
assert(not prepareAt(10, idA, 1, 110, 0, true, false), "Foreign actor prepared")
assert(not prepareAt(20, idB, 1, 110, 0, true, false), "Wrong offer prepared")
assert(not prepareAt(20, idA, 2, 110, 0, true, false), "Wrong generation prepared")
assert(not prepareAt(20, idA, 1, 200, 0, true, false), "Expired offer prepared")
assert(
	not prepareAt(20, idA, 1, 110, Config.maxItems, true, false),
	"Full recipient inventory reserved"
)
assert(not prepareAt(20, idA, 1, 110, 1, false, false), "Existing incoming reservation ignored")
assert(not prepareAt(20, idA, 1, 110, 1, true, true), "Duplicate inventory claim prepared")
assert(not prepareAt(20, idA, 1, 110, -1, true, false), "Invalid capacity admitted")
local ready = assert(
	prepareAt(20, idA, 1, 110, Config.maxItems - 1, true, false),
	"Last free slot could not prepare"
)
local repeated =
	assert(prepareAt(20, idA, 1, 111, Config.maxItems - 1, true, false), "Identical prepare failed")
assert(
	ready.operationId == repeated.operationId and table.isfrozen(ready),
	"Preparing a retry generated another claim identity"
)
assert(not Inbox.accept(open, 20, ready :: any, 112), "Unconfirmed claim accepted")
local confirmed = claim(ready)
assert(not Inbox.accept(open, 21, confirmed, 112), "Foreign recipient accepted")
assert(not Inbox.accept(open, 20, confirmed, 200), "Expiry boundary accepted")
local wrongClaim = claim({ offer = ready.offer, operationId = "wrong" })
assert(not Inbox.accept(open, 20, wrongClaim, 112), "Wrong recipient reserve proof accepted")
local noConfirmation = claim(ready)
noConfirmation.confirmationId = ""
assert(not Inbox.accept(open, 20, noConfirmation, 112), "Unknown recipient write accepted")

local accepted = assert(Inbox.accept(open, 20, confirmed, 112), "Confirmed claim refused")
assert(
	accepted.slot
		and accepted.slot.decision == "Accepted"
		and open.slot
		and open.slot.decision == nil,
	"Decision did not preserve original value and exact existing vocabulary"
)
assert(
	Inbox.accept(accepted, 20, confirmed, 250) == accepted,
	"Lost acceptance acknowledgement changed verdict"
)
assert(not Inbox.decline(accepted, 20, idA, 1, 113), "Decline reversed accepted settlement")
assert(Inbox.expire(accepted, 200) == accepted, "Expiry reversed accepted settlement")
assert(
	not Inbox.view(accepted, 20, 113)
		and not Inbox.prepare(accepted, 20, idA, 1, 113, 0, true, false),
	"Settled offer exposed a second claim"
)
assert(not Inbox.pending(accepted, 21), "Foreign actor got settlement intent")
local spend = assert(Inbox.pending(accepted, 10), "Sender spend missing")
local grant = assert(Inbox.pending(accepted, 20), "Recipient grant missing")
assert(
	spend.action == "Spend" and grant.action == "Grant" and spend.operationId ~= grant.operationId,
	"Decision did not bind separate side intents"
)
assert(
	(assert(Inbox.pending(accepted, 20), "Pending retry disappeared")).operationId
		== grant.operationId,
	"Uncertain recipient confirmation produced a new grant ID"
)
assert(not Inbox.acknowledge(accepted, 10, grant, "fixture"), "Sender acknowledged recipient grant")
assert(not Inbox.acknowledge(accepted, 20, grant, ""), "Unconfirmed grant cleared")
local forgedGrant = table.clone(grant)
forgedGrant.action = "Refund"
assert(
	not Inbox.acknowledge(accepted, 20, forgedGrant, "fixture"),
	"Altered settlement intent acknowledged"
)
assert(not Inbox.retire(accepted, 20, idA, 1), "Unacknowledged decision discarded")
local one = assert(
	Inbox.acknowledge(accepted, 20, grant, "fixture-grant"),
	"Confirmed recipient grant not acknowledged"
)
assert(
	not Inbox.pending(one, 20) and not Inbox.acknowledge(one, 20, grant, "fixture-grant"),
	"Recipient grant reopened after acknowledgement"
)
assert(
	(assert(Inbox.pending(one, 10), "Sender absent lost spend")).operationId == spend.operationId,
	"Recipient acknowledgement changed sender intent"
)
assert(not Inbox.retire(one, 10, idA, 1), "Missing sender acknowledgement discarded")
local both = assert(
	Inbox.acknowledge(one, 10, spend, "fixture-spend"),
	"Confirmed sender spend not acknowledged"
)
assert(not Inbox.pending(both, 10) and not Inbox.pending(both, 20), "Settled sides reopened")
assert(
	not Inbox.retire(both, 21, idA, 1) and not Inbox.retire(both, 20, idB, 1),
	"Foreign/stale retirement accepted"
)
local cleared = assert(Inbox.retire(both, 20, idA, 1), "Both-ack terminal slot not retired")
assert(
	cleared.generation == 1 and cleared.retiredId == idA and not cleared.slot,
	"Empty state lost replay tombstone"
)
assert(not Inbox.publish(cleared, 10, fa, 150), "Retired funded identity replayed")
assert(
	not Inbox.quote(cleared, 10, 8, idA, "floor-plant-v1", 150, 170, 100),
	"Immediate duplicate retired ID reissued"
)
assert(
	not Inbox.accept(cleared, 20, confirmed, 150)
		and not Inbox.acknowledge(cleared, 20, grant, "fixture-grant"),
	"Retired grant identity replayed"
)
assert(not Inbox.publish(cleared, 11, funding(b), 150), "Losing old-generation intent republished")

local nextOffer = assert(
	Inbox.quote(cleared, 11, 2, idB, "side-table-v1", 150, 190, 100),
	"Second-generation offer refused"
)
local second = assert(
	Inbox.publish(cleared, 11, funding(nextOffer), 151),
	"Second-generation funded slot failed"
)
assert(
	second.generation == 2 and not Inbox.view(second, 10, 152),
	"Second generation lost privacy or monotonicity"
)
assert(not Inbox.decline(second, 20, idA, 1, 152), "Old generation declined current offer")
local secondClaim = assert(
	Inbox.prepare(second, 20, idB, 2, 152, 0, true, false),
	"Second recipient cannot prepare"
)
assert(not Inbox.decline(second, 11, idB, 2, 152), "Sender declined recipient offer")
local refund =
	assert(Inbox.decline(second, 20, idB, 2, 152), "Addressed decline did not decide Refund")
assert(
	refund.slot and refund.slot.decision == "Refund",
	"Decline did not use existing Refund decision"
)
assert(not Inbox.accept(refund, 20, claim(secondClaim), 153), "Acceptance reversed Refund")
assert(Inbox.expire(refund, 190) == refund, "Expiry changed prior Refund")
local refundSender = assert(Inbox.pending(refund, 11), "Sender refund missing")
local release = assert(Inbox.pending(refund, 20), "Recipient release missing")
assert(
	refundSender.action == "Refund"
		and release.action == "Release"
		and release.operationId ~= grant.operationId,
	"Refund granted an item or reused old operation ID"
)
local senderDone = assert(
	Inbox.acknowledge(refund, 11, refundSender, "fixture-refund"),
	"Confirmed refund not acknowledged"
)
assert(
	not Inbox.pending(senderDone, 11)
		and not Inbox.acknowledge(senderDone, 11, refundSender, "fixture-refund"),
	"Refund replay reopened the sender intent"
)
assert(not Inbox.retire(senderDone, 11, idB, 2), "Missing recipient release discarded refund")
local done = assert(
	Inbox.acknowledge(senderDone, 20, release, "fixture-release"),
	"Recipient release not acknowledged"
)
local secondCleared = assert(Inbox.retire(done, 11, idB, 2), "Second terminal not retired")
assert(
	secondCleared.generation == 2 and secondCleared.retiredId == idB,
	"Second retirement lost high-water state"
)
assert(
	not Inbox.publish(secondCleared, 10, fa, 160),
	"Older immutable spent offer replayed after another retirement"
)

-- Alternative expiry winner on the *same* unopened snapshot. A future adapter
-- must select only one transition atomically; this pure function is not a CAS.
local expired = assert(Inbox.expire(open, 200), "Boundary expiry did not decide")
assert(
	expired.slot
		and expired.slot.decision == "Refund"
		and not Inbox.accept(expired, 20, confirmed, 200),
	"Expiry winner allowed a late claim"
)

-- Synthetic old *already published and trusted* value, not a way to create
-- historical funding. The future versioned reader must preserve its provenance
-- and item/model support if the original allowed SKU is retired.
local historicalOffer = table.clone(a)
historicalOffer.gift = table.clone(a.gift)
historicalOffer.gift.item = "retired-catalog-v1"
local historicalFunding = funding(historicalOffer)
assert(
	not Inbox.publish(empty, 10, historicalFunding, 100),
	"New publication accepted a retired SKU"
)
local historicalState: Inbox.State = {
	recipient = 20,
	generation = 1,
	retiredId = nil,
	slot = {
		funding = historicalFunding,
		decision = nil,
		senderSettled = false,
		recipientSettled = false,
	},
}
assert(
	Inbox.publish(historicalState, 10, historicalFunding, 120) == historicalState,
	"Catalogue retirement made a matching already-published retry unreadable"
)
local historicView =
	assert(Inbox.view(historicalState, 20, 120), "Previously published recipient offer disappeared")
assert(
	historicView.item == historicalOffer.gift.item,
	"Already published SKU was silently replaced"
)
local historicClaim = assert(
	Inbox.prepare(historicalState, 20, idA, 1, 120, 0, true, false),
	"Historic slot lost claim"
)
local historicAccepted = assert(
	Inbox.accept(historicalState, 20, claim(historicClaim), 121),
	"Historic offer could not settle"
)
local historicGrant = assert(Inbox.pending(historicAccepted, 20), "Historic grant missing")
local historicAck = assert(
	Inbox.acknowledge(historicAccepted, 20, historicGrant, "fixture-historic-grant"),
	"Historic settlement could not acknowledge"
)
assert(not Inbox.pending(historicAck, 20), "Historic item claim reopened after acknowledgement")
local historicSpend = assert(Inbox.pending(historicAck, 10), "Historic sender spend missing")
local historicBoth = assert(
	Inbox.acknowledge(historicAck, 10, historicSpend, "fixture-historic-spend"),
	"Historic sender settlement could not acknowledge"
)
local historicRetired =
	assert(Inbox.retire(historicBoth, 10, idA, 1), "Historic terminal could not retire")
assert(
	historicRetired.generation == 1
		and not Inbox.publish(historicRetired, 10, historicalFunding, 122),
	"Historic retired funded identity replayed"
)

local nearlyFull: Inbox.State =
	{ recipient = MAX, generation = MAX - 1, retiredId = nil, slot = nil }
local last = assert(
	Inbox.quote(nearlyFull, 1, 1, idC, "bookcase-v1", 100, 110, 10),
	"Last generation refused"
)
assert(
	last.generation == MAX and Profile.identifier(Inbox.fundingOperation(last)),
	"Largest generation lost precision or bounded operation ID"
)
local lastOpen = assert(Inbox.publish(nearlyFull, 1, funding(last), 100), "Last slot not published")
local lastRefund = assert(Inbox.expire(lastOpen, 110), "Last slot timeout failed")
local lastSender = assert(Inbox.pending(lastRefund, 1), "Last refund intent missing")
local lastRecipient = assert(Inbox.pending(lastRefund, MAX), "Last release intent missing")
local lastOne = assert(
	Inbox.acknowledge(lastRefund, 1, lastSender, "fixture-last-refund"),
	"Last sender ack failed"
)
local lastBoth = assert(
	Inbox.acknowledge(lastOne, MAX, lastRecipient, "fixture-last-release"),
	"Last recipient ack failed"
)
local exhausted = assert(Inbox.retire(lastBoth, MAX, idC, MAX), "Last generation retirement failed")
assert(
	exhausted.generation == MAX
		and not Inbox.quote(exhausted, 1, 2, idB, "bookcase-v1", 111, 121, 10),
	"Generation rolled over/reset"
)

print(
	"PASS OfflineGiftInbox: canonical privacy, exact catalogue, reserve/claim proof shape, bounded generation, immutable verdict, independent idempotent settlement intents"
)
