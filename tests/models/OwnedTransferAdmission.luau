--!strict
-- R0 reference model, NOT a profile codec, provider, or gameplay service.
-- Each input snapshot is assumed confirmed and immutable by an abstract reader.
-- The harness uses object identity for single-record compare-and-swap revisions;
-- neither a table nor a proposed transition is proof of a real durable write.
local MAX = 9007199254740991

type Basis = { recipient: number, round: number, generation: number }
export type Intent = {
	sender: number,
	sequence: number,
	request: string,
	transfer: string,
	lineage: string,
	basis: Basis,
	round: number,
	generation: number,
	issued: number,
	expires: number,
}
type Pending = { intent: Intent, phase: "Preparing" | "Locked" }
type Effect = "NoLock" | "Unlocked"
type ProofKind = "OwnRejection" | "NoClaimRoundFence"
type Reason = "Cancel" | "Expired" | "Ineligible"
type Rejection = { intent: Intent, reason: Reason, decidedAt: number }
type Result = {
	intent: Intent,
	effect: Effect,
	proofKind: ProofKind,
	rejection: Rejection?,
	fenceRound: number?,
}
export type Source = {
	sender: number,
	sequence: number,
	ready: boolean,
	pending: Pending?,
	last: Result?,
}
type Slot = {
	intent: Intent,
	phase: "Provisional" | "NotAdmitted" | "Admitted",
	rejection: Rejection?,
	ack: Result?,
}
export type Address = { recipient: number, round: number, generation: number, slot: Slot? }
export type Proposal<T> = { before: T, after: T, notBefore: number?, notAfter: number? }
-- These are ASSUMPTIONS supplied by the test at the admitted-service boundary.
-- They stand for already-verified terminal acknowledgements, not actual effects.
export type AssumedAdmittedAck = { intent: Intent, side: "Source" | "Recipient" }

local Model = {}

local function freeze<T>(value: T): T
	table.freeze(value :: any)
	return value
end

local function integer(value: number, min: number, max: number): boolean
	return value >= min and value <= max and value % 1 == 0
end

local function proposal<T>(before: T, after: T, notBefore: number?, notAfter: number?): Proposal<T>
	local result: Proposal<T> =
		{ before = before, after = freeze(after), notBefore = notBefore, notAfter = notAfter }
	return freeze(result)
end

local function sourceProposal(before: Source, after: Source): Proposal<Source>
	return proposal(before, after, nil, nil)
end

local function addressProposal(
	before: Address,
	after: Address,
	notBefore: number?,
	notAfter: number?
): Proposal<Address>
	return proposal(before, after, notBefore, notAfter)
end

function Model.cas<T>(current: T, candidate: Proposal<T>?, trustedNow: number?): T?
	if not candidate or candidate.before ~= current then
		return nil
	end
	-- Admission and publication must still be in the model's trusted time
	-- window at their address CAS, not merely when a proposal was prepared.
	-- A source lock CAS may have been in flight at rejection; source-stage
	-- fencing and the exact terminal effect resolve that cross-key race.
	if
		candidate.notBefore ~= nil
		and (
			trustedNow == nil
			or not integer(trustedNow, candidate.notBefore, candidate.notAfter or MAX)
		)
	then
		return nil
	end
	return candidate.after
end

-- Fixtures summarize an already settled history. Never use as a missing-record
-- fallback or to initialize/repair real addresses or sequence counters.
function Model.fixtureSource(sender: number, sequence: number): Source
	assert(integer(sender, 1, MAX) and integer(sequence, 0, MAX), "Invalid model source fixture")
	local state: Source =
		{ sender = sender, sequence = sequence, ready = true, pending = nil, last = nil }
	return freeze(state)
end

function Model.fixtureAddress(recipient: number, round: number, generation: number): Address
	assert(
		integer(recipient, 1, MAX) and integer(round, 0, MAX) and integer(generation, 0, round),
		"Invalid model address fixture"
	)
	local state: Address =
		{ recipient = recipient, round = round, generation = generation, slot = nil }
	return freeze(state)
end

local function same(a: Intent, b: Intent): boolean
	return a.sender == b.sender
		and a.sequence == b.sequence
		and a.request == b.request
		and a.transfer == b.transfer
		and a.lineage == b.lineage
		and a.basis.recipient == b.basis.recipient
		and a.basis.round == b.basis.round
		and a.basis.generation == b.basis.generation
		and a.round == b.round
		and a.generation == b.generation
		and a.issued == b.issued
		and a.expires == b.expires
end

local function active(source: Source, address: Address): Pending?
	local pending = source.pending
	if
		pending
		and pending.intent.sender == source.sender
		and pending.intent.sequence == source.sequence
		and pending.intent.basis.recipient == address.recipient
	then
		return pending
	end
	return nil
end

