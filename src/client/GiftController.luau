--!strict
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
type Product = { id: string, dollars: number }
type Offer = { id: string, sender: number, recipient: number, item: string, dollars: number }
type State = {
	available: boolean,
	catalog: { Product },
	dollars: number,
	sequence: number,
	outgoing: Offer?,
	incoming: Offer?,
	offer: Offer?,
	notice: string?,
	rejectedSequence: number?,
}
type Intent = { item: string, to: number, sequence: number, at: number }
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
	local remote = RS:WaitForChild("GiftCommand")
	assert(remote:IsA("RemoteEvent"), "Gift command missing")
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
	assert(screen and screen:IsA("ScreenGui"), "Gift menu missing HUD")
	local toast =
		text(screen, "GiftNotice", UDim2.new(0.5, 0, 0, 140), UDim2.new(1, -36, 0, 44), 14)
	toast.AnchorPoint, toast.Visible, toast.ZIndex = Vector2.new(0.5, 0), false, 25
	toast.BackgroundTransparency, toast.BackgroundColor3 = 0.08, panel.BackgroundColor3
	local toastLimit = Instance.new("UISizeConstraint")
	toastLimit.MaxSize, toastLimit.Parent = Vector2.new(440, 44), toast

	local state: State? = nil
	local product: Product? = nil
	local target: Player? = nil
	local pending: Intent? = nil
	local notice: string? = nil
	local version = 0
	local function name(id: number): string
		local player = Players:GetPlayerByUserId(id)
		return if player then player.DisplayName else t("visitPlayer")
	end
	local function render()
		app.Text = t("giftsTitle") .. (if state and state.offer then " •" else "")
		toast.Text = if notice then t(notice) else ""
		if not panel.Visible then
			return
		end
		title.Text, close.Text = t("giftsTitle"), t("backHome")
		body:ClearAllChildren()
		local y = 0
		local function label(key: string, caption: string)
			local child = text(body, key, UDim2.fromOffset(16, y), UDim2.new(1, -32, 0, 44), 14)
			child.ZIndex, child.Text, child.TextWrapped = 16, caption, true
			y += 48
		end
		local function action(key: string, caption: string, press: () -> (), disabled: boolean?)
			local b = button(body, key, UDim2.fromOffset(16, y), UDim2.new(1, -32, 0, 44))
			b.Text, b.ZIndex, b.TextWrapped = caption, 16, true
			b.Active, b.AutoButtonColor = not disabled, not disabled
			b.BackgroundTransparency = if disabled then 0.5 else 0
			b.Activated:Connect(function()
				if
					panel.Visible
					and b.Parent == body
					and b.Active
					and me:GetAttribute("ProfileStatus") == "Ready"
				then
					press()
				end
			end)
			y += 50
		end
		local snapshot = state
		local function submit(intent: Intent)
			intent.at = os.clock()
			pending = intent
			remote:FireServer("send", intent.item, intent.to, intent.sequence)
			render()
			task.delay(5, function()
				if panel.Parent and pending == intent then
					render()
				end
			end)
		end
		if not snapshot then
			label("Waiting", t("offerWaiting"))
		elseif not snapshot.available then
			label("Locked", t("giftUnlock"))
		else
			local offer = snapshot.offer
			if snapshot.incoming then
				label("Receiving", t("giftReceiving"))
			elseif offer then
				label("Offer", string.format(t("giftFrom"), name(offer.sender), t(offer.item)))
				action("Accept", t("giftAccept"), function()
					remote:FireServer("accept", offer.id)
				end)
				action("Decline", t("giftDecline"), function()
					remote:FireServer("decline", offer.id)
				end)
			end
			local outgoing = snapshot.outgoing
			local intent = pending
			if outgoing then
				label(
					"Outgoing",
					string.format(
						t("giftReserved"),
						t(outgoing.item),
						name(outgoing.recipient),
						outgoing.dollars
					)
				)
			elseif intent then
				label("Pending", t("giftSending"))
				action("Retry", t("giftRetry"), function()
					submit(intent)
				end, os.clock() - intent.at < 5)
			else
				if target and target.Parent ~= Players then
					target = nil
				end
				local person, selected = target, product
				local count = 0
				for _, player in Players:GetPlayers() do
					if player ~= me then
						count += 1
					end
				end
				if count == 0 then
					label("Empty", t("giftNobody"))
				elseif person and selected then
					label(
						"Quote",
						string.format(
							t("giftQuote"),
							t(selected.id),
							person.DisplayName,
							selected.dollars
						)
					)
					action("Send", t("giftSend"), function()
						submit({
							item = selected.id,
							to = person.UserId,
							sequence = snapshot.sequence,
							at = 0,
						})
					end, snapshot.dollars < selected.dollars)
					action("Change", t("giftChooseAgain"), function()
						product, target = nil, nil
						render()
					end)
				elseif person then
					label("Catalog", t("giftChooseItem"))
					for _, row in snapshot.catalog do
						action(
							row.id,
							string.format("%s · $%d", t(row.id), row.dollars),
							function()
								product = row
								body.CanvasPosition = Vector2.zero
								render()
							end,
							snapshot.dollars < row.dollars
						)
					end
					action("Change", t("giftChooseAgain"), function()
						target = nil
						render()
					end)
				else
					label("Players", t("giftChoosePlayer"))
					for _, player in Players:GetPlayers() do
						if player ~= me then
							action("Player" .. player.UserId, player.DisplayName, function()
								target = player
								body.CanvasPosition = Vector2.zero
								render()
							end)
						end
					end
				end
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
		if me:GetAttribute("ProfileStatus") == "Ready" then
			open()
			panel.Visible, body.CanvasPosition = true, Vector2.zero
			remote:FireServer("sync")
			render()
		end
	end)
	local function alert(key: string)
		version += 1
		local show = version
		notice, toast.Visible = key, true
		task.delay(5, function()
			if version == show and toast.Parent then
				toast.Visible = false
			end
		end)
	end
	local response = remote.OnClientEvent:Connect(function(nextState: State)
		local oldOffer, nextOffer = if state then state.offer else nil, nextState.offer
		state = nextState
		local intent = pending
		if
			intent
			and (
				nextState.sequence ~= intent.sequence
				or nextState.rejectedSequence == intent.sequence
			)
		then
			pending = nil
			if nextState.sequence ~= intent.sequence then
				product, target = nil, nil
			end
		end
		if nextState.notice then
			alert(nextState.notice)
		elseif nextOffer and (not oldOffer or oldOffer.id ~= nextOffer.id) then
			alert("giftArrived")
		end
		render()
	end)
	local added = Players.PlayerAdded:Connect(render)
	local leaving = Players.PlayerRemoving:Connect(function()
		task.defer(function()
			if panel.Parent then
				render()
			end
		end)
	end)
	panel.Destroying:Once(function()
		response:Disconnect()
		added:Disconnect()
		leaving:Disconnect()
		toast:Destroy()
	end)
	render()
	return { hide = hide, render = render }
end
return Controller
