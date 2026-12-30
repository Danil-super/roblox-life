# Optional van wash (disabled QA slice)

GDD §8.2 lists later vehicle maintenance. The standard scene still has
`ServerStorage.DevelopmentSettings.CompactWashEnabled = false`. In an isolated,
authorized test copy only, set it true before starting Play.

After buying the usual compact van, normal server-observed movement can
accumulate three capped levels of session-only cosmetic dirt. Only the seven
original body panels change tint; wheels, glass, controls and cargo are untouched.
No client mileage input, passive timer, offline accumulation, speed penalty,
fuel, new purchase, currency, XP, receipt or profile fields.

Return an empty, unoccupied van to its existing Parking point (ordinary E return
still works). With the van within three studs of the parking position, hold F
or the wash touch prompt. The server verifies the owner, current home/model,
confirmed ownership, Ready profile, current living avatar, empty hands, no
van lease or active furniture-moving job, proximity and LOS, and valid hold timing. Release before the minimum interval
invalidates the pending hold. The wash restores the exact original body colours without
moving the vehicle. It is free and optional; no chores are required. Dirt
state is session-only and a newly created van starts clean.

The automated fixture runs the real garage, compact van factory, road controller,
owner prompt and wash source against a local engine stand-in. It proves default-off
parity, movement/zero/clamp/cap, empty parking, active lease/carry suppression,
foreign/stale/early-release/LOS/replay/recovery and no profile writes. It is not a
native Studio, phone, multi-player or published-game test. Before allowing the
flag beyond a QA copy, check actual road/parking reachability, keyboard and
touch presentation, colors under in-game lighting, real two-prompt layout and
existing delivery behavior on the current accepted build. This is not the full
vehicle fuel, repair, upgrades or maintenance system.
