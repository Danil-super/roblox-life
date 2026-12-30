--!strict
local Profile = require("../src/server/Domain/Profile")
local Store = require("../src/server/Domain/ProfileStore")
local Gifts = require("../src/server/Domain/Gifts")
local Economy = require("../src/server/Domain/Economy")
local Config = require("../src/server/Domain/EconomyConfig")
local Workwear = require("../src/server/Domain/Workwear")
local WorkwearCatalog = require("../src/server/Domain/WorkwearCatalog")

local time = 100
local function now(): number
	return time
end
local records: { [string]: unknown } = {}
local loseReply = false
local adapter: Store.Adapter = {
	update = function(key, transform)
		local result = transform(records[key])
		if result ~= nil then
			records[key] = result
		end
		if loseReply then
			loseReply = false
			return false, "Lost response"
		end
		return true, result
	end,
}
local sender = Store.new(adapter, 1, "sender", now, 300)
local recipient = Store.new(adapter, 2, "recipient", now, 300)
assert(sender.load() and recipient.load(), "Initial profiles could not load")
assert(
	sender.transact(function(profile)
		profile.onboarding = { step = "DONE", completed = true }
		profile.wallet.dollars = 300
		return Profile.setRoomAccess(profile, "Friends")
	end),
	"Could not seed sender"
)
assert(
	recipient.transact(function(profile)
		profile.onboarding = { step = "DONE", completed = true }
		return true
	end),
	"Could not seed recipient"
)

local first = string.rep("a", 32)
loseReply = true
assert(not sender.transact(function(profile)
	assert(not Gifts.reserve(profile, 1, first, 1, "side-table-v1", now()), "Self gift reserved")
	assert(
		not Gifts.reserve(profile, 1, first, 2, "cozy-sofa-v1", now()),
		"Disallowed gift reserved"
	)
	return Gifts.reserve(profile, 1, first, 2, "side-table-v1", now())
end), "Lost reserve reply was reported as confirmed")
assert(not sender.read() and sender.retry(), "Lost reservation did not reconcile")
local senderData = assert(sender.read(), "Sender not ready")
local outgoing = assert(senderData.giftOutgoing, "Reservation disappeared on retry")
assert(outgoing.dollars == 120 and senderData.wallet.dollars == 180, "Incorrect reserved price")
assert(senderData.housing.access == "Friends", "Gift upgrade lost visit policy")
assert(not sender.transact(function(profile)
	return Gifts.reserve(profile, 1, first, 2, "side-table-v1", now())
end), "Repeated sequence reserved twice")
local bystander = Profile.new(3)
bystander.onboarding = { step = "DONE", completed = true }
assert(
	not Gifts.prepare(bystander, outgoing, now()),
	"Bystander could prepare another player's gift"
)
assert(
	recipient.transact(function(profile)
		return Gifts.prepare(profile, outgoing, now())
	end),
	"Could not reserve a place in recipient inventory"
)
loseReply = true
assert(not Gifts.decide(adapter, outgoing, "Accept", now), "Unconfirmed decision exposed")
assert(sender.close() and recipient.close(), "Profiles could not release their lease")
time = outgoing.expires + 1
local senderReload = Store.new(adapter, 1, "sender-reload", now, 300)
local recipientReload = Store.new(adapter, 2, "recipient-reload", now, 300)
assert(senderReload.load() and recipientReload.load(), "Could not restore either profile")
local verdict = assert((Gifts.decide(adapter, outgoing, "Decline", now)), "Decision lost on reload")
assert(verdict == "Accepted", "Timeout or decline overrode confirmed acceptance")
assert(
	senderReload.transact(function(profile)
		return Gifts.settleSender(profile, first, verdict)
	end),
	"Confirmed charge did not settle on sender"
)
loseReply = true
assert(not recipientReload.transact(function(profile)
	return Gifts.settleRecipient(profile, first, verdict, now())
end), "Lost item acknowledgement became success")
assert(recipientReload.retry(), "Could not recover accepted item after lost grant response")
assert(not recipientReload.transact(function(profile)
	return Gifts.settleRecipient(profile, first, verdict, now())
end), "Repeat granted a duplicate item")
local receiverData = assert(recipientReload.read(), "Recipient not ready after retry")
local inventory = receiverData.inventory
local itemId, item = next(inventory)
assert(
	itemId == "gift:" .. first and item and item.paidDollars == 0 and not next(inventory, itemId),
	"Gift was missing, duplicated or charged to the recipient"
)
assert(
	assert(senderReload.read(), "Sender not ready after settlement").wallet.dollars == 180,
	"Sender charge changed"
)
assert(receiverData.wallet.dollars == 0, "Recipient balance changed")

