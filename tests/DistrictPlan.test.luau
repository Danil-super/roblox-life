--!strict
local Plan = require("../src/server/Domain/DistrictPlan")
local Move = require("../src/server/Domain/MovingJob")
local Repair = require("../src/server/Domain/DoorRepair")
local Assembly = require("../src/server/Domain/StoolAssembly")
local Economy = require("../src/server/Domain/Economy")
local Profile = require("../src/server/Domain/Profile")
local assets = { Depot = true, Bay = true, Driver = true, Recipient = true, Straps = true }
assert(
	Plan.valid({
		{ id = "Load", needs = "Bay", after = {} },
		{ id = "CheckAddress", needs = "Depot", after = {} },
		{ id = "Handover", needs = "Recipient", after = { "Load", "CheckAddress" } },
	}, assets),
	"Parallel prerequisites were rejected"
)
assert(not Plan.valid({
	{ id = "Load", needs = "Bay", after = { "Handover" } },
	{ id = "Handover", needs = "Recipient", after = { "Load" } },
}, assets), "Cyclic order was accepted")
assert(not Plan.valid({
	{ id = "Handover", needs = "Recipient", after = {} },
	{ id = "Load", needs = "Bay", after = {} },
}, assets), "Unreachable work was accepted")
assert(
	not Plan.valid({ { id = "Handover", needs = "Recipient", after = { "Missing" } } }, assets),
	"Missing prerequisite passed"
)

local counts: { [string]: number } = {}
local repairAssets = { Stand = true, Hinge = true, Latch = true, Guide = true, Scale = true }
local assemblyAssets = { Desk = true, Tool = true, stool = true, shelf = true, cabinet = true }
for user = 1, 64 do
	for sequence = 1, 32 do
		local order = Move.generated(user, sequence)
		assert(
			Move.valid(order, assets) and order == Move.generated(user, sequence),
			"Invalid or non-reproducible move"
		)
		counts[order.id] = (counts[order.id] or 0) + 1
		local repair = Repair.generated(user, sequence)
		local key = Repair.template(repair)
		assert(
			Repair.valid(repair, repairAssets)
				and repair.target > 1
				and repair.target <= repair.notches,
			"Invalid repair resources or alignment target"
		)
		counts[key] = (counts[key] or 0) + 1
		local kit = Assembly.commission(user, sequence)
		assert(Assembly.valid(kit, assemblyAssets), "Missing assembly material or tool")
		counts[kit] = (counts[kit] or 0) + 1
		if sequence <= 2 then
			assert(order == Move.order(sequence), "First offers changed")
		end
	end
end
assert(
	counts["move-cabinet-v1"] > 0
		and counts["move-wardrobe-v1"] > 0
		and counts["move-secured-v1"] > 0,
	"A moving template is unreachable"
)
assets.Straps = false
assert(
	not Move.valid(Move.generated(1, 3), assets) and Move.valid(Move.order(3), assets),
	"Fallback did not survive missing straps"
)
assets.Recipient = false
assert(not Move.valid(Move.order(3), assets), "Offer survived missing handover point")
for _, key in
	{
		"door-hinge-v1",
		"door-latch-v1",
		"door-paired-v1",
		"door-precision-v1",
		"stool",
		"shelf",
		"cabinet",
	}
do
	assert((counts[key] or 0) > 0, "Variant is unreachable: " .. key)
end
repairAssets.Scale = false
assert(
	not Repair.valid(Repair.generated(1, 4), repairAssets)
		and Repair.valid(Repair.new(4), repairAssets),
	"Precision fallback failed"
)
assemblyAssets.Tool = false
assert(not Assembly.valid("cabinet", assemblyAssets), "Accepted assembly without the hex tool")

local p = Profile.new(7)
assert(
	Economy.assemblyCommission(p) == nil and not Economy.deliverAssembly(p, "stool", 1, 0, 20, true),
	"Early assembly got commission"
)
for _, kit in { "stool", "shelf", "cabinet" } do
	assert(Economy.deliverAssembly(p, kit, 1, 0, 20), "Training work refused")
end
p = Profile.copy(p)
local kit = Economy.assemblyCommission(p)
assert(kit, "All three kits did not unlock commissions")
local nextCount = Economy.assemblyCount(p, kit) + 1
local priorCash, priorXP = p.wallet.dollars, p.progression.xp
local dirty = Profile.copy(p)
assert(
	Economy.deliverAssembly(dirty, kit, nextCount, 1, 22, true)
		and dirty.wallet.dollars == priorCash + Economy.assemblyDollars(kit, 1),
	"Sloppy commission earned the bonus"
)
assert(Economy.deliverAssembly(p, kit, nextCount, 0, 22, true), "Clean commission failed to settle")
assert(
	p.wallet.dollars == priorCash + Economy.assemblyDollars(kit, 0) + 18
		and p.progression.xp > priorXP + 6
		and Economy.assemblyCommission(p) ~= kit
		and not Economy.deliverAssembly(Profile.copy(p), kit, nextCount, 0, 23, true),
	"Commission reward, rotation or replay failed"
)
print(
	"PASS district plans: 6144 work orders, reproducible terms, graph validity, qualification and safe fallback"
)
