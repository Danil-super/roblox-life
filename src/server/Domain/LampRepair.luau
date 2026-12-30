--!strict
export type Stage =
	"Offer"
	| "Inspect"
	| "Diagnose"
	| "Replace"
	| "Low"
	| "High"
	| "Submit"
	| "Paid"
export type Work = { stage: Stage, emitter: boolean }

local Lamp = {}
local actions: { [string]: string } = {
	Offer = "lampAccept",
	Inspect = "lampInspect",
	Diagnose = "lampDiagnose",
	Replace = "lampReplace",
	Low = "lampLow",
	High = "lampHigh",
	Submit = "lampSubmit",
	Paid = "lampAccept",
}
Lamp.actions = table.freeze(actions)
function Lamp.new(sequence: number): Work
	return { stage = "Offer", emitter = sequence % 2 == 1 }
end

function Lamp.advance(work: Work, action: string): string?
	local stage = work.stage
	if stage == "Diagnose" then
		if action == (if work.emitter then "lampTraceEmitter" else "lampTraceControl") then
			work.stage = "Replace"
		else
			return "lampWrongSignal"
		end
	elseif stage == "Replace" then
		if action == (if work.emitter then "lampFitEmitter" else "lampFitControl") then
			work.stage = "Low"
		else
			return "lampWrongPart"
		end
	elseif action == actions[stage] then
		if stage == "Offer" then
			work.stage = "Inspect"
		elseif stage == "Inspect" then
			work.stage = "Diagnose"
		elseif stage == "Low" then
			work.stage = "High"
		elseif stage == "High" then
			work.stage = "Submit"
		end
	end
	return nil
end
return table.freeze(Lamp)
