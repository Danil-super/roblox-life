--!strict
local Move = {}
Move.rent = 30
local cabinet =
	table.freeze({ width = 4, height = 3, depth = 2, dollars = 120, xp = 20, tall = false })
local wardrobe =
	table.freeze({ width = 3, height = 4, depth = 2, dollars = 155, xp = 25, tall = true })
export type Order = typeof(cabinet)
local slots = { Bike = { 1.22, 1.5, 1.26 }, Van = { 4.4, 3.6, 4.8 } }

function Move.order(sequence: number): Order
	return if sequence % 2 == 0 then wardrobe else cabinet
end

function Move.fits(vehicle: string, load: Order, sideways: boolean): boolean
	local slot = slots[vehicle]
	local width = if sideways then load.height else load.width
	local height = if sideways then load.width else load.height
	return slot ~= nil and width <= slot[1] and height <= slot[2] and load.depth <= slot[3]
end
return table.freeze(Move)
