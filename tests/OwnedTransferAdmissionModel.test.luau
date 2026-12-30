--!strict
local Model = require("./models/OwnedTransferAdmission")

local function apply<T>(current: T, candidate: Model.Proposal<T>?, message: string): T
	return assert(Model.cas(current, candidate, candidate and candidate.notBefore), message)
end

local function prepare(source: Model.Source, address: Model.Address, key: string): Model.Source
	return apply(
		source,
		Model.prepare(
			source,
			address,
			"request-" .. key,
			"transfer-" .. key,
			"lineage-" .. key,
			100,
			200
		),
		"Valid confirmed free basis could not prepare"
	)
end

local function claim(source: Model.Source, address: Model.Address): Model.Address
	return apply(
		address,
		Model.claim(address, source, 101),
		"Exact source Preparing could not claim"
	)
end

local function lock(source: Model.Source, address: Model.Address): Model.Source
	return apply(source, Model.lock(source, address, 102), "Exact Provisional claim could not lock")
end

local function rejectionTerminal(source: Model.Source, address: Model.Address): Model.Source
	return apply(
		source,
		Model.resolveRejection(source, address),
		"Exact authoritative rejection did not settle source"
	)
end

local function finishRejected(
	source: Model.Source,
	address: Model.Address
): (Model.Source, Model.Address)
	assert(Model.retireRejected(address) == nil, "Rejected claim retired before source ack")
	assert(
		Model.observeRejectionRetired(source, address) == nil,
		"Source reused sequence before claim retirement"
	)
	assert(
		Model.prepare(source, Model.fixtureAddress(99, 0, 0), "next", "next", "next", 201, 202)
			== nil,
		"Source could start another intent before own rejection retired"
	)
	address = apply(
		address,
		Model.ackRejection(address, source),
		"Exact source terminal proof could not acknowledge rejection"
	)
	assert(
		Model.ackRejection(address, source) == nil,
		"Unknown/repeated ack proposed another transition"
	)
	assert(
		Model.observeRejectionRetired(source, address) == nil,
		"Ack alone incorrectly freed source sequence"
	)
	local oldRound, oldGeneration = address.round, address.generation
	local retire = Model.retireRejected(address)
	address = apply(address, retire, "Confirmed rejection could not retire")
	assert(
		address.slot == nil and address.round == oldRound and address.generation == oldGeneration,
		"Reject retirement consumed admitted generation or lost round fence"
	)
	assert(Model.cas(address, retire) == nil, "Late retirement retry changed current address")
	source = apply(
		source,
		Model.observeRejectionRetired(source, address),
		"Confirmed round retirement did not release next source intent"
	)
	assert(source.ready and source.pending == nil, "Source not ready after exact retirement")
	return source, address
end

-- Unknown prepare: no speculative address use before its source CAS is confirmed,
-- then the same immutable proposal cannot consume another sequence.
do
	local s = Model.fixtureSource(10, 0)
	local a = Model.fixtureAddress(20, 0, 0)
	assert(
		Model.prepare(s, nil, "r", "t", "lineage", 100, 200) == nil,
		"Unavailable address created source Prepare"
	)
	local candidate =
		assert(Model.prepare(s, a, "r", "t", "lineage", 100, 200), "Prepare candidate missing")
	assert(
		Model.claim(a, s, 101) == nil and Model.lock(s, a, 101) == nil,
		"Uncommitted Prepare enabled a claim or lock"
	)
	s = apply(s, candidate, "First Prepare did not commit")
	local pending = assert(s.pending, "Committed Prepare missing")
	assert(
		pending.phase == "Preparing" and s.sequence == 1 and not s.ready,
		"Preparing did not consume exactly one intent"
	)
	assert(
		table.isfrozen(s)
			and table.isfrozen(pending)
			and table.isfrozen(pending.intent)
			and table.isfrozen(pending.intent.basis),
		"Immutable source proof changed by caller"
	)
	assert(
		Model.cas(s, candidate) == nil and Model.prepare(s, a, "r", "t", "lineage", 100, 200) == nil,
		"Unknown Prepare retried as a second intent"
	)
	assert(Model.resolveRejection(s, a) == nil, "Unconsumed free round treated as rejection")
	assert(
		Model.resolveRejection(s, nil) == nil and Model.lock(s, nil, 101) == nil,
		"Unavailable claim response resolved or locked source"
	)
	assert(Model.publish(a, s, 103) == nil, "Preparing published without lock")
