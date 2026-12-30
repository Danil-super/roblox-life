--!strict
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local Profiles = require("./ProfileService")
local Profile = require("./Domain/Profile")
local Economy = require("./Domain/Economy")
local Team = require("./Domain/TeamProject")
local Journal = require("./Domain/TeamStore")
local Storage = require("./Storage")
local World = require("./World")
local Room = require("./Domain/RoomRules")
local Site = require("./TeamSite")
type Link = Profile.TeamLink
type Registration = { link: Link, userId: number }
type Workshop = Site.Workshop
type Entry = {
	id: string,
	origin: string,
	project: Team.Project?,
	busy: boolean,
	nextScan: number,
	scene: Workshop?,
	index: number?,
	comparison: { before: { Site.Piece }, after: { Site.Piece } }?,
}
type Invitation = { entry: Entry, leader: Player, expires: number, token: string }
local Service = {}

local function key(): string
	return (HttpService:GenerateGUID(false):gsub("-", "")):lower()
end

function Service.start(profiles: Profiles.API)
	local event = RS:WaitForChild("TeamCommand")
	local review = RS:WaitForChild("NookReview")
	assert(event:IsA("RemoteEvent") and review:IsA("RemoteEvent"), "Team remotes missing")
	local origin, journal = key(), Storage.teamJournal()
	local teams: { [string]: Entry } = {}
	local registered: { [Player]: Registration } = {}
	local slots: { [number]: boolean } = {}
	local invitations: { [Player]: Invitation } = {}
	local last: { [Player]: number } = {}
	local closing = false

	local function same(registration: Registration?, entry: Entry): boolean
		return registration ~= nil
			and registration.link.id == entry.id
			and registration.link.origin == entry.origin
	end
	local function isMember(registration: Registration?, project: Team.Project): boolean
		if not registration then
			return false
		end
		local member = Team.member(project, registration.userId)
		return member ~= nil and member.ticket == registration.link.ticket
	end
	local function lookup(entry: Entry, project: Team.Project, userId: number?): Player?
		for player, registration in registered do
			if
				registration.userId == userId
				and same(registration, entry)
				and isMember(registration, project)
				and player.Parent == Players
				and player:GetAttribute("ProfileStatus") ~= "Error"
			then
				return player
			end
		end
		return nil
	end
	local function offer(player: Player): Invitation?
		local invitation = invitations[player]
		if invitation then
			local project = invitation.entry.project
			local leader = registered[invitation.leader]
			if
				invitation.expires <= os.time()
				or not project
				or not leader
				or not same(leader, invitation.entry)
				or project.leader ~= leader.userId
				or project.phase ~= "Lobby"
			then
				invitations[player] = nil
				return nil
			end
		end
		return invitation
	end
	local function send(player: Player, notice: string?)
		if player.Parent ~= Players then
			return
		end
		local data = profiles.read(player)
		if not data then
			return
		end
		local link = data.team
		local entry = if link then teams[link.id] else nil
		local project = if entry then entry.project else nil
		local invitation = if not link then offer(player) else nil
		local view = nil
		if entry and project and isMember(registered[player], project) then
			local members = {}
			for _, m in project.members do
				local actor = lookup(entry, project, m.userId)
				table.insert(members, {
					id = m.userId,
					units = m.units,
					name = if actor then actor.DisplayName else nil,
					online = actor ~= nil,
				})
			end
			view = {
				phase = project.phase,
				leader = project.leader,
				members = members,
				assembly = project.assembly,
				lamp = project.lamp,
				ready = Team.ready(project),
				localSite = entry.origin == origin,
				capacity = Team.capacity,
			}
		end
		event:FireClient(player, {
			available = data.onboarding.completed,
			total = Team.units * Team.dollarsPerUnit,
			assemblySteps = Team.assemblyEnd - 1,
			lampSteps = Team.lampEnd - 1,
			user = data.userId,
			waiting = link ~= nil,
			sequence = (data.teamSequence or 0) + 1,
			project = view,
			receipt = data.teamReceipt,
			invite = if invitation
				then { id = invitation.token, name = invitation.leader.DisplayName }
				else nil,
			notice = notice,
		})
	end
	local function publish(entry: Entry)
		for player, registration in registered do
			if same(registration, entry) then
				send(player)
			end
		end
		for player, invitation in invitations do
			if invitation.entry == entry then
				send(player)
			end
		end
	end
	local function removeScene(entry: Entry)
		local scene = entry.scene
		if not scene then
			return
		end
		for player, registration in registered do
			local char = player.Character
			local home = profiles.home(player)
			if
				same(registration, entry)
				and char
				and home
				and (char:GetPivot().Position - scene.entry.Position).Magnitude < 24
			then
				World.returnHome(player, home)
			end
		end
		scene.model:Destroy()
		if entry.index then
			slots[entry.index] = nil
		end
		entry.scene, entry.index = nil, nil
	end
	local act: (Entry, Player, Team.Station?, number, string, () -> boolean) -> ()
	local function draw(entry: Entry)
		local project = entry.project
		if not project or project.phase ~= "Work" or entry.origin ~= origin then
			if entry.scene and project and project.phase == "Completed" then
				entry.comparison = { before = entry.scene.before, after = entry.scene.pieces() }
			end
			removeScene(entry)
			return
		end
		if not entry.scene then
			for i = 1, Room.SLOTS do
				if not slots[i] then
					slots[i], entry.index = true, i
					entry.scene = Site.create(
						profiles,
						i,
						function(player, station, step, action, guard)
							act(entry, player, station, step, action, guard)
						end
					)
					break
				end
			end
		end
		local scene = entry.scene
		if scene then
			scene.render(project, function(userId)
				return lookup(entry, project, userId)
			end)
		end
	end
	local function update(entry: Entry, mutation: (Team.Project?) -> Team.Project?): boolean
		if entry.busy then
			return false
		end
		entry.busy = true
		local project, known = Journal.update(journal, entry.id, function(p)
			if p and p.origin ~= entry.origin then
				return nil
			end
			return mutation(p)
		end)
		entry.busy = false
		if not known or (project and project.origin ~= entry.origin) then
			entry.nextScan = os.time() + 3
			return false
		end
		entry.project = project
		draw(entry)
		publish(entry)
		return true
	end
	local function reconcile(entry: Entry)
		entry.nextScan = math.huge
		local known = update(entry, function(project)
			local now = os.time()
			if not project then
				if entry.origin == origin then
					for player, registration in registered do
						local link = registration.link
						if
							same(registration, entry)
							and link.starter
							and link.at + Team.lifetime > now
							and player.Parent == Players
						then
							return Team.new(origin, registration.userId, link.ticket, now)
						end
					end
				end
				return nil
			end
			if Team.expire(project, now) then
				return project
			end
			if entry.origin ~= origin then
				return nil
			end
			local changed = false
			local online: { [number]: boolean } = {}
			for player, registration in registered do
				if
					same(registration, entry)
					and player.Parent == Players
					and player:GetAttribute("ProfileStatus") ~= "Error"
				then
					if
						not registration.link.starter
						and not Team.member(project, registration.userId)
						and Team.join(project, registration.userId, registration.link.ticket)
					then
						changed = true
					end
					if isMember(registration, project) then
						online[registration.userId] = true
					end
				end
			end
			if Team.presence(project, online) or changed then
				project.expires = now + Team.lifetime
				return project
			end
			return nil
		end)
		if not known then
			return
		end
		local project = entry.project
		local present = false
		for player, registration in registered do
			if same(registration, entry) then
				present = true
				local link = registration.link
				local units = if project
					then Team.payout(project, registration.userId, link.ticket)
					else nil
				local cancelled = (
					project
					and (
						project.phase == "Expired"
						or (
							(entry.origin == origin or project.phase == "Completed")
							and not isMember(registration, project)
						)
					)
				) or (not project and link.at + Team.lifetime <= os.time())
				if units ~= nil or cancelled then
					local paid = units or 0
					local ok = profiles.change(player, function(candidate)
						return Economy.settleTeam(candidate, entry.id, link.ticket, paid, os.time())
					end)
					if ok then
						local comparison = entry.comparison
						if comparison and units ~= nil then
							review:FireClient(player, {
								jobId = Team.template,
								operationId = "team:" .. entry.id,
								dollars = paid * Team.dollarsPerUnit,
								xp = paid * Team.xpPerUnit,
							}, comparison.after, comparison.before, "team")
						end
						send(
							player,
							if paid > 0
								then "teamPaid"
								elseif units ~= nil then "teamSubmitted"
								else "teamClosed"
						)
					else
						entry.nextScan = math.min(entry.nextScan, os.time() + 3)
					end
				end
			end
		end
		if
			not present
			and (
				not project
				or project.phase == "Expired"
				or project.phase == "Completed"
				or entry.origin ~= origin
			)
		then
			removeScene(entry)
			teams[entry.id] = nil
		elseif project and project.phase ~= "Completed" and project.phase ~= "Expired" then
			entry.nextScan = math.min(entry.nextScan, project.expires)
		end
		if present and (entry.origin ~= origin or not project) then
			entry.nextScan = math.min(entry.nextScan, os.time() + 15)
		end
	end
	local function refresh(player: Player)
		local data = profiles.read(player)
		if not data then
			return
		end
		local prior, link = registered[player], data.team
		if prior and (not link or prior.link.ticket ~= link.ticket or prior.link.id ~= link.id) then
			local old = teams[prior.link.id]
			if old then
				old.nextScan = 0
			end
			registered[player] = nil
		end
		if link and not registered[player] then
			registered[player] = { link = link, userId = data.userId }
			local entry: Entry = teams[link.id]
				or { id = link.id, origin = link.origin, busy = false, nextScan = 0 }
			teams[link.id] = entry
			entry.nextScan = 0
		end
		send(player)
	end
	local function command(entry: Entry, player: Player, mutate: (Team.Project, number) -> boolean)
		if closing or entry.busy or entry.origin ~= origin then
			send(player, "teamBusy")
			return
		end
		local success = update(entry, function(record)
			local registration = registered[player]
			if
				not record
				or not registration
				or not same(registration, entry)
				or not isMember(registration, record)
				or not profiles.read(player)
				or player.Parent ~= Players
			then
				return nil
			end
			if Team.expire(record, os.time()) then
				return record
			end
			if mutate(record, registration.userId) then
				if record.phase ~= "Completed" then
					record.expires = os.time() + Team.lifetime
				end
				return record
			end
			return nil
		end)
		local saved = entry.project
		if not success then
			entry.nextScan = os.time() + 3
		elseif saved then
			entry.nextScan = if saved.phase == "Completed"
					or saved.phase == "Expired"
					or saved.phase == "Lobby"
				then 0
				else math.min(entry.nextScan, saved.expires)
		end
		if not success then
			send(player, "teamBusy")
		end
	end
	act = function(entry, player, station, step, action, guard)
		command(entry, player, function(project, user)
			if not guard() then
				return false
			end
			if station then
				return Team.advance(project, user, station, step, action)
			end
			return action == "teamFinish" and Team.finish(project, user)
		end)
	end

	event.OnServerEvent:Connect(function(player: Player, action: unknown, argument: unknown)
		local time = os.clock()
		if closing or player.Parent ~= Players or time - (last[player] or -math.huge) < 0.6 then
			return
		end
		last[player] = time
		local data = profiles.read(player)
		if not data then
			return
		end
		if action == "sync" then
			refresh(player)
		elseif data.onboarding.completed then
			local link = data.team
			local entry = if link then teams[link.id] else nil
			local invitation = offer(player)
			if not link then
				local create = action == "create"
					and type(argument) == "number"
					and argument == (data.teamSequence or 0) + 1
				local accept = action == "accept" and invitation and argument == invitation.token
				if create or accept then
					local initial = if invitation and accept then invitation.entry.id else key()
					local proposed: Link = {
						id = initial,
						origin = origin,
						ticket = key(),
						at = os.time(),
						starter = create == true,
					}
					local ok = profiles.change(player, function(candidate)
						return Profile.joinTeam(candidate, (data.teamSequence or 0) + 1, proposed)
					end, function()
						return create == true
							or (
								offer(player) == invitation
								and invitation ~= nil
								and not invitation.entry.busy
							)
					end)
					if ok then
						invitations[player] = nil
						refresh(player)
					else
						send(player, "teamBusy")
					end
				elseif action == "decline" and invitation and argument == invitation.token then
					invitations[player] = nil
					send(player)
				end
			elseif entry and entry.origin == origin then
				local project = entry.project
				if not project or not isMember(registered[player], project) then
					return
				end
				if
					action == "invite"
					and project.phase == "Lobby"
					and project.leader == data.userId
					and type(argument) == "number"
					and Profile.integer(argument, 1, 9007199254740991)
					and #project.members < Team.capacity
				then
					local target = Players:GetPlayerByUserId(argument)
					local other = if target then profiles.read(target) else nil
					if
						target
						and other
						and target ~= player
						and other.onboarding.completed
						and not other.team
						and not offer(target)
					then
						invitations[target] = {
							entry = entry,
							leader = player,
							expires = os.time() + 90,
							token = key(),
						}
						send(target, "teamInvited")
						send(player, "teamInvitationSent")
					end
				elseif action == "leave" then
					command(entry, player, Team.leaveLobby)
				elseif action == "start" and argument == Team.template then
					command(entry, player, function(record, user)
						return Team.start(record, user, Team.template)
					end)
				elseif
					(action == "claim" or action == "release")
					and (argument == "Assembly" or argument == "Lamp")
				then
					command(entry, player, function(record, user)
						return if action == "claim"
							then Team.claim(record, user, argument :: Team.Station)
							else Team.release(record, user, argument :: Team.Station)
					end)
				elseif action == "enter" and entry.scene and project.phase == "Work" then
					if World.moveCharacter(player, entry.scene.entry) then
						World.forgetVisit(player.UserId)
					end
				end
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		local prior = registered[player]
		registered[player], invitations[player], last[player] = nil, nil, nil
		if prior then
			local entry = teams[prior.link.id]
			if entry then
				entry.nextScan = 0
			end
		end
	end)
	profiles.changed:Connect(refresh)
	for _, player in Players:GetPlayers() do
		refresh(player)
	end
	task.spawn(function()
		while true do
			task.wait(1)
			if closing then
				return
			end
			for _, entry in teams do
				if not entry.busy and entry.nextScan <= os.time() then
					task.spawn(reconcile, entry)
				end
			end
		end
	end)
	game:BindToClose(function()
		closing = true
		local pending, deadline = 0, os.clock() + 8
		for _, entry in teams do
			local project = entry.project
			if
				entry.origin == origin
				and (
					entry.busy
					or (project and project.leader ~= nil and project.phase ~= "Completed")
				)
			then
				pending += 1
				task.spawn(function()
					while entry.busy and os.clock() < deadline do
						task.wait(0.1)
					end
					if not entry.busy then
						Journal.update(journal, entry.id, function(p)
							if p and p.origin == origin and Team.presence(p, {}) then
								p.expires = os.time() + Team.lifetime
								return p
							end
							return nil
						end)
					end
					pending -= 1
				end)
			end
		end
		while pending > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end
return Service
