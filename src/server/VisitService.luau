--!strict
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local Profiles = require("./ProfileService")
local Profile = require("./Domain/Profile")
local Access = require("./Domain/RoomAccess")
local World = require("./World")

type Entry = {
	home: World.Home,
	bell: ProximityPrompt,
	mode: Access.Mode,
	generation: number,
	status: RBXScriptConnection,
}
type Invite = { host: Player, entry: Entry, token: string, expires: number }
local Service = {}

function Service.start(profiles: Profiles.API)
	local remote = RS:WaitForChild("VisitCommand")
	assert(remote:IsA("RemoteEvent"), "Visit command missing")
	local entries: { [Player]: Entry } = {}
	local invites: { [Player]: Invite } = {}
	local checking: { [Player]: boolean } = {}
	local last: { [Player]: number } = {}
	local function mode(p: Profile.Profile?): Access.Mode?
		return if p and p.onboarding.completed then p.housing.access or "Private" else nil
	end
	local function currentInvite(player: Player): Invite?
		local offer = invites[player]
		if
			offer
			and (
				offer.expires <= os.clock()
				or entries[offer.host] ~= offer.entry
				or offer.entry.mode ~= "InviteOnly"
			)
		then
			invites[player] = nil
			return nil
		end
		return offer
	end
	local function send(player: Player, notice: string?)
		if player.Parent ~= Players then
			return
		end
		local own, visiting, offer =
			entries[player], World.guestHome(player.UserId), currentInvite(player)
		remote:FireClient(player, {
			mode = mode(profiles.read(player)),
			guests = if own then World.guestIds(own.home) else {},
			visiting = if visiting then visiting.ownerId else nil,
			invite = if offer then { id = offer.token, host = offer.host.UserId } else nil,
			notice = notice,
		})
	end
	local function revoke(host: Player, entry: Entry)
		for _, id in World.guestIds(entry.home) do
			local guest = Players:GetPlayerByUserId(id)
			if guest then
				World.exitVisit(guest)
				send(guest, "visitClosedNotice")
			else
				World.forgetVisit(id)
			end
		end
		for guest, offer in invites do
			if offer.host == host then
				invites[guest] = nil
				send(guest)
			end
		end
	end
	local function eligible(player: Player): boolean
		return player.Parent == Players
			and player:GetAttribute("ProfileStatus") == "Ready"
			and profiles.read(player) ~= nil
	end
	local function reachesDoor(player: Player, entry: Entry): boolean
		local char, target = player.Character, entry.bell.Parent
		local root = if char then char:FindFirstChild("HumanoidRootPart") else nil
		if
			not char
			or not root
			or not root:IsA("BasePart")
			or not target
			or not target:IsA("BasePart")
			or not target:IsDescendantOf(entry.home.model)
			or not (root.Position.Z > entry.home.origin.Z + 12)
		then
			return false
		end
		local delta = target.Position - root.Position
		if not (delta.Magnitude <= 8) then
			return false
		end
		local ray = RaycastParams.new()
		ray.FilterType, ray.FilterDescendantsInstances = Enum.RaycastFilterType.Exclude, { char }
		return workspace:Raycast(root.Position, delta, ray) == nil
	end
	local function enter(guest: Player, host: Player, offer: Invite?)
		if
			checking[guest]
			or guest == host
			or not eligible(guest)
			or World.guestHome(guest.UserId)
		then
			return
		end
		local entry = entries[host]
		local policy = mode(profiles.read(host))
		if
			not entry
			or not policy
			or not eligible(host)
			or entry.mode ~= policy
			or (not offer and not reachesDoor(guest, entry))
		then
			send(guest, "visitDenied")
			return
		end
		local character, generation = guest.Character, entry.generation
		local friend = false
		if policy == "Friends" then
			checking[guest] = true
			local ok, related = pcall(function()
				return guest:IsFriendsWithAsync(host.UserId)
			end)
			checking[guest] = nil
			friend = ok and related == true
		end
		-- The friendship check can yield while either player leaves, respawns or changes policy.
		if
			not eligible(guest)
			or not eligible(host)
			or entries[host] ~= entry
			or entry.generation ~= generation
			or mode(profiles.read(host)) ~= policy
			or guest.Character ~= character
			or profiles.home(host) ~= entry.home
			or (not offer and not reachesDoor(guest, entry))
		then
			send(guest, "visitDenied")
			return
		end
		local invited = offer ~= nil and offer.host == host and currentInvite(guest) == offer
		local count = #World.guestIds(entry.home)
		if
			not Access.allows(policy, friend, invited, count) or not World.visit(guest, entry.home)
		then
			send(guest, if count >= Access.capacity then "visitFull" else "visitDenied")
			return
		end
		invites[guest] = nil
		send(guest, "visitArrived")
		send(host)
	end
	local function allowedRate(player: Player): boolean
		local now = os.clock()
		if now - (last[player] or -math.huge) < 0.6 then
			return false
		end
		last[player] = now
		return true
	end
	local function changed(host: Player)
		local home, policy = profiles.home(host), mode(profiles.read(host))
		if not policy or not home then
			return
		end
		local entry = entries[host]
		if not entry then
			local post = Instance.new("Part")
			post.Name, post.Size, post.Position =
				"VisitBell",
				Vector3.new(0.35, 0.55, 0.18),
				home.origin + Vector3.new(1.9, 3.2, 12.62)
			post.Anchored, post.CanCollide, post.CanTouch, post.CanQuery = true, false, false, false
			post.Color, post.Material, post.Parent =
				Color3.fromRGB(228, 177, 108), Enum.Material.Metal, home.model
			local bell = Instance.new("ProximityPrompt")
			bell.Name, bell.ActionText, bell.ObjectText =
				"HomeVisit", "Visit / В гости", host.DisplayName
			bell.AutoLocalize, bell.HoldDuration, bell.MaxActivationDistance, bell.Enabled =
				false, 0.35, 7.5, false
			bell.Parent = post
			local status = host:GetAttributeChangedSignal("ProfileStatus"):Connect(function()
				local live = entries[host]
				if live and host:GetAttribute("ProfileStatus") == "Error" then
					live.generation += 1
					bell.Enabled = false
					revoke(host, live)
				end
			end)
			entry = {
				home = home,
				bell = bell,
				mode = policy :: Access.Mode,
				generation = 0,
				status = status,
			}
			entries[host] = entry
			bell.Triggered:Connect(function(guest)
				if guest ~= host and allowedRate(guest) then
					enter(guest, host, nil)
				end
			end)
		elseif entry.mode ~= policy then
			entry.mode, entry.generation = policy :: Access.Mode, entry.generation + 1
			revoke(host, entry)
		end
		entry.bell.Enabled = policy == "Public" or policy == "Friends"
		local plate = home.model:FindFirstChild("EntryPlate")
		if plate then
			local key = if policy == "Private" then "streetHomeDoor" else "streetVisit" .. policy
			for _, sign in plate:GetChildren() do
				local label = sign:FindFirstChild("WorldLabel")
				if label then
					label:SetAttribute("SignKey", key)
				end
			end
		end
		send(host)
	end
	remote.OnServerEvent:Connect(function(player: Player, action: unknown, argument: unknown)
		if type(action) ~= "string" or #action > 10 or not allowedRate(player) then
			return
		end
		if action == "sync" then
			send(player)
		elseif action == "leave" then
			if World.exitVisit(player) then
				send(player, "visitLeft")
			end
		elseif eligible(player) then
			local entry = entries[player]
			if action == "policy" and entry then
				local chosen = Access.decode(argument)
				if chosen and chosen ~= entry.mode then
					local ok = profiles.change(player, function(candidate)
						return Profile.setRoomAccess(candidate, chosen :: Access.Mode)
					end, function()
						return profiles.home(player) == entry.home
					end)
					send(player, if ok then "visitSaved" else "visitSaveFailed")
				end
			elseif
				action == "invite"
				and entry
				and entry.mode == "InviteOnly"
				and type(argument) == "number"
				and Profile.integer(argument, 1, 9007199254740991)
			then
				local guest = Players:GetPlayerByUserId(argument)
				if
					guest
					and guest ~= player
					and eligible(guest)
					and not currentInvite(guest)
					and not World.guestHome(argument)
				then
					local offer = {
						host = player,
						entry = entry,
						token = HttpService:GenerateGUID(false),
						expires = os.clock() + 90,
					}
					invites[guest] = offer
					send(guest, "visitInvited")
					send(player, "visitSent")
					task.delay(90, function()
						if invites[guest] == offer then
							invites[guest] = nil
							send(guest, "visitExpired")
						end
					end)
				end
			elseif action == "accept" or action == "decline" then
				local offer = currentInvite(player)
				if offer and offer.token == argument then
					if action == "accept" then
						enter(player, offer.host, offer)
					else
						invites[player] = nil
						send(player)
					end
				end
			elseif
				action == "kick"
				and entry
				and type(argument) == "number"
				and Profile.integer(argument, 1, 9007199254740991)
				and World.guestHome(argument) == entry.home
			then
				local guest = Players:GetPlayerByUserId(argument)
				if guest then
					World.exitVisit(guest)
					send(guest, "visitClosedNotice")
				end
			end
		end
	end)
	World.visitEnded:Connect(function(guestId: number, hostId: number)
		local guest, host = Players:GetPlayerByUserId(guestId), Players:GetPlayerByUserId(hostId)
		if guest then
			send(guest)
		end
		if host then
			send(host)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		local entry = entries[player]
		if entry then
			entries[player] = nil
			entry.status:Disconnect()
			revoke(player, entry)
		end
		World.forgetVisit(player.UserId)
		invites[player], checking[player], last[player] = nil, nil, nil
	end)
	profiles.changed:Connect(changed)
	for _, player in Players:GetPlayers() do
		changed(player)
	end
end
return Service
