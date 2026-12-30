--!strict
-- The same normalized geometry defines the existing scraped patches and primer targets.
local Zones =
	{ width = 0.22, height = 0.45, spacing = 0.29, color = table.freeze({ 0.72, 0.8, 0.84 }) }
export type Target = { mask: string, count: number }
export type Progress = { mask: string, count: number, covered: number }
function Zones.target(columns: number, rows: number): Target?
	if
		not (columns >= 1 and columns <= 64 and rows >= 1 and rows <= 64)
		or columns % 1 ~= 0
		or rows % 1 ~= 0
	then
		return nil
	end
	local cells, count = {}, 0
	for row = 1, rows do
		for col = 1, columns do
			local u, v = (col - 0.5) / columns, (row - 0.5) / rows
			local needed = false
			if math.abs(v - 0.5) <= Zones.height / 2 then
				for i = 1, 3 do
					if math.abs(u - (0.5 + (i - 2) * Zones.spacing)) <= Zones.width / 2 then
						needed = true
						break
					end
				end
			end
			table.insert(cells, if needed then "1" else "0")
			if needed then
				count += 1
			end
		end
	end
	return if count > 0 then { mask = table.concat(cells), count = count } else nil
end
local defaultTarget = Zones.target(12, 8)
function Zones.project(
	columns: number,
	rows: number,
	painted: string?,
	targetMask: string?,
	targetCount: number?,
	covered: number?
): Progress?
	local target = if columns == 12 and rows == 8
		then defaultTarget
		else Zones.target(columns, rows)
	if
		not target
		or targetMask ~= target.mask
		or targetCount ~= target.count
		or type(painted) ~= "string"
		or #painted ~= #target.mask
		or not painted:match("^[01]+$")
	then
		return nil
	end
	local actual = 0
	for i = 1, #target.mask do
		if target.mask:sub(i, i) == "1" and painted:sub(i, i) == "1" then
			actual += 1
		end
	end
	return if covered == actual
		then { mask = target.mask, count = target.count, covered = actual }
		else nil
end
return table.freeze(Zones)
