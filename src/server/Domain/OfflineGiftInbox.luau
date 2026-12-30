--!strict
-- In-memory contract only. This module is not a storage reader, writer or API.
-- All evidence must eventually be supplied by a trusted, confirmed server reader.
local Profile = require("./Profile")
local Gifts = require("./Gifts")
local Config = require("./EconomyConfig")
local MAX = 9007199254740991
type Decision = Gifts.Decision
export type Offer = {
	gift: Profile.Gift,
	sequence: number,
	generation: number,
	issuedAt: number,
}
export type Funding = {
	offer: Offer,
	operationId: string,
	confirmationId: string,
}
export type Claim = { offer: Offer, operationId: string }
export type ConfirmedClaim = { candidate: Claim, confirmationId: string }
export type RecipientView = {
	id: string,
	sender: number,
	item: string,
	expires: number,
	generation: number,
}
type Slot = {
	funding: Funding,
	decision: Decision?,
	senderSettled: boolean,
	recipientSettled: boolean,
}
export type State = { recipient: number, generation: number, retiredId: string?, slot: Slot? }
export type Side = "Sender" | "Recipient"
export type Action = "Spend" | "Refund" | "Grant" | "Release"
export type Intent = {
	offer: Offer,
	side: Side,
	decision: Decision,
	action: Action,
	operationId: string,
}
local Inbox = {}
-- Runtime freeze is intentional; keep the existing Luau structural interface
-- for the shared quote shape (the checker otherwise narrows it to a new read-only type).
local function immutable<T>(value: T): T
	table.freeze(value :: any)
	return value
end

-- A logical private address, distinct from existing live "gift:<id>" decisions.
-- This does not select/create any provider storage or authorize a read.
function Inbox.address(recipient: unknown): string?
	return if Profile.integer(recipient, 1, MAX)
		then "offline-inbox:" .. string.format("%.0f", recipient :: number)
		else nil
end

-- Construct only for a proven absent address. Never overwrite an existing
-- generation, including an empty one, or use this as a corrupt-data fallback.
function Inbox.empty(recipient: unknown): State?
	if not Inbox.address(recipient) then
		return nil
	end
	local result: State =
		{ recipient = recipient :: number, generation = 0, retiredId = nil, slot = nil }
	immutable(result)
	return result
end

local function same(a: Offer, b: Offer): boolean
	local x, y = a.gift, b.gift
	return a.generation == b.generation
		and a.sequence == b.sequence
		and a.issuedAt == b.issuedAt
		and x.id == y.id
		and x.sender == y.sender
		and x.recipient == y.recipient
		and x.item == y.item
		and x.dollars == y.dollars
		and x.modelVersion == y.modelVersion
		and x.expires == y.expires
end

local function validOffer(offer: Offer): boolean
	if type(offer) ~= "table" or type(offer.gift) ~= "table" then
		return false
	end
	local gift = offer.gift
	return Profile.giftId(gift.id)
		and Profile.integer(gift.sender, 1, MAX)
		and Profile.integer(gift.recipient, 1, MAX)
		and gift.sender ~= gift.recipient
		and Profile.integer(offer.sequence, 1, 1000000000)
		and Profile.integer(offer.generation, 1, MAX)
		and Profile.integer(offer.issuedAt, 1, MAX)
		and Profile.integer(gift.expires, 1, MAX)
		and gift.expires > offer.issuedAt
		and Profile.identifier(gift.item)
		and Profile.integer(gift.dollars, 1, Config.maxDollars)
		and Profile.integer(gift.modelVersion, 1, 1000000)
end

local function copyOffer(offer: Offer): Offer
	local gift = offer.gift
	local giftCopy: Profile.Gift = {
		id = gift.id,
		sender = gift.sender,
		recipient = gift.recipient,
		item = gift.item,
		dollars = gift.dollars,
		modelVersion = gift.modelVersion,
		expires = gift.expires,
	}
	immutable(giftCopy)
	local result: Offer = {
		gift = giftCopy,
		sequence = offer.sequence,
		generation = offer.generation,
		issuedAt = offer.issuedAt,
	}
	immutable(result)
	return result
end

local function openAt(offer: Offer, now: number): boolean
	return Profile.integer(now, 1, MAX) and now >= offer.issuedAt and now < offer.gift.expires
end

