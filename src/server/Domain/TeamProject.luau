--!strict
local Assembly = require("./StoolAssembly")
local Lamp = require("./LampRepair")
local Plan = require("./DistrictPlan")
export type Phase = "Lobby" | "Work" | "Paused" | "Completed" | "Expired"
export type Station = "Assembly" | "Lamp"
export type Member = { userId: number, ticket: string, units: number }
export type Track = { step: number, worker: number? }
export type Project = {
	version: number,
	origin: string,
	expires: number,
	phase: Phase,
	leader: number?,
	members: { Member },
	template: string?,
	seed: number?,
	assembly: Track,
	lamp: Track,
}
local Team = {}
Team.template = "reading-workshop-v1"
Team.lifetime = 1800
Team.capacity = 4
Team.assemblyEnd = Assembly.checkStep("stool") + 1
local lampStages: { Lamp.Stage } = { "Inspect", "Diagnose", "Replace", "Low", "High", "Submit" }
Team.lampEnd = #lampStages
Team.dollarsPerUnit = 12
Team.xpPerUnit = 2
Team.units = Team.assemblyEnd + Team.lampEnd - 2

local graph: { Plan.Step } = {
	{ id = "Assembly", needs = "Bench", after = {} },
	{ id = "Lamp", needs = "Lamp", after = {} },
	{ id = "Handover", needs = "Desk", after = { "Assembly", "Lamp" } },
}
assert(Plan.valid(graph, { Bench = true, Lamp = true, Desk = true }), "Invalid team contract plan")

local function integer(value: unknown, min: number, max: number): boolean
	return type(value) == "number" and value >= min and value <= max and value % 1 == 0
end
function Team.key(value: unknown): boolean
	return type(value) == "string" and #value == 32 and string.match(value, "^[a-f0-9]+$") ~= nil
end

function Team.member(project: Project, userId: number): Member?
	for _, member in project.members do
		if member.userId == userId then
			return member
		end
	end
	return nil
end

function Team.new(origin: string, userId: number, ticket: string, now: number): Project
	assert(Team.key(origin) and Team.key(ticket), "Team keys must be generated on the server")
	assert(integer(userId, 1, 9007199254740991), "Invalid team owner")
	return {
		version = 1,
		origin = origin,
		expires = now + Team.lifetime,
		phase = "Lobby",
		leader = userId,
		members = { { userId = userId, ticket = ticket, units = 0 } },
		assembly = { step = 1 },
		lamp = { step = 1 },
	}
end

function Team.join(project: Project, userId: number, ticket: string): boolean
	if
		project.template ~= nil
		or (project.phase ~= "Lobby" and project.phase ~= "Paused")
		or #project.members >= Team.capacity
		or Team.member(project, userId)
		or not integer(userId, 1, 9007199254740991)
		or not Team.key(ticket)
	then
		return false
	end
	table.insert(project.members, { userId = userId, ticket = ticket, units = 0 })
	return true
end

function Team.leaveLobby(project: Project, userId: number): boolean
	if project.phase ~= "Lobby" then
		return false
	end
	for index, member in project.members do
		if member.userId == userId then
			if #project.members == 1 then
				project.phase, project.leader = "Expired", nil
			else
				table.remove(project.members, index)
				if project.leader == userId then
					project.leader = project.members[1].userId
				end
			end
			return true
		end
	end
	return false
end

function Team.presence(project: Project, online: { [number]: boolean }): boolean
	local phase = project.phase
	if phase == "Completed" or phase == "Expired" then
		return false
	end
	local nextLeader = project.leader
	if nextLeader == nil or not online[nextLeader] then
		nextLeader = nil
		for _, member in project.members do
			if online[member.userId] then
				nextLeader = member.userId
				break
			end
		end
	end
	local nextPhase: Phase = if nextLeader == nil
		then "Paused"
		elseif project.template then "Work"
		else "Lobby"
	local changed = phase ~= nextPhase or project.leader ~= nextLeader
	project.leader, project.phase = nextLeader, nextPhase
	for _, track in { project.assembly, project.lamp } do
		local worker = track.worker
		if worker ~= nil and not online[worker] then
			track.worker = nil
			changed = true
		end
	end
	return changed
end