end
print("PASS: R0 prepare and lost acknowledgement preserve exact immutable intent")

-- Both contenders use the SAME free snapshot: one claim, other no lock and
-- strictly source-local fence. Reverse actual CAS order to avoid biased result.
for _, reverse in { false, true } do
	local free = Model.fixtureAddress(20, 4, 2)
	local sourceA = prepare(Model.fixtureSource(10, 0), free, "A")
	local sourceC = prepare(Model.fixtureSource(30, 0), free, "C")
	local winner = if reverse then sourceC else sourceA
	local loser = if reverse then sourceA else sourceC
	local winnerProposal = assert(Model.claim(free, winner, 101), "Winner candidate missing")
	local loserProposal = assert(Model.claim(free, loser, 101), "Competing candidate missing")
	local occupied = apply(free, winnerProposal, "Claim CAS failed")
	assert(occupied.round == 5 and occupied.generation == 2, "Claim consumed admitted generation")
	assert(Model.cas(occupied, loserProposal, 101) == nil, "Second CAS claimed occupied address")
	assert(
		Model.claim(occupied, loser, 101) == nil
			and Model.lock(loser, occupied, 102) == nil
			and Model.publish(occupied, loser, 103) == nil,
		"Losing source locked or published"
	)
	assert(
		Model.reject(occupied, loser, "Cancel", 103) == nil,
		"Loser rejected winner or consumed its generation"
	)
	assert(
		Model.resolveRejection(winner, occupied) == nil,
		"Own unknown successful claim was treated as loser"
	)
	local result = rejectionTerminal(loser, occupied)
	local terminal = assert(result.last, "Losing source missing terminal")
	assert(
		terminal.effect == "NoLock" and terminal.proofKind == "NoClaimRoundFence" and result.ready,
		"Loser did not complete source-local NoLock"
	)
	assert(Model.ackRejection(occupied, result) == nil, "Loser acknowledged winner")
	assert(Model.retireRejected(occupied) == nil, "Loser retired winner")
	winner = lock(winner, occupied)
	assert(
		assert(winner.pending, "Winner lock missing").phase == "Locked",
		"Winner no longer owns exact claim"
	)
	assert(
		occupied.slot and occupied.slot.intent.sender == winner.sender,
		"Winner address changed by loser"
	)
end
print("PASS: exclusive claim CAS in both orders; loser never locks or touches winner")

-- A previously FREE basis may be stale only because its exact target round
-- was consumed. Busy successor preparation must not predict a generation.
do
	local free = Model.fixtureAddress(20, 10, 8)
	local first = prepare(Model.fixtureSource(10, 0), free, "winner")
	local stale = prepare(Model.fixtureSource(30, 0), free, "stale")
	local successor = Model.fixtureSource(40, 0)
	local a = claim(first, free)
	assert(
		Model.prepare(successor, a, "r", "t", "l", 110, 200) == nil,
		"Provisional predecessor permitted successor Prepare"
	)
	first = lock(first, a)
	a = apply(a, Model.publish(a, first, 103), "First candidate did not publish")
	assert(
		Model.prepare(successor, a, "r", "t", "l", 110, 200) == nil,
		"Admitted busy predecessor permitted successor Prepare"
	)
	assert(successor.sequence == 0 and not successor.pending, "Busy prepare wrote source sequence")
	local exact = assert(first.pending, "Admitted source intent absent").intent
	local other = assert(stale.pending, "Stale contender intent absent").intent
	assert(
		Model.assumeAdmittedRetirement(
			a,
			{ intent = other, side = "Source" },
			{ intent = exact, side = "Recipient" }
		) == nil,
		"Foreign terminal acknowledgement accepted"
	)
	assert(
		Model.assumeAdmittedRetirement(
			a,
			{ intent = exact, side = "Source" },
			{ intent = exact, side = "Source" }
		) == nil,
		"Two source acks advanced generation"
	)
	-- Explicit external premise; no economic/recipient effect is modeled here.
	local retirement = Model.assumeAdmittedRetirement(
		a,
		{ intent = exact, side = "Source" },
		{ intent = exact, side = "Recipient" }
	)
	a = apply(a, retirement, "Exact assumed admitted completion did not advance generation")
	assert(
		a.round == 11 and a.generation == 9 and a.slot == nil,
		"Admitted retirement did not advance one generation"
	)
	assert(Model.cas(a, retirement) == nil, "Repeated admitted retirement advanced again")
	assert(
		Model.claim(a, stale, 104) == nil and Model.reject(a, stale, "Cancel", 104) == nil,
		"Stale free contender retargeted new round"
	)
	stale = rejectionTerminal(stale, a)
	assert(
		assert(stale.last, "Stale fence absent").effect == "NoLock",
		"Old round fence did not resolve NoLock"
	)
	successor = prepare(successor, a, "fresh")
	local intent = assert(successor.pending, "Fresh pending missing").intent
	assert(
		intent.round == 12
			and intent.generation == 10
			and intent.basis.round == 11
			and intent.basis.generation == 9,
		"Successor mixed address snapshots"
	)
	assert(Model.claim(a, successor, 105) ~= nil, "Fresh free basis could not claim")
	local inconsistent = Model.fixtureAddress(20, free.round, free.generation + 1)
	local mixed = prepare(Model.fixtureSource(50, 0), free, "mixed")
	assert(
		Model.claim(inconsistent, mixed, 105) == nil
			and Model.reject(inconsistent, mixed, "Cancel", 105) == nil
			and Model.resolveRejection(mixed, inconsistent) == nil,
		"Unconsumed round with mismatching generation was treated as terminal"
	)
