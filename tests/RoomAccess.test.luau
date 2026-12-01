--!strict
local Access = require("../src/server/Domain/RoomAccess")
local Profile = require("../src/server/Domain/Profile")
local Economy = require("../src/server/Domain/Economy")
local Rental = require("../src/server/Domain/Rental")

assert(not Access.decode({ "Public" }) and not Access.decode("public"), "Unexpected modes decoded")
assert(not Access.allows("Private", true, true, 0), "Private accepted a guest")
assert(
	Access.allows("Public", false, false, 2) and not Access.allows("Public", true, true, 3),
	"Capacity was bypassed"
)
assert(
	Access.allows("Friends", true, false, 0) and not Access.allows("Friends", false, true, 0),
	"Friend mode was interchangeable with invites"
)
assert(
	Access.allows("InviteOnly", false, true, 0) and not Access.allows("InviteOnly", true, false, 0),
	"Invite mode accepted friends without an invite"
)

local owner = Profile.new(71)
assert(
	Profile.copy(owner).housing.access == nil and not Profile.setRoomAccess(owner, "Public"),
	"New profile could list a public room"
)
owner.onboarding = { step = "DONE", completed = true }
owner.wallet.dollars = 1000
assert(
	Economy.repairDoor(owner, 1, 200) and Economy.repairLamp(owner, 1, 201) and Rental.pay(owner, 0),
	"Legacy fixture failed"
)
assert(
	Profile.setRoomAccess(owner, "Public") and not Profile.setRoomAccess(owner, "Public"),
	"Policy did not save idempotently"
)
assert(Profile.startAtelier(owner), "Atelier could not start after changing access")
owner = Profile.copy(owner)
assert(
	owner.schemaVersion == 22
		and owner.housing.access == "Public"
		and owner.housing.lease
		and owner.atelier
		and owner.lampsRepaired == 1,
	"Access changed existing profile fields or got lost"
)
assert(
	Profile.setRoomAccess(owner, "Friends")
		and Profile.setRoomAccess(owner, "InviteOnly")
		and Profile.setRoomAccess(owner, "Private")
		and Profile.copy(owner).housing.access == "Private",
	"Closing access did not persist"
)
owner.housing.access = nil
assert(not Profile.decode(owner, 71), "A profile with an absent access mode appeared confirmed")
print(
	"PASS room access: policies, capacity, backward default, migration with rental and projects, and saved privacy"
)
