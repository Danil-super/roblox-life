# Own workshop: standalone scene asset (post MVP)

`OwnWorkshopGeometry.plan(slot, layout)` and `OwnWorkshopScene.create(slot,
layout)` are not called by any live service. The factory returns an unparented
anchored Model and references to its real Desk, opaque door and neutral marker
parts. It does not allocate a slot, create UI or prompts, register a World or
profile, teleport, change spawn, sell property, touch currency or use a feature
flag. It does not make the owned-workshop policy a playable feature. The free
home assembly desk, Lev's separate customer studio, and current map are unchanged.

## Design and bounded geometry

* Two actual arranged layouts: Assembly (birch workbench to the right, shelving
  to the left) and Supplies (workbench to the left, right-hand shelving closer
  to the work area). Warm cream and teal/navy steel, yellow edge stripes,
  organized mounted hand tools, labeled shelves, cartons, drawer cabinet, task
  and ceiling lights. The central corridor and both bench approaches stay
  open. All decor/markers are anchored, noncolliding, nonqueryable and have no
  touch or interaction behavior. There are 99 BaseParts including solid shell,
  fixtures and five tiny invisible markers per cell; the actual kit renderers
  are not installed by this factory.
* The sealed 32 × 24 × 10 interior retains existing room dimensions and a
  6.2 × 8.2 × 1.05 anchored opaque leaf overlapping its jambs, floor and lintel.
  Floor and front landing are anchored and flush. The current authored ground
  ends at z=512. The 16 deterministic future cells begin at z=640 on a 48-stud
  four-by-four grid, each with its own floor/foundation, no connecting bridge
  to existing streets. Slot origins are session geometry only, not saved property
  coordinates. No public shop facade or admission/exit logic is implemented.
* The 6 × 0.4 × 3 Desk at y=3 is directly parented to the returned Model, matching
  the actual free-home tabletop. Decorative objects are outside its surface.
  The existing StoolBench can attach and render stool/shelf/cabinet steps without
  installing a second payable assembly context. Selecting a venue would require
  a later explicit single-authoritative-runtime binding, not another job service.

## Evidence and limits

The pure geometry tests check both arrangements, seal overlap, all 16 nonoverlap
slot envelopes, flat floor, 2.4-stud-wide avatar-clear passage and actual 8-stud
bench-approach distance. The model fixture executes the real factory, serialized
existing world/rooms, StreetLayout, and actual Lev construction including cabinet,
art supply and easel models; current road motion bounds are checked from source.
It checks every generated Part's actual transform/materialization, occluding
opaque-door rays, collision/query flags, no dynamic entry or prompts, actual
model envelopes against existing roads/ground/rooms/Lev, and the original three
assembly renderers through their work stages at each layout/slot. Grounded shell
and camera-occlusion fixtures are offline tests, not a proof of hostile-client
nonreplication or native rendering or performance. The source remains original
code-native geometry; no external assets are fetched.

Before any activation: verify exact facade position/route, controlled authorized
entry and safe exit, owner/guest membership and cleanup, real camera occlusion,
physical touch and 12–16 participant performance on the private native QA scene.
A separate guarded ownership writer and compatible reader rollout are still
required; schema and enabling flags are intentionally outside this patch.