local second = string.rep("b", 32)
assert(
	senderReload.transact(function(profile)
		assert(
			not Gifts.reserve(profile, 1, second, 2, "side-table-v1", now()),
			"Reused send sequence"
		)
		return Gifts.reserve(profile, 2, second, 2, "floor-plant-v1", now())
	end),
	"Second valid gift could not reserve"
)
outgoing =
	assert(assert(senderReload.read(), "Sender not ready").giftOutgoing, "Second gift not found")
assert(not Gifts.decide(adapter, outgoing, "Check", now), "Fresh offer was decided early")
time = outgoing.expires
assert(Gifts.decide(adapter, outgoing, "Accept", now) == "Refund", "Expired offer accepted")
assert(
	senderReload.transact(function(profile)
		return Gifts.settleSender(profile, second, "Refund")
	end),
	"Timeout did not refund"
)
assert(not senderReload.transact(function(profile)
	return Gifts.settleSender(profile, second, "Refund")
end), "Timeout refunded twice")
senderData = assert(senderReload.read(), "Sender not ready after refund")
assert(
	senderData.wallet.dollars == 180 and senderData.giftSequence == 2,
	"Refund or send sequence did not persist"
)

local capped = Profile.new(4)
capped.onboarding = { step = "DONE", completed = true }
capped.wallet.dollars = Config.maxDollars
assert(
	Gifts.reserve(capped, 1, string.rep("c", 32), 2, "side-table-v1", now()),
	"Could not reserve at dollar cap"
)
assert(not Economy.repairDoor(capped, 1, time), "Award consumed reserved refund headroom")
assert(
	Gifts.settleSender(capped, string.rep("c", 32), "Refund")
		and capped.wallet.dollars == Config.maxDollars,
	"Refund failed at cap"
)
local full = Profile.new(2)
full.onboarding = { step = "DONE", completed = true }
full.wallet.dollars = 50000
for i = 1, Config.maxItems - 1 do
	assert(
		(Economy.purchase(full, "purchase" .. i, "side-table-v1", "item" .. i, time)),
		"Could not fill inventory fixture"
	)
end
local last = Profile.copy(capped)
last.wallet.dollars = 1000
assert(
	Gifts.reserve(last, 2, string.rep("d", 32), 2, "side-table-v1", now()),
	"Could not reserve capacity test gift"
)
outgoing = assert(last.giftOutgoing, "Capacity test offer missing")
assert(Gifts.prepare(full, outgoing, now()), "Last slot was not available")
assert(
	not Economy.purchase(full, "too-many", "side-table-v1", "one-too-many", time),
	"Purchase filled reserved slot"
)
assert(Gifts.decide(adapter, outgoing, "Decline", now) == "Refund", "Decline did not win")
assert(Gifts.decide(adapter, outgoing, "Accept", now) == "Refund", "Late acceptance undid decline")
assert(Gifts.settleRecipient(full, outgoing.id, "Refund", now()), "Decline did not release slot")
assert(
	(Economy.purchase(full, "now-fit", "side-table-v1", "final-slot", time)),
	"Last slot could not be used"
)
assert(not Gifts.prepare(full, outgoing, now()), "Full inventory accepted offer")
assert((Profile.decode(full, full.userId)), "Full valid inventory could not reload")
print(
	"PASS gifts: durable reserve/decision/grant retries, decline and expiry, sequence and capacity"
)