end
print("PASS: same free snapshot, busy predecessor, stale and mixed generation fences")

-- Unknown acquire/cancel ordering when the original free round has not yet
-- been consumed. CAS on one address prevents a direct NotAdmitted claim from
-- being overtaken; if acquire wins, reject that exact claim instead.
for _, acquireFirst in { false, true } do
	local a = Model.fixtureAddress(20, 0, 0)
	local s = prepare(Model.fixtureSource(10, 0), a, "cancel")
	local delayedAcquire = assert(Model.claim(a, s, 101), "Delayed claim missing")
	local directReject =
		assert(Model.reject(a, s, "Cancel", 102), "Direct exact round fence missing")
	if acquireFirst then
		a = apply(a, delayedAcquire, "Acquire first failed")
		assert(Model.cas(a, directReject, 102) == nil, "Stale direct reject bypassed CAS")
		assert(Model.resolveRejection(s, a) == nil, "Unknown own claim misread as rejection")
		a = apply(a, Model.reject(a, s, "Cancel", 102), "Own claimed round did not reject")
	else
		a = apply(a, directReject, "Direct reject first failed")
		assert(Model.cas(a, delayedAcquire, 103) == nil, "Late claim crossed own rejection")
	end
	assert(
		Model.prepare(Model.fixtureSource(30, 0), a, "r", "t", "l", 110, 200) == nil,
		"Unresolved NotAdmitted allowed successor Prepare"
	)
	assert(
		Model.claim(a, s, 103) == nil
			and Model.lock(s, a, 103) == nil
			and Model.publish(a, s, 103) == nil,
		"Rejected admission revived"
	)
	assert(
		Model.ackRejection(a, Model.fixtureSource(30, 0)) == nil,
		"Foreign source acknowledged rejection"
	)
	s = rejectionTerminal(s, a)
	assert(
		assert(s.last, "Own NoLock result missing").effect == "NoLock" and not s.ready,
		"Direct rejection changed actual lock or skipped ack"
	)
	s, a = finishRejected(s, a)
	local nextSource = prepare(s, a, "next")
	local nextIntent = assert(nextSource.pending, "Next pending missing").intent
	assert(
		nextSource.sequence == 2 and nextIntent.round == 2 and nextIntent.generation == 1,
		"Rejected round consumed generation or reset seq"
	)
	assert(Model.claim(a, nextSource, 104) ~= nil, "Next round remains stuck after exact recovery")
end
print("PASS: unknown acquire/cancel CAS race and exact no-lock ack/retire")

