# Advanced Sunroom finish coats (GDD §5.3)

`ServerStorage.DevelopmentSettings.AdvancedPaintSecondCoatEnabled` defaults to **false**.
The feature is an opt-in advanced variant of the existing ordinary Sunroom commission,
330 painting XP and completed onboarding. Wall 1 remains warm white with one normal
finish; only the smaller 10×8 mint wall 2 requires two finish coats. Atelier's primer
is independent, and other jobs and novice flow are unchanged. Existing cover feature,
material, tools, qualification, $600 base/140 XP and optional perfect tip remain
independent and unchanged.

Select mint once. Use real server-authoritative roller strokes until all 96 cells of
the first finish coat are covered; even 95/96 cannot pass the check. First checking
requires no extra timer or storage transaction. It retains the chosen roller, gives
the same job and wall a new server work identity, starts the actual second mask and
sequence at zero, and provides an explicit next action in Jobs or the map. The second
pass uses the existing 80% acceptance and existing final grade/time; only the final
check writes the ordinary second wall checkpoint. Explicit handover still pays once.
The actual first-coat tint is muted mint over gray with the same selected material;
second-coat strokes visibly overlay it in ordinary mint. The existing final inspected
mask visualization takes precedence after final check.

The first coat is volatile, not another stored wall. Before final wall 2 check,
respawn/rejoin preserves the actual saved first wall and repeats unchecked wall 2
passes. Old valid v27 two-mask checkpoints remain accepted, including touch-up;
no new layer is invented on reload. Cancel does not charge or pay. No persistent
profile schema is introduced.

Offline server/stroke/store/renderer and actual UI fixture tests cover the guards,
not real Studio or physical phone acceptance. Enable only in an authorized private
test place with real high-qualified profile and verify time/effort, visible layers,
touch controls, rejoin and final payout independently. Do not enable by default
until native acceptance.
