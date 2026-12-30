--!strict
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
type Member = { id: number, name: string?, online: boolean, units: number }
type Track = { step: number, worker: number? }
type Project = {
	phase: string,
	leader: number?,
	members: { Member },
	assembly: Track,
	lamp: Track,
	ready: boolean,
	localSite: boolean,
	capacity: number,
}
type State = {
	user: number,
	available: boolean,
	waiting: boolean,
	sequence: number,
	total: number,
	project: Project?,
	invite: { id: string, name: string }?,
	receipt: { dollarsDelta: number, xpDelta: number }?,
	assemblySteps: number,
	lampSteps: number,
	notice: string?,
}
local Controller = {}

function Controller.start(
	panel: Frame,
	app: TextButton,
	t: (string) -> string,
	text: (Instance, string, UDim2, UDim2, number) -> TextLabel,
	button: (Instance, string, UDim2, UDim2) -> TextButton,
	open: () -> (),
	back: () -> ()
)
	local me = Players.LocalPlayer
	local remote = RS:WaitForChild("TeamCommand")
	assert(remote:IsA("RemoteEvent"), "Team command missing")
	panel.AnchorPoint, panel.Visible, panel.ZIndex = Vector2.one * 0.5, false, 14
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize, limit.Parent = Vector2.new(480, 440), panel
	local title = text(panel, "Title", UDim2.fromOffset(16, 8), UDim2.new(1, -32, 0, 36), 21)
	local body = Instance.new("ScrollingFrame")
	body.Name, body.Size, body.Position = "Body", UDim2.new(1, 0, 1, -112), UDim2.fromOffset(0, 48)
	body.BackgroundTransparency, body.BorderSizePixel, body.ScrollBarThickness, body.ZIndex, body.Parent =
		1, 0, 4, 15, panel
	local close = button(panel, "Back", UDim2.new(0, 16, 1, -52), UDim2.new(1, -32, 0, 44))
	title.ZIndex, close.ZIndex = 15, 15
	local screen = panel.Parent
	assert(screen and screen:IsA("ScreenGui"), "Team app needs HUD")
	local toast =
		text(screen, "TeamNotice", UDim2.new(0.5, 0, 0, 192), UDim2.new(1, -36, 0, 44), 14)
	toast.AnchorPoint, toast.Visible, toast.ZIndex = Vector2.new(0.5, 0), false, 25
	toast.BackgroundTransparency, toast.BackgroundColor3 = 0.08, panel.BackgroundColor3
	local toastLimit = Instance.new("UISizeConstraint")
	toastLimit.MaxSize, toastLimit.Parent = Vector2.new(440, 44), toast
	local state: State? = nil
	local notice: string? = nil
	local revision = 0
	local function hide()
		panel.Visible = false
	end
	local function render()
		app.Text = t("teamTitle") .. (if state and state.invite then " •" else "")
		toast.Text = if notice then t(notice) else ""
		if not panel.Visible then
			return
		end
		title.Text, close.Text = t("teamTitle"), t("backHome")
		body:ClearAllChildren()
		local y = 0
		local function label(key: string, caption: string)
			local child = text(body, key, UDim2.fromOffset(16, y), UDim2.new(1, -32, 0, 38), 14)
			child.ZIndex, child.Text, child.TextWrapped = 16, caption, true
			y += 42
		end
		local function action(key: string, caption: string, verb: string, value: string | number?)
			local b = button(body, key, UDim2.fromOffset(16, y), UDim2.new(1, -32, 0, 44))
			b.Text, b.ZIndex, b.TextWrapped = caption, 16, true
			b.Activated:Connect(function()
				if
					panel.Visible
					and b.Parent == body
					and me:GetAttribute("ProfileStatus") == "Ready"
				then
					if verb == "enter" then
						hide()
					end
					remote:FireServer(verb, value)
				end
			end)
			y += 50
		end
		local snapshot = state
		if not snapshot then
			label("Waiting", t("offerWaiting"))
		elseif not snapshot.available then
			label("Locked", t("teamUnlock"))
		elseif not snapshot.waiting then
			local invitation = snapshot.invite
			if invitation then
				label("Offer", string.format(t("teamInvitation"), invitation.name))
				action("Accept", t("teamAccept"), "accept", invitation.id)
				action("Decline", t("giftDecline"), "decline", invitation.id)
			else
				action("Create", t("teamCreate"), "create", snapshot.sequence)
			end
			if snapshot.receipt then
				label(
					"Receipt",
					string.format(
						t("teamLastPay"),
						snapshot.receipt.dollarsDelta,
						snapshot.receipt.xpDelta
					)
				)
			end
		elseif snapshot.project then
			local project = snapshot.project
			local leader = project.leader == snapshot.user
			local members: { [number]: Member } = {}
			for _, m in project.members do
				members[m.id] = m
			end
			local function name(id: number): string
				local m = members[id]
				return if m and m.name then m.name else t("teamOffline")
			end
			if project.phase == "Lobby" and project.localSite then
				label("Contract", string.format(t("teamOffer"), snapshot.total))
				if leader then
					action("Start", t("teamStart"), "start", "reading-workshop-v1")
				end
				if leader and #project.members < project.capacity then
					for _, player in Players:GetPlayers() do
						if player ~= me and not members[player.UserId] then
							action(
								"Invite" .. player.UserId,
								string.format(t("visitInvite"), player.DisplayName),
								"invite",
								player.UserId
							)
						end
					end
				end
				action("Leave", t("teamLeave"), "leave", nil)
			elseif project.phase == "Work" and project.localSite then
				label("Contract", t("teamContract"))
				action("Enter", t("teamEnter"), "enter", nil)
				if project.ready then
					label("Handover", t(if leader then "teamLeaderSubmit" else "teamAwaitSubmit"))
				end
				local function station(id: string, track: Track, total: number)
					local worker = track.worker
					local status = if track.step > total
						then t("teamDone")
						elseif worker then name(worker)
						else t("teamFree")
					label(
						id .. "Progress",
						string.format(
							t("teamProgress"),
							t("team" .. id),
							track.step - 1,
							total,
							status
						)
					)
					if worker == snapshot.user then
						action(id .. "Release", t("teamRelease"), "release", id)
					elseif
						not worker
						and track.step <= total
						and project.assembly.worker ~= snapshot.user
						and project.lamp.worker ~= snapshot.user
					then
						action(
							id .. "Claim",
							string.format(t("teamClaim"), t("team" .. id)),
							"claim",
							id
						)
					end
				end
				station("Assembly", project.assembly, snapshot.assemblySteps)
				station("Lamp", project.lamp, snapshot.lampSteps)
			else
				label(
					"Status",
					t(
						if project.phase == "Completed"
							then "teamProcessing"
							elseif project.phase == "Expired" then "teamClosed"
							else "teamPaused"
					)
				)
			end
			for _, member in project.members do
				local person = name(member.id)
					.. (if project.leader == member.id then " · " .. t("teamLeader") else "")
				label(
					"Member" .. member.id,
					string.format(t("teamContribution"), person, member.units)
				)
			end
		else
			label("Waiting", t("teamProcessing"))
		end
		body.CanvasSize = UDim2.fromOffset(0, y)
	end
	close.Activated:Connect(function()
		if panel.Visible then
			hide()
			back()
		end
	end)
	app.Activated:Connect(function()
		if me:GetAttribute("ProfileStatus") == "Ready" then
			open()
			panel.Visible, body.CanvasPosition = true, Vector2.zero
			remote:FireServer("sync")
			render()
		end
	end)
	local response = remote.OnClientEvent:Connect(function(nextState: State)
		state = nextState
		if nextState.notice then
			revision += 1
			local visible = revision
			notice, toast.Visible = nextState.notice, true
			task.delay(5, function()
				if revision == visible and toast.Parent then
					toast.Visible = false
				end
			end)
		end
		render()
	end)
	panel.Destroying:Once(function()
		response:Disconnect()
		toast:Destroy()
	end)
	render()
	return { hide = hide, render = render }
end
return Controller