-- Quote from the current server catalogue before reserving anything.
-- Lifetime policy is explicitly supplied by a future authorized caller; no
-- new offline expiry default, monetary formula, or profile field is chosen.
function Inbox.quote(
	state: State,
	sender: number,
	sequence: number,
	id: string,
	item: string,
	now: number,
	expires: number,
	lifetimeLimit: number
): Offer?
	local product = Config.catalog[item]
	if
		state.slot ~= nil
		or not Inbox.address(sender)
		or not Inbox.address(state.recipient)
		or state.recipient == sender
		or not Profile.integer(state.generation, 0, MAX - 1)
		or not Profile.giftId(id)
		or id == state.retiredId
		or not Profile.integer(sequence, 1, 1000000000)
		or not Profile.integer(now, 1, MAX)
		or not Profile.integer(expires, 1, MAX)
		or not Profile.integer(lifetimeLimit, 1, MAX)
		or expires <= now
		or expires - now > lifetimeLimit
		or not table.find(Gifts.catalog, item)
		or not product
	then
		return nil
	end
	return copyOffer({
		gift = {
			id = id,
			sender = sender,
			recipient = state.recipient,
			item = item,
			dollars = product.dollars,
			modelVersion = product.modelVersion,
			expires = expires,
		},
		sequence = sequence,
		generation = state.generation + 1,
		issuedAt = now,
	})
end

local function operation(offer: Offer, phase: string): string
	return "offline-gift:"
		.. string.format("%.0f", offer.gift.recipient)
		.. ":"
		.. string.format("%.0f", offer.generation)
		.. ":"
		.. offer.gift.id
		.. ":"
		.. phase
end

function Inbox.fundingOperation(offer: Offer): string
	return operation(offer, "reserve")
end

local function updated(state: State, generation: number, slot: Slot?, retiredId: string?): State
	if slot then
		immutable(slot)
	end
	local result: State = {
		recipient = state.recipient,
		generation = generation,
		retiredId = retiredId or state.retiredId,
		slot = slot,
	}
	immutable(result)
	return result
end

-- Funding is evidence-shaped, not a proof of persistence by itself. A future
-- caller must re-read a confirmed outbox bound to this exact actor, offer,
-- generation, sequence and operation; a mere quote/client value is invalid.
function Inbox.publish(state: State, actor: number, funding: Funding?, now: number): State?
	if not funding or type(funding) ~= "table" then
		return nil
	end
	local offer = funding.offer
	if
		not validOffer(offer)
		or actor ~= offer.gift.sender
		or state.recipient ~= offer.gift.recipient
		or funding.operationId ~= Inbox.fundingOperation(offer)
		or not Profile.identifier(funding.confirmationId)
	then
		return nil
	end
	local slot = state.slot
	if slot then
		-- An uncertain publication may reconcile the identical offer and funding
		-- without opening a second slot; never replace the first winner.
		return if same(slot.funding.offer, offer)
				and slot.funding.confirmationId == funding.confirmationId
				and slot.funding.operationId == funding.operationId
			then state
			else nil
	end
	if
		not Profile.integer(state.generation, 0, MAX - 1)
		or offer.generation ~= state.generation + 1
		or offer.gift.id == state.retiredId
		or not openAt(offer, now)
	then
		return nil
	end
	-- Initial publication must match the server catalogue quote. If the
	-- catalogue changes before publication, refuse; the future outbox
	-- recovery protocol must resolve its reservation, never silently reprice.
	local product = Config.catalog[offer.gift.item]
	if
		not product
		or not table.find(Gifts.catalog, offer.gift.item)
		or offer.gift.dollars ~= product.dollars
		or offer.gift.modelVersion ~= product.modelVersion
	then
		return nil
	end
	local evidence: Funding = {
		offer = copyOffer(offer),
		operationId = funding.operationId,
		confirmationId = funding.confirmationId,
	}
	immutable(evidence)
	return updated(state, offer.generation, {
		funding = evidence,
		decision = nil,
		senderSettled = false,
		recipientSettled = false,
	})
end

-- Expose only the active offer to its recipient. Do not send State, Funding,
-- or any terminal evidence/other recipient records to a client.
function Inbox.view(state: State, actor: number, now: number): RecipientView?
	local slot = state.slot
	if not slot or slot.decision or actor ~= state.recipient then
		return nil
	end
	local offer = slot.funding.offer
	if not openAt(offer, now) then
		return nil
	end
	-- A recipient needs the addressed choice, not the sender's sequence,
	-- reserved dollars, funding proof or another player's profile metadata.
	local result: RecipientView = {
		id = offer.gift.id,
		sender = offer.gift.sender,
		item = offer.gift.item,
		expires = offer.gift.expires,
		generation = offer.generation,
	}
	return immutable(result)
end

local function addressed(state: State, actor: number, id: string, generation: number): Slot?
	local slot = state.slot
	return if slot
			and actor == state.recipient
			and generation == state.generation
			and id == slot.funding.offer.gift.id
		then slot
		else nil
end

