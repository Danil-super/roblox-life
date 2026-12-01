--!strict
local Profile = require("../src/server/Domain/Profile")
local Economy = require("../src/server/Domain/Economy")
local Moving = require("../src/server/Domain/MovingJob")
local Store = require("../src/server/Domain/ProfileStore")
local Gifts = require("../src/server/Domain/Gifts")
local Motion = require("../src/server/Domain/VanMotion")

local record: unknown = nil
local lost = false
local adapter: Store.Adapter = {
	update = function(_, transform)
		local saved = transform(record)
		if saved ~= nil then
			record = saved
		end
		if lost then
			lost = false
			return false, "Lost response"
		end
		return true, saved
	end,
}
local session = Store.new(adapter, 16, "garage", function()
	return 100
end, 120)
assert(session.load(), "Garage profile did not load")
assert(
	session.transact(function(p)
		p.onboarding = { step = "DONE", completed = true }
		p.wallet.dollars = 501
		assert(not Economy.buyCompact(p), "Van unlocked before first move")
		assert(not Economy.completeMove(p, 1, 100, false, true), "Unowned van got owner rate")
		assert(Economy.completeMove(p, 1, 100), "First rental move did not pay")
		assert(Profile.setRoomAccess(p, "Friends"), "Visits fixture could not save")
		local gift = string.rep("a", 32)
		assert(
			Gifts.reserve(p, 1, gift, 77, "side-table-v1", 101),
			"Gift fixture could not reserve"
		)
		return Profile.joinTeam(p, 1, {
			id = string.rep("b", 32),
			ticket = string.rep("c", 32),
			origin = string.rep("d", 32),
			at = 101,
			starter = false,
		})
	end),
	"Earlier feature state could not be saved"
)
assert(Moving.canUseCompact(Moving.order(1)), "Compact does not hold a cabinet")
assert(
	not Moving.fits("Compact", Moving.order(2), false)
		and Moving.fits("Compact", Moving.order(2), true),
	"Tall load fit unrotated or could not tilt"
)
assert(not Moving.canUseCompact(Moving.generated(16, 3)), "Compact accepted a strap load")
lost = true
assert(
	not session.transact(Economy.buyCompact) and not session.read(),
	"Lost purchase was exposed as confirmed"
)
assert(session.retry(), "Van purchase could not recover")
assert(not session.transact(Economy.buyCompact), "Replay charged for a second van")
local owned = assert(session.read(), "Owned profile missing")
assert(
	owned.ownsCompact and owned.schemaVersion == 25 and owned.wallet.dollars == 51,
	"One purchase failed to reserve the configured $450"
)
local team = assert(owned.team, "Van upgrade cleared team")
assert(
	owned.giftOutgoing and owned.housing.access == "Friends",
	"Van upgrade lost existing profile state"
)
assert(Economy.settleTeam(owned, team.id, team.ticket, 2, 101), "Team payout after upgrade failed")
assert(
	Economy.completeMove(owned, 2, 102, false, true) and owned.wallet.dollars == 260,
	"Own van did not receive full $185"
)
assert(not Economy.completeMove(owned, 2, 103, false, true), "Delivery replay paid twice")
assert(not Economy.completeMove(owned, 3, 104, true, true), "Own van credited without tie-downs")
assert(
	Economy.completeMove(owned, 3, 105, true) and owned.wallet.dollars == 405,
	"Rental terms changed"
)
assert(Profile.decode(owned, 16) ~= nil, "Upgraded profile or receipt could not reload")
local short = Profile.new(33)
short.onboarding = { step = "DONE", completed = true }
assert(Economy.completeMove(short, 1, 100), "Low balance fixture failed")
assert(
	not Economy.buyCompact(short) and not short.ownsCompact,
	"Insufficient balance created a van"
)

local speed, distance, turn = Motion.step(0, 1, 1, 14, 0.1)
assert(
	speed > 0 and speed < 14 and distance > 0 and turn > 0,
	"Van snapped to limit or did not steer"
)
for _ = 1, 40 do
	speed = Motion.step(speed, 1, 0, 14, 0.1)
end
assert(speed == 14, "Van exceeded or did not reach speed limit")
speed, distance = Motion.step(speed, 0, 0, 14, 0.1)
assert(speed > 0 and speed < 14 and distance > 0, "Releasing throttle did not coast")
for _ = 1, 30 do
	speed = Motion.step(speed, 0, 0, 14, 0.1)
end
assert(speed == 0, "Van kept rolling")
speed, distance = Motion.step(1, -1, 0, 14, 0.1)
assert(speed == 0 and distance > 0, "Reverse skipped braking")
for _ = 1, 40 do
	speed = Motion.step(speed, -1, 0, 14, 0.1)
end
assert(math.abs(speed + 6.3) < 0.001, "Reverse speed was not limited")
print(
	"PASS compact van: durable purchase, v25 migrations, capacity, rental and owner payouts, and inertia"
)