function Team.start(project: Project, userId: number, template: string): boolean
	if project.phase ~= "Lobby" or project.leader ~= userId or template ~= Team.template then
		return false
	end
	project.phase, project.template = "Work", Team.template
	project.seed = Plan.seed(project.members[1].userId, #project.members + 1)
	return true
end

function Team.track(project: Project, station: Station): (Track, number)
	return if station == "Assembly" then project.assembly else project.lamp,
		if station == "Assembly" then Team.assemblyEnd else Team.lampEnd
end

function Team.claim(project: Project, userId: number, station: Station): boolean
	local track, finish = Team.track(project, station)
	if
		project.phase ~= "Work"
		or not Team.member(project, userId)
		or track.step >= finish
		or track.worker ~= nil
		or project.assembly.worker == userId
		or project.lamp.worker == userId
	then
		return false
	end
	track.worker = userId
	return true
end

function Team.release(project: Project, userId: number, station: Station): boolean
	local track = Team.track(project, station)
	if project.phase ~= "Work" or track.worker ~= userId then
		return false
	end
	track.worker = nil
	return true
end

local function lampState(project: Project): Lamp.Work
	local work = Lamp.new(project.seed or 0)
	work.stage = lampStages[project.lamp.step]
	return work
end

function Team.actions(project: Project, station: Station): (string?, string?)
	local track, finish = Team.track(project, station)
	if project.phase ~= "Work" or track.step >= finish then
		return nil, nil
	end
	if station == "Assembly" then
		return Assembly.action(track.step, "stool")
	end
	local work = lampState(project)
	if work.stage == "Diagnose" then
		return "lampTraceEmitter", "lampTraceControl"
	elseif work.stage == "Replace" then
		return "lampFitEmitter", "lampFitControl"
	end
	return Lamp.actions[work.stage], nil
end

function Team.advance(
	project: Project,
	userId: number,
	station: Station,
	expected: number,
	action: string
): boolean
	local member = Team.member(project, userId)
	local track, finish = Team.track(project, station)
	if
		project.phase ~= "Work"
		or not member
		or track.worker ~= userId
		or track.step ~= expected
		or track.step >= finish
	then
		return false
	end
	if station == "Assembly" then
		local work: Assembly.State = { step = track.step, kit = "stool", mistakes = 0 }
		if not Assembly.advance(work, action) or work.step ~= expected + 1 then
			return false
		end
	else
		local work = lampState(project)
		Lamp.advance(work, action)
		if work.stage ~= lampStages[expected + 1] then
			return false
		end
	end
	member.units += 1
	track.step += 1
	if track.step == finish then
		track.worker = nil
	end
	return true
end

function Team.ready(project: Project): boolean
	return project.assembly.step == Team.assemblyEnd and project.lamp.step == Team.lampEnd
end

function Team.finish(project: Project, userId: number): boolean
	if project.phase ~= "Work" or project.leader ~= userId or not Team.ready(project) then
		return false
	end
	project.phase = "Completed"
	return true
end

function Team.expire(project: Project, now: number): boolean
	if project.phase == "Completed" or project.phase == "Expired" or project.expires > now then
		return false
	end
	project.phase, project.leader = "Expired", nil
	project.assembly.worker, project.lamp.worker = nil, nil
	return true
end

function Team.payout(project: Project, userId: number, ticket: string): number?
	local member = Team.member(project, userId)
	if project.phase == "Completed" and member and member.ticket == ticket then
		return member.units
	end
	return nil
end

function Team.decode(raw: unknown): Project?
	if type(raw) ~= "table" then
		return nil
	end
	local saved = raw :: Project
	local phase = saved.phase
	local completed = phase == "Completed"
	if
		saved.version ~= 1
		or not Team.key(saved.origin)
		or not integer(saved.expires, 1, 9007199254740991)
		or (phase ~= "Lobby" and phase ~= "Work" and phase ~= "Paused" and phase ~= "Completed" and phase ~= "Expired")
		or type(saved.members) ~= "table"
		or #saved.members < 1
		or #saved.members > Team.capacity
		or (saved.template ~= nil and saved.template ~= Team.template)
		or ((phase == "Work" or phase == "Completed") and saved.template == nil)
		or (phase == "Lobby" and saved.template ~= nil)
		or ((phase == "Paused" or phase == "Expired") ~= (saved.leader == nil))
	then
		return nil
	end
	local members: { Member } = {}
	local ids, tickets = {}, {}
	local count, units = 0, 0
	for key, m in saved.members do
		if
			not integer(key, 1, #saved.members)
			or type(m) ~= "table"
			or not integer(m.userId, 1, 9007199254740991)
			or ids[m.userId]
			or not Team.key(m.ticket)
			or tickets[m.ticket]
			or not integer(m.units, 0, Team.units)
		then
			return nil
		end
		ids[m.userId], tickets[m.ticket] = true, true
		members[key] = { userId = m.userId, ticket = m.ticket, units = m.units }
		count += 1
		units += m.units
	end
	local leader = saved.leader
	local assembly, lamp = saved.assembly, saved.lamp
	if
		count ~= #saved.members
		or (leader ~= nil and not ids[leader])
		or type(assembly) ~= "table"
		or not integer(assembly.step, 1, Team.assemblyEnd)
		or type(lamp) ~= "table"
		or not integer(lamp.step, 1, Team.lampEnd)
		or (assembly.worker ~= nil and (not ids[assembly.worker] or phase ~= "Work" or assembly.step == Team.assemblyEnd))
		or (lamp.worker ~= nil and (not ids[lamp.worker] or phase ~= "Work" or lamp.step == Team.lampEnd or lamp.worker == assembly.worker))
		or units ~= assembly.step + lamp.step - 2
		or (saved.template == nil and (units ~= 0 or saved.seed ~= nil))
		or (saved.template ~= nil and saved.seed ~= Plan.seed(members[1].userId, #members + 1))
		or (completed and units ~= Team.units)
	then
		return nil
	end
	return {
		version = saved.version,
		origin = saved.origin,
		expires = saved.expires,
		phase = phase,
		leader = leader,
		members = members,
		template = saved.template,
		seed = saved.seed,
		assembly = { step = assembly.step, worker = assembly.worker },
		lamp = { step = lamp.step, worker = lamp.worker },
	}
end

return table.freeze(Team)
