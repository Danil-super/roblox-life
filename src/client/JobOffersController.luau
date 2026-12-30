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
local PaintOfferPlan = require(RS.Shared.PaintOfferPlan)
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
	local listKey = ""
	local availableOnly, highestPay = false, false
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
	local render: () -> ()
	local function option(name: string, right: boolean): TextButton
		local button = Instance.new("TextButton")
		button.Name = name
		button.Position = if right then UDim2.new(0.5, 3, 0, 70) else UDim2.fromOffset(16, 70)
		button.Size = UDim2.new(0.5, -19, 0, 44)
		button.TextWrapped, button.TextSize, button.Font = true, 14, Enum.Font.GothamBold
		button.TextColor3, button.ZIndex, button.Parent = paper, 10, list
		return button
	end
	local filter = option("AvailabilityFilter", false)
	local sort = option("SortOrder", true)
	local empty = label(list, "NoAvailableJobs", 124, 56, 14)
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
	local offerWorkPlan = Instance.new("Frame")
	offerWorkPlan.Name, offerWorkPlan.Size = "OfferWorkPlan", UDim2.fromScale(1, 0)
	offerWorkPlan.BackgroundTransparency, offerWorkPlan.Visible, offerWorkPlan.ZIndex, offerWorkPlan.Parent =
		1, false, 9, details
	offerWorkPlan.Active, offerWorkPlan.Selectable = false, false
	local planTitle = label(offerWorkPlan, "PlanTitle", 0, 28, 16)
	planTitle.Font, planTitle.TextXAlignment = Enum.Font.GothamBold, Enum.TextXAlignment.Left
	planTitle.Active, planTitle.Selectable = false, false
	local planRows: { TextLabel } = {}
	for i = 1, 11 do
		local row = label(offerWorkPlan, "PlanStep" .. i, 32 + (i - 1) * 36, 36, 14)
		row.TextXAlignment, row.Active, row.Selectable, row.Visible =
			Enum.TextXAlignment.Left, false, false, false
		row.Text = ""
		table.insert(planRows, row)
	end
	local confirm = Instance.new("TextButton")
	confirm.Name, confirm.Position, confirm.Size =
		"AcceptOffer", UDim2.new(0.5, 8, 1, -56), UDim2.new(0.5, -24, 0, 44)
	confirm.BackgroundColor3, confirm.TextColor3 = accent, paper
	confirm.TextSize, confirm.TextWrapped, confirm.Font = 14, true, Enum.Font.GothamBold
	confirm.ZIndex, confirm.Visible, confirm.Parent = 10, false, panel
	local function t(key: string): string
		return Strings.text(language(), key)
	end
	local function showPlan(o: Types.Offer?, shown: boolean, bottom: number): number
		local steps = PaintOfferPlan.steps(o)
		offerWorkPlan.Visible = shown and steps ~= nil
		if steps then
			planTitle.Text = t("offerPlannedStages")
		end
		for i, row in planRows do
			local step = if steps then steps[i] else nil
			row.Visible = step ~= nil
			if step then
				local titleText = t(step.key)
				row.Text = tostring(i)
					.. ". "
					.. (if step.wall then string.format(titleText, step.wall) else titleText)
			else
				row.Text = ""
			end
		end
		if not steps then
			return bottom
		end
		local height = 32 + #steps * 36
		offerWorkPlan.Position, offerWorkPlan.Size =
			UDim2.fromOffset(0, bottom + 8), UDim2.new(1, 0, 0, height)
		return bottom + 8 + height + 8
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
		if offer then
			local bonus = offer.perfectBonus or 0
			tip.Visible = bonus > 0
			tip.Text = if bonus > 0 then string.format(t("perfectTipOffer"), bonus) else ""
			local bottom = if bonus > 0 then 614 else 556
			local planOffer = if target or (s ~= nil and s.available and ready())
				then offer
				else nil
			details.CanvasSize = UDim2.fromOffset(
				0,
				showPlan(
					planOffer,
					panel.Visible and visible and (screen == nil or screen.Enabled),
					bottom
				)
			)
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
			preparation.Text = t(
				if offer.coverFurniture
					then "offerScrapeCoverAndProtect"
					elseif offer.needsCleaning then "offerScrapeAndProtect"
					else "offerProtectFloor"
			)
			locked.Text = if target
				then t("acceptPendingStatus")
				elseif offer.unlocked then t("offerReady")
				else string.format(
					t("offerXPNeeded"),
					math.max(0, offer.requiredXP - experience)
				)
		else
			showPlan(nil, false, 556)
		end
		local availableCount = 0
		local key = language()
			.. tostring(experience)
			.. tostring(mastery.ready)
			.. tostring(availableOnly)
			.. tostring(highestPay)
		if s and s.offers then
			for _, o in s.offers do
				if o.unlocked then
					availableCount += 1
				end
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
		local canBrowse = mastery.ready
			and ready()
			and panel.Visible
			and visible
			and list.Visible
			and target == nil
			and (screen == nil or screen.Enabled)
		filter.Visible, sort.Visible = mastery.ready, mastery.ready
		filter.Active, sort.Active = canBrowse, canBrowse
		filter.Text = if availableOnly
			then "✓ " .. string.format(t("offerFilterAvailable"), availableCount)
			else t("offerFilterAll")
		sort.Text = t(if highestPay then "offersByPay" else "offersByXP")
		filter.BackgroundColor3 = if availableOnly then accent else color(Theme.colors.surface)
		sort.BackgroundColor3 = if highestPay then accent else color(Theme.colors.surface)
		empty.Visible = mastery.ready and availableOnly and availableCount == 0
		empty.Text = t("offerNoAvailable")
		if key == listKey then
			return
		end
		listKey = key
		for _, child in list:GetChildren() do
			if
				child ~= xpLabel
				and child ~= progressTrack
				and child ~= filter
				and child ~= sort
				and child ~= empty
			then
				child:Destroy()
			end
		end
		local y = 124
		local offers: { Types.Offer } = {}
		if s and s.offers then
			for _, o in s.offers do
				if not availableOnly or (mastery.ready and o.unlocked) then
					table.insert(offers, o)
				end
			end
		end
		if highestPay then
			table.sort(offers, function(a, b)
				if a.reward ~= b.reward then
					return a.reward > b.reward
				end
				return if a.requiredXP == b.requiredXP
					then a.id < b.id
					else a.requiredXP < b.requiredXP
			end)
		end
		for _, o in offers do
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
		list.CanvasSize = UDim2.fromOffset(0, if empty.Visible then 188 else y)
	end
	for _, button in { filter, sort } do
		button.Activated:Connect(function()
			if
				disposed
				or target
				or not button.Active
				or not button.Visible
				or not ready()
				or not panel.Visible
				or not root.Visible
				or not list.Visible
				or (screen and not screen.Enabled)
			then
				return
			end
			if button == filter then
				availableOnly = not availableOnly
			else
				highestPay = not highestPay
			end
			list.CanvasPosition = Vector2.zero
			render()
		end)
	end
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
		offerWorkPlan.Visible = false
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
