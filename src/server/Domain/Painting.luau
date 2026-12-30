--!strict
export type ConfigData = {
	columns: number,
	rows: number,
	threshold: number,
	minSeconds: number,
	maxPoints: number,
	packetInterval: number,
	maxSegment: number,
	rollerRadius: number,
	wideRollerRadius: number,
	proRollerRadius: number?,
	wideRollerXP: number,
	areaPerSecond: number,
	areaBurst: number,
	colorId: string,
	secondaryColorId: string?,
}
export type Size = { width: number, height: number }
type Point = { u: number, v: number }
export type CoverStage = "Scrape" | "Pickup" | "Cover" | "Covered"
export type PrimerState = "Pending" | "Active" | "Verified"
export type SecondCoatState = "Pending" | "First" | "Second" | "Checked"
export type CoatPass = "Coat1" | "Coat2"
export type State = {
	config: ConfigData,
	jobId: string,
	workId: string,
	phase: string,
	cells: { [number]: boolean },
	count: number,
	seq: number,
	lastAt: number,
	startedAt: number,
	tokens: number,
	lastPoint: Point?,
	toolId: string,
	basicRadius: number,
	completedMasks: { string },
	touchUpBase: string?,
	sizes: { Size },
	preparationRequired: number,
	prepared: { [number]: boolean },
	prepTarget: number?,
	prepStartedAt: number,
	coverState: ("Pickup" | "Cover" | "Covered")?,
	primerState: PrimerState?,
	primerTarget: string?,
	primerMask: string?,
	secondCoatState: SecondCoatState?,
	firstCoatMask: string?,
}
export type Colors = { primary: string, secondary: string? }
export type Finish = { columns: number, rows: number, masks: { string } }
local Painting = {}
local function finite(n: unknown): boolean
	return type(n) == "number" and n == n and math.abs(n) < math.huge
