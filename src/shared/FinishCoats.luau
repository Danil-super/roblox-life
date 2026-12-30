--!strict
local Config = require("./PaintConfig")
local Types = require("./JobTypes")
local Coats = { contractId = "paint-sunroom-v1", wall = 2 }
function Coats.project(
	contractId: string?,
	index: number?,
	total: number?,
	mask: string?,
	count: number?
): boolean
	if
		contractId ~= Coats.contractId
		or index ~= Coats.wall
		or total ~= 2
		or type(mask) ~= "string"
		or #mask ~= Config.columns * Config.rows
		or not mask:match("^[01]+$")
	then
		return false
	end
	local _, painted = mask:gsub("1", "")
	return painted == count
end
function Coats.validLocation(s: Types.Snapshot): boolean
	return s.phase == "Painting"
		and s.contractId == Coats.contractId
		and s.surfaceIndex == Coats.wall
		and s.surfaceTotal == 2
end
function Coats.validSnapshot(s: Types.Snapshot): boolean
	return s.available == true
		and s.phase == "Painting"
		and (s.paintPass == "Coat1" or s.paintPass == "Coat2")
		and not s.touchingUp
		and type(s.jobId) == "string"
		and #s.jobId > 0
		and #s.jobId <= 80
		and type(s.workId) == "string"
		and #s.workId > 0
		and #s.workId <= 80
		and type(s.sequence) == "number"
		and s.sequence >= 0
		and s.sequence <= 1000000000
		and s.sequence % 1 == 0
		and s.wallId == "wall-b"
		and s.requiredColorId == "mint"
		and Coats.project(s.contractId, s.surfaceIndex, s.surfaceTotal, s.mask, s.count)
end
-- A new scoped coat cannot open from an incomplete snapshot. Existing verified
-- touch-up is deliberately the legacy/final path, with no coat discriminant.
function Coats.needsValidPass(s: Types.Snapshot): boolean
	if s.paintPass == "Coat1" or s.paintPass == "Coat2" then
		return true
	end
	if
		s.phase ~= "Painting"
		or s.contractId ~= Coats.contractId
		or s.surfaceIndex == 1
		or s.touchingUp
	then
		return false
	end
	local offers = s.offers
	if offers then
		for _, offer in offers do
			if offer.id == Coats.contractId and offer.secondCoatWall == Coats.wall then
				return true
			end
		end
	end
	return false
end
function Coats.entryAllowed(s: Types.Snapshot): boolean
	return not Coats.needsValidPass(s) or Coats.validSnapshot(s)
end
-- First finish coat is the selected pigment over the substrate, not different material.
function Coats.tint(color: { number }): { number }
	local base = { 145 / 255, 148 / 255, 140 / 255 }
	return {
		base[1] + (color[1] - base[1]) * 0.48,
		base[2] + (color[2] - base[2]) * 0.48,
		base[3] + (color[3] - base[3]) * 0.48,
	}
end
return table.freeze(Coats)
