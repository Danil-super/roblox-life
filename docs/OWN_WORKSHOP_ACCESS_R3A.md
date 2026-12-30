# Own workshop: closed R3a server access, not an enabled feature

This is **unreferenced server code and synthetic actual-service tests only**.
No production Main import or call, no flag definition/activation, no production
scope, historic quote, price, player permission or layout terms. Current v29
reader / max writable v28 remains untouched; no real Ready v29 or workshop
ownership writer, lease mutation, currency, XP, inventory/receipt mutation,
migration, guest access, decor renderer, assembly service, or new spawn. The
existing free home desk, HomePortalService, World, ProfileService, home/road/shop,
Lev and job services are unchanged. R2b purchase-location proof remains separate.

`OwnWorkshopAccessService.scope` is a pure constructor taking explicit trusted
server-side test historical terms and template mapping, using the existing
Codec.history constructor. It validates nonempty immutable scope and known
historical template version-1 Assembly/Supplies layouts; private constructor
provenance rejects copied/forged scope. No actual terms or template IDs in the
module. OFF, nil, empty, unconstructed scope and repeated start refuse before
engine dependency imports, new objects, listeners, or recovery loop. A synthetic
test starts the actual service with decoded positive-owner v29 data via a
read-only fixture API. This is not a profile lease or actual storage session.
Fresh server read + actual Profile.decode/history, current positive actor,
same registered home, completed onboarding, exact deed/workshop revision,
known template and **no saved workshop placements** are necessary. Nonempty
or unsupported historical objects remain unavailable, never discarded/rendered
as an apparently empty owned room. Creation stays closed until separate
approved real authority and compatible writer/Ready/recovery.

## Owner access and recovery

- Slot is derived from exact actual registered home origin: destructure
  RoomRules.origin(slot) into x,z before creating Vector3(x,0,z). Up to 16
  owner facade entries and lazy cell models in independent workspace.OwnWorkshops
  when this closed service is explicitly started. Cell is the actual detached
  OwnWorkshopScene factory, not a World.Home, no spawn or job bench runtime.
  Model data contain only generic layout, public actor ID and session origin/
  epoch plus presentation AdmittedOwnerId after confirmed successful pivot
  (cleared on reclaim); none is server authorization. Workspace replication is
  not protection from malicious-client observation of generic scene geometry.
- Facade marker local (14,3.2,12.85), tiny noncolliding plate, landing
  (14,3,18.5) on actual row sidewalk. Narrow shared approach x=13.5..15.5,
  z=14.25..19, y between 0 and 8, range 7.5. Lower z refined to keep the tested
  avatar hull outside the solid front wall; old x=11.5,z=18 conflicts with
  courier control and is denied. Actual fixture uses all 16 current registered
  home origins, modeled authored ground/house/shop/scenery and real Cargo.post,
  DoorScene, workwear locker, lamp, bell geometries plus exact existing depot/
  parking positions. Checks real part-AABB/ray/hull clearance at selected
  approach corners against actual station points and current 7.5 proximity
  range, not engine PathfindingService or rendered prompt competition.
  Existing OwnWorkshopScene tests cover current world/client/Lev envelopes and
  kit scene separately. No public road or isolated exterior bridge built.
- Unique owner-only OwnWorkshopEntry/OwnWorkshopExit prompts: ordinary 0.35s
  hold, explicit .28–3s accepted elapsed and bounded .35s release-before-trigger
  window, early abort/repeated release, marker ancestry and exact side, actual
  ray excluding actor only, current character/epoch, fresh entitlement for
  entry. Pending holds checked each 0.1s, so an observed break cancels; no
  continuous physics sampling claim. No arbitrary remote. Only a verified
  successful hold creates/parents actual cell and pivots to its actual
  insideLanding. Opaque leaf remains solid/anchored. Exit uses actual inside
  marker, prefers verified facade sidewalk, or existing safe home return if
  clear. No warp from isolated outside marker. Entry, exit and emergency
  relocation require actual live unseated/hands-free character; existing
  Courier/Moving known phases, Cargo.handsFree and actual connected-parts check.
  Unknown/carry/seated denies. Recheck exact character, home, hands/seat and
  physical admission/escape guard after clearance immediately before mover;
  existing World.moveCharacter can dismount and then return false, so it is
  never used as a seat/cargo probe. No forced weld, cargo, respawn or payment.