end
local function settings(raw: unknown, colors: Colors?): ConfigData
	assert(type(raw) == "table", "Painting configuration required")
	local values = raw :: { [string]: unknown }
	local function number(key: string, low: number, high: number): number
		local value = values[key]
		assert(
			finite(value) and (value :: number) >= low and (value :: number) <= high,
			"Invalid paint setting: " .. key
		)
		return value :: number
	end
	local color = if colors then colors.primary else values.colorId
	local secondary = if colors then colors.secondary else values.secondaryColorId
	assert(
		secondary == nil
			or (
				type(secondary) == "string"
				and #secondary > 0
				and #secondary <= 32
				and secondary ~= color
			),
		"Invalid second paint color"
	)
	assert(type(color) == "string" and #color > 0 and #color <= 32, "Invalid paint color")
	local config: ConfigData = {
		columns = number("columns", 1, 64),
		rows = number("rows", 1, 64),
		threshold = number("threshold", 0.1, 1),
		minSeconds = number("minSeconds", 1, 600),
		maxPoints = number("maxPoints", 1, 64),
		packetInterval = number("packetInterval", 0.02, 1),
		maxSegment = number("maxSegment", 0.01, 1),
		rollerRadius = number("rollerRadius", 0.1, 2),
		wideRollerRadius = number("wideRollerRadius", 0.1, 1.5),
		proRollerRadius = if values.proRollerRadius ~= nil
			then number("proRollerRadius", 0.1, 2)
			else nil,
		wideRollerXP = number("wideRollerXP", 0, 1000000000),
		areaPerSecond = number("areaPerSecond", 1, 128),
		areaBurst = number("areaBurst", 1, 4096),
		colorId = color,
		secondaryColorId = if type(secondary) == "string" then secondary else nil,
	}
	assert(
		config.columns % 1 == 0 and config.rows % 1 == 0 and config.maxPoints % 1 == 0,
		"Integer paint dimensions required"
	)
	return config
end
function Painting.new(
	jobId: string,
	workId: string,
	now: number,
	rawConfig: unknown,
	colors: Colors?,
	geometry: { Size }?,
	needsCleaning: boolean?,
	coverFurniture: boolean?,
	primerTarget: string?,
	secondCoatEnabled: boolean?
): State
	assert(finite(now), "Valid clock required")
	local Config = settings(rawConfig, colors)
	local total = if Config.secondaryColorId then 2 else 1
	assert(
		not secondCoatEnabled or (total == 2 and primerTarget == nil),
		"Invalid two-coat configuration"
	)
	if primerTarget ~= nil then
		assert(
			type(primerTarget) == "string"
				and #primerTarget == Config.columns * Config.rows
				and primerTarget:match("^[01]+$")
				and primerTarget:find("1", 1, true),
			"Invalid primer target"
		)
	end
	assert(geometry == nil or #geometry == total, "Paint size count must match surfaces")
	local sizes: { Size } = {}
	for i = 1, total do
		local size = if geometry
			then geometry[i]
			else { width = Config.columns, height = Config.rows }
		assert(
			finite(size.width)
				and finite(size.height)
				and size.width >= 1
				and size.width <= 64
				and size.height >= 1
				and size.height <= 64,
			"Invalid paint surface size"
		)
		table.insert(sizes, { width = size.width, height = size.height })
	end
	return {
		config = table.clone(Config),
		jobId = jobId,
		workId = workId,
		phase = "Inspect",
		cells = {},
		count = 0,
		seq = 0,
		lastAt = now,
		startedAt = now,
		tokens = Config.areaBurst,
		lastPoint = nil,
		toolId = "basic",
		basicRadius = Config.rollerRadius,
		completedMasks = {},
		sizes = sizes,
		preparationRequired = if needsCleaning then 3 else 0,
		prepared = {},
		prepTarget = nil,
		prepStartedAt = now,
		coverState = if coverFurniture == true then "Pickup" else nil,
		primerState = if primerTarget then "Pending" else nil,
		primerTarget = primerTarget,
		secondCoatState = if secondCoatEnabled then "Pending" else nil,
	}
end
function Painting.preparedCount(s: State): number
	local count = 0
	for i = 1, s.preparationRequired do
		if s.prepared[i] then
			count += 1
		end
	end
	return count
end
function Painting.coverStage(s: State): CoverStage?
	if s.coverState == "Pickup" and Painting.preparedCount(s) < s.preparationRequired then
		return "Scrape"
	end
	return s.coverState
end
function Painting.takeCloth(s: State, now: number, eligible: boolean): boolean
	if
		not eligible
		or s.phase ~= "Prepare"
		or Painting.coverStage(s) ~= "Pickup"
		or not finite(now)
		or now < s.lastAt
	then
		return false
	end
	s.coverState, s.lastAt = "Cover", now
	return true
end
function Painting.coverFurniture(s: State, now: number, eligible: boolean): boolean
	if
		not eligible
		or s.phase ~= "Prepare"
		or s.coverState ~= "Cover"
		or Painting.preparedCount(s) ~= s.preparationRequired
		or not finite(now)
		or now < s.lastAt
	then
		return false
	end
	s.coverState, s.lastAt = "Covered", now
	return true
end
local function prepared(s: State): boolean
	return Painting.preparedCount(s) == s.preparationRequired
		and (s.coverState == nil or s.coverState == "Covered")
end
local function primed(s: State): boolean
	return s.primerState == nil or s.primerState == "Verified"
end
local function newPass(s: State, workId: string, now: number): ()
	s.workId, s.cells, s.count, s.seq, s.lastPoint = workId, {}, 0, 0, nil
	s.toolId, s.config.rollerRadius, s.touchUpBase = "basic", s.basicRadius, nil
	s.startedAt, s.lastAt, s.tokens = 0, now, s.config.areaBurst
end
local function validNewPass(s: State, workId: string, now: number): boolean
	return workId ~= s.workId and #workId > 0 and #workId <= 80 and finite(now) and now >= s.lastAt
end
function Painting.beginPrimer(s: State, workId: string, now: number, eligible: boolean): boolean
	if
		not eligible
		or s.phase ~= "Prepare"
		or s.primerState ~= "Pending"
		or Painting.surface(s) ~= 1
		or not prepared(s)
		or not validNewPass(s, workId, now)
	then
		return false
	end
	newPass(s, workId, now)
	s.phase, s.primerState = "Painting", "Active"
	s.startedAt = now
	return true
end
function Painting.primerProgress(
	s: State
): { targetMask: string, targetCount: number, covered: number }?
	local mask = s.primerTarget
	if s.phase ~= "Painting" or s.primerState ~= "Active" or not mask then
		return nil
	end
	local count, covered = 0, 0
	for i = 1, #mask do
		if mask:sub(i, i) == "1" then
			count += 1
			if s.cells[i] then
				covered += 1
			end
		end
	end
	return { targetMask = mask, targetCount = count, covered = covered }
end
function Painting.primerReviewError(s: State, now: number): string?
	local progress = Painting.primerProgress(s)
	if
		not progress
		or not finite(now)
		or now < s.lastAt
		or Painting.surface(s) ~= 1
		or not prepared(s)
	then
		return "Retry"
	end
	return if progress.targetCount > 0 and progress.covered == progress.targetCount
		then nil
		else "Coverage"
end
function Painting.verifyPrimer(s: State, workId: string, now: number, eligible: boolean): boolean
	if
		not eligible
		or not validNewPass(s, workId, now)
		or Painting.primerReviewError(s, now) ~= nil
	then
		return false
	end
	s.primerMask = Painting.mask(s)
	newPass(s, workId, now)
	s.primerState, s.phase = "Verified", "ChooseMaterial"
	return true
end
-- Only wall two of a configured ordinary job has a separate first finish coat.
function Painting.coatPass(s: State): CoatPass?
	if s.phase ~= "Painting" or Painting.surface(s) ~= 2 then
		return nil
	end
	return if s.secondCoatState == "First"
		then "Coat1"
		elseif s.secondCoatState == "Second" then "Coat2"
		else nil
end
function Painting.firstCoatReviewError(s: State, now: number): string?
	if
		Painting.coatPass(s) ~= "Coat1"
		or not finite(now)
		or now < s.lastAt
		or Painting.total(s) ~= 2
		or not prepared(s)
		or not primed(s)
	then
		return "Retry"
	end
	local mask = Painting.mask(s)
	local total = s.config.columns * s.config.rows
	return if s.count == total and mask == string.rep("1", total) then nil else "Coverage"
end
function Painting.verifyFirstCoat(s: State, workId: string, now: number, eligible: boolean): boolean
	if
		not eligible
		or not validNewPass(s, workId, now)
		or Painting.firstCoatReviewError(s, now) ~= nil
	then
		return false
	end
	local selectedTool, selectedRadius = s.toolId, s.config.rollerRadius
	s.firstCoatMask = Painting.mask(s)
	newPass(s, workId, now)
	s.toolId, s.config.rollerRadius = selectedTool, selectedRadius
	s.secondCoatState, s.phase, s.startedAt = "Second", "Painting", now
	return true
end
local function finalCoatAllowed(s: State): boolean
	return Painting.surface(s) ~= 2
		or s.secondCoatState == nil
		or (s.secondCoatState == "Second" and s.firstCoatMask == string.rep(
			"1",
			s.config.columns * s.config.rows
		))
		or s.secondCoatState == "Checked"
end
function Painting.beginPreparation(s: State, index: number, now: number, eligible: boolean): boolean
	if
		not eligible
		or s.phase ~= "Prepare"
		or not finite(index)
		or index % 1 ~= 0
		or index < 1
		or index > s.preparationRequired
		or s.prepared[index]
		or not finite(now)
		or now < s.lastAt
	then
		return false
	end
	s.prepTarget, s.prepStartedAt, s.lastAt = index, now, now
	return true
end
function Painting.finishPreparation(
	s: State,
	index: number,
	now: number,
	eligible: boolean
): boolean
	if
		not eligible
		or s.phase ~= "Prepare"
		or s.prepTarget ~= index
		or s.prepared[index]
		or not finite(now)
		or now < s.lastAt
		or now - s.prepStartedAt < 0.6
		or now - s.prepStartedAt > 4
	then
		return false
	end
	s.prepared[index], s.prepTarget, s.lastAt = true, nil, now
	return true
end
function Painting.surface(s: State): number
	return #s.completedMasks + 1
end
function Painting.total(s: State): number
	return if s.config.secondaryColorId then 2 else 1
end
function Painting.allReady(s: State): boolean
	if
		s.phase ~= "Ready"
		or Painting.surface(s) ~= Painting.total(s)
		or not prepared(s)
		or not primed(s)
		or (s.secondCoatState ~= nil and s.secondCoatState ~= "Checked")
	then
		return false
	end
	for _, mask in s.completedMasks do
		if #mask ~= s.config.columns * s.config.rows or not string.match(mask, "^[01]+$") then
			return false
		end
		local _, count = string.gsub(mask, "1", "")
		if count / (s.config.columns * s.config.rows) < s.config.threshold then
			return false
		end
	end
	return true
end
function Painting.nextSurface(s: State, workId: string, now: number): boolean
	local second = s.config.secondaryColorId
	if
		s.phase ~= "Ready"
		or (s.coverState ~= nil and not prepared(s))
		or not primed(s)
		or Painting.surface(s) ~= 1
		or second == nil
		or workId == s.workId
		or #workId == 0
		or #workId > 80
		or not finite(now)
		or now < s.lastAt
	then
		return false
	end
	table.insert(s.completedMasks, Painting.mask(s))
	s.workId, s.phase, s.config.colorId = workId, "ChooseMaterial", second
	s.cells, s.count, s.seq, s.lastPoint = {}, 0, 0, nil
	s.startedAt, s.lastAt, s.tokens = 0, now, s.config.areaBurst
	s.toolId, s.config.rollerRadius = "basic", s.basicRadius
	s.touchUpBase = nil
	return true
end
function Painting.tool(s: State, id: string, experience: number, proAccess: boolean?): boolean
	if
		s.phase ~= "ChooseMaterial"
		or not finite(experience)
		or experience < 0
		or experience % 1 ~= 0
		or (id ~= "basic" and id ~= "wide" and id ~= "pro")
	then
		return false
	end
	local proRadius = s.config.proRollerRadius
	if
		(id == "wide" and experience < s.config.wideRollerXP)
		or (id == "pro" and not (proAccess and proRadius))
	then
		return false
	end
	s.toolId = id
	s.config.rollerRadius = if id == "wide"
		then s.config.wideRollerRadius
		elseif id == "pro" and proRadius then proRadius
		else s.basicRadius
	return true
end
function Painting.reviewError(s: State, now: number): string?
	if s.phase ~= "Painting" or not finite(now) or now < s.lastAt then
		return "Retry"
	end
	if (s.coverState and not prepared(s)) or not primed(s) or not finalCoatAllowed(s) then
		return "Preparation"
	end
	if s.count / (s.config.columns * s.config.rows) < s.config.threshold then
		return "Coverage"
	end
	return if s.touchUpBase == nil and now - s.startedAt < s.config.minSeconds
		then "Drying"
		else nil
end
function Painting.step(
	s: State,
	action: string,
	material: string?,
	now: number,
	eligible: boolean
): boolean
	local Config = s.config
	if not eligible or not finite(now) or now < s.lastAt then
		return false
	end
	if action == "inspect" and s.phase == "Inspect" then
		s.phase = "Prepare"
	elseif action == "prepare" and s.phase == "Prepare" and prepared(s) and primed(s) then
		s.phase = "ChooseMaterial"
	elseif
		action == "choose"
		and s.phase == "ChooseMaterial"
		and material == Config.colorId
		and primed(s)
	then
		s.phase, s.startedAt, s.lastAt = "Painting", now, now
		if Painting.surface(s) == 2 and s.secondCoatState == "Pending" then
			s.secondCoatState = "First"
		end
	elseif action == "review" and Painting.reviewError(s, now) == nil then
		s.phase = "Ready"
	else
		return false
	end
	return true
end
local function points(Config: ConfigData, raw: unknown): { Point }?
	if type(raw) ~= "table" then
		return nil
	end
	local entries = raw :: { [number]: unknown }
	local result: { Point } = {}
	local count = 0
	for key, value in next, entries do
		count += 1
		if
			count > Config.maxPoints
			or type(key) ~= "number"
			or key % 1 ~= 0
			or key < 1
			or key > Config.maxPoints
			or type(value) ~= "table"
		then
			return nil
		end
		local p = value :: { [string]: unknown }
		local fields = 0
		for field in next, p do
			if field ~= "u" and field ~= "v" then
				return nil
			end
			fields += 1
		end
		if fields ~= 2 or not finite(p.u) or not finite(p.v) then
			return nil
		end
		local u, v = p.u :: number, p.v :: number
		if u < 0 or u > 1 or v < 0 or v > 1 then
			return nil
		end
		result[key] = { u = u, v = v }
	end
	if count < 1 then
		return nil
	end
	for i = 1, count do
		if result[i] == nil then
			return nil
		end
	end
	return result
end
local function mark(Config: ConfigData, size: Size, cells: { [number]: boolean }, p: Point): ()
	local x, y = p.u * Config.columns, p.v * Config.rows
	local cx, cy =
		math.min(math.floor(x), Config.columns - 1), math.min(math.floor(y), Config.rows - 1)
	cells[cy * Config.columns + cx + 1] = true
	local cellWidth, cellHeight = size.width / Config.columns, size.height / Config.rows
	local rx, ry =
		math.ceil(Config.rollerRadius / cellWidth), math.ceil(Config.rollerRadius / cellHeight)
	for row = math.max(0, cy - ry), math.min(Config.rows - 1, cy + ry) do
		for col = math.max(0, cx - rx), math.min(Config.columns - 1, cx + rx) do
			if
				((col + 0.5 - x) * cellWidth) ^ 2 + ((row + 0.5 - y) * cellHeight) ^ 2
				<= Config.rollerRadius ^ 2
			then
				cells[row * Config.columns + col + 1] = true
			end
		end
	end
end
function Painting.batch(
	s: State,
	sequence: number,
	raw: unknown,
	starts: boolean,
	now: number,
	eligible: boolean
): boolean
	local Config = s.config
	if
		not eligible
		or s.phase ~= "Painting"
		or not finite(now)
		or now - s.lastAt < Config.packetInterval
		or not finite(sequence)
		or sequence % 1 ~= 0
		or sequence ~= s.seq + 1
		or sequence > 1000000000
	then
		return false
	end
	local size = s.sizes[Painting.surface(s)]
	local path = points(Config, raw)
	if path == nil then
		return false
	end
	local previous = if starts then nil else s.lastPoint
	local cells = table.clone(s.cells)
	for _, p in path do
		if previous ~= nil then
			local du, dv = p.u - previous.u, p.v - previous.v
			local distance = math.sqrt(du * du + dv * dv)
			if distance > Config.maxSegment then
				return false
			end
			local from = previous
			local steps = math.max(1, math.ceil(distance / 0.02))
			for i = 1, steps do
				mark(
					Config,
					size,
					cells,
					{ u = from.u + du * i / steps, v = from.v + dv * i / steps }
				)
			end
		else
			mark(Config, size, cells, p)
		end
		previous = p
	end
	local count = 0
	for _ in cells do
		count += 1
	end
	local tokens = math.min(Config.areaBurst, s.tokens + (now - s.lastAt) * Config.areaPerSecond)
	if count - s.count > tokens then
		return false
	end
	s.tokens, s.cells, s.count, s.seq, s.lastAt, s.lastPoint =
		tokens - (count - s.count), cells, count, sequence, now, previous
	return true
end
function Painting.mask(s: State): string
	local Config = s.config
	local result = {}
	for i = 1, Config.columns * Config.rows do
		result[i] = if s.cells[i] then "1" else "0"
	end
	return table.concat(result)
end
function Painting.validCheckpoint(s: State, saved: Finish): boolean
	if
		saved.columns ~= s.config.columns
		or saved.rows ~= s.config.rows
		or #saved.masks < 1
		or #saved.masks > Painting.total(s)
	then
		return false
	end
	local total = saved.columns * saved.rows
	for _, mask in saved.masks do
		if #mask ~= total or not string.match(mask, "^[01]+$") then
			return false
		end
		local _, count = string.gsub(mask, "1", "")
		if count / total < s.config.threshold then
			return false
		end
	end
	return true
end
function Painting.canTouchUp(s: State, saved: Finish?): boolean
	return s.phase == "Ready"
		and s.count < s.config.columns * s.config.rows
		and prepared(s)
		and primed(s)
		and (Painting.surface(s) ~= 2 or s.secondCoatState == nil or s.secondCoatState == "Checked")
		and saved ~= nil
		and #saved.masks == Painting.surface(s)
		and Painting.validCheckpoint(s, saved)
		and saved.masks[#saved.masks] == Painting.mask(s)
end
function Painting.touchUp(s: State, saved: Finish?, workId: string, now: number): boolean
	if
		workId == s.workId
		or #workId == 0
		or #workId > 80
		or not finite(now)
		or now < s.lastAt
		or not Painting.canTouchUp(s, saved)
	then
		return false
	end
	assert(saved, "Missing checked wall")
	s.touchUpBase = saved.masks[#saved.masks]
	s.tokens = math.min(s.config.areaBurst, s.tokens + (now - s.lastAt) * s.config.areaPerSecond)
	s.workId, s.phase, s.seq, s.lastAt, s.lastPoint = workId, "Painting", 0, now, nil
	return true
end
local function checkedMasks(s: State): Finish?
	local masks = table.clone(s.completedMasks)
	table.insert(masks, Painting.mask(s))
	local saved = { columns = s.config.columns, rows = s.config.rows, masks = masks }
	return if Painting.validCheckpoint(s, saved) then saved else nil
end
function Painting.finish(s: State): Finish?
	return if Painting.allReady(s) then checkedMasks(s) else nil
end
function Painting.checkpoint(s: State, now: number): Finish?
	if Painting.reviewError(s, now) ~= nil or not prepared(s) then
		return nil
	end
	return checkedMasks(s)
end
function Painting.restore(s: State, saved: Finish): boolean
	if
		(s.phase ~= "Inspect" and (s.phase ~= "Painting" or Painting.surface(s) ~= #saved.masks))
		or not Painting.validCheckpoint(s, saved)
	then
		return false
	end
	local masks = table.clone(saved.masks)
	local current = table.remove(masks)
	assert(current, "Checked surface missing")
	if #masks == 1 and s.config.secondaryColorId then
		s.config.colorId = s.config.secondaryColorId
	end
	s.cells, s.count, s.lastPoint = {}, 0, nil
	for i = 1, #current do
		if current:sub(i, i) == "1" then
			s.cells[i] = true
			s.count += 1
		end
	end
	s.completedMasks, s.phase, s.prepTarget = masks, "Ready", nil
	s.touchUpBase = nil
	for i = 1, s.preparationRequired do
		s.prepared[i] = true
	end
	if s.coverState then
		s.coverState = "Covered"
	end
	if s.primerState then
		s.primerState, s.primerMask = "Verified", nil
	end
	if s.secondCoatState then
		s.secondCoatState = if #saved.masks == 2 then "Checked" else "Pending"
		s.firstCoatMask = nil
	end
	return true
end
return Painting
