# Advanced painting: furniture protection (disabled QA slice)

GDD §5.3 approves extra preparation for qualified painters. The existing Sunroom
and Artist studio **ordinary paint** contracts can optionally add furniture
protection. The separate Lev ART complex contract, starter tutorial and other
offers are unchanged. Standard Rojo scene has
`ServerStorage.DevelopmentSettings.AdvancedPaintCoverEnabled = false`. In an
isolated authorized QA copy only, set it true before starting Play. The server
checks both actual room styles define the existing reading chair at Decor2,
and only advertises the step for those templates after onboarding is finished.
No new price, XP, job ID, profile version, tool price, reward or monetary
operation.

1. Accept an eligible ordinary offer. Inspect and remove the three existing
   patches; the next route leads to the protective cloth.
2. Hold E or the native touch prompt at the cloth pack. It disappears when
   the server confirms pickup. Follow the new marker to the client chair.
3. Hold the chair prompt. Fabric visibly covers the actual chair; the server
   then permits the existing floor protection action and selection of paint.
4. Paint, review and submit as before. The first checked wall is not paid;
   the second wall does not repeat preparation. Only final handover pays.

The two prompts validate the current player, Ready profile, live character,
current accepted job/work, current actual chair and exact target, room
bounds, distance, LOS, hold duration and matching stage. No client can assign
coverage or money. The new scene is noncollidable/nonquery decorative parts
and is cleared on cancellation, completion, character restart or unavailable
work. If the required target is missing, display a retry/cancel hint rather
than an invented action or route to an unrelated wall.

Cloth pickup/cover is **volatile runtime state**, not a persistent item.
Unfinished work restarts normally at Inspect after a lost character/session.
A valid already-checked v27 wall restores completed preparation (including
legacy checked walls from before this feature); the checked mask and stored
profile schema do not change. Turning the flag off on the next server removes
the optional action without a data migration. No primer or multiple-layer
system is included in this slice.

Run `bash scripts/dev.sh test`, `types`, `build` and the normal format/lint.
Tests use real domain and ProfileStore with memory transport, actual
FurnitureModels chair and adapter hold callbacks, actual JobService creation/
snapshot projection, offer details, prompt ownership/locale and actual
preparation navigation. These are not a native Roblox playtest or live
DataStore/physical-phone proof. Before enabling beyond the isolated copy,
verify the rotated room, keyboard and phone prompts, all prior steps and
narrow EN/RU layouts, legacy checked rejoin and a single final payout.