local function freeMatch(address: Address, intent: Intent): boolean
	return address.slot == nil
		and address.round == intent.basis.round
		and address.generation == intent.basis.generation
		and intent.round == address.round + 1
		and intent.generation == address.generation + 1
		and address.round < MAX
		and address.generation < MAX
end

local function ownSlot(address: Address, intent: Intent): Slot?
	local slot = address.slot
	if
		slot
		and same(slot.intent, intent)
		and address.round == intent.round
		and address.generation + 1 == intent.generation
	then
		return slot
	end
	return nil
end

local function within(intent: Intent, now: number): boolean
	return integer(now, intent.issued, intent.expires - 1)
end

function Model.prepare(
	source: Source,
	freeAddress: Address?,
	request: string,
	transfer: string,
	lineage: string,
	issued: number,
	expires: number
): Proposal<Source>?
	if
		not freeAddress
		or source.pending
		or not source.ready
		or freeAddress.slot ~= nil
		or source.sender == freeAddress.recipient
		or source.sequence >= MAX
		or freeAddress.round >= MAX
		or freeAddress.generation >= MAX
		or request == ""
		or transfer == ""
		or lineage == ""
		or not integer(issued, 1, MAX)
		or not integer(expires, issued + 1, MAX)
	then
		return nil
	end
	-- Both counters come from the same confirmed claim-absent snapshot.
	local basis: Basis = freeze({
		recipient = freeAddress.recipient,
		round = freeAddress.round,
		generation = freeAddress.generation,
	})
	local intent: Intent = {
		sender = source.sender,
		sequence = source.sequence + 1,
		request = request,
		transfer = transfer,
		lineage = lineage,
		basis = basis,
		round = basis.round + 1,
		generation = basis.generation + 1,
		issued = issued,
		expires = expires,
	}
	freeze(intent)
	local pending: Pending = freeze({ intent = intent, phase = "Preparing" })
	return sourceProposal(source, {
		sender = source.sender,
		sequence = intent.sequence,
		ready = false,
		pending = pending,
		last = source.last,
	})
end

function Model.claim(address: Address, source: Source, now: number): Proposal<Address>?
	local pending = active(source, address)
	if
		not pending
		or pending.phase ~= "Preparing"
		or not freeMatch(address, pending.intent)
		or not within(pending.intent, now)
	then
		return nil
	end
	local slot: Slot =
		{ intent = pending.intent, phase = "Provisional", rejection = nil, ack = nil }
	freeze(slot)
	return addressProposal(address, {
		recipient = address.recipient,
		round = pending.intent.round,
		generation = address.generation,
		slot = slot,
	}, now, pending.intent.expires - 1)
end

function Model.lock(source: Source, address: Address?, now: number): Proposal<Source>?
	if not address then
		return nil
	end
	local pending = active(source, address)
	if not pending or pending.phase ~= "Preparing" or not within(pending.intent, now) then
		return nil
	end
	local slot = ownSlot(address, pending.intent)
	if not slot or slot.phase ~= "Provisional" then
		return nil
	end
	-- Other actual item, lease and owner eligibility belongs to future service.
	local locked: Pending = freeze({ intent = pending.intent, phase = "Locked" })
	return sourceProposal(source, {
		sender = source.sender,
		sequence = source.sequence,
		ready = false,
		pending = locked,
		last = source.last,
	})
end

function Model.reject(
	address: Address,
	source: Source,
	reason: Reason,
	now: number
): Proposal<Address>?
	local pending = active(source, address)
	if
		not pending
		or not integer(now, pending.intent.issued, MAX)
		or (reason == "Expired" and now < pending.intent.expires)
	then
		return nil
	end
	local existing = ownSlot(address, pending.intent)
	-- If acquisition never committed, install an exact rejected claim to
	-- consume the original free round. Never reject a foreign claim.
	if
		not (existing and existing.phase == "Provisional")
		and not (pending.phase == "Preparing" and freeMatch(address, pending.intent))
	then
		return nil
	end
	local decision: Rejection = { intent = pending.intent, reason = reason, decidedAt = now }
	freeze(decision)
	local slot: Slot =
		{ intent = pending.intent, phase = "NotAdmitted", rejection = decision, ack = nil }
	freeze(slot)
	return addressProposal(address, {
		recipient = address.recipient,
		round = pending.intent.round,
		generation = address.generation,
		slot = slot,
	}, now, nil)
end

function Model.publish(address: Address, source: Source, now: number): Proposal<Address>?
	local pending = active(source, address)
	local slot = pending and ownSlot(address, pending.intent)
	if
		not pending
		or pending.phase ~= "Locked"
		or not slot
		or slot.phase ~= "Provisional"
		or not within(pending.intent, now)
	then
		return nil
	end
	local admitted: Slot =
		{ intent = pending.intent, phase = "Admitted", rejection = nil, ack = nil }
	freeze(admitted)
	return addressProposal(address, {
		recipient = address.recipient,
		round = address.round,
		generation = address.generation,
		slot = admitted,
	}, now, pending.intent.expires - 1)
