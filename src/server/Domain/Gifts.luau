--!strict
local Profile = require("./Profile")
local Config = require("./EconomyConfig")
local Store = require("./ProfileStore")
type Gift = Profile.Gift
type Data = Profile.Profile
export type Decision = "Accepted" | "Refund"
type Intent = "Check" | "Accept" | "Decline"
local Gifts = {}
Gifts.seconds = 90
Gifts.catalog = table.freeze({ "side-table-v1", "floor-plant-v1", "floor-lamp-v1", "bookcase-v1" })

local function upgrade(profile: Data)
	profile.schemaVersion = math.max(23, profile.schemaVersion)
	profile.giftSequence = profile.giftSequence or 0
	local room = profile.housing
	room.wallFinish, room.floorFinish =
		room.wallFinish or "wallLinen", room.floorFinish or "floorOak"
end

function Gifts.reserve(
	sender: Data,
	sequence: number,
	id: string,
	to: number,
	item: string,
	now: number
): boolean
	local product = Config.catalog[item]
	if
		not sender.onboarding.completed
		or sender.giftOutgoing ~= nil
		or not Profile.integer(sequence, 1, 1000000000)
		or (sender.giftSequence or 0) + 1 ~= sequence
		or not Profile.giftId(id)
		or not Profile.integer(to, 1, 9007199254740991)
		or to == sender.userId
		or not Profile.integer(now, 1, 9007199254740991 - Gifts.seconds)
		or not table.find(Gifts.catalog, item)
		or not product
		or sender.wallet.dollars < product.dollars
	then
		return false
	end
	upgrade(sender)
	sender.wallet.dollars -= product.dollars
	sender.giftSequence, sender.giftOutgoing =
		sequence, {
			id = id,
			sender = sender.userId,
			recipient = to,
			item = item,
			dollars = product.dollars,
			modelVersion = product.modelVersion,
			expires = now + Gifts.seconds,
		}
	return true
end

function Gifts.prepare(recipient: Data, offer: Gift, now: number): boolean
	if
		not recipient.onboarding.completed
		or recipient.userId ~= offer.recipient
		or now >= offer.expires
		or recipient.giftIncoming ~= nil
		or recipient.inventory["gift:" .. offer.id] ~= nil
	then
		return false
	end
	local count = 0
	for _ in recipient.inventory do
		count += 1
		if count >= Config.maxItems then
			return false
		end
	end
	upgrade(recipient)
	recipient.giftIncoming = table.clone(offer)
	return true
end

function Gifts.decide(
	journal: Store.Adapter,
	offer: Gift,
	intent: Intent,
	clock: () -> number
): Decision?
	local ran, ok, saved = pcall(
		journal.update,
		"gift:" .. offer.id,
		function(current: unknown): unknown
			if current ~= nil then
				return if current == "Accepted" or current == "Refund" then current else nil
			end
			if intent == "Decline" or clock() >= offer.expires then
				return "Refund"
			end
			return if intent == "Accept" then "Accepted" else nil
		end
	)
	if ran and ok and (saved == "Accepted" or saved == "Refund") then
		return saved :: Decision
	end
	return nil
end

function Gifts.settleSender(sender: Data, id: string, decision: Decision): boolean
	local offer = sender.giftOutgoing
	if not offer or offer.id ~= id then
		return false
	end
	if decision == "Refund" then
		sender.wallet.dollars += offer.dollars
	end
	sender.giftOutgoing = nil
	return true
end

function Gifts.settleRecipient(
	recipient: Data,
	id: string,
	decision: Decision,
	now: number
): boolean
	local offer = recipient.giftIncoming
	if not offer or offer.id ~= id then
		return false
	end
	if decision == "Accepted" then
		local itemId = "gift:" .. id
		recipient.inventory[itemId] = {
			catalogItemId = offer.item,
			modelVersion = offer.modelVersion,
			acquiredAt = now,
			purchaseOperationId = itemId,
			paidDollars = 0,
		}
	end
	recipient.giftIncoming = nil
	return true
end

return table.freeze(Gifts)
