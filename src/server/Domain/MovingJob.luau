--!strict
local Move = {}
Move.width, Move.height, Move.depth = 4, 3, 2
Move.gross, Move.rent = 150, 30
Move.pay = table.freeze({ dollars = Move.gross - Move.rent, xp = 20 })
local slots = { Bike = { 1.22, 1.5, 1.26 }, Van = { 4.4, 3.6, 4.8 } }
function Move.fits(vehicle: string): boolean
	local slot = slots[vehicle]
	return slot ~= nil
		and Move.width <= slot[1]
		and Move.height <= slot[2]
		and Move.depth <= slot[3]
end
return table.freeze(Move)