-- A delayed address CAS may not admit/publish merely because its proposal
-- was prepared before expiry. Rejection stays exact and recoverable afterwards.
do
	local a = Model.fixtureAddress(20, 0, 0)
	local s = prepare(Model.fixtureSource(10, 0), a, "clock")
	local delayedClaim = assert(Model.claim(a, s, 199), "Valid pre-expiry claim proposal absent")
	assert(
		Model.cas(a, delayedClaim, 200) == nil and Model.cas(a, delayedClaim, nil) == nil,
		"Delayed/unknown-clock claim crossed deadline"
	)
	a = apply(a, Model.claim(a, s, 198), "Claim inside deadline was rejected")
	s = apply(s, Model.lock(s, a, 199), "Lock inside deadline was rejected")
	local delayedPublish =
		assert(Model.publish(a, s, 199), "Valid pre-expiry publish proposal absent")
	assert(
		Model.cas(a, delayedPublish, 200) == nil and Model.cas(a, delayedPublish, nil) == nil,
		"Delayed/unknown-clock publication crossed deadline"
	)
	a = apply(a, Model.reject(a, s, "Expired", 200), "Deadline could not reject own claimed lock")
	s = rejectionTerminal(s, a)
	assert(
		assert(s.last, "Expired terminal proof missing").effect == "Unlocked",
		"Expired delayed publication did not unlock"
	)
	s, a = finishRejected(s, a)
	assert(a.generation == 0 and s.ready, "Deadline settlement consumed generation")
end
print("PASS: delayed address CAS cannot claim or publish after deadline")

-- Cross-key race: a source lock proposal prepared while Provisional can be
-- delayed beyond address rejection. Only source CAS ordering determines
-- NoLock vs Unlocked. NotAdmitted can never publish.
for _, lockFirst in { false, true } do
	local a = Model.fixtureAddress(20, 0, 0)
	local s = prepare(Model.fixtureSource(10, 0), a, "expiry")
	a = claim(s, a)
	assert(Model.reject(a, s, "Expired", 199) == nil, "Early expiry accepted")
	assert(Model.lock(s, a, 200) == nil, "Expired lock admitted")
	local delayedLock = assert(Model.lock(s, a, 199), "Pre-expiry lock missing")
	a = apply(a, Model.reject(a, s, "Expired", 200), "Expiry did not decide exact own rejection")
	local noLock = assert(Model.resolveRejection(s, a), "NoLock candidate missing")
	if lockFirst then
		s = apply(s, delayedLock, "Delayed source lock did not model cross-key race")
		assert(Model.cas(s, noLock) == nil, "Stale NoLock cleared already committed Locked state")
		assert(Model.resolveRejection(s, nil) == nil, "Unavailable address released Locked source")
		assert(
			Model.resolveRejection(s, Model.fixtureAddress(20, 1, 0)) == nil,
			"Locked source released on empty/retired round alone"
		)
		assert(
			Model.resolveRejection(s, Model.fixtureAddress(21, 1, 0)) == nil,
			"Foreign address released locked source"
		)
		assert(Model.publish(a, s, 199) == nil, "Late pre-expiry publish crossed rejection")
		s = rejectionTerminal(s, a)
		assert(
			assert(s.last, "Unlocked result missing").effect == "Unlocked",
			"Locked race did not unlock same source"
		)
	else
		s = apply(s, noLock, "NoLock terminal failed")
		assert(Model.cas(s, delayedLock) == nil, "Late source lock crossed committed NoLock")
		assert(assert(s.last, "NoLock result missing").effect == "NoLock", "Wrong terminal effect")
	end
	assert(
		s.pending == nil and Model.resolveRejection(s, a) == nil,
		"Repeated rejection generated second effect"
	)
	s, a = finishRejected(s, a)
	assert(
		s.sequence == 1 and a.generation == 0,
		"Expired pre-admission consumed generation/second source intent"
	)
end
print("PASS: expired claim versus delayed source lock; stale source CAS cannot resurrect")

