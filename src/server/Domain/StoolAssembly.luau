--!strict
local Assembly = {}
export type Kit = "stool" | "shelf"
export type State = { step: number, mistakes: number, kit: Kit? }
function Assembly.checkStep(kit: Kit?): number
	return if kit == "shelf" then 12 else 15
end
-- Four legs, each picked, fitted into its socket and fastened.
function Assembly.action(step: number, kit: Kit?): (string, string?)
	local check = Assembly.checkStep(kit)
	if step == 0 or step == check + 2 then
		return "kitAccept", "shelfAccept"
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
function Assembly.advance(work: State, action: string): boolean
	local expected, wrong = Assembly.action(work.step, work.kit)
	if expected == "kitAccept" and (action == expected or action == "shelfAccept") then
		work.kit = if action == "shelfAccept" then "shelf" else "stool"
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
