# Own workshop: isolated domain foundation (GDD §2, §7, §12.3, §16.1, §32)

The new `OwnWorkshopPolicy` is a pure, currently unbound server-domain module.
It is not a workshop sale or feature: no public API, scene, price, unlock level,
capacity default, UI, profile field, migration, persistence writer, flag or
runtime service consumes it. Lev's existing client order and the free assembly
desk are unchanged. No player obtains property by loading this module.

## Contract

* `quote(raw)` validates explicit trusted terms (identity, catalogue/template
  IDs/version and positive integer game dollars). Missing terms mean unavailable.
  There are no production terms in the module; numerical quote and capacity
  values in tests are deliberately synthetic.
* `operationId(owner)` is the stable singleton namespace `personal-workshop:<id>`.
  `deed(raw, owner, historicalQuote)` compares all historical terms and permanent
  purchase identity, validates the positive acquisition time, and returns a
  detached runtime-frozen proof. A future adapter must resolve historical terms
  from a trusted immutable catalogue, not take them from a player or equate them
  with mutable current prices.
* `acquisition(profile, actor, request, context)` returns `Eligible` with an
  **uncommitted proposal**, `Replay` with the same already-confirmed deed,
  `AlreadyOwned` with that deed, or `Rejected`. Expected displayed price is
  compared against trusted terms, never accepted as a charge. Fresh acquisition
  requires current eligibility, valid time/revision, completed onboarding and
  sufficient existing wallet funds. Replaying a confirmed matching request is
  independent of new terms, qualification and wallet balance; differing terms
  under the same request are an operation conflict. Neither result debits money,
  increments revision, creates a receipt, changes schema nor mutates input.
* `placement(profile, actor, itemId, contextName, context)` evaluates **only**
  cross-context eligibility. A workshop requires valid ownership and a bounded
  explicit set of already placed IDs, and new placements need a supplied
  capacity. Current and archived home layouts may share an owned ID because they
  are alternate layouts; workshop must be disjoint from both. The initial proposed
  decor allow-list is existing floor plants, side-table and bookcase, validated
  against current catalogue/model versions. Ordinary housing is not restricted
  by that list. A placed ID can move without consuming a second slot; lowering a
  future capacity does not delete furniture. No workshop context means ordinary
  housing does not require a workshop quote or capacity. All operations remain
  read-only decisions: existing Furniture validation must separately handle
  geometry, revision, pose, authorization, store/withdraw and actual persistence.

## Next gated work, not implemented here

Reader-first v29 design needs a new, distinct profile record with strict
historical deed validation, separate placement map, and exact old v1–28
compatibility (including the existing workwear writer's hard-coded v28 assignment
changed to monotonic max(version) before enabling any new writer). The reader and
rollback build must preserve v29 ownership even when new purchases are disabled;
old versions that cannot read v29 must never write the same records after adoption.
Drain old servers, prove actual clean/uncertain DataStore transactions and keep
new writer disabled until approved prices and spatial/eligibility conditions.
Only a guarded single-profile transaction can debit once and persist the deed;
its confirmed proof precedes creating a physical, server-authorized interior.
Workshop occupancy, furniture withdrawal, single assembly runtime, entrance/exit,
visits, tool storage/repair, UI/controller and physical phone/native acceptance
are separate implementation and acceptance steps. This patch does not change any
of the existing flags or profile schema.

`tests/OwnWorkshopPolicy.test.luau` uses the real Profile, Economy, Furniture and
Rental domains in memory, including genuine rental swap/expiry. No Roblox session,
real purchase or persistent records are involved.
