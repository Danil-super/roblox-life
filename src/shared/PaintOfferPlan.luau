--!strict
local Types = require("./JobTypes")
local Config = require("./PaintConfig")
local Geometry = require("./PaintGeometry")
local Plan = {}
export type Stage = { key: string, wall: number? }
function Plan.steps(raw: unknown): { Stage }?
	if type(raw) ~= "table" then
		return nil
	end
	local offer = raw :: Types.Offer
	if
		type(offer.id) ~= "string"
		or type(offer.needsCleaning) ~= "boolean"
		or (offer.coverFurniture ~= nil and type(offer.coverFurniture) ~= "boolean")
		or (offer.coverFurniture == true and not offer.needsCleaning)
		or (offer.primerRequired ~= nil and type(offer.primerRequired) ~= "boolean")
		or (offer.primerRequired == true and (offer.id ~= "paint-atelier-v1" or not offer.needsCleaning))
		or (offer.secondCoatWall ~= nil and (offer.secondCoatWall ~= 2 or offer.id ~= "paint-sunroom-v1" or not offer.needsCleaning))
		or type(offer.colorId) ~= "string"
		or Config.palette[offer.colorId] == nil
	then
		return nil
	end
	local layout = Geometry.layout(offer.id)
	if layout == nil then
		return nil
	end
	local total = #layout
	local secondary = offer.secondaryColorId
	if
		(total ~= 1 and total ~= 2)
		or (total == 1 and secondary ~= nil)
		or (total == 2 and (type(secondary) ~= "string" or Config.palette[secondary] == nil))
	then
		return nil
	end
	local rows: { Stage } = {
		{ key = "offerPaintInspect" },
		{
			key = if offer.coverFurniture
				then "offerPaintCleanCover"
				elseif offer.needsCleaning then "offerPaintClean"
				else "offerPaintProtect",
		},
	}
	if offer.primerRequired then
		table.insert(rows, { key = "offerPrimeFirstWall" })
		table.insert(rows, { key = "primerCheck" })
	end
	if total == 2 then
		for wall = 1, total do
			table.insert(rows, { key = "offerPaintChooseWall", wall = wall })
			if offer.secondCoatWall == wall then
				table.insert(rows, { key = "offerCoatOne" })
				table.insert(rows, { key = "offerCoatOneCheck" })
				table.insert(rows, { key = "offerCoatTwo" })
			else
				table.insert(rows, { key = "offerPaintRollWall", wall = wall })
			end
			table.insert(rows, { key = "offerPaintCheckWall", wall = wall })
		end
	else
		table.insert(rows, { key = "offerPaintChoose" })
		table.insert(rows, { key = "offerPaintRoll" })
		table.insert(rows, { key = "offerPaintCheck" })
	end
	table.insert(rows, { key = "offerPaintHandover" })
	return rows
end
return table.freeze(Plan)
