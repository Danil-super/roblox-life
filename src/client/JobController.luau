--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Strings = require(ReplicatedStorage.Shared.Strings)
local Config = require(ReplicatedStorage.Shared.PaintConfig)
local Coats = require(ReplicatedStorage.Shared.FinishCoats)
local Types = require(ReplicatedStorage.Shared.JobTypes)
local Goals = require(ReplicatedStorage.Shared.NavigationGoal)
local Mastery = require(ReplicatedStorage.Shared.PaintingMastery)
local Abandon = require("./JobAbandonController")
local PaintController = require("./PaintController")
local Navigation = require("./JobNavigation")
local MapController = require("./MapController")
local JobOffers = require("./JobOffersController")
local ClientInteraction = require("./ClientInteractionController")
local FirstSteps = require("./FirstStepsController")
local WorkPlan = require("./JobWorkPlanController")
local Finish = require(ReplicatedStorage.Shared.PaintFinish)
local ResultScene = require("./PaintResultScene")
local HomeObjective = require(ReplicatedStorage.Shared.HomeObjective)
local Sites = require("./DistrictSites")
local PortalRoute = require("./HomePortalRoute")
local Controller = {}
function Controller.start(
	screen: ScreenGui,
	homePanel: Frame,
	language: () -> string,
	homeAction: (string) -> (),
	hideHousing: () -> (),
	travelGoal: () -> Goals.Goal?,
	stopTravel: () -> (),
	getHomeObjective: () -> HomeObjective.Cue?,
	routeDistrict: (string) -> boolean
)
	local player = Players.LocalPlayer
	local preparationGoal = require("./PreparationGoal").start(screen, player.UserId)
	local command = ReplicatedStorage:WaitForChild("JobCommand")
	local stateEvent = ReplicatedStorage:WaitForChild("JobState")
	assert(command:IsA("RemoteEvent") and stateEvent:IsA("RemoteEvent"), "Job remotes missing")
	local districtCommand = ReplicatedStorage:WaitForChild("DistrictJobCommand")
	assert(districtCommand:IsA("RemoteEvent"), "District job command missing")
	local state: Types.Snapshot? = nil
	local nearWall = false
	local lastError: string? = nil
	local errorUntil = 0
	local actions = {
		Offer = "openJobs",
		Inspect = "meetClient",
		Prepare = "protectFloor",
		ChooseMaterial = "choosePaint",
		Painting = "useRoller",
		SurfaceReady = "nextSurface",
		Ready = "handoverClient",
		Completed = "openJobs",
	}
	local phaseKeys = {
		Inspect = "jobInspect",
		Prepare = "jobPrepare",
		ChooseMaterial = "jobColor",
		Painting = "jobPaint",
		SurfaceReady = "jobSurfaceReady",
		Ready = "jobReady",
		Completed = "jobDone",
		Offer = "jobOffer",
	}
	local function t(k: string): string
		return Strings.text(language(), k)
	end
	local function text(
		parent: Instance,
		name: string,
		y: number,
		height: number,
		size: number
	): TextLabel
		local l = Instance.new("TextLabel")
		l.Name = name
		l.Position = UDim2.fromOffset(16, y)
		l.Size = UDim2.new(1, -32, 0, height)
		l.BackgroundTransparency = 1
		l.TextColor3 = Color3.fromRGB(244, 239, 224)
		l.Font = Enum.Font.GothamMedium
		l.TextSize = size
		l.TextWrapped = true
		l.Parent = parent
		return l
	end
	local function button(parent: Instance, name: string, y: number): TextButton
		local b = Instance.new("TextButton")
		b.Name = name
		b.Size = UDim2.new(1, -32, 0, 44)
		b.Position = UDim2.fromOffset(16, y)
		b.BackgroundColor3 = Color3.fromRGB(55, 120, 102)
		b.TextColor3 = Color3.fromRGB(244, 239, 224)
		b.Font = Enum.Font.GothamMedium
		b.TextSize = 15
		b.Parent = parent
		return b
	end
	local function panel(name: string): (Frame, TextLabel, TextButton, ScrollingFrame)
		local f = Instance.new("Frame")
		f.Name = name
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale(0.5, 0.5)
		f.Size = UDim2.new(1, -24, 1, -24)
		f.BackgroundColor3 = Color3.fromRGB(26, 43, 43)
		f.Visible = false
		f.ZIndex = 8
		f.Parent = screen
		local limit = Instance.new("UISizeConstraint")
		limit.MaxSize = Vector2.new(480, 388)
		limit.Parent = f
		local h = text(f, "Heading", 12, 32, 22)
		local back = button(f, "Back", 332)
		back.Position = UDim2.new(0, 16, 1, -56)
		local body = Instance.new("ScrollingFrame")
		body.Name = "Body"
		body.Position = UDim2.fromOffset(0, 54)
		body.Size = UDim2.new(1, 0, 1, -122)
		body.CanvasSize = UDim2.fromOffset(0, 274)
		body.BackgroundTransparency = 1
		body.BorderSizePixel = 0
		body.ScrollBarThickness = 4
		body.Parent = f
		return f, h, back, body
	end
	local jobs, heading, back, jobBody = panel("JobsPanel")
	local description = text(jobBody, "Description", 0, 70, 17)
	local progress = text(jobBody, "Progress", 74, 36, 15)
	local hint = text(jobBody, "Hint", 116, 44, 14)
	local action = button(jobBody, "Action", 168)
	local touchUp = button(jobBody, "TouchUp", 168)
	touchUp.Position, touchUp.Size = UDim2.new(0.5, 4, 0, 168), UDim2.new(0.5, -20, 0, 44)
	touchUp.BackgroundColor3 = Color3.fromRGB(51, 79, 75)
	touchUp.TextSize, touchUp.TextWrapped, touchUp.Visible = 13, true, false
	local cancel = button(jobBody, "Cancel", 224)
	local workPlan = WorkPlan.start(jobBody, language)
	local colors = Instance.new("Frame")
	colors.Name = "Colors"
	colors.BackgroundTransparency = 1
	colors.Size = UDim2.new(1, -32, 0, 44)
	colors.Position = UDim2.fromOffset(16, 168)
	colors.Visible = false
	colors.Parent = jobBody
	local tools = Instance.new("Frame")
	tools.Name, tools.Position, tools.Size =
		"Tools", UDim2.fromOffset(16, 116), UDim2.new(1, -32, 0, 44)
	tools.BackgroundTransparency, tools.Visible, tools.Parent = 1, false, jobBody
	local toolButtons: { TextButton } = {}
	for index, id in { "basic", "wide" } do
		local b = button(tools, id, 0)
		b.Position, b.Size = UDim2.new((index - 1) / 2, 2, 0, 0), UDim2.new(0.5, -4, 1, 0)
		b.TextSize = 13
		table.insert(toolButtons, b)
	end
	local rentRoller = button(jobBody, "RentRoller", 168)
	local buyRoller = button(jobBody, "BuyRoller", 168)
	local proRoller = button(jobBody, "ProRoller", 168)
	rentRoller.Size = UDim2.new(0.5, -20, 0, 44)
	buyRoller.Size = rentRoller.Size
	buyRoller.Position = UDim2.new(0.5, 4, 0, 168)
	for _, b in { rentRoller, buyRoller, proRoller } do
		b.TextSize, b.TextWrapped, b.Visible = 13, true, false
	end
	local swatches: { TextButton } = {}
	for index, colorId in { "rose", Config.colorId, "mint" } do
		local b = Instance.new("TextButton")
		b.Name = if colorId == Config.colorId
			then "WarmWhite"
			elseif colorId == "rose" then "Rose"
			else "Mint"
		b.Position = UDim2.new((index - 1) / 3, 2, 0, 0)
		b.Size = UDim2.new(1 / 3, -4, 1, 0)
		b.TextSize = 13
		b.Font = Enum.Font.GothamMedium
		b.TextColor3 = Color3.fromRGB(26, 43, 43)
		b.BackgroundColor3 = Color3.new(table.unpack(Config.palette[colorId] or Config.color))
		b.Parent = colors
		table.insert(swatches, b)
	end
	local map = MapController.start(screen, homePanel, language)
	local results, resultHeading, resultContinue, resultBody = panel("ResultsPanel")
	resultContinue.Name = "Continue"
	resultHeading.Size = UDim2.new(1, -90, 0, 36)
	resultBody.CanvasSize = UDim2.fromOffset(0, 388)
	local resultLimit = results:FindFirstChildOfClass("UISizeConstraint")
	assert(resultLimit, "Result size constraint missing")
	resultLimit.MaxSize = Vector2.new(520, 488)
	local comparison = ResultScene.start(resultBody)
	results:GetPropertyChangedSignal("Visible"):Connect(function()
		if not results.Visible then
			comparison.render(nil, "")
		end
	end)
	local resultClose = button(results, "Close", 12)
	resultClose.Position = UDim2.new(1, -60, 0, 12)
	resultClose.Size = UDim2.fromOffset(44, 44)
	resultClose.Text = "×"
	local before = text(resultBody, "Before", 92, 24, 13)
	before.Size = UDim2.new(0.5, -20, 0, 24)
	before.BackgroundTransparency = 0
	before.BackgroundColor3 = Color3.fromRGB(145, 148, 140)
	before.TextColor3 = Color3.fromRGB(26, 43, 43)
	local after = text(resultBody, "After", 92, 24, 13)
	after.Position = UDim2.new(0.5, 4, 0, 92)
	after.Size = UDim2.new(0.5, -20, 0, 24)
	after.BackgroundTransparency = 0
	after.BackgroundColor3 = Color3.new(table.unpack(Config.color))
	after.TextColor3 = Color3.fromRGB(26, 43, 43)
	local afterGradient = Instance.new("UIGradient")
	afterGradient.Enabled, afterGradient.Parent = false, after
	local resultMoney = text(resultBody, "Dollars", 0, 36, 24)
	resultMoney.Size = UDim2.new(0.5, -20, 0, 36)
	local resultXP = text(resultBody, "XP", 0, 36, 14)
	resultXP.Position, resultXP.Size = UDim2.new(0.5, 4, 0, 0), UDim2.new(0.5, -20, 0, 36)
	local resultQuality = text(resultBody, "Quality", 40, 44, 13)
	local resultHint = text(resultBody, "Hint", 264, 112, 13)
	local shownOperation: string? = nil
	resultClose.Activated:Connect(function()
		results.Visible = false
	end)

	local abandon: Abandon.API? = nil
	local acceptancePending: () -> boolean = function(): boolean
		return false
	end
	local function currentHomeCue(): HomeObjective.Cue?
		local s = state
		if
			s == nil
			or not s.available
			or (s.phase ~= "Offer" and s.phase ~= "Completed")
			or player:GetAttribute("ProfileStatus") ~= "Ready"
			or player:GetAttribute("OnboardingStep") ~= "DONE"
			or screen:GetAttribute("Building") == true
			or travelGoal() ~= nil
			or acceptancePending()
			or (abandon and abandon.pending())
			or (lastError ~= nil and os.clock() < errorUntil)
		then
			return nil
		end
		return getHomeObjective()
	end
	local function send(actionName: string, fields: { [string]: unknown }?): ()
		if ((abandon and abandon.pending()) or acceptancePending()) and actionName ~= "sync" then
			return
		end
		local data: { [string]: unknown } = fields or {}
		data.action = actionName
		local s = state
		if s then
			data.jobId = s.jobId
			data.workId = s.workId
		end
		command:FireServer(data)
	end
	local offers = JobOffers.start(
		jobs,
		jobBody,
		back,
		language,
		function(id: string, previousJobId: string, requestId: string)
			stopTravel()
			-- Retry must retain the original baseline, rather than taking IDs from newer UI state.
			command:FireServer({
				action = "accept",
				offerId = id,
				jobId = previousJobId,
				requestId = requestId,
			})
		end,
		function(): boolean
			return player:GetAttribute("ProfileStatus") == "Ready"
		end
	)
	acceptancePending = offers.pending
	local renderDistrict = require("./DistrictJobsController").start(
		jobs,
		heading,
		player,
		stateEvent,
		t,
		function()
			return state ~= nil
				and state.available
				and player:GetAttribute("OnboardingStep") == "DONE"
				and player:GetAttribute("ProfileStatus") == "Ready"
				and not acceptancePending()
				and not (abandon and abandon.pending())
		end,
		routeDistrict,
		function(kind: "Repair" | "Lamp" | "Workshop" | "Courier" | "Moving", token: string)
			districtCommand:FireServer(
				if kind == "Lamp"
					then "abandonLamp"
					elseif kind == "Workshop" then "abandonWorkshop"
					elseif kind == "Courier" then "abandonCourier"
					elseif kind == "Moving" then "abandonMoving"
					else "abandonDoor",
				token
			)
		end
	)
	local painter = PaintController.start(screen, send, language)
	local interaction: ClientInteraction.API
	local guide: FirstSteps.API
	local function hidePanels(): ()
		if abandon then
			abandon.hide()
		end
		jobs.Visible = false
		map.hide()
		results.Visible = false
		interaction.hide()
		guide.hide()
	end
	local function returnPhone(): ()
		if offers.back() then
			return
		end
		hidePanels()
		homePanel.Visible = true
	end
	back.Activated:Connect(returnPhone)
	local function currentWall(): BasePart?
		local s = state
		if s == nil or s.location == nil then
			return nil
		end
		local folder = workspace:FindFirstChild("Homes")
		local room = if folder then folder:FindFirstChild(s.location) else nil
		local wall = if room then room:FindFirstChild(s.wallName or "PaintableWall") else nil
		return if wall and wall:IsA("BasePart") then wall else nil
	end
	local function preparationPending(): boolean
		local s = state
		return s ~= nil
			and s.phase == "Prepare"
			and (
				(s.preparedCount or 0) < (s.preparationRequired or 0)
				or s.coverStage == "Pickup"
				or s.coverStage == "Cover"
			)
	end
	local function phaseTitleKey(phase: string): string
		return if phase == "Painting"
				and state
				and state.paintPass == "Primer"
			then "primerApply"
			elseif phase == "Painting" and state and state.paintPass == "Coat1" then "coatOneApply"
			elseif phase == "Painting" and state and state.paintPass == "Coat2" then "coatTwoApply"
			elseif phase == "Prepare" and preparationPending() then (if state
					and state.coverStage == "Pickup"
				then "coverPickupTitle"
				elseif state and state.coverStage == "Cover" then "coverApplyTitle"
				else "jobScrape")
			else phaseKeys[phase] or "jobOffer"
	end
	local function activate(): ()
		if acceptancePending() then
			hideHousing()
			hidePanels()
			homePanel.Visible, jobs.Visible = false, true
			offers.show()
			send("sync", nil)
			return
		end
		if abandon and abandon.pending() then
			hideHousing()
			hidePanels()
			homePanel.Visible = false
			abandon.resume()
			return
		end
		local travel = travelGoal()
		if travel then
			if travel.available and player:GetAttribute("ProfileStatus") == "Ready" then
				if travel.near then
					if Goals.isDistrict(travel.kind) then
						stopTravel()
					else
						homeAction(if travel.kind == "Home" then "Room" else "Shop")
					end
				else
					jobs.Visible = false
					map.show()
				end
			end
			return
		end
		local s = state
		if s == nil or not s.available then
			return
		end
		if
			s.phase == "Completed"
			and (
				player:GetAttribute("OnboardingStep") == "BUY"
				or player:GetAttribute("OnboardingStep") == "PLACE"
			)
		then
			homeAction(
				if player:GetAttribute("OnboardingStep") == "BUY" then "Shop" else "Furniture"
			)
		elseif s.phase == "Offer" or s.phase == "Completed" then
			homePanel.Visible, jobs.Visible = false, true
			map.hide()
			offers.show()
			send("sync", nil)
		elseif not nearWall then
			jobs.Visible = false
			map.show()
		elseif s.phase == "ChooseMaterial" or preparationPending() then
			homePanel.Visible, jobs.Visible = false, true
			map.hide()
		elseif s.phase == "Painting" then
			if not Coats.entryAllowed(s) then
				return
			end
			local wall = currentWall()
			if wall then
				hidePanels()
				homePanel.Visible = false
				painter.enter(wall, s)
			end
		else
			local a = ({
				Inspect = "talk",
				Prepare = "prepare",
				SurfaceReady = "nextSurface",
				Ready = "talk",
			})[s.phase]
			if a then
				send(a, nil)
			end
		end
	end
	interaction = ClientInteraction.start(screen, language, function()
		stopTravel()
		hideHousing()
		guide.hide()
		painter.stop()
		jobs.Visible, results.Visible, homePanel.Visible = false, false, false
		map.hide()
	end, function(a: string)
		if a == "palette" or a == "paint" then
			activate()
		else
			send(a, nil)
		end
	end)
	guide = FirstSteps.start(screen, language, function()
		hideHousing()
		painter.stop()
		interaction.hide()
		jobs.Visible, results.Visible, homePanel.Visible = false, false, false
		map.hide()
	end, function(target: string): boolean
		if target == "Jobs" then
			stopTravel()
			homePanel.Visible, jobs.Visible = false, true
			offers.show()
			send("sync", nil)
		elseif target == "Phone" then
			homePanel.Visible = true
		elseif target == "Current" then
			stopTravel()
			activate()
		else
			homeAction(target)
			if Goals.isDistrict(target) then
				local goal = travelGoal()
				return goal ~= nil and goal.kind == target
			end
		end
		return true
	end)
	local function activateObjective(): ()
		if currentHomeCue() then
			homeAction("Room")
		else
			activate()
		end
	end
	local navigation = Navigation.start(screen, activateObjective)
	local function revealActions(): ()
		if jobs.Visible then
			local phase = if state then state.phase else "Offer"
			local bottom = if phase == "ChooseMaterial"
					and state
					and state.proRoller
				then 264
				elseif
					phase == "Offer"
					or phase == "Completed"
					or phase == "ChooseMaterial"
				then 212
				else 268
			jobBody.CanvasPosition = Vector2.new(0, math.max(0, bottom - jobBody.AbsoluteSize.Y))
		end
	end
	jobs:GetPropertyChangedSignal("Visible"):Connect(revealActions)
	jobBody:GetPropertyChangedSignal("AbsoluteSize"):Connect(revealActions)
	local function stepHint(phase: string): string
		local priming = phase == "Painting" and state ~= nil and state.paintPass == "Primer"
		local coating = phase == "Painting" and state ~= nil and Coats.needsValidPass(state)
		if lastError and os.clock() < errorUntil then
			if priming and lastError == "Coverage" and nearWall then
				return t("primerMissingHint")
			end
			if lastError == "Color" then
				local id = if state then state.requiredColorId or Config.colorId else Config.colorId
				return string.format(t("contractMaterial"), t(Config.colorKeys[id] or "warmWhite"))
					.. " · "
					.. t("colorRetry")
			end
			return t("jobError" .. lastError)
		end
		if phase == "Offer" then
			return t(if acceptancePending() then "acceptPendingStatus" else "offerHint")
		end
		if phase == "Completed" then
			return t(
				if player:GetAttribute("OnboardingStep") == "BUY"
					then "firstPurchaseHint"
					elseif
						player:GetAttribute("OnboardingStep") == "PLACE"
					then "firstPlacementHint"
					else "doneHint"
			)
		end
		if state and state.canTouchUp and state.near then
			return t(
				if phase == "SurfaceReady" then "nextSurfaceTouchUpHint" else "handoverTouchUpHint"
			)
		end
		if phase == "Prepare" and state then
			if
				(state.coverStage == "Pickup" or state.coverStage == "Cover")
				and state.coverTargetReady ~= true
			then
				return t("coverUnavailableHint")
			end
			if state.coverStage == "Pickup" then
				return t("coverPickupHint")
			elseif state.coverStage == "Cover" then
				return t("coverApplyHint")
			end
		end
		if not nearWall then
			return t(
				if state and state.checkpointSaved then "jobCheckpointRoute" else "jobRouteHint"
			)
		end
		if priming then
			return t("primerHint")
		end
		if coating and state then
			return t(
				if not Coats.validSnapshot(state)
					then "coatWaiting"
					elseif state.paintPass == "Coat1" then "coatOneHint"
					else "coatTwoHint"
			)
		end
		if phase == "ChooseMaterial" then
			local id = if state then state.requiredColorId or Config.colorId else Config.colorId
			return string.format(t("contractMaterial"), t(Config.colorKeys[id] or "warmWhite"))
		end
		if preparationPending() then
			return string.format(
				t("scrapeHint"),
				if state then state.preparedCount or 0 else 0,
				if state then state.preparationRequired or 0 else 0
			)
		end
		local hints = {
			Inspect = "meetClientHint",
			Prepare = "prepareHint",
			ChooseMaterial = "colorHint",
			Painting = "paintHint",
			SurfaceReady = "nextSurfaceHint",
			Ready = "handoverClientHint",
		}
		return t(hints[phase] or "jobRouteHint")
	end
	local function render(): ()
		local s = state
		if abandon then
			abandon.render(s)
		end
		offers.render(s)
		renderDistrict()
		interaction.render(s)
		guide.render(s)
		local phase = if s then s.phase else "Offer"
		heading.Text = t("jobs")
		back.Text = t("backHome")
		local quote = if phase == "ChooseMaterial" and s then s.proRoller else nil
		local offset = if quote then 52 else 0
		local ready = player:GetAttribute("ProfileStatus") == "Ready"
		local planCaption = workPlan.render(s, ready, offset)
		local coatBlocked = s ~= nil and not Coats.entryAllowed(s)
		description.Text = t(if coatBlocked then "coatWaiting" else phaseTitleKey(phase))
		if phase == "ChooseMaterial" then
			description.Text ..= "\n" .. stepHint(phase)
		end
		progress.Text = if coatBlocked
			then t("coatWaiting")
			elseif planCaption then planCaption
			elseif phase == "Offer" then "$" .. (if s then s.reward else 0)
			elseif phase == "Completed" then "+$" .. (if s then s.reward else 0)
			else string.format(
				"%d%%",
				math.floor((if s then s.count else 0) / (Config.columns * Config.rows) * 100)
			)
		if
			not planCaption
			and s
			and (s.surfaceTotal or 1) > 1
			and phase ~= "Completed"
			and phase ~= "Offer"
		then
			progress.Text = string.format(
				t("surfaceProgress"),
				s.surfaceIndex or 1,
				s.surfaceTotal or 1
			) .. " · " .. progress.Text
		end
		hint.Text = stepHint(phase)
		hint.Visible = phase ~= "ChooseMaterial"
		tools.Visible = phase == "ChooseMaterial"
		for index, b in toolButtons do
			local id = if index == 1 then "basic" else "wide"
			local xp = if s then s.paintingXP or 0 else 0
			b.Text = t(if id == "basic" then "basicRoller" else "wideRoller")
				.. (
					if s and s.toolId == id
						then " " .. t("toolSelected")
						elseif id == "wide" and xp < Config.wideRollerXP then " · "
							.. Config.wideRollerXP
							.. " XP"
						else ""
				)
			b.Active = s ~= nil
				and s.available
				and phase == "ChooseMaterial"
				and (id == "basic" or xp >= Config.wideRollerXP)
			b.AutoButtonColor, b.BackgroundTransparency = b.Active, if b.Active then 0 else 0.6
		end
		colors.Position = UDim2.fromOffset(16, 168 + offset)
		cancel.Position = UDim2.fromOffset(16, 224 + offset)
		local canUsePro = s ~= nil
			and s.available
			and s.near
			and ready
			and not (abandon and abandon.pending())
			and not acceptancePending()
		if quote then
			rentRoller.Text = string.format(t("rentProRoller"), quote.rent)
			buyRoller.Text = string.format(t("buyProRoller"), quote.buy)
			proRoller.Text = t("proRoller")
				.. (if s and s.toolId == "pro" then " " .. t("toolSelected") else "")
		end
		rentRoller.Visible = quote ~= nil and not quote.access
		buyRoller.Visible = rentRoller.Visible
		proRoller.Visible = quote ~= nil and quote.access
		rentRoller.Active = canUsePro
			and quote ~= nil
			and not quote.access
			and quote.dollars >= quote.rent
		buyRoller.Active = canUsePro
			and quote ~= nil
			and not quote.access
			and quote.dollars >= quote.buy
		proRoller.Active = canUsePro and proRoller.Visible
		for _, b in { rentRoller, buyRoller, proRoller } do
			b.AutoButtonColor, b.BackgroundTransparency = b.Active, if b.Active then 0 else 0.6
		end
		cancel.Text = t("cancelJob")
		cancel.Visible = phase ~= "Offer" and phase ~= "Completed"
		cancel.Active = s ~= nil
			and s.available
			and player:GetAttribute("ProfileStatus") == "Ready"
			and not (abandon and abandon.pending())
			and not acceptancePending()
		cancel.AutoButtonColor = cancel.Active
		colors.Visible = phase == "ChooseMaterial"
		action.Visible = not colors.Visible
		action.Text = t(actions[phase] or "acceptJob")
		action.Active = s ~= nil
			and s.available
			and not (abandon and abandon.pending())
			and not preparationPending()
			and (not coatBlocked or not nearWall)
		action.AutoButtonColor = action.Active
		touchUp.Visible = s ~= nil and s.canTouchUp == true
		touchUp.Active = touchUp.Visible and cancel.Active and s ~= nil and s.near
		touchUp.AutoButtonColor, touchUp.BackgroundTransparency =
			touchUp.Active, if touchUp.Active then 0 else 0.6
		touchUp.Text = t("jobTouchUp")
		action.Size = if touchUp.Visible
			then UDim2.new(0.5, -20, 0, 44)
			else UDim2.new(1, -32, 0, 44)
		action.TextWrapped = touchUp.Visible
		for index, b in swatches do
			b.Text = t(({ "rose", "warmWhite", "mint" })[index])
			b.Active = s ~= nil and s.available
		end
		map.render()
		painter.render()
		local travel = travelGoal()
		local homeCue = currentHomeCue()
		local onboarding = player:GetAttribute("OnboardingStep")
		local nextKey = if phase == "Completed" and onboarding == "BUY"
			then "shopTitle"
			elseif phase == "Completed" and onboarding == "PLACE" then "furnitureApp"
			elseif preparationPending() then "viewPreparation"
			elseif coatBlocked then "coatWaiting"
			elseif phase == "Painting" and s and s.paintPass == "Primer" then "primerApply"
			elseif phase == "Painting" and s and s.paintPass == "Coat1" then "coatOneApply"
			elseif phase == "Painting" and s and s.paintPass == "Coat2" then "coatTwoApply"
			else actions[phase] or "openJobs"
		navigation.render(
			t(
				if travel
					then (if not travel.near
						then "openMap"
						elseif Goals.isDistrict(travel.kind) then "stopWorkshopRoute"
						elseif travel.kind == "Home" then "roomPlan"
						else "openShop")
					elseif homeCue then "roomPlan"
					elseif s and s.destination and not nearWall then "openMap"
					else nextKey
			),
			if travel
				then travel.available
				else s ~= nil
					and s.available
					and (not coatBlocked or not nearWall or homeCue ~= nil)
		)
		action.Text = t(nextKey)
		if preparationPending() then
			action.Text = if s and s.coverStage == "Pickup"
				then t("coverPickupTitle")
				elseif s and s.coverStage == "Cover" then t("coverApplyTitle")
				else string.format(
					t("scrapeProgress"),
					if s then s.preparedCount or 0 else 0,
					if s then s.preparationRequired or 0 else 0
				)
		end
		resultHeading.Text = t("resultTitle")
		before.Text, after.Text = t("resultBefore"), t("resultAfter")
		local receipt = if s then s.result else nil
		resultMoney.Text = if receipt then string.format("+$%d", receipt.dollars) else ""
		resultXP.Text = if receipt then string.format(t("resultXP"), receipt.xp) else ""
		resultQuality.Text = t("resultAccepted")
		local mastery = Mastery.evaluate(
			if s then s.paintingXP else nil,
			if s then s.offers else nil,
			s ~= nil and s.available,
			if receipt then receipt.xp else nil
		)
		local firstHome = onboarding == "BUY" or onboarding == "PLACE"
		resultHint.Text = if firstHome
			then t("resultNext")
			elseif mastery.ready then (if mastery.nextId
				then Mastery.goalText(mastery, language())
				else t("masteryRepeatHint"))
			else t("offerWaiting")
		for _, opened in mastery.opened do
			resultHint.Text = string.format(t("masteryOpened"), t(opened.titleKey))
				.. "\n"
				.. resultHint.Text
		end
		if mastery.wideJustUnlocked then
			resultHint.Text = t("wideUnlockedResult") .. "\n" .. resultHint.Text
		end
		if receipt and receipt.baseDollars and (receipt.perfectBonus or 0) > 0 then
			resultHint.Text = string.format(
				t("perfectTipPaid"),
				receipt.baseDollars,
				receipt.perfectBonus
			) .. "\n" .. resultHint.Text
		end
		local required = if receipt and receipt.primaryColorId
			then receipt.primaryColorId
			elseif s then s.requiredColorId or Config.colorId
			else Config.colorId
		local secondary = if receipt then receipt.secondaryColorId else nil
		local primary = Color3.new(table.unpack(Config.palette[required] or Config.color))
		afterGradient.Enabled = secondary ~= nil
		after.BackgroundColor3 = if secondary then Color3.new(1, 1, 1) else primary
		if secondary then
			afterGradient.Color = ColorSequence.new(
				primary,
				Color3.new(table.unpack(Config.palette[secondary] or Config.color))
			)
			after.Text, resultQuality.Text = t("resultAfterDuo"), t("resultAcceptedDuo")
		end
		local quality = Finish.evaluate(if receipt then receipt.finish else nil)
		if quality then
			resultQuality.Text = string.format(t("finish" .. quality.grade), quality.percent)
				.. "\n"
				.. (
					if #quality.surfaces == 2
						then string.format(
							t("finishWallScores"),
							quality.surfaces[1],
							quality.surfaces[2]
						)
						else t("finishPaid")
				)
		end
		comparison.render(
			if results.Visible and s and s.available then receipt else nil,
			t("finishLegacy")
		)
		resultContinue.Text = t(
			if onboarding == "BUY"
				then "shopTitle"
				elseif onboarding == "PLACE" then "furnitureApp"
				elseif mastery.ready and mastery.recommendedId then "masteryView"
				else "openJobs"
		)
		resultContinue.Active = s ~= nil
			and not acceptancePending()
			and s.available
			and s.phase == "Completed"
			and receipt ~= nil
			and player:GetAttribute("ProfileStatus") == "Ready"
		resultContinue.AutoButtonColor = resultContinue.Active
		screen:SetAttribute("HomeObjectiveQuiet", homeCue ~= nil)
		screen:SetAttribute("JobHintError", lastError ~= nil and os.clock() < errorUntil)
		local objective = screen:FindFirstChild("Objective")
		if
			objective
			and objective:IsA("Frame")
			and player:GetAttribute("ProfileStatus") == "Ready"
		then
			local label = objective:FindFirstChild("Title")
			local detail = objective:FindFirstChild("Hint")
			if label and label:IsA("TextLabel") then
				label.Text = if homeCue
					then (if homeCue.kind == "Ready"
						then t("homeHudReady")
						else string.format(
							t("homeHud" .. homeCue.kind),
							homeCue.placed,
							homeCue.total
						))
					else t(
						if travel
							then (if Goals.isDistrict(travel.kind)
								then travel.labelKey
								elseif travel.kind == "Home" then (if travel.near
									then "arrivedHome"
									else "goToHome")
								else (if travel.near then "arrivedShop" else "goToShop"))
							elseif s and s.destination and not nearWall then "goToClient"
							else phaseTitleKey(phase)
					)
			end
			if travel and travel.address and label and label:IsA("TextLabel") then
				label.Text ..= " №" .. travel.address
			end
			if detail and detail:IsA("TextLabel") then
				detail.Text = if homeCue
					then t("homeHudHint")
					elseif travel then t(
						if Goals.isDistrict(travel.kind)
							then (if travel.actionKey
									and travel.actionKey ~= "districtPrompt"
									and travel.actionKey ~= "workshopPrompt"
								then travel.actionKey
								elseif travel.near then travel.actionKey or "districtPrompt"
								elseif travel.kind == "Workshop" then "workshopWalk"
								else "districtWalk")
							elseif travel.kind == "Home" then (if travel.near
								then "homeArrivalHint"
								else "homeRouteHint")
							else (if travel.near then "shopArrivalHint" else "shopRouteHint")
					)
					else stepHint(phase)
			end
		end
	end
	action.Activated:Connect(activate)
	touchUp.Activated:Connect(function()
		if jobs.Visible and jobBody.Visible and touchUp.Active then
			send("touchUp", nil)
		end
	end)
	resultContinue.Activated:Connect(function()
		local s = state
		if
			not results.Visible
			or acceptancePending()
			or s == nil
			or not s.available
			or s.phase ~= "Completed"
			or s.result == nil
			or player:GetAttribute("ProfileStatus") ~= "Ready"
		then
			return
		end
		results.Visible = false
		local step = player:GetAttribute("OnboardingStep")
		if step == "BUY" or step == "PLACE" then
			homeAction(if step == "BUY" then "Shop" else "Furniture")
		else
			local mastery = Mastery.evaluate(s.paintingXP, s.offers, s.available, s.result.xp)
			stopTravel()
			hideHousing()
			hidePanels()
			homePanel.Visible, jobs.Visible = false, true
			offers.show(mastery.recommendedId)
			render()
		end
	end)
	abandon = Abandon.start(screen, language, function(jobId: string, workId: string)
		command:FireServer({ action = "cancel", jobId = jobId, workId = workId })
	end, function(waiting: boolean)
		jobs.Visible, homePanel.Visible = not waiting, waiting
	end)
	cancel.Activated:Connect(function()
		if
			not jobs.Visible
			or not cancel.Active
			or state == nil
			or state.phase == "Offer"
			or state.phase == "Completed"
		then
			return
		end
		hideHousing()
		hidePanels()
		homePanel.Visible = false
		painter.stop()
		if abandon then
			abandon.ask(state)
		end
	end)
	for index, b in swatches do
		b.Activated:Connect(function()
			local fields: { [string]: unknown } =
				{ color = ({ "rose", Config.colorId, "mint" })[index] }
			send("choose", fields)
		end)
	end
	for index, b in toolButtons do
		b.Activated:Connect(function()
			if b.Active then
				local fields: { [string]: unknown } =
					{ toolId = if index == 1 then "basic" else "wide" }
				send("tool", fields)
			end
		end)
	end
	rentRoller.Activated:Connect(function()
		if rentRoller.Active then
			send("rentRoller", nil)
		end
	end)
	buyRoller.Activated:Connect(function()
		if buyRoller.Active then
			send("buyRoller", nil)
		end
	end)
	proRoller.Activated:Connect(function()
		if proRoller.Active then
			local fields: { [string]: unknown } = { toolId = "pro" }
			send("tool", fields)
		end
	end)
	local inspectingNook = false
	stateEvent.OnClientEvent:Connect(function(s: Types.Snapshot)
		local old = state
		if old == nil or old.phase ~= s.phase then
			lastError = nil
		end
		if s.error then
			lastError, errorUntil = s.error, os.clock() + 4
			local deadline = errorUntil
			task.delay(4, function()
				if errorUntil == deadline and screen.Parent ~= nil then
					render()
				end
			end)
		end
		state = s
		if s.available then
			if inspectingNook and s.phase == "Offer" and s.jobId == "" then
				homeAction("Renovation")
			end
			inspectingNook = s.contractId == "paint-nook-v1" and s.phase == "Ready"
		end
		local wasPainting = painter.isActive()
		painter.update(s)
		if s.phase == "Inspect" and old and (old.phase == "Offer" or old.phase == "Completed") then
			hidePanels()
			homePanel.Visible = false
		end
		if
			s.phase == "ChooseMaterial"
			and old
			and (
				old.phase == "SurfaceReady"
				or (
					old.phase == "Painting"
					and old.paintPass == "Primer"
					and s.available
					and old.jobId == s.jobId
					and old.workId ~= s.workId
				)
			)
		then
			hidePanels()
			homePanel.Visible = false
			if s.near then
				jobs.Visible = true
			else
				map.show()
			end
		end
		if
			wasPainting
			and old
			and old.phase == "Painting"
			and old.paintPass == "Coat1"
			and s.paintPass == "Coat2"
			and old.jobId == s.jobId
			and old.workId ~= s.workId
			and Coats.validSnapshot(s)
		then
			hidePanels()
			homePanel.Visible = false
			if s.near then
				jobs.Visible = true
			else
				map.show()
			end
		end
		if
			s.phase == "Painting"
			and old
			and old.jobId == s.jobId
			and Coats.entryAllowed(s)
			and (
				if s.touchingUp
					then jobs.Visible and old.canTouchUp and old.workId ~= s.workId
					else old.phase == "ChooseMaterial"
						or old.phase == "Ready"
						or old.phase == "SurfaceReady"
			)
		then
			local wall = currentWall()
			if wall and s.near then
				hidePanels()
				homePanel.Visible = false
				painter.enter(wall, s)
			end
		end
		local result = s.result
		if result and s.available and result.operationId ~= shownOperation then
			hidePanels()
			homePanel.Visible = false
			resultBody.CanvasPosition = Vector2.zero
			results.Visible = true
			shownOperation = result.operationId
		elseif result == nil then
			results.Visible = false
		end
		render()
		if old == nil or old.phase ~= s.phase or old.workId ~= s.workId then
			revealActions()
		end
	end)
	for _, rootPanel in { jobs, results } do
		for _, item in rootPanel:GetDescendants() do
			if item:IsA("GuiObject") then
				item.ZIndex = 9
			end
		end
	end
	local syncAt = 0
	RunService.RenderStepped:Connect(function()
		local s = state
		local root = if player.Character
			then player.Character:FindFirstChild("HumanoidRootPart")
			else nil
		local travel = travelGoal()
		local goal = travel or Goals.job(s, nearWall)
		local navigating = goal ~= nil
			and player:GetAttribute("ProfileStatus") == "Ready"
			and not painter.isActive()
			and not screen:GetAttribute("Building")
			and not interaction.isVisible()
			and not (abandon and (abandon.isVisible() or abandon.pending()))
		local wall = currentWall()
		local rootPart = if root and root:IsA("BasePart") then root else nil
		local close = s ~= nil
			and s.near
			and wall ~= nil
			and rootPart ~= nil
			and (wall.Position - rootPart.Position).Magnitude <= Config.maxDistance
		if close and s and (s.phase == "Inspect" or s.phase == "Ready") then
			close = s.canTalk == true
		end
		if close ~= nearWall then
			nearWall = close
			render()
		end
		local target = wall
		if wall and s and (s.phase == "Inspect" or s.phase == "Ready") then
			local room = wall.Parent
			local resident = if room then room:FindFirstChild("Resident") else nil
			local torso = if resident then resident:FindFirstChild("Torso") else nil
			if torso and torso:IsA("BasePart") then
				target = torso
			end
		end
		local preparation, preparationTarget = preparationGoal(if travel then nil else s, rootPart)
		if travel then
			local homes = workspace:FindFirstChild("Homes")
			local room = if homes and travel.roomName
				then homes:FindFirstChild(travel.roomName)
				else nil
			local shop = workspace:FindFirstChild("NeighborhoodShop")
			local destination = if Goals.isDistrict(travel.kind)
				then (if room then Sites.station(room, travel.kind) else nil)
				elseif travel.kind == "Home" then (if room
					then room:FindFirstChild("HomeSpawn")
					else nil)
				else (if shop then shop:FindFirstChild("Counter") else nil)
			target = if destination and destination:IsA("BasePart") then destination else nil
		elseif preparation then
			goal, target = preparation, preparationTarget
		elseif
			s
			and s.phase == "Prepare"
			and (s.coverStage == "Pickup" or s.coverStage == "Cover")
		then
			-- A missing replicated cover target is not the old wall destination.
			goal, target = nil, nil
		else
			goal = Goals.job(s, nearWall)
		end
		-- Only the map/marker leg changes; terminal action and acknowledged route stay on the true target.
		goal, target = PortalRoute.project(
			workspace:FindFirstChild("Homes"),
			player.UserId,
			screen:GetAttribute("VisitingOwnerId"),
			goal,
			target,
			rootPart
		)
		navigation.update(goal, target, rootPart, navigating, t)
		local home = player:GetAttribute("HomePosition")
		local routePoints, routeIndex = navigation.route()
		map.update(
			rootPart,
			if typeof(home) == "Vector3" then home else nil,
			goal,
			routePoints,
			routeIndex
		)
		interaction.step(painter.isActive() or screen:GetAttribute("Building") == true)
		guide.step(painter.isActive() or screen:GetAttribute("Building") == true)
		if
			(
				navigating
				or jobs.Visible
				or map.isVisible()
				or interaction.isVisible()
				or (abandon and abandon.pending())
				or acceptancePending()
			) and os.clock() - syncAt > 0.75
		then
			syncAt = os.clock()
			send("sync", nil)
			render()
		end
	end)
	player:GetAttributeChangedSignal("ProfileStatus"):Connect(function()
		if player:GetAttribute("ProfileStatus") == "Ready" then
			send("sync", nil)
			render()
		end
	end)
	local travelChanged = screen:GetAttributeChangedSignal("TravelState"):Connect(render)
	local homeChanged = screen:GetAttributeChangedSignal("HomeObjectiveState"):Connect(render)
	local onboardingChanged = player:GetAttributeChangedSignal("OnboardingStep"):Connect(render)
	local buildChanged = screen:GetAttributeChangedSignal("Building"):Connect(render)
	screen.Destroying:Once(function()
		travelChanged:Disconnect()
		homeChanged:Disconnect()
		onboardingChanged:Disconnect()
		buildChanged:Disconnect()
	end)
	send("sync", nil)
	return {
		render = render,
		isWorking = painter.isActive,
		suspend = function(): ()
			painter.stop()
			hidePanels()
		end,
		hide = hidePanels,
		show = function(tab: string): ()
			homePanel.Visible = false
			hidePanels()
			if tab == "Jobs" and abandon and abandon.pending() then
				abandon.resume()
				send("sync", nil)
				render()
				return
			end
			jobs.Visible = tab == "Jobs"
			if tab == "Jobs" then
				stopTravel()
				offers.show()
			end
			if tab == "Map" then
				map.show()
			end
			if tab == "Guide" then
				guide.show()
			end
			send("sync", nil)
			render()
		end,
	}
end
return Controller
