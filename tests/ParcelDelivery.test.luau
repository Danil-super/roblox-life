--!strict
local Economy = require("../src/server/Domain/Economy")
local Profile = require("../src/server/Domain/Profile")
local Changes = require("../src/server/Domain/ProfileChanges")
local Config = require("../src/server/Domain/EconomyConfig")
for sequence = 1, 12 do
	local labels = Config.parcelLabels(sequence, 104)
	if sequence % 3 == 0 then
		assert(
			labels and #labels == 2 and labels[1] ~= labels[2],
			"Missing distinct dispatch labels"
		)
		assert(
			labels[if sequence % 2 == 0 then 1 else 2] == 104,
			"Order address missing from dispatch"
		)
	else
		assert(labels == nil, "Unexpected sorting step")
	end
end
local p = Profile.new(814)
local before = Changes.capture(p)
assert(not Economy.deliverParcel(p, 2, 99), "Skipped parcel number paid")
assert(not Economy.deliverParcel(p, 1, 0 / 0), "Invalid completion time paid")
assert(Economy.deliverParcel(p, 1, 100), "First delivery did not pay")
local after = Changes.capture(p)
local events = Changes.diff(before, after)
assert(
	events and #events.changes == 1 and events.changes[1].subject == "bike-parcel-v1",
	"Delivery was not logged under its own job"
)
local saved = Profile.copy(p)
assert(
	saved.schemaVersion == 7
		and saved.parcelsDelivered == 1
		and saved.wallet.dollars == 45
		and saved.progression.xp == 10
		and saved.progression.paintingXP == 0,
	"Saved delivery changed wallet or profession XP"
)
assert(not Economy.deliverParcel(saved, 1, 101), "Retry paid again")
for _, kit in { "cabinet", "shelf", "stool" } do
	assert(Economy.deliverAssembly(saved, kit, 1, 0, 102), "Cross-profession settlement failed")
	assert(
		Profile.copy(saved).schemaVersion == 7 and saved.parcelsDelivered == 1,
		"Assembly downgraded courier profile"
	)
end
for _, fault in { "counter", "subject", "version", "serial" } do
	local invalid = Profile.copy(saved)
	if fault == "counter" then
		invalid.parcelsDelivered = nil
	elseif fault == "version" then
		invalid.schemaVersion = 6
	elseif fault == "serial" then
		invalid.recentOperations[1].operationId = "parcel:2"
	else
		invalid.recentOperations[1].subjectId = "assembly-stool-v1"
	end
	assert(Profile.decode(invalid, 814) == nil, "Invalid parcel receipt accepted: " .. fault)
end
local second = Profile.copy(p)
assert(Economy.deliverParcel(second, 2, 101), "Ceramics delivery missing")
assert(second.wallet.dollars == 110 and second.progression.xp == 25, "Incorrect ceramics reward")
assert(not Economy.deliverParcel(Profile.copy(second), 2, 102), "Reload paid twice")
assert(
	Economy.deliverParcel(second, 3, 103) and second.wallet.dollars == 155,
	"Third parcel did not return to base pay"
)
local old = Profile.copy(second)
old.recentOperations[2].dollarsDelta, old.recentOperations[2].xpDelta = 45, 10
old.wallet.dollars, old.progression.xp = 135, 30
assert(
	Profile.decode(old, 814) and not Economy.deliverParcel(old, 2, 104),
	"Legacy delivery read or replay failed"
)
for i = 2, Config.maxRecentOperations + 2 do
	assert(Economy.deliverParcel(saved, i, 110 + i), "Later delivery failed")
end
assert(
	not Economy.deliverParcel(Profile.copy(saved), 1, 200),
	"Receipt eviction permitted another payout"
)
local full = Profile.copy(p)
full.wallet.dollars = Config.maxDollars - 64
assert(
	not Economy.deliverParcel(full, 2, 201) and full.parcelsDelivered == 1,
	"Wallet overflow advanced delivery"
)
print(
	"PASS bicycle delivery: single payment, independent XP, migration, invalid receipts, replay and wallet cap"
)
