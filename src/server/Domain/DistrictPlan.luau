--!strict
export type Step = { id: string, needs: string, after: { string } }
export type Assets = { [string]: boolean }
local Plan = {}

function Plan.seed(userId: number, sequence: number): number
	local prime = 2147483647
	return ((userId % prime) * 48271 + sequence * 65537) % prime
end

function Plan.chain(ids: { string }, assets: { string }): { Step }
	local steps = {}
	for index, id in ids do
		steps[index] = {
			id = id,
			needs = assets[index],
			after = if index == 1 then {} else { ids[index - 1] },
		}
	end
	return steps
end

function Plan.valid(steps: { Step }, assets: Assets): boolean
	local graph: { [string]: Step } = {}
	for _, step in steps do
		if graph[step.id] or not assets[step.needs] then
			return false
		end
		graph[step.id] = step
	end
	local state: { [string]: boolean } = {}
	local count = 0
	local function visit(id: string): boolean
		if state[id] ~= nil then
			return state[id]
		end
		local step = graph[id]
		if not step then
			return false
		end
		state[id] = false
		for _, dependency in step.after do
			if not visit(dependency) then
				return false
			end
		end
		state[id] = true
		count += 1
		return true
	end
	return visit("Handover") and count == #steps
end

return table.freeze(Plan)
