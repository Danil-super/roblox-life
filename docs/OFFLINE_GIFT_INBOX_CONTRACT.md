# Offline gift inbox: a pure future contract, not an enabled feature

GDD §9.1 places offline UserId gifts and owned-item transfers after the stable
online gifts phase. This module is **not wired** to gameplay: only the unit test
imports it. Existing online catalogue gifts, the 90-second offer, profile
versions v23–v28, live journal, receipt and inventory format are unchanged.
There is no inbox storage, user lookup, service, remote, UI, new persistent
schema, profile mutation, provider access or account/Robux transfer.

The one-slot in-memory contract prepares a bounded first offline catalogue gift:

1. Construct an empty state only for a **proven absent** recipient address. The
   logical address uses the positive exact numeric Roblox UserId, not a display
   name. It is disjoint from the online `gift:<id>` decision namespace and is
   **not** access authorization, a provider key choice or a user lookup.
2. Quote from the four existing permitted gift catalogue items using their
   current server prices/model versions. A caller supplies the authorized
   lifetime limit and expiry; there is no new default policy. Bind one proposed
   recipient generation, sender, sender sequence, stable ID, original quote and
   expiry. Do not retarget/reissue a funded intent. The state retains a
   monotonically increasing generation even when empty, plus the immediately
   retired ID. Retrying the same immutable old funding cannot republish; a
   future outbox must enforce stable unique IDs/sequences, including historical
   IDs, since one bounded slot is not an unlimited replay ledger.
3. Before any publication, a future sender reader must prove exactly that
   reserve has durably committed, retain the original quote and reuse its
   operation identity. Verify the original authorized lifetime and expiry in
   that trusted read; quote-time lifetime validation is not independently
   authenticated by the pure evidence shape. The in-memory Funding shape is only **evidence-shaped
   data**, not proof of persistence or permission; a confirmation-looking
   string from a client must never reach this domain call. Publish into the
   recipient's current available generation atomically. Repeated matching
   publication reconciles the same slot, while a competing one fails. If the
   catalogue changes before first publication the current contract refuses
   rather than repricing; future recovery must resolve that reserve safely.
   Later transitions compare the exact original published offer without
   requiring its SKU to remain in the current sale list. Future versioned
   readers and item writers must preserve historical quote provenance and
   supported model versions; the synthetic old-state test is not a decoder.
4. Only the authenticated recipient can view the open unexpired offer (ID,
   sender, item, expiry and generation only; no sender sequence or reserved
   funds). Do not
   return the internal State, funding confirmation, other addresses or whole
   records to clients. Capacity preparation uses a confirmed snapshot of all
   occupied/reserved slots and existing item identity. Full inventory, occupied
   incoming slot, duplicate item, foreign actor, stale generation and expiry
   refuse. A Claim is only a proposed operation; the future writer must commit
   the recipient's reservation and re-read exact matching evidence before
   accepting. This contract does not reserve anything by itself.
5. The first accepted/declined/expired decision must be committed by **one
   atomic transition** at the authoritative logical address. Existing decision
   vocabulary is Accepted/Refund; acceptance requires the exact confirmed
   claim and strictly precedes expiry. The terminal decision never changes.
   Running both functions independently on the same initial value does **not**
   guarantee concurrency safety; the eventual reader/writer must implement the
   actual compare-and-update boundary.
6. Each side has its own stable, replayable settlement intent. Spend closes the
   already reserved debit (not a second charge); Refund releases it; Grant is
   the recipient's single-item transfer; Release clears a recipient reservation
   or confirms there was none. No intent applies any of these effects here.
   Actual future profile writers must commit idempotently and bind a durable
   result to the original identity, including recipient/generation and sender
   sequence. A lost acknowledgement must recover the same intent/committed
   result, not apply money/items again. Acknowledgement in the pure contract
   requires the exact side, decision, action, identity and trusted confirmed
   evidence; it removes only that side's outstanding intent. Retire only once
   **both** sides are confirmed; keep the high-water generation even empty.
   A permanently offline party can hold this first bounded slot; do not claim
   cleanup proves either party's economic settlement.

## Reader-first work still required

The runtime values are not an approved durable format. Before any writer, design
and deploy a backward-compatible versioned reader, separate sender outbox,
addressed atomic inbox/journal, durable recipient reservation and idempotent
profile effects/receipts. Choose storage boundaries, validated address/identity
lookups and privacy/access policy, and preserve v27 checked masks, v28 workwear,
online gift reserves and all existing balances. Do not infer a missing or
corrupt value is a new inbox; never reset generation. Do not use the old bare
Accepted/Refund record as this new addressed journal, or assume two-key
transactional semantics. Existing offers already published must remain
readable if catalogue or feature settings change.

Explicitly test unknown responses and competing publishers before releasing a
losing reserve: a publish response can be lost, and a terminal slot can retire
only after its independent settlements. No refund based solely on a missing
local UI or transient transport failure. A future stable outbox and actual
journal/profile recovery are necessary for exactly-once **economic effects**;
the pure tests only verify monotonic decisions, bounded space and stable actions.
Owned-inventory gifts require an additional independent escrow design and are
outside this contract. The two-account online AT-12, offline cross-server
delivery, genuine Roblox DataStore/rejoin and privacy/capacity acceptance are
all still open.
