--!strict
local Assembly = {}
export type State = { step: number, mistakes: number }
-- Four legs, each picked, fitted into its socket and fastened.
function Assembly.action(step: number): (string, string?)
	if step == 0 or step == 17 then
		return "kitAccept", nil
	end
	if step == 1 then
		return "kitUnpack", nil
	end
	if step == 2 then
		return "kitPlan", nil
	end
	if step >= 3 and step <= 14 then
		local phase = (step - 3) % 3
		if phase == 0 then
			return "kitLeg", "kitOffcut"
		end
		if phase == 1 then
			return "kitFit", nil
		end
		return "kitHex", "kitHammer"
	end
	if step == 15 then
		return "kitCheck", nil
	end
	if step == 16 then
		return "kitHandover", nil
	end
	error("Invalid stool assembly step")
end
function Assembly.advance(work: State, action: string): boolean
	local expected, wrong = Assembly.action(work.step)
	if wrong and action == wrong then
		work.mistakes = math.min(work.mistakes + 1, 999)
		return true
	end
	if action ~= expected or action == "kitHandover" then
		return false
	end
	if action == "kitAccept" then
		work.step, work.mistakes = 1, 0
	else
		work.step += 1
	end
	return true
end
return table.freeze(Assembly)
