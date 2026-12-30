--!strict
local Plan = require("./DistrictPlan")
local Assembly = {}
export type Kit = "stool" | "shelf" | "cabinet"
export type State = { step: number, mistakes: number, kit: Kit? }
local offers: { [string]: Kit } =
	{ kitAccept = "stool", shelfAccept = "shelf", cabinetAccept = "cabinet" }
Assembly.offers = table.freeze(offers)
-- The drawer must run both ways before it can be handed over.
local cabinetSteps = {
	"kitUnpack",
	"cabinetPlan",
	"cabinetSides",
	"cabinetCase",
	"kitHex",
	"cabinetRails",
	"cabinetAlign",
	"kitHex",
	"cabinetTray",
	"cabinetInsert",
	"cabinetHandle",
	"cabinetOpen",
	"cabinetClose",
	"cabinetHandover",
}
function Assembly.checkStep(kit: Kit?): number
	return if kit == "cabinet" then #cabinetSteps - 1 elseif kit == "shelf" then 12 else 15
end
-- Four legs, each picked, fitted into its socket and fastened.
function Assembly.action(step: number, kit: Kit?): (string, string?)
	local check = Assembly.checkStep(kit)
	if step == 0 or step == check + 2 then
		return "kitAccept", nil
	end
	if kit == "cabinet" then
		local action = cabinetSteps[step]
		assert(action, "Invalid cabinet assembly step")
		return action,
			if step == 6
				then "cabinetReversed"
				elseif action == "kitHex" then "kitHammer"
				elseif step == 3 or step == 9 then "kitOffcut"
				else nil
	end
	if step == 1 then
		return "kitUnpack", nil
	end
	if step == 2 then
		return if kit == "shelf" then "shelfPlan" else "kitPlan", nil
	end
	if kit == "shelf" and step >= 3 and step < check then
		local phase = (step - 3) % 3
		if phase == 0 then
			return if step == 3 then "shelfLeft" elseif step == 6 then "shelfRight" else "shelfPlank",
				"kitOffcut"
		end
		if phase == 1 then
			return if step == 10 then "shelfSlide" else "shelfSeat", nil
		end
		return "kitHex", "kitHammer"
	end
	if step >= 3 and step < check then
		local phase = (step - 3) % 3
		if phase == 0 then
			return "kitLeg", "kitOffcut"
		end
		if phase == 1 then
			return "kitFit", nil
		end
		return "kitHex", "kitHammer"
	end
	if step == check then
		return if kit == "shelf" then "shelfTest" else "kitCheck", nil
	end
	if step == check + 1 then
		return if kit == "shelf" then "shelfHandover" else "kitHandover", nil
	end
	error("Invalid assembly step")
end

local function makePlan(kit: Kit): { Plan.Step }
	local actions, assets = {}, {}
	for step = 1, Assembly.checkStep(kit) do
		local action = Assembly.action(step, kit)
		actions[step] = action .. step
		assets[step] = if action == "kitHex" then "Tool" else kit
	end
	table.insert(actions, "Handover")
	table.insert(assets, "Desk")
	return Plan.chain(actions, assets)
end
local plans: { [Kit]: { Plan.Step } } =
	{ stool = makePlan("stool"), shelf = makePlan("shelf"), cabinet = makePlan("cabinet") }

function Assembly.commission(userId: number, sequence: number): Kit
	local slot = Plan.seed(userId, sequence) % 3
	return if slot == 0 then "stool" elseif slot == 1 then "shelf" else "cabinet"
end

function Assembly.valid(kit: Kit, assets: Plan.Assets): boolean
	return Plan.valid(plans[kit], assets)
end
function Assembly.canPress(work: State): boolean
	return work.step >= 3
		and work.step < Assembly.checkStep(work.kit)
		and Assembly.action(work.step + 1, work.kit) == "kitHex"
end
function Assembly.press(work: State, unlocked: boolean): boolean
	if not unlocked or not Assembly.canPress(work) then
		return false
	end
	work.step += 2
	return true
end
function Assembly.advance(work: State, action: string): boolean
	local expected, wrong = Assembly.action(work.step, work.kit)
	if expected == "kitAccept" and offers[action] then
		work.kit = offers[action]
		work.step, work.mistakes = 1, 0
		return true
	end
	if wrong and action == wrong then
		work.mistakes = math.min(work.mistakes + 1, 999)
		return true
	end
	if action ~= expected or work.step == Assembly.checkStep(work.kit) + 1 then
		return false
	end
	work.step += 1
	return true
end
return table.freeze(Assembly)
