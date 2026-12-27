--!strict
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local Profiles = require("./ProfileService")
local Profile = require("./Domain/Profile")
local Gifts = require("./Domain/Gifts")
local Config = require("./Domain/EconomyConfig")
local Storage = require("./Storage")

type Live = {
	id: string,
	to: Player,
	offer: Profile.Gift?,
	declined: boolean?,
	decision: Gifts.Decision?,
}
local Service = {}

function Service.start(profiles: Profiles.API)
	local remote = RS:WaitForChild("GiftCommand")
	assert(remote:IsA("RemoteEvent"), "Gift command missing")
	local journal = Storage.giftJournal()
	local live: { [Player]: Live } = {}
	local waiting: { [Player]: boolean } = {}
	local running: { [Player]: boolean } = {}
	local last: { [Player]: number } = {}
	local catalog = {}
	for _, id in Gifts.catalog do
		table.insert(catalog, { id = id, dollars = Config.catalog[id].dollars })
	end

	local function ready(player: Player): Profile.Profile?
		local data = if player.Parent == Players then profiles.read(player) else nil
		return if data and data.onboarding.completed then data else nil
	end

	local function addressed(player: Player): (Live?, Player?)
		for sender, entry in live do
			if entry.to == player and not entry.decision then
				return entry, sender
			end
		end
		return nil, nil
	end

	local function send(player: Player, notice: string?, rejectedSequence: number?)
		if player.Parent ~= Players then
			return
		end
		local data = profiles.read(player)
		if not data then
			return
		end
		local entry, sender = addressed(player)
		local offer = if entry
				and not entry.declined
				and sender
				and sender.Parent == Players
			then entry.offer
			else nil
		remote:FireClient(player, {
			available = data.onboarding.completed,
			sequence = (data.giftSequence or 0) + 1,
			dollars = data.wallet.dollars,
			catalog = catalog,
			outgoing = data.giftOutgoing,
			incoming = data.giftIncoming,
			offer = if offer and offer.expires > os.time() then offer else nil,
			notice = notice,
			rejectedSequence = rejectedSequence,
		})
	end

	local function refresh(player: Player)
		local data = profiles.read(player)
		if not data then
			return
		end
		local entry = live[player]
		if entry then
			local offer = data.giftOutgoing
			if offer and offer.id == entry.id then
				entry.offer = offer
			else
				live[player] = nil
			end
			send(entry.to)
		end
		if data.giftOutgoing or data.giftIncoming then
			waiting[player] = true
		else
			waiting[player] = nil
		end
		send(player)
	end

	local function settle(player: Player)
		local data = ready(player)
		if not data then
			return
		end
		local incoming = data.giftIncoming
		if incoming then
			local sender = Players:GetPlayerByUserId(incoming.sender)
			local entry = if sender then live[sender] else nil
			if entry and entry.id ~= incoming.id then
				entry = nil
			end
			local verdict = if entry and entry.decision
				then entry.decision
				else Gifts.decide(journal, incoming, "Accept", os.time)
			if verdict then
				if entry and sender then
					entry.decision = verdict :: Gifts.Decision
					send(sender)
				end
				local ok = profiles.change(player, function(candidate)
					return Gifts.settleRecipient(
						candidate,
						incoming.id,
						verdict :: Gifts.Decision,
						os.time()
					)
				end)
				if ok then
					send(player, if verdict == "Accepted" then "giftReceived" else "giftClosed")
					print("[NeighborhoodFixer] gift_recipient_settled", incoming.id, verdict)
				end
			end
		end
		local outgoing = data.giftOutgoing
		if not outgoing then
			return
		end
		local entry = live[player]
		local verdict = if entry and entry.id == outgoing.id then entry.decision else nil
		if not verdict then
			if
				entry
				and not entry.declined
				and entry.to.Parent == Players
				and outgoing.expires > os.time()
			then
				return
			end
			verdict = Gifts.decide(
				journal,
				outgoing,
				if entry and entry.declined then "Decline" else "Check",
				os.time
			)
		end
		if verdict then
			if entry then
				entry.decision = verdict :: Gifts.Decision
				send(entry.to, if verdict == "Refund" then "giftClosed" else nil)
			end
			local ok = profiles.change(player, function(candidate)
				return Gifts.settleSender(candidate, outgoing.id, verdict :: Gifts.Decision)
			end)
			if ok then
				send(player, if verdict == "Accepted" then "giftSent" else "giftReturned")
				print("[NeighborhoodFixer] gift_sender_settled", outgoing.id, verdict)
			end
		end
	end

	remote.OnServerEvent:Connect(
		function(player: Player, action: unknown, arg: unknown, to: unknown, seq: unknown)
			local time = os.clock()
			if player.Parent ~= Players or time - (last[player] or -math.huge) < 0.6 then
				return
			end
			last[player] = time
			if action == "sync" then
				refresh(player)
				return
			end
			local data = ready(player)
			if not data then
				return
			end
			if
				action == "send"
				and type(arg) == "string"
				and #arg <= 24
				and type(to) == "number"
				and Profile.integer(to, 1, 9007199254740991)
				and type(seq) == "number"
				and Profile.integer(seq, 1, 1000000000)
			then
				local guest = Players:GetPlayerByUserId(to)
				local target = if guest then ready(guest) else nil
				if
					not guest
					or not target
					or guest == player
					or target.giftIncoming
					or addressed(guest)
					or data.giftOutgoing
					or live[player]
					or seq ~= (data.giftSequence or 0) + 1
				then
					send(player, "giftUnavailable", if live[player] then nil else seq)
					return
				end
				local product = Config.catalog[arg]
				if
					not table.find(Gifts.catalog, arg)
					or not product
					or data.wallet.dollars < product.dollars
				then
					send(player, "giftCannotBuy", seq)
					return
				end
				local id = (HttpService:GenerateGUID(false):gsub("-", "")):lower()
				local entry: Live = { id = id, to = guest }
				live[player] = entry
				local ok, reason = profiles.change(player, function(candidate)
					return Gifts.reserve(candidate, seq, id, target.userId, arg, os.time())
				end, function()
					return guest.Parent == Players
				end)
				if not ok then
					if reason ~= "StorageUnavailable" and live[player] == entry then
						live[player] = nil
					end
					send(
						player,
						"giftUnavailable",
						if reason == "StorageUnavailable" then nil else seq
					)
				end
			elseif (action == "accept" or action == "decline") and Profile.giftId(arg) then
				local entry, sender = addressed(player)
				local offer = if entry then entry.offer else nil
				if
					not entry
					or not sender
					or not offer
					or offer.id ~= arg
					or os.time() >= offer.expires
					or entry.declined
					or data.giftIncoming ~= nil
					or not ready(sender)
				then
					send(player, "giftUnavailable")
					return
				end
				if action == "decline" then
					entry.declined = true
					send(player)
				else
					local ok = profiles.change(player, function(candidate)
						return Gifts.prepare(candidate, offer, os.time())
					end, function()
						return live[sender] == entry
							and not entry.declined
							and sender.Parent == Players
							and os.time() < offer.expires
					end)
					if not ok then
						send(player, "giftCannotReceive")
					end
				end
			end
		end
	)

	Players.PlayerRemoving:Connect(function(player: Player)
		local own = live[player]
		local incoming = addressed(player)
		waiting[player], live[player], last[player] = nil, nil, nil
		if own then
			send(own.to, "giftClosed")
		end
		if incoming then
			incoming.declined = true
		end
	end)
	profiles.changed:Connect(refresh)
	for _, player in Players:GetPlayers() do
		refresh(player)
	end
	task.spawn(function()
		while true do
			task.wait(3)
			for player in waiting do
				if not running[player] then
					running[player] = true
					task.spawn(function()
						settle(player)
						running[player] = nil
					end)
				end
			end
		end
	end)
end

return Service
