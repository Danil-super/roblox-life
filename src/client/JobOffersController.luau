--!strict
local RS = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local Strings = require(RS.Shared.Strings)
local Types = require(RS.Shared.JobTypes)
local Config = require(RS.Shared.PaintConfig)
local Mastery = require(RS.Shared.PaintingMastery)
local Theme = require(RS.Shared.Theme)
local Geometry = require(RS.Shared.PaintGeometry)
local Flow = require(RS.Shared.JobAcceptFlow)
local OfferScene = require("./PaintOfferScene")
export type API = {
	render: (Types.Snapshot?) -> (),
	show: (string?) -> (),
	back: () -> boolean,
	pending: () -> boolean,
}
local Controller = {}
function Controller.start(
	panel: Frame,
	workBody: ScrollingFrame,
	back: TextButton,
	language: () -> string,
	accept: (string, string, string) -> (),
	ready: () -> boolean
): API
	local function color(values: { number }): Color3
		return Color3.fromRGB(values[1], values[2], values[3])
	end
	local paper, accent = color(Theme.colors.paper), color(Theme.colors.accent)
	local state: Types.Snapshot? = nil
	local selected: string? = nil
	local target: Flow.Target? = nil
	local pendingOffer: Types.Offer? = nil
	local disposed = false
	local availableOnly = false
	local payoutFirst = false
	local listKey = ""
	local ancestor = panel:FindFirstAncestorOfClass("ScreenGui")
	local screen = if ancestor and ancestor:IsA("ScreenGui") then ancestor else nil
	local root = Instance.new("Frame")
	root.Name, root.Position, root.Size =
		"Offers", UDim2.fromOffset(0, 54), UDim2.new(1, 0, 1, -122)
	root.BackgroundTransparency, root.Visible, root.ZIndex, root.Parent = 1, false, 9, panel
	local function scroll(name: string): ScrollingFrame
		local f = Instance.new("ScrollingFrame")
		f.Name, f.Size = name, UDim2.fromScale(1, 1)
		f.BackgroundTransparency, f.BorderSizePixel, f.ScrollBarThickness = 1, 0, 4
		f.ZIndex, f.Parent = 9, root
		return f
	end
	local list, details = scroll("List"), scroll("Details")
	local function label(
		parent: Instance,
		name: string,
		y: number,
		height: number,
		size: number
	): TextLabel
		local l = Instance.new("TextLabel")
		l.Name, l.Position, l.Size = name, UDim2.fromOffset(16, y), UDim2.new(1, -32, 0, height)
		l.BackgroundTransparency, l.TextWrapped, l.TextSize = 1, true, size
		l.Font, l.TextColor3, l.ZIndex, l.Parent = Enum.Font.GothamMedium, paper, 10, parent
		return l
	end
	local xpLabel = label(list, "Experience", 0, 54, 13)
	local progressTrack = Instance.new("Frame")
	progressTrack.Name, progressTrack.Position, progressTrack.Size =
		"MasteryProgress", UDim2.fromOffset(16, 56), UDim2.new(1, -32, 0, 6)
	progressTrack.BackgroundColor3, progressTrack.BorderSizePixel, progressTrack.ZIndex, progressTrack.Parent =
		color(Theme.colors.surface), 0, 10, list
	local progressFill = Instance.new("Frame")
	progressFill.Name, progressFill.Size = "Fill", UDim2.fromScale(0, 1)
	progressFill.BackgroundColor3, progressFill.BorderSizePixel, progressFill.ZIndex, progressFill.Parent =
		accent, 0, 11, progressTrack
	local function listButton(name: string, position: UDim2, size: UDim2): TextButton
		local button = Instance.new("TextButton")
		button.Name, button.Position, button.Size = name, position, size
		button.TextColor3, button.TextSize, button.TextWrapped = paper, 13, true
		button.Font, button.ZIndex, button.Parent = Enum.Font.GothamBold, 10, list
		return button
	end
	local filterSize = UDim2.new(0.5, -20, 0, 44)
	local allJobs = listButton("AllJobs", UDim2.fromOffset(16, 72), filterSize)
	local availableJobs = listButton("AvailableJobs", UDim2.new(0.5, 4, 0, 72), filterSize)
	local sortJobs = listButton("SortJobs", UDim2.fromOffset(16, 124), UDim2.new(1, -32, 0, 44))
	local listContentY = 176
	local empty = label(list, "NoAvailableJobs", listContentY, 56, 14)
	local title = label(details, "Title", 0, 40, 18)
	local reward = label(details, "Reward", 44, 28, 16)
	local previewCaption = label(details, "PlanCaption", 78, 24, 13)
	local preview = OfferScene.start(details)
	local requirements = label(details, "Requirements", 252, 62, 14)
	local brief = label(details, "Brief", 322, 72, 14)
	local shape = label(details, "SurfaceSize", 402, 44, 14)
	local preparation = label(details, "Preparation", 450, 48, 14)
	local locked = label(details, "Availability", 504, 44, 14)
	local tip = label(details, "PerfectTip", 556, 50, 14)
	local confirm = Instance.new("TextButton")
	confirm.Name, confirm.Position, confirm.Size =
		"AcceptOffer", UDim2.new(0.5, 8, 1, -56), UDim2.new(0.5, -24, 0, 44)
	confirm.BackgroundColor3, confirm.TextColor3 = accent, paper
	confirm.TextSize, confirm.TextWrapped, confirm.Font = 14, true, Enum.Font.GothamBold
	confirm.ZIndex, confirm.Visible, confirm.Parent = 10, false, panel
	local function t(key: string): string
		return Strings.text(language(), key)
	end
	local function materials(o: Types.Offer): string
		local first = t(Config.colorKeys[o.colorId] or "warmWhite")
		return if o.secondaryColorId
			then first .. " + " .. t(Config.colorKeys[o.secondaryColorId] or "warmWhite")
			else first
	end
	local function difficulty(o: Types.Offer): string
		return t(
			if o.secondaryColorId
				then "offerAdvanced"
				elseif o.needsCleaning then "offerStandard"
				else "offerQuick"
		)
	end
	local function selectedOffer(): Types.Offer?
		if target and pendingOffer and selected == target.offerId then
			return pendingOffer
		end
		local s = state
		if s and s.offers then
			for _, offer in s.offers do
				if offer.id == selected then
					return offer
				end
			end
		end
		return nil
	end
	local render: () -> ()
	render = function(): ()
		local s = state
		local visible = target ~= nil
			or (s ~= nil and (s.phase == "Offer" or s.phase == "Completed"))
		root.Visible, workBody.Visible = visible, not visible
		if not visible then
			selected = nil
		elseif target then
			selected = target.offerId
		end
		local offer = selectedOffer()
		list.Visible, details.Visible = offer == nil, offer ~= nil
		previewCaption.Text = t("offerPlanCaption")
		previewCaption.Visible = preview.render(
			if panel.Visible and visible and (screen == nil or screen.Enabled) then offer else nil
		)
		confirm.Visible = visible and offer ~= nil
		back.Size = if confirm.Visible then UDim2.new(0.5, -24, 0, 44) else UDim2.new(1, -32, 0, 44)
		back.Text = t(if target or not confirm.Visible then "backHome" else "backOffers")
		confirm.Text = t(
			if target
				then (if Flow.canSend(target, s, os.clock(), ready())
					then "acceptRetry"
					else "acceptingJob")
				elseif offer and not offer.unlocked then "offerLocked"
				else "acceptJob"
		)
		confirm.Active = if target
			then Flow.canSend(target, s, os.clock(), ready())
			else Flow.available(s, if offer then offer.id else "", ready())
		confirm.AutoButtonColor, confirm.BackgroundTransparency =
			confirm.Active, if confirm.Active then 0 else 0.6
		local experience = if s then s.paintingXP or 0 else 0
		local mastery = Mastery.evaluate(
			if s then s.paintingXP else nil,
			if s then s.offers else nil,
			s ~= nil and s.available,
			nil
		)
		xpLabel.Text = if mastery.ready
			then string.format(t("paintingExperience"), mastery.xp) .. "\n" .. Mastery.goalText(
				mastery,
				language()
			) .. "\n" .. (if mastery.wide
				then t("wideRollerUnlocked")
				else string.format(t("wideRollerGoal"), Config.wideRollerXP - mastery.xp))
			else t("offerWaiting")
		progressTrack.Visible = mastery.ready
		progressFill.Size = UDim2.fromScale(mastery.fraction, 1)
		allJobs.Visible, availableJobs.Visible = mastery.ready, mastery.ready
		sortJobs.Visible, sortJobs.Active = mastery.ready, mastery.ready
		sortJobs.Text = t(if payoutFirst then "offerSortPayout" else "offerSortProgression")
		sortJobs.BackgroundColor3 = if payoutFirst then accent else color(Theme.colors.surface)
		allJobs.Text = t("offerFilterAll")
		availableJobs.Text = string.format(t("offerFilterAvailable"), mastery.openCount)
		if availableOnly then
			availableJobs.Text = "✓ " .. availableJobs.Text
		else
			allJobs.Text = "✓ " .. allJobs.Text
		end
		allJobs.BackgroundColor3 = if availableOnly then color(Theme.colors.surface) else accent
		availableJobs.BackgroundColor3 = if availableOnly
			then accent
			else color(Theme.colors.surface)
		allJobs.Active, availableJobs.Active =
			mastery.ready and availableOnly, mastery.ready and not availableOnly
		empty.Visible = mastery.ready and availableOnly and mastery.openCount == 0
		empty.Text = t("offerNoAvailable")
		if offer then
			local bonus = offer.perfectBonus or 0
			tip.Visible = bonus > 0
			tip.Text = if bonus > 0 then string.format(t("perfectTipOffer"), bonus) else ""
			details.CanvasSize = UDim2.fromOffset(0, if bonus > 0 then 614 else 556)
			title.Text, brief.Text = t(offer.titleKey), t(offer.briefKey)
			if target then
				brief.Text = t("acceptPendingHint")
			end
			reward.Text = string.format(t("contractReward"), offer.reward, offer.xp)
			requirements.Text = string.format(t("contractMaterial"), materials(offer))
				.. "\n"
				.. t(offer.clientKey or "residentNina")
				.. " · "
				.. t("contractAddress")
			local layout = Geometry.layout(offer.id)
			local sizes: { string } = {}
			if layout then
				for _, size in layout do
					table.insert(sizes, size.width .. "×" .. size.height)
				end
			end
			shape.Text = string.format(t("offerPaintType"), difficulty(offer))
			if layout then
				shape.Text ..= "\n" .. string.format(
					t("paintSurfaceSizes"),
					table.concat(sizes, " + ")
				)
			end
			preparation.Visible = offer.needsCleaning ~= nil
			preparation.Text =
				t(if offer.needsCleaning then "offerScrapeAndProtect" else "offerProtectFloor")
			locked.Text = if target
				then t("acceptPendingStatus")
				elseif offer.unlocked then t("offerReady")
				else string.format(
					t("offerXPNeeded"),
					math.max(0, offer.requiredXP - experience)
				)
		end
		local key = language()
			.. tostring(experience)
			.. tostring(mastery.ready)
			.. tostring(availableOnly)
			.. tostring(payoutFirst)
		if s and s.offers then
			for _, o in s.offers do
				key ..= table.concat({
					o.id,
					o.titleKey,
					o.colorId,
					o.secondaryColorId or "",
					difficulty(o),
					tostring(o.reward),
					tostring(o.xp),
					tostring(o.requiredXP),
					tostring(o.unlocked),
				}, "|")
			end
		end
		if key == listKey then
			return
		end
		listKey = key
		for _, child in list:GetChildren() do
			if
				child ~= xpLabel
				and child ~= progressTrack
				and child ~= allJobs
				and child ~= availableJobs
				and child ~= sortJobs
				and child ~= empty
			then
				child:Destroy()
			end
		end
		local y = listContentY
		local offers: { Types.Offer } = if s then s.offers or {} else {}
		if payoutFirst then
			offers = table.clone(offers)
			table.sort(offers, function(a: Types.Offer, b: Types.Offer): boolean
				if a.reward ~= b.reward then
					return a.reward > b.reward
				end
				return if a.requiredXP == b.requiredXP
					then a.id < b.id
					else a.requiredXP < b.requiredXP
			end)
		end
		for _, o in offers do
			if availableOnly and (not mastery.ready or not o.unlocked) then
				continue
			end
			local b = Instance.new("TextButton")
			b.Name, b.Position, b.Size = o.id, UDim2.fromOffset(16, y), UDim2.new(1, -32, 0, 128)
			y += 136
			b.Text, b.BackgroundColor3, b.ZIndex, b.Parent =
				"", color(Theme.colors.surface), 9, list
			local name = label(b, "Title", 6, 32, 16)
			name.Text = t(o.titleKey)
			local scope = label(b, "Scope", 38, 30, 13)
			scope.Text = difficulty(o)
			scope.Size, scope.TextXAlignment = UDim2.new(1, -70, 0, 30), Enum.TextXAlignment.Left
			local paintColors = { o.colorId }
			if o.secondaryColorId then
				table.insert(paintColors, o.secondaryColorId)
			end
			for index, id in paintColors do
				local swatch = Instance.new("Frame")
				swatch.Name = "PaintSwatch" .. index
				swatch.Size, swatch.Position =
					UDim2.fromOffset(14, 14), UDim2.new(1, -56 + index * 18, 0, 46)
				swatch.BackgroundColor3 =
					Color3.new(table.unpack(Config.palette[id] or Config.color))
				swatch.BorderSizePixel, swatch.ZIndex, swatch.Parent = 0, 10, b
			end
			local info = label(b, "Info", 70, 50, 13)
			info.Text = string.format(t("contractReward"), o.reward, o.xp)
				.. " · "
				.. materials(o)
				.. "\n"
				.. (
					if o.unlocked
						then t("offerReady")
						else string.format(
							t("offerXPNeeded"),
							math.max(0, o.requiredXP - experience)
						)
				)
			b.Activated:Connect(function()
				if
					disposed
					or target
					or not panel.Visible
					or not root.Visible
					or not list.Visible
					or b.Parent ~= list
					or (screen ~= nil and not screen.Enabled)
				then
					return
				end
				selected = o.id
				details.CanvasPosition = Vector2.zero
				render()
			end)
		end
		list.CanvasSize = UDim2.fromOffset(0, if empty.Visible then listContentY + 64 else y)
	end
	local function canChangeList(): boolean
		return not disposed
			and target == nil
			and panel.Visible
			and root.Visible
			and list.Visible
			and allJobs.Visible
			and (screen == nil or screen.Enabled)
	end
	local function setFilter(onlyAvailable: boolean): ()
		if not canChangeList() or availableOnly == onlyAvailable then
			return
		end
		availableOnly = onlyAvailable
		list.CanvasPosition = Vector2.zero
		render()
	end
	allJobs.Activated:Connect(function()
		setFilter(false)
	end)
	availableJobs.Activated:Connect(function()
		setFilter(true)
	end)
	sortJobs.Activated:Connect(function()
		if not canChangeList() then
			return
		end
		payoutFirst = not payoutFirst
		list.CanvasPosition = Vector2.zero
		render()
	end)
	confirm.Activated:Connect(function()
		local offer = selectedOffer()
		if
			disposed
			or not panel.Visible
			or not root.Visible
			or not confirm.Visible
			or (screen ~= nil and not screen.Enabled)
			or offer == nil
		then
			return
		end
		local candidate = target
			or Flow.request(state, offer.id, ready(), HttpService:GenerateGUID(false))
		local attempt = Flow.sent(candidate, state, os.clock(), ready())
		if attempt == nil then
			return
		end
		target, pendingOffer = attempt, offer
		render()
		accept(attempt.offerId, attempt.jobId, attempt.requestId)
		task.delay(8, function()
			if target == attempt and not disposed and panel.Parent ~= nil then
				render()
			end
		end)
	end)
	local visibilityConnection = panel:GetPropertyChangedSignal("Visible"):Connect(render)
	local enabledConnection = if screen
		then screen:GetPropertyChangedSignal("Enabled"):Connect(render)
		else nil
	panel.Destroying:Once(function()
		disposed = true
		target, pendingOffer, state = nil, nil, nil
		visibilityConnection:Disconnect()
		if enabledConnection then
			enabledConnection:Disconnect()
		end
		preview.render(nil)
	end)
	return {
		render = function(s: Types.Snapshot?): ()
			if disposed then
				return
			end
			state = s
			target = Flow.observe(target, s)
			if target == nil then
				pendingOffer = nil
			end
			render()
		end,
		show = function(id: string?): ()
			if disposed then
				return
			end
			if target then
				selected = target.offerId
				render()
				return
			end
			selected = nil
			local s = state
			if
				id
				and s
				and s.available
				and s.offers
				and (s.phase == "Offer" or s.phase == "Completed")
			then
				for _, o in s.offers do
					if o.id == id and o.unlocked then
						selected = id
						break
					end
				end
			end
			details.CanvasPosition = Vector2.zero
			list.CanvasPosition = Vector2.zero
			render()
		end,
		back = function(): boolean
			if disposed or target then
				return false
			end
			if selected then
				selected = nil
				render()
				return true
			end
			return false
		end,
		pending = function(): boolean
			return target ~= nil
		end,
	}
end
return Controller
