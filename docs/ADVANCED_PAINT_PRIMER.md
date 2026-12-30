# Advanced ordinary paint: repaired-area primer (GDD §5.3)

`ServerStorage.DevelopmentSettings.AdvancedPaintPrimerEnabled` defaults to **false**. In the closed candidate
only, enabling it adds a first-wall primer pass to the highest qualified ordinary
Atelier order (`paint-atelier-v1`, 470 painting XP, completed onboarding). No
novice, rotation, other painting offer or complex contract acquires this pass.
The independent furniture-cover flag may also be enabled. Existing preparation,
material selection, final grade, optional touch-up, handover and quote remain unchanged.

After inspecting, scraping the three physical repair patches and protecting the floor
(and covering the chair if that independent feature is enabled), apply the neutral
primer using the existing roller, camera, pointer and gap guide. The same normalized
patch geometry gives the 32 required cells in the 12×8 authoritative stroke grid.
Other strokes may be visually present but never contribute to the repaired-area
counter; full repaired-area coverage is necessary. A check at 31/32 does not advance.
The check uses the existing review button and command, with the current job/work/wall
identity, server stroke sequence, spatial and rate guards. It is not a storage write.
The player then explicitly chooses the requested rose finish. New work identity,
zero final paint coverage/sequence and ordinary grading prevent primer from earning
finish coverage, quality, XP, payment or a tip. The checked neutral undercoat is visible
while applying the finish, then the actual saved final wall replaces it. The second
wall is finished normally in warm white.

This is a volatile worksite pass, not a new profile schema or another finish coat.
A respawn/rejoin before final first-wall inspection repeats unchecked work. An already
checked first wall (including old v27 checkpoints) is sufficient and does not repeat
primer; existing touch-ups and next-wall routing remain available. Cancel discards
transient work and does not pay. This patch does not change final reward or eligibility.

Offline domain, extracted actual server/GUI/renderer fixtures and real ProfileStore
memory adapter test the guards and reset. Native Studio, physical phone, private cloud
entry/rejoin and both flags enabled in a real closed experience remain separate
acceptance, not implied by CI. Do not enable this flag by default until those pass.
Extra finish layers are a separate GDD slice and are not implemented here.