-- Capacity values are from a trusted confirmed recipient reader (including
-- all reservations). This creates an intent only: the caller still must
-- durably reserve that recipient's slot before any Accepted transition.
function Inbox.prepare(
	state: State,
	actor: number,
	id: string,
	generation: number,
	now: number,
	occupiedSlots: number,
	incomingSlotFree: boolean,
	duplicateItem: boolean
): Claim?
	local slot = addressed(state, actor, id, generation)
	if
		not slot
		or slot.decision
		or not openAt(slot.funding.offer, now)
		or not Profile.integer(occupiedSlots, 0, Config.maxItems - 1)
		or incomingSlotFree ~= true
		or duplicateItem ~= false
	then
		return nil
	end
	local result: Claim = {
		offer = slot.funding.offer,
		operationId = operation(slot.funding.offer, "prepare"),
	}
	immutable(result)
	return result
end

local function resolve(state: State, slot: Slot, decision: Decision): State
	local nextSlot = table.clone(slot)
	nextSlot.decision = decision
	return updated(state, state.generation, nextSlot)
end

function Inbox.accept(state: State, actor: number, claim: ConfirmedClaim?, now: number): State?
	if
		not claim
		or type(claim) ~= "table"
		or type(claim.candidate) ~= "table"
		or not validOffer(claim.candidate.offer)
		or not Profile.identifier(claim.confirmationId)
	then
		return nil
	end
	local offer = claim.candidate.offer
	local slot = addressed(state, actor, offer.gift.id, offer.generation)
	if
		not slot
		or not same(slot.funding.offer, offer)
		or claim.candidate.operationId ~= operation(offer, "prepare")
	then
		return nil
	end
	if slot.decision == "Accepted" then
		return state
	end
	if slot.decision ~= nil or not openAt(offer, now) then
		return nil
	end
	return resolve(state, slot, "Accepted")
end

function Inbox.decline(
	state: State,
	actor: number,
	id: string,
	generation: number,
	now: number
): State?
	local slot = addressed(state, actor, id, generation)
	if not slot then
		return nil
	end
	if slot.decision == "Refund" then
		return state
	end
	if slot.decision ~= nil or not openAt(slot.funding.offer, now) then
		return nil
	end
	return resolve(state, slot, "Refund")
end

-- A trusted server clock may close an undecided expired slot. The existing
-- journal decision vocabulary is monotonic; expiry cannot undo Accepted.
function Inbox.expire(state: State, now: number): State?
	local slot = state.slot
	if not slot or not Profile.integer(now, 1, MAX) or now < slot.funding.offer.gift.expires then
		return nil
	end
	return if slot.decision then state else resolve(state, slot, "Refund")
end

-- No wallet or inventory writes here. A pending action is a *replayable
-- intent*, not authority to apply a payment twice, and its identity is stable
-- across unknown acknowledgements. Future per-profile writes must be idempotent.
function Inbox.pending(state: State, actor: number): Intent?
	local slot = state.slot
	if not slot or not slot.decision then
		return nil
	end
	local offer = slot.funding.offer
	local side: Side
	local action: Action
	if actor == offer.gift.sender and not slot.senderSettled then
		side, action = "Sender", if slot.decision == "Accepted" then "Spend" else "Refund"
	elseif actor == offer.gift.recipient and not slot.recipientSettled then
		side, action = "Recipient", if slot.decision == "Accepted" then "Grant" else "Release"
	else
		return nil
	end
	local result: Intent = {
		offer = offer,
		side = side,
		decision = slot.decision,
		action = action,
		operationId = operation(offer, string.lower(side)),
	}
	immutable(result)
	return result
end

function Inbox.acknowledge(
	state: State,
	actor: number,
	intent: Intent,
	confirmationId: string
): State?
	local slot, pending = state.slot, Inbox.pending(state, actor)
	if
		not slot
		or not pending
		or type(intent) ~= "table"
		or not validOffer(intent.offer)
		or not Profile.identifier(confirmationId)
		or intent.side ~= pending.side
		or intent.action ~= pending.action
		or intent.decision ~= pending.decision
		or intent.operationId ~= pending.operationId
		or not same(intent.offer, pending.offer)
	then
		return nil
	end
	local nextSlot = table.clone(slot)
	if pending.side == "Sender" then
		nextSlot.senderSettled = true
	else
		nextSlot.recipientSettled = true
	end
	return updated(state, state.generation, nextSlot)
end

function Inbox.retire(state: State, actor: number, id: string, generation: number): State?
	local slot = state.slot
	if
		not slot
		or not slot.decision
		or not slot.senderSettled
		or not slot.recipientSettled
		or generation ~= state.generation
		or slot.funding.offer.gift.id ~= id
		or (actor ~= slot.funding.offer.gift.sender and actor ~= state.recipient)
	then
		return nil
	end
	-- Keep the high-water generation even after both sides have confirmed.
	return updated(state, state.generation, nil, id)
end
return table.freeze(Inbox)