- Independent owner/member registry; exact actual footprint is guarded every
  0.5s, not registered as ordinary home/visitor. Scan all actual present players
  even if count briefly exceeds 16; new admission fails closed on overflow.
  Current partial live avatar pivot, tracked same/old admitted character, all
  previously observed live body references (including before an attempted pivot can partially fail) until physically outside/dead/gone,
  plus narrow local noncollidable overlap identify lingering character bodies.
  If query unavailable, keep proof/floor, no unsafe teleport. Landing checks
  solid floor, ray/clearance and all present partial/live avatar positions +
  actual queryable character bodies. Track observed position only; native
  collision/streaming/query coverage against exploits remains to be verified.
  Unexpected seat/cargo/no trustworthy current Home or uncertain body means
  quarantine occupied floor; do not force dismount/drop/kick or use a guessed
  public fallback. No new public fallback is implemented. Emergency recovery
  only under verified safe current home/facade and actor still physically in
  the restricted footprint, not moving ordinary city actors. No reuse/destroy
  before every actual/observed live occupancy is safely cleared. Fail-closed
  stop continues recovery while retained occupied cells resolve.
- Short read-unavailable grace while same actual owner/member home remains
  matching: hide admission, clear entry holds, no new actions, allow safe
  tracked exit. At 3s from observed unavailable state (sampled at 0.5s)
  reclaim if still unavailable; actual recovery only when safe. Confirmed
  changed deed/revision/error or destroyed home invalidates. ReturnHome
  observed outside, death/new character and disconnect release only when floor
  clear. No automatic re-entry, no saved slot/location. R1 Store busy can
  transiently hide read; before writable v29, real heartbeat/lease status
  usability/fencing must be reviewed separately.

## Evidence and remaining gates

`tests/OwnWorkshopAccessGeometry.test.luau` checks the shared pure facade/
reserved-region predicate against actual all 16 cell origins, old overlap and
wall-hull boundaries, no city/void false region. This is presentation geometry
for future client R3b, not membership. `tests/OwnWorkshopAccess.test.py` executes
actual service body, real Scene, actual World.cloneRoom/moveCharacter/returnHome
and actual geometry constructors in deterministic repo-style mocked engine.
Only external ReadAPI, synthetic history/positive actors, time/engine
raycast/AABB/scheduling and service phase fixtures are mocked; it asserts
no profile change and no production import. Tests cover no allocation/listeners
on denied startup, nonempty historical refusal, all 16 actual pivots and
prompt approaches, observed hold break/early/delayed/duplicate/foreign,
scope/membership/transport guards, late seat/cargo/position during clearance,
partial avatar landing, blocked exit/recovery/read uncertainty/query failures,
overflow intruder and same live owner removed from Players before model leaves,
no premature slot reuse, partial pivot followed by disconnect with nonqueryable body before admitted membership, actual stale callback/death/new character/ReturnHome
observation, stop cleanup. Tests are not native movement, actual client
ProximityPrompt filtering, physical phone, live DataStore or Roblox publication.

R3b client dedicated narrow matching approach/prompt visibility and correct
exit leg/local map projection are not implemented here. No client code was
changed. The fixed shared reserved region is used for future fail-closed
presentation even if member/model metadata replication is missing, never
server authorization. Need actual native keyboard/touch/gamepad, private
positive-ID account real compatible profile/recovery (never bypass write fence),
opaque scene/camera, streaming, separate two-player privacy and 12–16 weak
device playing performance tests before any activation. Real R2/R4 writer,
historical scope, decor/placement/editor, single authoritative venue binding,
guest/repair/equipment and closed cloud rejoin remain separately reviewed.
