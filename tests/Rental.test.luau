--!strict
local Profile = require("../src/server/Domain/Profile")
local Rental = require("../src/server/Domain/Rental")
local Terms = require("../src/server/Domain/RentalRules")
local Economy = require("../src/server/Domain/Economy")
local Furniture = require("../src/server/Domain/Furniture")

local profile = Profile.new(42)
profile.wallet.dollars = 2000
assert(not Rental.pay(profile, 0), "Training restriction failed")
profile.onboarding = { step = "DONE", completed = true }
profile.wallet.dollars = Terms.price - 1
assert(
	not Rental.pay(profile, 0) and not profile.housing.lease,
	"Unaffordable rent modified the profile"
)
profile.wallet.dollars = 2000
assert(Economy.purchase(profile, "bought-plant", "floor-plant-v1", "plant", 1))
local dorm = { x = 8, z = 6, rotationY = 0, mode = "Grid" }
local alcove = { x = -10, z = -6, rotationY = 0, mode = "Grid" }
assert(not Furniture.place(profile, "plant", alcove, 0), "Dorm allowed placement through the bed")
assert(Furniture.place(profile, "plant", dorm, 0), "Dorm placement failed")
assert(Profile.setRoomFinish(profile, "wallClay", 1), "Dorm finish failed")
local before = profile.wallet.dollars
assert(Rental.pay(profile, 2), "Rent failed")
assert(
	not Rental.pay(profile, 2) and not Rental.pay(profile, 3),
	"Active lease accepted a repeat charge"
)
assert(
	profile.wallet.dollars == before - Terms.price and profile.housing.wallFinish == "wallLinen",
	"Incorrect charge or rental finish"
)
assert(not profile.housing.placements.plant, "Dorm placement leaked into the apartment")
assert(Furniture.place(profile, "plant", alcove, 3), "Apartment alcove blocked")
assert(Profile.setRoomFinish(profile, "floorSlate", 4), "Rental finish failed")
profile = Profile.copy(profile)
assert(Rental.consume(profile, Terms.term), "Could not advance into grace")
assert(
	assert(profile.housing.lease, "Lease missing").remaining == Terms.grace,
	"Grace timer did not match terms"
)
assert(Rental.pay(profile, 5), "Renewal failed")
assert(profile.housing.placements.plant.x == -10, "Renewal moved the plant")
assert(Rental.consume(profile, Terms.term + Terms.grace), "Could not expire the lease")
assert(
	assert(profile.housing.lease, "Lease missing").remaining == 0,
	"Expired lease remained active"
)
assert(
	profile.housing.placements.plant.x == 8 and profile.housing.wallFinish == "wallClay",
	"Dorm layout or finish was lost"
)
assert(not Rental.consume(profile, 100), "Expired lease kept counting")
profile = Profile.copy(profile)
assert(Rental.pay(profile, 7), "Second lease failed")
assert(
	profile.housing.placements.plant.x == -10 and profile.housing.floorFinish == "floorSlate",
	"Rented layout or finish was lost"
)
assert(
	profile.wallet.dollars == before - 3 * Terms.price,
	"Rental was charged an incorrect number of times"
)
local invalid = Profile.copy(profile)
assert(invalid.housing.lease, "Lease missing").archive.placements.unknown =
	invalid.housing.placements.plant
assert(not Profile.decode(invalid, 42), "Archive accepted an unowned item")
local legacy = Profile.new(42)
assert(
	not legacy.housing.lease and Profile.copy(legacy).schemaVersion == 3,
	"Legacy profile gained a lease"
)
print(
	"PASS rental: distinct placement, affordability, renewal, expiry, saved interiors and archived ownership"
)
