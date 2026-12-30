--!strict
local Profile = require("./Profile")
local Rules = require("./RentalRules")
local Rental = {}
local MAX = 9007199254740991

local function swap(profile: Profile.Profile, lease: Profile.Lease)
	local room = profile.housing
	local archive = lease.archive
	lease.archive = {
		wallFinish = room.wallFinish or "wallLinen",
		floorFinish = room.floorFinish or "floorOak",
		placements = room.placements,
	}
	room.wallFinish, room.floorFinish, room.placements =
		archive.wallFinish, archive.floorFinish, archive.placements
end

function Rental.pay(profile: Profile.Profile, revision: number): (boolean, string?)
	local room = profile.housing
	local lease = room.lease
	if not profile.onboarding.completed then
		return false, "RentTraining"
	end
	if revision ~= room.revision then
		return false, "StaleRevision"
	end
	if profile.revision >= MAX or room.revision >= MAX then
		return false, "LimitReached"
	end
	if lease and lease.remaining > Rules.grace then
		return false, "RentActive"
	end
	if profile.wallet.dollars < Rules.price then
		return false, "InsufficientFunds"
	end
	local current: Profile.Lease = lease
		or {
			remaining = 0,
			archive = { wallFinish = "wallLinen", floorFinish = "floorOak", placements = {} },
		}
	if current.remaining == 0 then
		swap(profile, current)
	end
	current.remaining = Rules.term + Rules.grace
	room.lease = current
	profile.wallet.dollars -= Rules.price
	profile.schemaVersion = math.max(18, profile.schemaVersion)
	room.revision += 1
	return true, nil
end

function Rental.consume(profile: Profile.Profile, seconds: number): boolean
	local room = profile.housing
	local lease = room.lease
	if
		not lease
		or lease.remaining == 0
		or not Profile.integer(seconds, 1, Rules.term + Rules.grace)
	then
		return false
	end
	if seconds < lease.remaining then
		lease.remaining -= seconds
		return true
	end
	if room.revision >= MAX then
		return false
	end
	swap(profile, lease)
	room.revision += 1
	lease.remaining = 0
	return true
end

return table.freeze(Rental)