end

local function retiredThrough(address: Address): number
	return if address.slot then address.round - 1 else address.round
end

function Model.resolveRejection(source: Source, address: Address?): Proposal<Source>?
	if not address then
		return nil
	end
	local pending = active(source, address)
	if not pending then
		return nil
	end
	local intent = pending.intent
	local own = ownSlot(address, intent)
	local proofKind: ProofKind
	if own and own.phase == "NotAdmitted" and own.rejection then
		proofKind = "OwnRejection"
	elseif
		pending.phase == "Preparing"
		and not own
		and (
			retiredThrough(address) >= intent.round
			or (
				address.slot ~= nil
				and address.round == intent.round
				and not same(address.slot.intent, intent)
			)
		)
	then
		-- NoClaimRoundFence is a NO-LOCK source effect only. It never authorizes
		-- unlocking on another claimant, expiry or an unavailable read.
		proofKind = "NoClaimRoundFence"
	else
		return nil
	end
	local result: Result = {
		intent = intent,
		effect = if pending.phase == "Locked" then "Unlocked" else "NoLock",
		proofKind = proofKind,
		rejection = if proofKind == "OwnRejection" and own then own.rejection else nil,
		fenceRound = if proofKind == "NoClaimRoundFence" then address.round else nil,
	}
	freeze(result)
	return sourceProposal(source, {
		sender = source.sender,
		sequence = source.sequence,
		ready = proofKind == "NoClaimRoundFence",
		pending = nil,
		last = result,
	})
end

local function sameRejection(a: Rejection?, b: Rejection?): boolean
	return a ~= nil
		and b ~= nil
		and same(a.intent, b.intent)
		and a.reason == b.reason
		and a.decidedAt == b.decidedAt
end

function Model.ackRejection(address: Address, source: Source): Proposal<Address>?
	local result = source.last
	local slot = result and ownSlot(address, result.intent)
	if
		source.pending
		or not result
		or result.intent.sender ~= source.sender
		or result.intent.sequence ~= source.sequence
		or result.proofKind ~= "OwnRejection"
		or not slot
		or slot.phase ~= "NotAdmitted"
		or slot.ack ~= nil
		or not sameRejection(result.rejection, slot.rejection)
	then
		return nil
	end
	local acknowledged: Slot =
		{ intent = slot.intent, phase = slot.phase, rejection = slot.rejection, ack = result }
	freeze(acknowledged)
	return addressProposal(address, {
		recipient = address.recipient,
		round = address.round,
		generation = address.generation,
		slot = acknowledged,
	}, nil, nil)
end

function Model.retireRejected(address: Address): Proposal<Address>?
	local slot = address.slot
	if
		not slot
		or slot.phase ~= "NotAdmitted"
		or not slot.ack
		or slot.ack.proofKind ~= "OwnRejection"
		or not same(slot.intent, slot.ack.intent)
		or not sameRejection(slot.rejection, slot.ack.rejection)
	then
		return nil
	end
	return addressProposal(address, {
		recipient = address.recipient,
		round = address.round,
		generation = address.generation,
		slot = nil,
	}, nil, nil)
end

function Model.observeRejectionRetired(source: Source, address: Address): Proposal<Source>?
	local result = source.last
	if
		source.pending
		or source.ready
		or not result
		or result.proofKind ~= "OwnRejection"
		or result.intent.sender ~= source.sender
		or result.intent.sequence ~= source.sequence
		or address.recipient ~= result.intent.basis.recipient
		or retiredThrough(address) < result.intent.round
	then
		return nil
	end
	return sourceProposal(source, {
		sender = source.sender,
		sequence = source.sequence,
		ready = true,
		pending = nil,
		last = result,
	})
end

-- Outside this model's pre-admission proof: the ordinary admitted lifecycle
-- must be verified separately. Only model its address-generation boundary
-- given assumed EXACT independently verified terminal acknowledgements.
function Model.assumeAdmittedRetirement(
	address: Address,
	sourceAck: AssumedAdmittedAck,
	recipientAck: AssumedAdmittedAck
): Proposal<Address>?
	local slot = address.slot
	if
		not slot
		or slot.phase ~= "Admitted"
		or sourceAck.side ~= "Source"
		or recipientAck.side ~= "Recipient"
		or not same(slot.intent, sourceAck.intent)
		or not same(slot.intent, recipientAck.intent)
	then
		return nil
	end
	return addressProposal(address, {
		recipient = address.recipient,
		round = address.round,
		generation = slot.intent.generation,
		slot = nil,
	}, nil, nil)
end

return Model
