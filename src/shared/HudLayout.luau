--!strict
local Theme = require("./Theme")
export type Rect = { x: number, y: number, w: number, h: number }
export type Layout = {
	compact: boolean,
	minimal: boolean,
	compactStatus: boolean,
	hintVisible: boolean,
	wallet: Rect,
	language: Rect,
	home: Rect,
	objective: Rect,
	navigation: Rect,
}
local Layout = {}
function Layout.compute(
	width: number,
	height: number,
	touch: boolean,
	ready: boolean?,
	hints: boolean?,
	homeQuiet: boolean?
): Layout
	local quiet = homeQuiet == true and ready ~= false
	if not touch and height < 360 and ready ~= false then
		return {
			compact = true,
			minimal = false,
			compactStatus = false,
			hintVisible = false,
			wallet = { x = 12, y = 12, w = 116, h = 44 },
			language = { x = width - 56, y = 12, w = 44, h = 44 },
			home = { x = width - 128, y = 12, w = 64, h = 44 },
			objective = { x = 12, y = height - 104, w = math.min(520, width - 24), h = 100 },
			navigation = { x = (width - 242) / 2, y = 56, w = 242, h = 64 },
		}
	end
	if not touch and quiet then
		return {
			compact = true,
			minimal = false,
			compactStatus = false,
			hintVisible = false,
			wallet = { x = 16, y = 12, w = 184, h = 76 },
			language = { x = width - 86, y = 12, w = 70, h = 44 },
			home = { x = width - 104, y = height - 68, w = 88, h = 52 },
			objective = { x = 16, y = height - 116, w = math.min(360, width - 136), h = 100 },
			navigation = { x = 16, y = 100, w = 242, h = 64 },
		}
	end
	if not touch then
		return {
			compact = false,
			minimal = false,
			compactStatus = false,
			hintVisible = ready ~= false and hints ~= false,
			wallet = { x = 16, y = 12, w = 184, h = 76 },
			language = { x = width - 86, y = 12, w = 70, h = 44 },
			home = { x = width - 104, y = height - 68, w = 88, h = 52 },
			objective = { x = 16, y = height - 172, w = math.min(520, width - 136), h = 156 },
			navigation = { x = 16, y = 100, w = 242, h = 64 },
		}
	end
	local margin, gap = Theme.margin, Theme.gap
	local compact = (height < 560 or quiet) and ready ~= false
	local landscape = width > height and height < 560 and ready ~= false
	-- The regular centred route (242 px) needs 140 px at each side for touch controls.
	if landscape and width < 242 + 2 * 140 then
		local statusY = margin + Theme.touchTarget + 2
		return {
			compact = true,
			minimal = true,
			compactStatus = true,
			hintVisible = false,
			wallet = { x = margin, y = statusY, w = 96, h = 24 },
			language = { x = width - margin - 44, y = margin, w = 44, h = 44 },
			home = { x = width - margin - 44 - gap - 64, y = margin, w = 64, h = 44 },
			objective = {
				x = margin,
				y = margin,
				w = width - 2 * margin - 44 - 64 - 2 * gap,
				h = Theme.touchTarget,
			},
			navigation = {
				x = margin + 96 + gap,
				y = statusY,
				w = width - 2 * margin - 96 - gap,
				h = 24,
			},
		}
	end
	-- In the shorter layout keep the primary action above the dynamic thumbstick.
	local minimal = landscape and height < 3 * (margin + 48 + Theme.touchTarget)
	local objectiveWidth = if landscape
		then math.min(440, width - 280)
		else math.min(520, width - margin * 2)
	local objectiveY = if landscape then margin else 88
	local objectiveHeight = if minimal then 60 elseif compact then 100 else 156
	local routeY = objectiveY + objectiveHeight + gap
	return {
		compact = compact,
		minimal = minimal,
		compactStatus = false,
		hintVisible = ready ~= false and not compact and hints ~= false,
		wallet = { x = margin, y = margin, w = 116, h = 64 },
		language = { x = width - margin - 44, y = margin, w = 44, h = 44 },
		home = { x = width - margin - 44 - gap - 64, y = margin, w = 64, h = 44 },
		objective = {
			x = (width - objectiveWidth) / 2,
			y = objectiveY,
			w = objectiveWidth,
			h = objectiveHeight,
		},
		navigation = { x = (width - 242) / 2, y = routeY, w = 242, h = 64 },
	}
end
return table.freeze(Layout)
