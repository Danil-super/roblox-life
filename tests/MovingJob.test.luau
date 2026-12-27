--!strict
local Move = require("../src/server/Domain/MovingJob")
local Economy = require("../src/server/Domain/Economy")
local Profile = require("../src/server/Domain/Profile")
local Config = require("../src/server/Domain/EconomyConfig")
local Changes = require("../src/server/Domain/ProfileChanges")
local cabinet, tall = Move.order(1), Move.order(2)
assert(
	Move.fits("Van", cabinet, false) and not Move.fits("Van", tall, false),
	"Upright loading height"
)
assert(Move.fits("Van", tall, true) and Move.order(3) == cabinet, "Sideways wardrobe must fit")
for _, load in { cabinet, tall } do
	assert(
		not Move.fits("Bike", load, false)
			and not Move.fits("Bike", load, true)
			and not Move.fits("invented", load, true),
		"Rack capacity"
	)
end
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
		and batch.dollarsDelta == cabinet.dollars,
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
local second = Profile.copy(saved)
local cash, xp = second.wallet.dollars, second.progression.xp
assert(Economy.completeMove(second, 2, 109), "Wardrobe handover")
assert(second.wallet.dollars == cash + 155 and second.progression.xp == xp + 25, "Wardrobe reward")
assert(not Economy.completeMove(Profile.copy(second), 2, 110), "Wardrobe replay")
local receipt = second.recentOperations[#second.recentOperations]
receipt.dollarsDelta, receipt.xpDelta = 120, 20
second.wallet.dollars, second.progression.xp = cash + 120, xp + 20
assert(
	Profile.decode(second, 911) and not Economy.completeMove(second, 2, 111),
	"Legacy second move replay"
)
saved.wallet.dollars = Config.maxDollars - 154
assert(
	not Economy.completeMove(saved, 2, 110) and saved.movesCompleted == 1,
	"Capped wallet advanced move"
)
assert(
	not Economy.completeMove(Profile.new(911), 1, 110, true),
	"Early move could claim the strap bonus"
)
local secured = Profile.copy(second)
assert(Economy.completeMove(secured, 3, 111, true), "Verified secured move refused")
secured = Profile.copy(secured)
assert(
	secured.wallet.dollars == second.wallet.dollars + 145
		and secured.progression.xp == second.progression.xp + 26
		and not Economy.completeMove(secured, 3, 112, true),
	"Generated move payout or replay differs"
)
assert(
	Economy.completeMove(second, 3, 111) and second.wallet.dollars == cash + 240,
	"Fallback did not pay the base offer"
)
print("PASS furniture move: size, rental net, reward, replay and v9 migration")
