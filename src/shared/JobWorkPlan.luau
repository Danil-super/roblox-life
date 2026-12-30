--!strict
local Types = require("./JobTypes")
local Config = require("./PaintConfig")
local PrimerZones = require("./PrimerZones")
local Coats = require("./FinishCoats")
local View = require("./PaintView")
local Plan = {}
export type Status = "Done" | "Current" | "Next"
export type Progress = {
	current: number,
	states: { Status },
	surfaceIndex: number,
	surfaceTotal: number,
	noteKey: string,
	percent: number?,
	preparationPending: boolean,
}
local phases: { [string]: number? } =
	{ Inspect = 1, Prepare = 2, ChooseMaterial = 3, Painting = 4, SurfaceReady = 0, Ready = 5 }
local notes = {
	Inspect = "meetClientHint",
	Prepare = "prepareHint",
	ChooseMaterial = "colorHint",
	Painting = "workPlanPaintHint",
	SurfaceReady = "workPlanNextHint",
	Ready = "handoverClientHint",
}
function Plan.evaluate(s: Types.Snapshot?, ready: boolean): Progress?
	if not s or not ready or not s.available or s.jobId == "" or s.workId == "" then
		return nil
	end
	local priming = s.phase == "Painting" and s.paintPass == "Primer"
	local coating = Coats.needsValidPass(s)
	local coatValid = not coating or Coats.validSnapshot(s)
	local primer = if priming
		then PrimerZones.project(
			Config.columns,
			Config.rows,
			s.mask,
			s.primerTargetMask,
			s.primerTargetCount,
			s.primerCovered
		)
		else nil
	local current = if priming then 2 else phases[s.phase]
	if current == nil then
		return nil
	end
	local index, total = s.surfaceIndex or 1, s.surfaceTotal or 1
	if
		(total ~= 1 and total ~= 2)
		or index % 1 ~= 0
		or index < 1
		or index > total
		or (priming and (index ~= 1 or total ~= 2))
		or (coating and not Coats.validLocation(s))
	then
		return nil
	end
	if
		(s.phase == "Ready" and index ~= total) or (s.phase == "SurfaceReady" and index >= total)
	then
		return nil
	end
	local states: { Status } = {}
	for step = 1, 5 do
		states[step] = if step < (if current == 0 then 5 else current)
			then "Done"
			elseif step == current then "Current"
			else "Next"
	end
	local coverage = if primer
		then View.progress(primer.covered, primer.count, 1)
		else View.progress(
			s.count,
			Config.columns * Config.rows,
			if s.paintPass == "Coat1" then 1 else Config.threshold
		)
	local clearing = s.phase == "Prepare" and (s.preparedCount or 0) < (s.preparationRequired or 0)
	local taking = s.phase == "Prepare" and s.coverStage == "Pickup"
	local covering = s.phase == "Prepare" and s.coverStage == "Cover"
	local preparing = clearing or taking or covering
	return {
		preparationPending = preparing,
		current = current,
		states = states,
		surfaceIndex = index,
		surfaceTotal = total,
		noteKey = if priming
			then (if not primer
				then "primerWaiting"
				elseif coverage.covered then "primerReviewHint"
				else "primerHint")
			elseif not coatValid then "coatWaiting"
			elseif s.paintPass == "Coat1" then (if coverage.covered
				then "coatOneReviewHint"
				else "coatOneHint")
			elseif s.paintPass == "Coat2" then (if coverage.covered
				then "workPlanReviewHint"
				else "coatTwoHint")
			elseif clearing then "scrapePlanHint"
			elseif (taking or covering) and s.coverTargetReady ~= true then "coverUnavailableHint"
			elseif taking then "coverPickupHint"
			elseif covering then "coverApplyHint"
			elseif s.phase == "Painting" and coverage.covered then "workPlanReviewHint"
			else notes[s.phase],
		percent = if priming
			then (if primer then coverage.percent else nil)
			elseif s.phase == "Painting" and coatValid then coverage.percent
			else nil,
	}
end
return table.freeze(Plan)
