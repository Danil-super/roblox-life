--!strict
local Move = require("../src/server/Domain/MovingJob")
local Economy = require("../src/server/Domain/Economy")
local Profile = require("../src/server/Domain/Profile")
local Config = require("../src/server/Domain/EconomyConfig")
local Changes = require("../src/server/Domain/ProfileChanges")
assert(not Move.fits("Bike") and not Move.fits("invented") and Move.fits("Van"), "Wrong cargo fit")
local p = Profile.new(911)
local before = Changes.capture(p)
assert(
	not Economy.completeMove(p, 2, 100) and Economy.completeMove(p, 1, 100),
	"Invalid moving sequence"
)
local batch = Changes.diff(before, Changes.capture(p))
assert(
	batch
		and batch.changes[1].subject == "furniture-move-v1"
		and batch.dollarsDelta == Move.gross - Move.rent,
	"Rent must settle once"
)
local saved = Profile.copy(p)
assert(
	saved.wallet.dollars == 120 and saved.progression.xp == 20 and saved.progression.paintingXP == 0,
	"Wrong moving pay"
)
assert(
	Economy.repairDoor(saved, 1, 105) and Economy.deliverParcel(saved, 1, 106),
	"Other professions after move failed"
)
assert(
	Profile.copy(saved).schemaVersion == 9 and saved.movesCompleted == 1,
	"Later work downgraded profile"
)
assert(not Economy.completeMove(saved, 1, 107), "Duplicate payment")
local bad = Profile.copy(saved)
bad.movesCompleted = nil
assert(Profile.decode(bad, 911) == nil, "Missing move proof accepted")
bad = Profile.copy(saved)
bad.recentOperations[1].subjectId = "bike-parcel-v1"
assert(Profile.decode(bad, 911) == nil, "Wrong moving receipt accepted")
saved.wallet.dollars = Config.maxDollars
assert(
	not Economy.completeMove(saved, 2, 110) and saved.movesCompleted == 1,
	"Capped wallet advanced move"
)
print("PASS furniture move: size, rental net, reward, replay and v9 migration")
