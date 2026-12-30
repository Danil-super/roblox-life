# Owned-item transfer: R0 reference model of admission

This is **test-only design evidence**, not a feature, a durable codec or a
Roblox/cloud acceptance result. The ordinary gifts/economy, Profile versions,
workshop, inventory and flags are unchanged. No source under `src/` imports the
model; it has no runtime entry point. No new quote, price, player access,
provider, migration, inventory or wallet mutation is defined.

The previous design's unsafe order allowed two senders to lock against one
recipient generation before competing to publish. The losing lock had no
authoritative matching Refund. An empty/currently foreign slot or timeout alone
cannot establish that a previous publication never happened.

## Reference model

`tests/models/OwnedTransferAdmission.luau` is a deterministic model over
immutable **confirmed snapshot assumptions** for two distinct records. Its
proposals identify their old snapshot; the harness compares object identity as
an abstract per-record CAS revision, not as a real storage identity or fence.
A proposal is not itself a committed decision. Tests explicitly apply or drop
proposals in different orders and lose acknowledgements. An unavailable read
does not synthesize an empty record; fixture constructors summarize assumed
settled histories only. The models' arbitrary tokens, types, counters and
time-window premises are not approved serialized fields, codecs, policy defaults
or platform limits.

- Source Preparing consumes its next workflow sequence only on a trusted FREE
  recipient snapshot with both round and generation from the same observation.
  Busy/unavailable produces no Prepare or lock. Exact immutable intent never
  retargets a successor round. An exclusive invisible Provisional address claim
  precedes the source lock, not the other way around. The admitted generation
  remains unchanged until actual admitted retirement.
- Preparing is not a lock. Only the exact own Provisional claim allows a source
  Locked proposal. Real inventory eligibility and authority are out of scope.
  Claim and publish have trusted half-open time windows checked at the model
  address CAS, not only proposal creation. A prevalidated source lock in flight
  can race an external rejection, because this is not multi-key atomic.
- Provisional can become NotAdmitted or Admitted, never both. A never-admitted
  contender may close only Preparing/NoLock with a conclusive immutable round
  fence (different exact claim consumed that round or retirement high-water).
  Mere timeout, unavailable snapshot, free unconsumed round or different
  candidate generation is not a rejection proof. No contender releases a Locked
  source or changes another claimant's state.
- Exact own NotAdmitted has a frozen intent, reason and decision timestamp as
  **model decision identity** (the trusted proposal timestamp, not measured
  durable commit time). Source-state CAS determines NoLock if still Preparing
  or Unlocked if Locked. A delayed lock cannot cross the source terminal CAS.
  Late publish cannot cross the address terminal CAS. Exact source terminal
  proof including matching rejection decision is required to acknowledge and
  retire that claim. Retirement preserves the admission round, consumes no
  admitted generation, and permits the next source sequence only after the
  source observes the retirement fence. No recipient-side effect is assumed.
- Admitted hands off to the existing *future design* for separate accepted or
  refunded settlement, source retirement before recipient grant and both
  acknowledgements. `assumeAdmittedRetirement` tests only a boundary: source and
  recipient acknowledgement values are stipulated by the test to have already
  been authoritatively verified for the SAME terminal decision, same exact
  intent and actual respective effects. The model checks side and full intent
  identity, advances the address generation once, and deliberately does not
  model/claim the economic decision, its agreement, the source settlement,
  actual recipient reserve/grant or the verification of these assumptions.
  No live receipt or recipient data exists in these tests.

The model is not a raw decoder: proof-shaped strings, flags, tables, cached
reads and revisions cannot authenticate real state. Do not copy model CAS
identity, fixture constructors or assumed acknowledgements into a service.

## Automated checks

`bash scripts/dev.sh test` runs `tests/OwnedTransferAdmissionModel.test.luau`
with the existing Luau suite discovery. It tests both contention orders, exact
free-basis prerequisites, mixed/stale generations, unknown prepare and
claim/cancel race, pre-expiry proposals delayed past address deadline, separate
source-lock/rejection CAS orders, opposite publish/reject CAS orders, unavailable
addresses, foreign/mismatched rejection evidence, premature retirement,
replayed effects and maximum exact model counters. No provider, account,
Studio, Roblox DataStore or physical-device action is performed.

## R0 implementation gate, still open

Before a production reader or writer, choose and independently verify the
actual trusted immutable quote/archive and ownership identity codecs, provider
single-key conditional transforms, fencing and trusted clock semantics,
confirmed source/recipient effect proof, address record and encoded-profile
bounds, authentication, rate limiting, and offline recovery under legitimate
leases. Actual source/recipient reservation, all simultaneous/archived
placements, purchase replay and receipt/tombstone provenance are separate
mandatory implementation tests. Each simulated stale proposal and lost response
here must become a test of the actual ProfileStore / worker / journal reader and
transport, not be replaced by shape booleans. Verify the exact same immutable
quote after expiry/catalog changes and reject a different same-price quote;
no quote helper exists here because the authority contract is unresolved.

A trusted finite claim deadline permits exact rejection; it does not guarantee
storage availability. Eventual recovery when sender disconnected requires an
authorized compatible worker or owner-session path after service restoration,
including resolving unknown commits and respecting existing leases. Without
that proof the feature remains unavailable; never bypass retirement fences,
unlock on missing/foreign state, clear a proof or call this exactly-once. A
compatible prior reader/rollback and no-overwrite tests, closed two-account
cloud rejoin, phone and stable solo MVP acceptance are still independent gates.
