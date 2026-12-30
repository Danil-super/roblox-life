--!strict
local Plan = require("./DistrictPlan")
local Move = {}
Move.rent = 30
Move.compactPrice = 450
Move.compactUnlock = 1
local cabinet = table.freeze({
	id = "move-cabinet-v1",
	width = 4,
	height = 3,
	depth = 2,
	dollars = 120,
	xp = 20,
	tall = false,
	straps = false,
})
local wardrobe = table.freeze({
	id = "move-wardrobe-v1",
	width = 3,
	height = 4,
	depth = 2,
	dollars = 155,
	xp = 25,
	tall = true,
	straps = false,
})
local securedCabinet = table.freeze({
	id = "move-secured-v1",
	width = 4,
	height = 3,
	depth = 2,
	dollars = 145,
	xp = 26,
	tall = false,
	straps = true,
})
export type Order = typeof(cabinet)
local slots = { Bike = { 1.22, 1.5, 1.26 }, Van = { 4.4, 3.6, 4.8 }, Compact = { 4.1, 3.25, 3.6 } }

function Move.order(sequence: number): Order
	return if sequence % 2 == 0 then wardrobe else cabinet
end

function Move.generated(userId: number, sequence: number): Order
	local seed = Plan.seed(userId, sequence)
	return if sequence == 3 or (sequence > 3 and sequence % 2 == 1 and seed % 3 ~= 0)
		then securedCabinet
		else Move.order(sequence)
end

local cabinetPlan = Plan.chain(
	{ "Rent", "Pickup", "Carry", "Ride", "Unload", "Handover" },
	{ "Depot", "Depot", "Bay", "Driver", "Recipient", "Recipient" }
)
local tallPlan = Plan.chain(
	{ "Rent", "Pickup", "Tilt", "Carry", "Ride", "Unload", "Handover" },
	{ "Depot", "Depot", "Bay", "Bay", "Driver", "Recipient", "Recipient" }
)
local strapsPlan = Plan.chain(
	{ "Rent", "Pickup", "Carry", "Secure", "Ride", "Unload", "Handover" },
	{ "Depot", "Depot", "Bay", "Straps", "Driver", "Recipient", "Recipient" }
)

function Move.valid(load: Order, assets: Plan.Assets): boolean
	return (Move.fits("Van", load, false) or Move.fits("Van", load, true))
		and Plan.valid(
			if load.straps then strapsPlan elseif load.tall then tallPlan else cabinetPlan,
			assets
		)
end

function Move.fits(vehicle: string, load: Order, sideways: boolean): boolean
	if vehicle == "Compact" and load.straps then
		return false
	end
	local slot = slots[vehicle]
	local width = if sideways then load.height else load.width
	local height = if sideways then load.width else load.height
	return slot ~= nil and width <= slot[1] and height <= slot[2] and load.depth <= slot[3]
end

function Move.canUseCompact(load: Order): boolean
	return Move.fits("Compact", load, false) or Move.fits("Compact", load, true)
end
return table.freeze(Move)