-- Competing terminal publications on one address: winner of CAS selects the
-- immutable pre-admission outcome; after Admitted this model hands off.
for _, publishFirst in { false, true } do
	local a = Model.fixtureAddress(20, 0, 0)
	local s = prepare(Model.fixtureSource(10, 0), a, "publish")
	a = claim(s, a)
	s = lock(s, a)
	local delayedPublish = assert(Model.publish(a, s, 199), "Pre-expiry publish missing")
	local reject = assert(Model.reject(a, s, "Cancel", 199), "Competing reject missing")
	if publishFirst then
		a = apply(a, delayedPublish, "Publish first failed")
		assert(Model.cas(a, reject, 199) == nil, "Stale reject changed admitted state")
		assert(
			Model.reject(a, s, "Expired", 200) == nil and Model.resolveRejection(s, a) == nil,
			"Unknown admitted publication reopened NotAdmitted"
		)
		assert(Model.retireRejected(a) == nil, "Admitted retired via pre-admission rejection")
	else
		a = apply(a, reject, "Reject first failed")
		assert(Model.cas(a, delayedPublish, 199) == nil, "Delayed publish crossed rejection")
		s = rejectionTerminal(s, a)
		assert(
			assert(s.last, "Own terminal result missing").effect == "Unlocked",
			"Locked notadmitted wrong effect"
		)
		s, a = finishRejected(s, a)
		assert(a.generation == 0 and s.ready, "Rejected publication consumed admitted generation")
	end
end
print("PASS: publish/reject CAS is mutually exclusive including unknown reply")

-- FOREIGN source terminal proof with reused request/transfer but different
-- immutable identity cannot acknowledge own rejected claim.
do
	local a = Model.fixtureAddress(20, 0, 0)
	local s = prepare(Model.fixtureSource(10, 0), a, "exact")
	a = claim(s, a)
	a = apply(a, Model.reject(a, s, "Cancel", 105), "Exact reject failed")
	local foreignA = Model.fixtureAddress(21, 0, 0)
	local foreignS = prepare(Model.fixtureSource(10, 0), foreignA, "exact")
	foreignA = claim(foreignS, foreignA)
	foreignA = apply(
		foreignA,
		Model.reject(foreignA, foreignS, "Cancel", 105),
		"Foreign fixture reject failed"
	)
	foreignS = rejectionTerminal(foreignS, foreignA)
	-- Same immutable intent in a contradictory synthetic history, different
	-- terminal decision/time: shape equality of intent alone is insufficient.
	local wrongA = Model.fixtureAddress(20, 0, 0)
	local wrongS = prepare(Model.fixtureSource(10, 0), wrongA, "exact")
	wrongA = claim(wrongS, wrongA)
	wrongA = apply(
		wrongA,
		Model.reject(wrongA, wrongS, "Expired", 200),
		"Alternate synthetic rejection failed"
	)
	wrongS = rejectionTerminal(wrongS, wrongA)
	assert(
		Model.ackRejection(a, wrongS) == nil,
		"Different rejection decision/time acknowledged same intent"
	)

	assert(
		Model.ackRejection(a, foreignS) == nil and Model.retireRejected(a) == nil,
		"Wrong recipient proof acknowledged own claim"
	)
	s = rejectionTerminal(s, a)
	s, a = finishRejected(s, a)
	assert(s.last and s.last.intent.basis.recipient == 20, "Exact local proof not preserved")
end
print("PASS: exact scoped terminal evidence; no foreign or premature acknowledgement")

-- Limits are model safety bounds, not proposed profile counter defaults.
do
	local MAX = 9007199254740991
	local a = Model.fixtureAddress(20, MAX - 1, MAX - 1)
	local s = prepare(Model.fixtureSource(10, MAX - 1), a, "limit")
	local pending = assert(s.pending, "Last legal intent missing")
	assert(
		pending.intent.round == MAX and pending.intent.generation == MAX and s.sequence == MAX,
		"Last exact model counters lost precision"
	)
	assert(
		Model.claim(a, s, 200) == nil and Model.claim(a, s, 99) == nil,
		"Expired or pre-issued claim accepted"
	)
	a = claim(s, a)
	a = apply(a, Model.reject(a, s, "Expired", 200), "Last round reject failed")
	s = rejectionTerminal(s, a)
	s, a = finishRejected(s, a)
	assert(
		a.round == MAX and a.generation == MAX - 1 and s.sequence == MAX,
		"Maximum rejection lost high-water"
	)
	assert(
		Model.prepare(Model.fixtureSource(11, 0), a, "r", "t", "l", 100, 200) == nil,
		"Admission round wrapped"
	)
	assert(
		Model.prepare(s, Model.fixtureAddress(20, 0, 0), "r", "t", "l", 100, 200) == nil,
		"Source sequence wrapped"
	)
end
print("PASS: bounded counters and expiry; rejected rounds never consume admitted generation")