-- Sales may be enabled in a separate QA build. Gifts must not lose the
-- recipient's pending intent or either player's paid v28 ownership.
local dressedSender = Store.new(adapter, 5, "dressed-sender", now, 300)
local dressedRecipient = Store.new(adapter, 6, "dressed-recipient", now, 300)
assert(dressedSender.load() and dressedRecipient.load(), "Workwear gift profiles could not load")
assert(
	dressedSender.transact(function(profile)
		profile.onboarding = { step = "DONE", completed = true }
		profile.wallet.dollars = 600
		return Workwear.buy(profile, now()) and Workwear.setEquipped(profile, true)
	end),
	"Could not equip the sender's purchased outfit"
)
assert(
	dressedRecipient.transact(function(profile)
		profile.onboarding = { step = "DONE", completed = true }
		profile.wallet.dollars = 600
		profile.schemaVersion = Profile.CHECKPOINT_SCHEMA_VERSION
		return true
	end),
	"Could not save an eligible v27 gift recipient"
)
local dressGiftId = string.rep("e", 32)
assert(
	dressedSender.transact(function(profile)
		return Gifts.reserve(profile, 1, dressGiftId, 6, "side-table-v1", now())
	end),
	"Gift reserve rejected the sender's equipped v28 profile"
)
local savedOffer = assert(
	assert(dressedSender.read(), "Sender unreadable after gift reserve").giftOutgoing,
	"Gift reserve did not persist the offer"
)
assert(
	dressedRecipient.transact(function(profile)
		return Gifts.prepare(profile, savedOffer, now())
	end),
	"Recipient could not reserve an inventory slot"
)
assert(
	dressedRecipient.transact(function(profile)
		return Workwear.buy(profile, now())
	end),
	"v28 purchase rejected a pending gift invitation"
)
assert(
	dressedSender.close() and dressedRecipient.close(),
	"Mixed gift/workwear leases did not release"
)

local dressedSenderReload = Store.new(adapter, 5, "dressed-sender-reload", now, 300)
local dressedRecipientReload = Store.new(adapter, 6, "dressed-recipient-reload", now, 300)
assert(
	dressedSenderReload.load() and dressedRecipientReload.load(),
	"v28 gift profiles did not rejoin"
)
local beforeGift = assert(dressedRecipientReload.read(), "Prepared recipient is unreadable")
assert(
	assert(beforeGift.giftIncoming, "v28 purchase lost the pending incoming gift").id == dressGiftId,
	"Rejoin changed the pending incoming gift ID"
)
assert(
	Gifts.decide(adapter, savedOffer, "Accept", now) == "Accepted",
	"Gift decision not committed"
)
assert(
	dressedSenderReload.transact(function(profile)
		return Gifts.settleSender(profile, dressGiftId, "Accepted")
	end),
	"A v28 sender could not settle the accepted gift"
)
assert(
	dressedRecipientReload.transact(function(profile)
		return Gifts.settleRecipient(profile, dressGiftId, "Accepted", now())
	end),
	"A v28 recipient could not claim the accepted gift"
)
assert(not dressedRecipientReload.transact(function(profile)
	return Gifts.settleRecipient(profile, dressGiftId, "Accepted", now())
end), "Replaying an accepted gift settled twice in v28")
local dressedSenderData = assert(dressedSenderReload.read(), "Settled sender is unreadable")
local dressedRecipientData =
	assert(dressedRecipientReload.read(), "Settled recipient is unreadable")
local dressItemId, dressItem = next(dressedRecipientData.inventory)
assert(
	dressedSenderData.schemaVersion == 28
		and dressedRecipientData.schemaVersion == 28
		and assert(dressedSenderData.workwear, "Sender lost owned workwear on gift settlement").equipped
		and not assert(
			dressedRecipientData.workwear,
			"Recipient lost owned workwear on gift settlement"
		).equipped,
	"Gift settlement dropped v28 or changed equipped workwear"
)
assert(
	not dressedSenderData.giftOutgoing
		and not dressedRecipientData.giftIncoming
		and dressedSenderData.wallet.dollars == 600 - WorkwearCatalog.price - savedOffer.dollars
		and dressedRecipientData.wallet.dollars == 600 - WorkwearCatalog.price
		and dressItemId == "gift:" .. dressGiftId
		and dressItem
		and dressItem.paidDollars == 0
		and not next(dressedRecipientData.inventory, dressItemId),
	"v28 gifts changed ownership, charged the recipient, duplicated the item, or kept a reservation"
)
print("PASS gifts/workwear: v28 ownership, pending receipt, rejoin and exactly-once grant coexist")
