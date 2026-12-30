--!strict
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Controller = {}
type Snapshot = {
	mode: string?,
	visiting: number?,
	invite: { id: string, host: number }?,
	guests: { number },
	notice: string?,
}

function Controller.start(
	panel: Frame,
	app: TextButton,
	t: (string) -> string,
	text: (Instance, string, UDim2, UDim2, number) -> TextLabel,
	button: (Instance, string, UDim2, UDim2) -> TextButton,
	open: () -> (),
	back: () -> ()
)
	local player = Players.LocalPlayer
	local remote = RS:WaitForChild("VisitCommand")
	assert(remote:IsA("RemoteEvent"), "Visit command missing")
	panel.AnchorPoint, panel.Visible, panel.ZIndex = Vector2.one * 0.5, false, 14
	local size = Instance.new("UISizeConstraint")
	size.MaxSize, size.Parent = Vector2.new(480, 420), panel
	local title = text(panel, "Title", UDim2.fromOffset(16, 8), UDim2.new(1, -32, 0, 36), 21)
	local body = Instance.new("ScrollingFrame")
	body.Name, body.Size, body.Position = "Body", UDim2.new(1, 0, 1, -116), UDim2.fromOffset(0, 48)
	body.BackgroundTransparency, body.BorderSizePixel, body.ScrollBarThickness, body.ZIndex, body.Parent =
		1, 0, 4, 15, panel
	local close = button(panel, "Back", UDim2.new(0, 16, 1, -56), UDim2.new(1, -32, 0, 44))
	title.ZIndex, close.ZIndex = 15, 15
	local screen = panel.Parent
	assert(screen and screen:IsA("ScreenGui"), "Visit menu missing HUD")
	local toast =
		text(screen, "VisitNotice", UDim2.new(0.5, 0, 0, 88), UDim2.new(1, -36, 0, 44), 14)
	toast.AnchorPoint, toast.Visible, toast.ZIndex = Vector2.new(0.5, 0), false, 25
	toast.BackgroundTransparency, toast.BackgroundColor3 = 0.08, panel.BackgroundColor3
	local toastSize = Instance.new("UISizeConstraint")
	toastSize.MaxSize, toastSize.Parent = Vector2.new(440, 44), toast
	local current: Snapshot? = nil
	local notice: string? = nil
	local version = 0
	local function name(id: number): string
		local user = Players:GetPlayerByUserId(id)
		return if user then user.DisplayName else t("visitPlayer")
	end
	local function render(): ()
		app.Text = t("visitsTitle") .. (if current and current.invite then " •" else "")
		toast.Text = if notice then t(notice) else ""
		if not panel.Visible then
			return
		end
		local y = 0
		local state = current
		title.Text, close.Text = t("visitsTitle"), t("backHome")
		body:ClearAllChildren()
		local function label(labelName: string, caption: string)
			local field =
				text(body, labelName, UDim2.fromOffset(16, y), UDim2.new(1, -32, 0, 44), 14)
			field.ZIndex, field.Text = 16, caption
			y += 46
		end
		local function action(
			key: string,
			value: string | number?,
			caption: string,
			id: string?,
			active: boolean?
		)
			local b = button(body, id or key, UDim2.fromOffset(16, y), UDim2.new(1, -32, 0, 44))
			b.Text, b.ZIndex, b.TextWrapped = caption, 16, true
			b.Active, b.AutoButtonColor = active ~= false, active ~= false
			b.BackgroundTransparency = if active == false then 0.5 else 0
			b.Activated:Connect(function()
				if
					panel.Visible
					and b.Parent == body
					and b.Active
					and player:GetAttribute("ProfileStatus") == "Ready"
				then
					remote:FireServer(key, value)
				end
			end)
			y += 50
		end
		if not state then
			label("Waiting", t("offerWaiting"))
		else
			if state.visiting then
				label("Host", string.format(t("visitAt"), name(state.visiting)))
				action("leave", nil, t("visitLeave"), "Leave")
			elseif state.invite then
				label("Invite", string.format(t("visitFrom"), name(state.invite.host)))
				action("accept", state.invite.id, t("visitAccept"), "Accept")
				action("decline", state.invite.id, t("visitDecline"), "Decline")
			end
			if state.mode then
				label("Policy", t("visitPolicy"))
				for _, mode in { "Private", "Friends", "InviteOnly", "Public" } do
					local chosen = mode == state.mode
					action(
						"policy",
						mode,
						(if chosen then "✓ " else "") .. t("visit" .. mode),
						mode,
						not chosen
					)
				end
				if #state.guests > 0 then
					label("Guests", t("visitsTitle"))
					for _, id in state.guests do
						action("kick", id, string.format(t("visitKick"), name(id)), "Kick" .. id)
					end
				end
				if state.mode == "InviteOnly" then
					label("InviteHelp", t("visitInviteHelp"))
					for _, guest in Players:GetPlayers() do
						if guest ~= player then
							action(
								"invite",
								guest.UserId,
								string.format(t("visitInvite"), guest.DisplayName),
								"Invite" .. guest.UserId
							)
						end
					end
				end
			elseif not state.visiting and not state.invite then
				label("Locked", t("visitUnlock"))
			end
		end
		body.CanvasSize = UDim2.fromOffset(0, y)
	end
	local function hide()
		panel.Visible = false
	end
	close.Activated:Connect(function()
		if panel.Visible then
			hide()
			back()
		end
	end)
	app.Activated:Connect(function()
		if player:GetAttribute("ProfileStatus") ~= "Ready" then
			return
		end
		open()
		panel.Visible, body.CanvasPosition = true, Vector2.zero
		if not current then
			remote:FireServer("sync")
		end
		render()
	end)
	local response = remote.OnClientEvent:Connect(function(state: Snapshot)
		current = state
		-- Private local route/prompt hint only; the server still checks actual membership.
		screen:SetAttribute("VisitingOwnerId", state.visiting)
		if state.notice then
			version += 1
			local show = version
			notice, toast.Visible = state.notice, true
			task.delay(5, function()
				if version == show and toast.Parent then
					toast.Visible = false
				end
			end)
			if state.notice == "visitArrived" or state.notice == "visitLeft" then
				hide()
			end
		end
		render()
	end)
	panel.Destroying:Once(function()
		response:Disconnect()
		screen:SetAttribute("VisitingOwnerId", nil)
		toast:Destroy()
	end)
	render()
	return { hide = hide, render = render }
end
return Controller
