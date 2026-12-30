--!strict
local Sites = require("./DistrictSites")
local AssemblyPlan = require(game:GetService("ReplicatedStorage").Shared.AssemblyWorkPlan)
local RoutePlan = require(game:GetService("ReplicatedStorage").Shared.RouteWorkPlan)
local RepairPlan = require(game:GetService("ReplicatedStorage").Shared.RepairWorkPlan)
local ProjectPlan = require(game:GetService("ReplicatedStorage").Shared.ProjectWorkPlan)
local OfferPreview = require(game:GetService("ReplicatedStorage").Shared.DistrictOfferPreview)
local GuiService = game:GetService("GuiService")
local District = {}
type AbandonKind = "Repair" | "Lamp" | "Workshop" | "Courier" | "Moving"
type PassiveProgress = {
	keys: { string },
	states: { RoutePlan.Status },
	current: number,
	title: string?,
	labels: { string }?,
	summary: string?,
}
function District.start(
	jobs: Frame,
	heading: TextLabel,
	player: Player,
	rates: Instance,
	t: (string) -> string,
	eligible: () -> boolean,
	choose: (string) -> boolean,
	abandonOrder: (AbandonKind, string) -> ()
)
	local function button(parent: Instance, name: string): TextButton
		local b = Instance.new("TextButton")
		b.Name, b.Font, b.TextSize, b.TextWrapped = name, Enum.Font.GothamMedium, 15, true
		b.BackgroundColor3, b.TextColor3 =
			Color3.fromRGB(55, 120, 102), Color3.fromRGB(244, 239, 224)
		b.ZIndex, b.Parent = 12, parent
		return b
	end
	local open = button(jobs, "District")
	open.AnchorPoint, open.Position, open.Size =
		Vector2.new(1, 0), UDim2.new(1, -16, 0, 6), UDim2.new(0.5, -20, 0, 44)
	local page = Instance.new("Frame")
	page.Name, page.Size, page.BackgroundColor3, page.ZIndex, page.Active, page.Visible, page.Parent =
		"DistrictPage", UDim2.fromScale(1, 1), jobs.BackgroundColor3, 15, true, false, jobs
	local title = Instance.new("TextLabel")
	title.Name, title.Size, title.Position =
		"Title", UDim2.new(1, -32, 0, 40), UDim2.fromOffset(16, 4)
	title.Font, title.TextSize, title.BackgroundTransparency, title.TextColor3, title.Parent =
		Enum.Font.GothamBold, 20, 1, open.TextColor3, page
	local list = Instance.new("ScrollingFrame")
	list.Name, list.Position, list.Size =
		"List", UDim2.fromOffset(8, 48), UDim2.new(1, -16, 1, -108)
	list.BackgroundTransparency, list.BorderSizePixel, list.ScrollBarThickness, list.CanvasSize, list.Parent =
		1, 0, 4, UDim2.fromOffset(0, 518), page
	local back = button(page, "Back")
	back.Position, back.Size = UDim2.new(0, 16, 1, -54), UDim2.new(0.5, -20, 0, 44)
	local sort = button(page, "Sort")
	sort.Position, sort.Size = UDim2.new(0.5, 4, 1, -54), back.Size
	-- Read-only inline milestones; no new focus target or gameplay command.
	local workshopPlan = Instance.new("Frame")
	workshopPlan.Name, workshopPlan.BackgroundColor3 = "WorkshopPlan", Color3.fromRGB(36, 83, 73)
	workshopPlan.Active, workshopPlan.Selectable, workshopPlan.Visible = false, false, false
	workshopPlan.ZIndex, workshopPlan.Parent = 12, list
	local function planLabel(
		parent: Frame,
		name: string,
		y: number,
		height: number,
		size: number
	): TextLabel
		local label = Instance.new("TextLabel")
		label.Name, label.Position, label.Size =
			name, UDim2.fromOffset(8, y), UDim2.new(1, -16, 0, height)
		label.Font, label.TextSize = Enum.Font.GothamMedium, size
		label.TextWrapped, label.TextXAlignment = true, Enum.TextXAlignment.Left
		label.TextColor3, label.BackgroundTransparency = Color3.fromRGB(244, 239, 224), 1
		label.Active, label.Selectable, label.ZIndex, label.Parent = false, false, 13, parent
		return label
	end
	-- Prospective contracts use this page. Active plans remain
	-- on the directory; the route button is not a remote accept command.
	local offerDetails = Instance.new("Frame")
	offerDetails.Name, offerDetails.Size, offerDetails.BackgroundColor3, offerDetails.Visible, offerDetails.ZIndex, offerDetails.Parent =
		"OfferDetails", UDim2.fromScale(1, 1), page.BackgroundColor3, false, 16, page
	local detailTitle = planLabel(offerDetails, "Title", 4, 42, 16)
	detailTitle.Font = Enum.Font.GothamBold
	local detailBody = Instance.new("ScrollingFrame")
	detailBody.Name, detailBody.Position, detailBody.Size =
		"Body", UDim2.fromOffset(8, 48), UDim2.new(1, -16, 1, -108)
	detailBody.BackgroundTransparency, detailBody.BorderSizePixel, detailBody.ScrollBarThickness, detailBody.Parent =
		1, 0, 4, offerDetails
	local detailRows: { TextLabel } = {}
	for i = 1, 18 do
		-- ScrollingFrame is also a GuiObject; these rows remain passive.
		local row = Instance.new("TextLabel")
		row.Name, row.Size = "Detail" .. i, UDim2.new(1, -16, 0, 36)
		row.Font, row.TextSize, row.TextWrapped, row.TextXAlignment =
			Enum.Font.GothamMedium, 14, true, Enum.TextXAlignment.Left
		row.TextColor3, row.BackgroundTransparency, row.Active, row.Selectable, row.Visible, row.Parent =
			open.TextColor3, 1, false, false, false, detailBody
		table.insert(detailRows, row)
	end
	local detailBack, detailRoute = button(offerDetails, "Back"), button(offerDetails, "Route")
	detailBack.Position, detailBack.Size = UDim2.new(0, 16, 1, -54), UDim2.new(0.5, -20, 0, 44)
	detailRoute.Position, detailRoute.Size = UDim2.new(0.5, 4, 1, -54), detailBack.Size
	detailBack.SelectionOrder, detailRoute.SelectionOrder = 1, 2
	local detailTarget: { kind: string, raw: string, model: Instance, ownQuote: number?, ownRide: boolean? }? =
		nil
	local returnFocus, retryRoute = false, false
	local function showDetails(p: OfferPreview.Details)
		detailTitle.Text = (if p.phase == "Paid" then t("offerNextOrder") .. " · " else "")
			.. t("districtCard" .. p.kind)
		detailBack.Text = t("backOffers")
		detailRoute.Text = t(if retryRoute then "offerRouteRetry" else "districtDirections")
		detailRoute.TextSize = if retryRoute then 14 else 15
		local lines: { string } = {}
		local function line(value: string)
			table.insert(lines, value)
		end
		line(
			t("offerAddress")
				.. ": "
				.. (
					if p.address
						then string.format(
							t(
								if p.kind == "Courier"
									then "offerPostAddress"
									else "offerMoveAddress"
							),
							p.address
						)
						else t(
							if p.kind == "Repair"
								then "offerDoorAddress"
								elseif p.kind == "Lamp" then "offerLampAddress"
								elseif p.kind == "Renovation" then "offerNookAddress"
								elseif p.kind == "Atelier" then "offerAtelierAddress"
								else "offerDeskAddress"
						)
				)
		)
		line(t("offerExpectedPayout"))
		if p.kits then
			for _, q in p.kits do
				line(
					t("assemblyPlan-" .. q.kit)
						.. " · "
						.. string.format(t("offerKitRange"), q.base, q.max)
						.. (if p.featured == q.kit then " · " .. t("offerFeaturedKit") else "")
				)
			end
		elseif p.quote then
			if p.rent then
				line(string.format(t("offerRentalNet"), p.quote, p.rent))
				if p.ownQuote then
					line(string.format(t("offerOwnNet"), p.ownQuote))
				end
			else
				line(
					"$"
						.. p.quote
						.. (
							if p.kind == "Renovation" or p.kind == "Atelier"
								then " · " .. t("offerWholeProject")
								else ""
						)
				)
			end
		end
		line(t("offerRequirements"))
		if p.kind == "Workshop" then
			line(t("offerKitTools"))
			line(t("offerKitSelect"))
		elseif p.kind == "Courier" then
			line(t(if p.ownRide then "offerBikeOption" else "offerBikeProvided"))
			if p.variant == "sorted" or p.variant == "sortedCeramic" then
				line(t("offerSortRequirement"))
			end
			if p.variant == "ceramic" or p.variant == "sortedCeramic" then
				line(t("offerFragileRequirement"))
			end
		elseif p.kind == "Repair" then
			line(t("offerDoorTools"))
			if p.variant == "paired" then
				line(t("doorPairBrief"))
			elseif p.variant == "precision" then
				line(t("doorPrecisionBrief"))
			end
		elseif p.kind == "Lamp" then
			line(t("offerLampPrerequisite"))
			line(t("offerLampTools"))
		elseif p.kind == "Renovation" then
			line(t("offerNookMaterials"))
			line(t("offerProjectFinalPay"))
		elseif p.kind == "Atelier" then
			line(t("offerAtelierMaterials"))
			line(t("offerProjectFinalPay"))
		else
			line(
				t(
					if p.variant == "wardrobe"
						then "moveTallSize"
						elseif p.variant == "securedCabinet" then "offerStrapsRequirement"
						else "moveDimensions"
				)
			)
			line(t("offerRentAtHandover"))
		end
		line(t("offerPlannedStages"))
		for i, key in p.steps do
			line(tostring(i) .. ". " .. t(key))
		end
		line(t("offerAcceptAtStation"))
		assert(#lines <= #detailRows, "Offer details exceeded layout row capacity")
		local y = 0
		for i, row in detailRows do
			local value = lines[i]
			row.Visible = value ~= nil
			if value then
				row.Text = value
				local height = if (utf8.len(value) or #value) > 55 then 58 else 44
				row.Position, row.Size = UDim2.fromOffset(8, y), UDim2.new(1, -16, 0, height)
				y += height
			else
				row.Text = ""
			end
		end
		detailBody.CanvasSize = UDim2.fromOffset(0, y + 4)
	end
	local planTitle = planLabel(workshopPlan, "Title", 4, 34, 15)
	planTitle.Font = Enum.Font.GothamBold
	local planRows: { TextLabel } = {}
	local planHeight = 38
	-- Build and functional verification can wrap in the narrow phone layout.
	for i, height in { 24, 24, 36, 36, 24 } do
		planRows[i] = planLabel(workshopPlan, "Step" .. i, planHeight, height, 14)
		planHeight += height
	end
	local planSummary = planLabel(workshopPlan, "Summary", planHeight, 34, 14)
	planHeight += 38
	workshopPlan.Size = UDim2.new(1, -16, 0, planHeight)
	local function showWorkshopPlan(): boolean
		local homes = workspace:FindFirstChild("Homes")
		local room = if homes then homes:FindFirstChild("Home_" .. player.UserId) else nil
		local bench = if room and room:GetAttribute("OwnerUserId") == player.UserId
			then room:FindFirstChild("StoolBench")
			else nil
		if not bench then
			return false
		end
		local plan = AssemblyPlan.evaluate({
			raw = bench:GetAttribute("AssemblyPlan"),
			token = bench:GetAttribute("CancelToken"),
			phase = bench:GetAttribute("Phase"),
			kit = bench:GetAttribute("Kit"),
			step = bench:GetAttribute("Step"),
			mistakes = bench:GetAttribute("Mistakes"),
			quote = bench:GetAttribute("Quote"),
		})
		if not plan then
			return false
		end
		planTitle.Text =
			string.format(t("assemblyPlanTitle"), t("assemblyPlan-" .. plan.kit), plan.completed)
		local details = {
			t("assemblyPlanUnpack"),
			t("assemblyPlanRead"),
			string.format(t("assemblyPlanBuild-" .. plan.kit), plan.units, plan.totalUnits),
			t("assemblyPlanCheck-" .. plan.kit),
			t("assemblyPlanHandover"),
		}
		for i, row in planRows do
			local status = plan.states[i]
			row.Text = t("workPlan" .. status) .. " · " .. details[i]
			row.Font = if status == "Current" then Enum.Font.GothamBold else Enum.Font.GothamMedium
		end
		planSummary.Text = string.format(t("assemblyPlanQuote"), plan.mistakes, plan.quote)
		return true
	end
	-- Fixed, passive rows can also describe other district work without adding
	-- focus targets, route commands, or a render subscription.
	local function passivePlan(
		name: string,
		maxRows: number,
		resolve: () -> PassiveProgress?,
		withSummary: boolean?
	)
		local block = Instance.new("Frame")
		block.Name, block.BackgroundColor3 = name, workshopPlan.BackgroundColor3
		block.Active, block.Selectable, block.Visible = false, false, false
		block.ZIndex, block.Parent = 12, list
		local headingLabel = planLabel(block, "Title", 4, 34, 15)
		headingLabel.Font = Enum.Font.GothamBold
		local rows: { TextLabel } = {}
		local rowHeight = 36
		for i = 1, maxRows do
			rows[i] = planLabel(block, "Step" .. i, 38 + (i - 1) * rowHeight, rowHeight, 14)
		end
		local summary = if withSummary
			then planLabel(block, "Summary", 38 + maxRows * rowHeight, 38, 14)
			else nil
		local function hide()
			block.Visible = false
		end
		local function place(y: number): number
			local progress = resolve()
			if not progress or #progress.keys > maxRows then
				hide()
				return y
			end
			headingLabel.Text = progress.title
				or (
					t("workPlanTitle")
					.. " · "
					.. string.format(t("workPlanStep"), progress.current, #progress.keys)
				)
			for i, row in rows do
				local key, status = progress.keys[i], progress.states[i]
				row.Visible = key ~= nil and status ~= nil
				if key and status then
					local label = if progress.labels then progress.labels[i] else t(key)
					row.Text = t("workPlan" .. status) .. " · " .. label
					row.Font = if status == "Current"
						then Enum.Font.GothamBold
						else Enum.Font.GothamMedium
				end
			end
			local height = 42 + #progress.keys * rowHeight
			if summary then
				summary.Visible = progress.summary ~= nil
				if progress.summary then
					summary.Position, summary.Text =
						UDim2.fromOffset(8, height - 4), progress.summary
					height += 38
				end
			end
			block.Position, block.Size = UDim2.fromOffset(8, y), UDim2.new(1, -16, 0, height)
			block.Visible = true
			return y + height + 6
		end
		return { place = place, hide = hide }
	end
	local function routeProgress(kind: "Courier" | "Moving"): PassiveProgress?
		local homes = workspace:FindFirstChild("Homes")
		local room = if homes then homes:FindFirstChild("Home_" .. player.UserId) else nil
		if not room or room:GetAttribute("OwnerUserId") ~= player.UserId then
			return nil
		end
		local route = room:FindFirstChild(kind)
		local part, stage = Sites.station(room, kind)
		if not route or not part then
			return nil
		end
		local progress = RoutePlan.evaluate({
			raw = route:GetAttribute("RoutePlan"),
			token = route:GetAttribute("CancelToken"),
			kind = kind,
			phase = route:GetAttribute("Phase"),
			stage = stage,
			address = route:GetAttribute("Address"),
			quote = route:GetAttribute("OfferPay"),
			rent = route:GetAttribute("Rent"),
			across = route:GetAttribute("AcrossStreet"),
			sortRequired = route:GetAttribute("SortRequired"),
			fragile = route:GetAttribute("Fragile"),
			tall = route:GetAttribute("Tall"),
			strapsRequired = route:GetAttribute("StrapsRequired"),
			template = route:GetAttribute("Template"),
		})
		return if progress
			then { keys = progress.keys, states = progress.states, current = progress.current }
			else nil
	end
	local courierPlan = passivePlan("CourierPlan", 7, function()
		return routeProgress("Courier")
	end)
	local movingPlan = passivePlan("MovingPlan", 7, function()
		return routeProgress("Moving")
	end)
	local function repairProgress(kind: "Door" | "Lamp"): PassiveProgress?
		local homes = workspace:FindFirstChild("Homes")
		local room = if homes then homes:FindFirstChild("Home_" .. player.UserId) else nil
		if not room or room:GetAttribute("OwnerUserId") ~= player.UserId then
			return nil
		end
		local station = room:FindFirstChild(if kind == "Door" then "RepairDoor" else "LampBench")
		local part, phase = Sites.station(room, if kind == "Door" then "Repair" else "Lamp")
		if not station or not part then
			return nil
		end
		local progress = RepairPlan.evaluate({
			raw = station:GetAttribute("RepairPlan"),
			token = station:GetAttribute("CancelToken"),
			kind = kind,
			phase = phase,
			round = station:GetAttribute("RepairRound"),
			paired = if kind == "Door" then station:GetAttribute("Paired") else nil,
			quote = station:GetAttribute("OfferPay"),
			action = if kind == "Lamp" then station:GetAttribute("RouteAction") else nil,
		})
		if not progress then
			return nil
		end
		local labels = {}
		for i, key in progress.keys do
			local caption = t(key)
			if progress.totals[i] > 1 then
				caption ..= string.format(" · %d/%d", progress.counts[i], progress.totals[i])
			end
			labels[i] = caption
		end
		return {
			keys = progress.keys,
			states = progress.states,
			current = progress.current,
			title = t(progress.titleKey),
			labels = labels,
			summary = string.format(
				t(progress.summaryKey),
				progress.checked,
				progress.checkTotal,
				progress.quote
			),
		}
	end
	local doorPlan = passivePlan("DoorPlan", 7, function()
		return repairProgress("Door")
	end, true)
	local lampPlan = passivePlan("LampPlan", 6, function()
		return repairProgress("Lamp")
	end, true)
	local function projectProgress(kind: "Renovation" | "Atelier"): PassiveProgress?
		local homes = workspace:FindFirstChild("Homes")
		local room = if homes then homes:FindFirstChild("Home_" .. player.UserId) else nil
		if not room or room:GetAttribute("OwnerUserId") ~= player.UserId then
			return nil
		end
		local site = room:FindFirstChild(kind)
		local part, phase = Sites.station(room, kind)
		if
			not site
			or not site:IsA("Folder")
			or not part
			or not part:IsDescendantOf(site)
			or phase ~= site:GetAttribute("Phase")
		then
			return nil
		end
		local progress = ProjectPlan.evaluate({
			kind = kind,
			phase = phase,
			quote = site:GetAttribute("OfferPay"),
			available = true,
		})
		return if progress
			then { keys = progress.keys, states = progress.states, current = progress.current }
			else nil
	end
	local nookPlan = passivePlan("NookPlan", 4, function()
		return projectProgress("Renovation")
	end)
	local atelierPlan = passivePlan("AtelierPlan", 3, function()
		return projectProgress("Atelier")
	end)
	local function hidePlans()
		workshopPlan.Visible = false
		courierPlan.hide()
		movingPlan.hide()
		doorPlan.hide()
		lampPlan.hide()
		nookPlan.hide()
		atelierPlan.hide()
	end
	local render: () -> ()
	local function abandonControls(kind: AbandonKind, stationName: string)
		local abandon = button(list, kind .. "Abandon")
		local keep = button(list, "Keep" .. kind)
		local confirm = button(list, "Confirm" .. kind)
		abandon.Visible, keep.Visible, confirm.Visible = false, false, false
		keep.Size, confirm.Size = UDim2.new(0.5, -12, 0, 44), UDim2.new(0.5, -12, 0, 44)
		local label = "district" .. kind .. "Abandon"
		local confirmation: string? = nil
		local sentAt: number? = nil
		local function currentToken(): (string?, boolean)
			local homes = workspace:FindFirstChild("Homes")
			local room = if homes then homes:FindFirstChild("Home_" .. player.UserId) else nil
			if not room or room:GetAttribute("OwnerUserId") ~= player.UserId then
				return nil, false
			end
			local station = room:FindFirstChild(stationName)
			if not station then
				return nil, false
			end
			local token, phase = station:GetAttribute("CancelToken"), station:GetAttribute("Phase")
			if phase == "Offer" or phase == "Paid" then
				return nil, true
			end
			local stage = phase
			if kind == "Workshop" then
				stage = if phase == "Active" then station:GetAttribute("Step") else nil
			end
			local active = if kind == "Courier"
				then phase == "Sort"
					or phase == "Pack"
					or phase == "Pickup"
					or phase == "Carry"
					or phase == "Loaded"
					or phase == "Handover"
				elseif kind == "Moving" then phase == "Rent"
					or phase == "Pickup"
					or phase == "Carry"
					or phase == "Secure"
					or phase == "Loaded"
					or phase == "Handover"
				else Sites.workAction(room, kind, stage) ~= nil
			if type(token) == "string" and #token > 0 and active then
				return token, true
			end
			-- A missing model or incomplete replicated attributes are not a server outcome.
			return nil, false
		end
		local function clear()
			confirmation, sentAt = nil, nil
		end
		local function dismiss()
			if sentAt == nil then
				clear()
			end
		end
		local function refresh()
			local token, observed = currentToken()
			if (observed or sentAt == nil) and confirmation ~= token then
				clear()
			end
			if not page.Visible then
				dismiss()
				return
			end
			abandon.Visible = token ~= nil or sentAt ~= nil
			keep.Visible, confirm.Visible = confirmation ~= nil, confirmation ~= nil
			abandon.Active, abandon.AutoButtonColor = confirmation == nil, confirmation == nil
			abandon.Text = t(
				if not confirmation
					then label
					elseif sentAt then label .. "Pending"
					else label .. "Warning"
			)
			abandon.Size = UDim2.new(1, -16, 0, if confirmation then 64 else 44)
			local allow = token ~= nil
				and confirmation == token
				and eligible()
				and (sentAt == nil or os.clock() - sentAt >= 2)
			keep.Text = t(if sentAt then "abandonClose" else "abandonKeep")
			confirm.Text =
				t(if sentAt then (if allow then "abandonRetry" else "saving") else "abandonConfirm")
			confirm.Active, confirm.AutoButtonColor = allow, allow
			confirm.BackgroundTransparency = if allow then 0 else 0.6
		end
		local function place(y: number, selection: number): (number, number)
			if not abandon.Visible then
				return y, selection
			end
			abandon.Position, abandon.SelectionOrder = UDim2.fromOffset(8, y), selection
			y, selection = y + (if confirmation then 70 else 50), selection + 1
			if confirmation then
				keep.Position, keep.SelectionOrder = UDim2.fromOffset(8, y), selection
				confirm.Position, confirm.SelectionOrder = UDim2.new(0.5, 4, 0, y), selection + 1
				y, selection = y + 50, selection + 2
			end
			return y, selection
		end
		abandon.Activated:Connect(function()
			if
				jobs.Visible
				and page.Visible
				and list.Visible
				and eligible()
				and not confirmation
			then
				confirmation = currentToken()
				sentAt = nil
				render()
			end
		end)
		keep.Activated:Connect(function()
			if jobs.Visible and page.Visible and list.Visible and confirmation then
				if sentAt ~= nil then
					page.Visible = false
				else
					clear()
				end
				render()
			end
		end)
		confirm.Activated:Connect(function()
			local token = confirmation
			if
				jobs.Visible
				and page.Visible
				and list.Visible
				and eligible()
				and token
				and token == currentToken()
				and (sentAt == nil or os.clock() - sentAt >= 2)
			then
				sentAt = os.clock()
				abandonOrder(kind, token)
				render()
			end
		end)
		return { refresh = refresh, place = place, dismiss = dismiss }
	end
	local doorAbandon = abandonControls("Repair", "RepairDoor")
	local lampAbandon = abandonControls("Lamp", "LampBench")
	local workshopAbandon = abandonControls("Workshop", "StoolBench")
	local courierAbandon = abandonControls("Courier", "Courier")
	local movingAbandon = abandonControls("Moving", "Moving")
	local function dismissConfirmation()
		doorAbandon.dismiss()
		lampAbandon.dismiss()
		workshopAbandon.dismiss()
		courierAbandon.dismiss()
		movingAbandon.dismiss()
	end
	local byPay = false
	local kinds: { Sites.Kind } =
		{ "Workshop", "Courier", "Repair", "Moving", "Renovation", "Lamp", "Atelier" }
	local cards: { [string]: TextButton } = {}
	local order: { number } = {}
	local amounts: { number } = {}
	local available: { boolean } = {}
	local active: { boolean } = {}
	local function hasActiveStep(stage: unknown, action: unknown): boolean
		return action ~= nil
			and stage ~= nil
			and stage ~= "Offer"
			and stage ~= "Paid"
			and stage ~= "Completed"
	end
	local function terms(kind: string): (string?, string?, number?, boolean)
		local homes = workspace:FindFirstChild("Homes")
		local room = if homes then homes:FindFirstChild("Home_" .. player.UserId) else nil
		if not room or room:GetAttribute("OwnerUserId") ~= player.UserId then
			return nil, nil, nil, false
		end
		if kind == "Courier" or kind == "Moving" or kind == "Renovation" or kind == "Atelier" then
			local part, stage = Sites.station(room, kind)
			local info = Sites.deliveryStep(kind, stage, part)
			local depot = room:FindFirstChild(kind)
			if (kind == "Courier" or kind == "Moving") and depot and part then
				local address, pay = depot:GetAttribute("Address"), depot:GetAttribute("OfferPay")
				if type(address) == "number" and type(pay) == "number" then
					local price = "$" .. pay .. " · №" .. address
					if kind == "Moving" and not info then
						local rent = depot:GetAttribute("Rent")
						if type(rent) ~= "number" then
							return nil, nil, nil, false
						end
						price = if depot:GetAttribute("OwnVanEligible") == true
							then string.format(t("districtOwnVanQuote"), pay + rent, pay)
							else string.format(
								t("districtMoveQuote"),
								address,
								pay + rent,
								rent,
								pay
							)
					end
					return price,
						if info
							then t(info.action)
							elseif depot:GetAttribute("Tall") then t("moveWardrobe")
							elseif depot:GetAttribute("StrapsRequired") then t(
								"moveStrapsOrder"
							)
							elseif depot:GetAttribute("SortRequired") then t(
								if depot:GetAttribute("Fragile")
									then "courierSortCeramics"
									else "courierSort"
							)
							elseif depot:GetAttribute("Fragile") then t("courierCeramics")
							else nil,
						pay,
						hasActiveStep(stage, info)
				end
				return nil, nil, nil, false
			end
			if
				(kind == "Renovation" or kind == "Atelier")
				and info
				and part
				and depot
				and depot:IsA("Folder")
				and part:IsDescendantOf(depot)
				and stage == depot:GetAttribute("Phase")
			then
				if stage == "Completed" then
					return t(if kind == "Atelier" then "atelierProject" else "nookProject"),
						t(info.action),
						0,
						false
				end
				local pay = depot:GetAttribute("OfferPay")
				if
					type(pay) == "number"
					and pay >= 1
					and pay <= 9007199254740991
					and pay % 1 == 0
				then
					return "$" .. pay, t(info.action), pay, hasActiveStep(stage, info)
				end
			end
		end
		if kind == "Repair" or kind == "Workshop" or kind == "Lamp" then
			local station, stage = Sites.station(room, kind)
			if not station then
				return nil, nil, nil, false
			end
			local nextAction = Sites.workAction(room, kind, stage)
			if not nextAction and not Sites.canStart(room, kind) then
				return nil, nil, nil, false
			end
			if kind == "Repair" or kind == "Lamp" then
				local door =
					room:FindFirstChild(if kind == "Lamp" then "LampBench" else "RepairDoor")
				local pay = if door then door:GetAttribute("OfferPay") else nil
				if type(pay) == "number" then
					return "$" .. pay,
						if nextAction
							then t(nextAction)
							elseif door and door:GetAttribute("Paired") then t("doorPairBrief")
							elseif door and door:GetAttribute("Precision") then t(
								"doorPrecisionBrief"
							)
							else nil,
						pay,
						hasActiveStep(stage, nextAction)
				end
			elseif nextAction then
				local bench = room:FindFirstChild("StoolBench")
				local quote = if bench then bench:GetAttribute("Quote") else nil
				if type(quote) == "number" then
					return "$" .. quote, t(nextAction), quote, true
				end
			else
				local bench = room:FindFirstChild("StoolBench")
				local featured = if bench then bench:GetAttribute("CommissionKit") else nil
				local maximum = if bench then bench:GetAttribute("CommissionQuote") else nil
				if
					type(maximum) == "number"
					and (featured == "stool" or featured == "shelf" or featured == "cabinet")
				then
					return string.format(t("assemblyCommissionMax"), maximum),
						t("assemblyCommission-" .. featured),
						maximum,
						false
				end
				local lo, hi = rates:GetAttribute("WorkshopMin"), rates:GetAttribute("WorkshopMax")
				if type(lo) == "number" and type(hi) == "number" then
					return "$" .. lo .. "–$" .. hi, nil, lo, false
				end
			end
		end
		return nil, nil, nil, false
	end
	-- Distinguish partial offer replication from a genuinely missing station.
	-- Never fall back to a one-tap route for an unvalidated prospective offer.
	-- Only these observed active phase/stage pairs may use the established
	-- one-tap resume path. A missing or malformed offer station never falls through.
	local function prospective(kind: string): (OfferPreview.Details?, boolean, Instance?)
		local repair = kind == "Repair" or kind == "Lamp"
		local project = kind == "Renovation" or kind == "Atelier"
		local logistics = kind == "Courier" or kind == "Moving"
		if kind ~= "Workshop" and not repair and not project and not logistics then
			return nil, false, nil
		end
		local homes = workspace:FindFirstChild("Homes")
		local room = if homes then homes:FindFirstChild("Home_" .. player.UserId) else nil
		if
			not room
			or not room:IsA("Model")
			or room:GetAttribute("OwnerUserId") ~= player.UserId
		then
			return nil, true, nil
		end
		local station, stage = Sites.station(room, kind)
		local model = room:FindFirstChild(
			if kind == "Workshop"
				then "StoolBench"
				elseif kind == "Repair" then "RepairDoor"
				elseif kind == "Lamp" then "LampBench"
				else kind
		)
		if
			not model
			or not station
			or not station:IsDescendantOf(room)
			or not model:IsA(if kind == "Workshop" or repair then "Model" else "Folder")
		then
			return nil, true, model
		end
		if (repair or project) and not station:IsDescendantOf(model) then
			return nil, true, model
		end
		local phase = model:GetAttribute("Phase")
		local endStep: number? = nil
		if kind == "Workshop" then
			local kit = model:GetAttribute("Kit")
			endStep = if kit == "cabinet"
				then 15
				elseif kit == "shelf" then 14
				elseif kit == "stool" then 17
				else nil
		end
		local activeObserved: boolean
		if repair then
			local action = Sites.workAction(room, kind, stage)
			local lampActions: { [string]: string? } = {
				Inspect = "lampInspect",
				Diagnose = "lampDiagnose",
				Replace = "lampReplace",
				Low = "lampLow",
				High = "lampHigh",
				Submit = "lampSubmit",
			}
			activeObserved = type(phase) == "string"
				and phase == stage
				and action ~= nil
				and (kind == "Repair" or lampActions[phase] == action)
		elseif project then
			activeObserved = phase == stage
				and Sites.deliveryStep(kind, stage, station) ~= nil
				and (
					phase == "Completed"
					or ProjectPlan.evaluate({
							kind = kind,
							phase = phase,
							quote = model:GetAttribute("OfferPay"),
							available = true,
						})
						~= nil
				)
		else
			activeObserved = if kind == "Workshop"
				then phase == "Active"
					and endStep ~= nil
					and type(stage) == "number"
					and stage % 1 == 0
					and stage >= 1
					and stage < endStep
					and Sites.workAction(room, kind, stage) ~= nil
				elseif phase == "Pickup" or phase == "Handover" then stage == phase
				elseif phase == "Sort" or phase == "Pack" then kind == "Courier" and stage == phase
				elseif phase == "Rent" or phase == "Secure" then kind == "Moving" and stage == phase
				elseif phase == "Carry" then stage == "Carry"
					or stage == "OwnCarry"
					or (kind == "Moving" and (stage == "Tilt" or stage == "OwnTilt"))
				elseif phase == "Loaded" then stage == "Mount"
					or stage == "OwnMount"
					or stage == "Ride"
					or stage == "Unload"
				else false
		end
		if activeObserved then
			return nil, false, nil
		end
		if (phase ~= "Offer" and phase ~= "Paid") or not Sites.canStart(room, kind) then
			return nil, true, model
		end
		if kind == "Workshop" then
			if
				(phase == "Offer" and stage ~= 0)
				or (phase == "Paid" and (endStep == nil or stage ~= endStep))
			then
				return nil, true, model
			end
		elseif phase ~= stage then
			return nil, true, model
		end
		if project then
			local depot = model:FindFirstChild("Depot")
			local pickup = if depot then depot:FindFirstChild("Plate") else nil
			local delivery = model:FindFirstChild("Delivery")
			if
				phase ~= "Offer"
				or not pickup
				or not pickup:IsA("BasePart")
				or not delivery
				or not delivery:IsA("BasePart")
			then
				return nil, true, model
			end
			if kind == "Renovation" then
				local clientRoom = if homes
					then homes:FindFirstChild("Client_" .. player.UserId)
					else nil
				if
					not clientRoom
					or not clientRoom:IsA("Model")
					or clientRoom:GetAttribute("OwnerUserId") ~= player.UserId
				then
					return nil, true, model
				end
			else
				local point = model:FindFirstChild("WorkPoint")
				local studio = model:FindFirstChild("StudioRoom")
				if
					not point
					or not point:IsA("BasePart")
					or not studio
					or not studio:IsA("Folder")
				then
					return nil, true, model
				end
			end
		elseif kind == "Lamp" and model:GetAttribute("RouteAction") ~= nil then
			return nil, true, model
		end
		local observation: OfferPreview.Observation = {
			raw = model:GetAttribute("OfferPreview"),
			kind = kind,
			phase = phase,
			stage = stage,
			key = model:GetAttribute("OfferPreviewKey"),
			token = model:GetAttribute("CancelToken"),
			address = model:GetAttribute("Address"),
			quote = model:GetAttribute("OfferPay"),
			rent = model:GetAttribute("Rent"),
			across = model:GetAttribute("AcrossStreet"),
			sorted = model:GetAttribute("SortRequired"),
			fragile = model:GetAttribute("Fragile"),
			tall = model:GetAttribute("Tall"),
			straps = model:GetAttribute("StrapsRequired"),
			template = if kind == "Moving" then model:GetAttribute("Template") else nil,
			own = model:GetAttribute(
				if kind == "Courier" then "OwnRideEligible" else "OfferOwnEligible"
			),
			personalKind = model:GetAttribute("OfferPersonalKind"),
			featured = model:GetAttribute("CommissionKit"),
			commissionId = model:GetAttribute("CommissionId"),
			commissionQuote = model:GetAttribute("CommissionQuote"),
			orderId = if kind == "Repair" then model:GetAttribute("OrderId") else nil,
			paired = if kind == "Repair" then model:GetAttribute("Paired") else nil,
			precision = if kind == "Repair" then model:GetAttribute("Precision") else nil,
		}
		local preview = OfferPreview.evaluate(observation)
		if preview and logistics then
			local function vehicle(
				parent: Instance?,
				vehicleName: string,
				cargo: string,
				seatName: string
			): (Instance?, VehicleSeat?)
				local unit = if parent then parent:FindFirstChild(vehicleName) else nil
				local bed = if unit then unit:FindFirstChild(cargo) else nil
				local driver = if unit then unit:FindFirstChild(seatName) else nil
				if
					unit
					and unit:IsA("Model")
					and bed
					and bed:IsA("BasePart")
					and driver
					and driver:IsA("VehicleSeat")
				then
					return unit, driver
				end
				return nil, nil
			end
			local fleet = if kind == "Courier"
				then vehicle(model, "CargoBike", "Rack", "Saddle")
				else vehicle(model, "CargoVan", "Bay", "Driver")
			local recipient = model:FindFirstChild(
				if kind == "Courier" and observation.across == true
					then "AcrossRecipient"
					else "Recipient"
			)
			local plate = if recipient then recipient:FindFirstChild("Plate") else nil
			if
				not fleet
				or not plate
				or not plate:IsA("BasePart")
				or plate:GetAttribute("RecipientAddress") ~= preview.address
			then
				return nil, true, model
			end
			-- The atomic offer identifies a structural personal option, not a
			-- reservation. Recompute the immediately usable option on every
			-- render/click; never hide a valid service/rental alternative.
			if preview.personalKind then
				local moving = kind == "Moving"
				local unit, driver = vehicle(
					room:FindFirstChild(if moving then "PersonalGarage" else "PersonalTransport"),
					if moving then "CompactVan" else "PersonalRide",
					if moving then "Bay" else "Rack",
					if moving then "Driver" else "Saddle"
				)
				local ready = room:GetAttribute(
					if moving then "CompactVanReady" else "PersonalRideReady"
				) == true and (not moving or model:GetAttribute("OwnVanEligible") == true)
				local free = ready
					and unit
					and unit:GetAttribute("Kind") == preview.personalKind
					and driver
					and driver:GetAttribute("CourierOwner") == player.UserId
					and driver:GetAttribute("OfferSeatUnoccupied") == true
					and driver.Occupant == nil
					and driver:FindFirstChild("ParcelTravel") == nil
				if not free then
					preview.ownQuote = nil
					preview.ownRide = if moving then nil else false
				end
			end
		end
		return preview, true, model
	end
	local function closeDetails(restore: boolean, stale: boolean?)
		local target = detailTarget
		detailTarget, retryRoute = nil, false
		offerDetails.Visible = false
		list.Visible, back.Visible, sort.Visible = true, true, true
		local focused = GuiService.SelectedObject == detailBack
			or GuiService.SelectedObject == detailRoute
		if restore and (returnFocus or focused) then
			local card = if target then cards[target.kind] else nil
			GuiService.SelectedObject = if not stale and card and card.Active then card else back
		elseif focused then
			GuiService.SelectedObject = nil
		end
		returnFocus = false
	end
	local function currentDetails(): OfferPreview.Details?
		local target = detailTarget
		if not target then
			return nil
		end
		local preview, _, model = prospective(target.kind)
		return if preview
				and model == target.model
				and preview.raw == target.raw
				and preview.ownQuote == target.ownQuote
				and preview.ownRide == target.ownRide
			then preview
			else nil
	end
	detailBack.Activated:Connect(function()
		if offerDetails.Visible and page.Visible and jobs.Visible then
			closeDetails(true, currentDetails() == nil)
			render()
		end
	end)
	detailRoute.Activated:Connect(function()
		if not offerDetails.Visible or not page.Visible or not jobs.Visible or not eligible() then
			return
		end
		local target = detailTarget
		local preview = currentDetails()
		if not target or not preview then
			closeDetails(true, true)
			render()
			return
		end
		-- Jobs and Home readiness arrive independently. A failed route does not
		-- consume the coherent offer; the player may explicitly try it again.
		if choose(target.kind) then
			if detailTarget == target then
				closeDetails(jobs.Visible)
			end
		elseif
			detailTarget == target
			and offerDetails.Visible
			and page.Visible
			and jobs.Visible
		then
			retryRoute = true
			render()
		end
	end)
	for index, kind in kinds do
		order[index] = index
		local b = button(list, kind)
		b.Size = UDim2.new(1, -16, 0, 68)
		cards[kind] = b
		b.Activated:Connect(function()
			if not jobs.Visible or not page.Visible or not list.Visible or not eligible() then
				return
			end
			local preview, offered, model = prospective(kind)
			if offered then
				if not preview or not model or not terms(kind) then
					return
				end
				detailTarget = {
					kind = kind,
					raw = preview.raw,
					model = model,
					ownQuote = preview.ownQuote,
					ownRide = preview.ownRide,
				}
				returnFocus, retryRoute = GuiService.SelectedObject == b, false
				list.Visible, back.Visible, sort.Visible = false, false, false
				offerDetails.Visible = true
				detailBody.CanvasPosition = Vector2.zero
				showDetails(preview)
				if returnFocus then
					GuiService.SelectedObject = detailRoute
				end
			elseif terms(kind) then
				choose(kind)
			end
		end)
	end
	render = function()
		local unlocked = player:GetAttribute("OnboardingStep") == "DONE"
		open.Visible = unlocked
		heading.Size = if unlocked then UDim2.new(0.5, -20, 0, 32) else UDim2.new(1, -32, 0, 32)
		open.Text = t("districtJobs")
		open.Active = unlocked and eligible()
		open.AutoButtonColor = open.Active
		if not jobs.Visible or not unlocked or not open.Active then
			page.Visible = false
		end
		doorAbandon.refresh()
		lampAbandon.refresh()
		workshopAbandon.refresh()
		courierAbandon.refresh()
		movingAbandon.refresh()
		if not page.Visible then
			closeDetails(false)
			hidePlans()
			return
		end
		if detailTarget then
			local preview = currentDetails()
			if preview then
				showDetails(preview)
			else
				closeDetails(true, true)
			end
		end
		title.Text, back.Text = t("districtJobs"), t("districtBack")
		sort.Text = t(if byPay then "offersByPay" else "districtByWork")
		for index, kind in kinds do
			local b = cards[kind]
			local pay, step, amount, working = terms(kind)
			local preview, offered, model = prospective(kind)
			local partial = offered and preview == nil and (pay ~= nil or model ~= nil)
			if offered then
				if preview and pay then
					step = (if step then step .. " · " else "") .. t("offerDetails")
					if kind == "Moving" and preview.address and preview.quote and preview.rent then
						pay = if preview.ownQuote
							then string.format(
								t("offerOwnList"),
								preview.address,
								preview.ownQuote,
								preview.quote
							)
							else string.format(
								t("districtMoveQuote"),
								preview.address,
								preview.quote + preview.rent,
								preview.rent,
								preview.quote
							)
					end
				else
					pay, step, amount, working = nil, nil, nil, false
				end
			end
			amounts[index] = amount or -1
			available[index], active[index] = pay ~= nil, pay ~= nil and working
			b.Text = (if active[index] then t("districtResume") .. " · " else "")
				.. t("districtCard" .. kind)
				.. "\n"
				.. (
					if pay
						then pay .. " · " .. (step or t("districtDirections"))
						elseif partial then t("offerDetailsLoading")
						elseif kind == "Lamp" then t("lampUnlock")
						else t("districtBusy")
				)
			b.TextSize = if offered then 14 else 15
			b.Active, b.AutoButtonColor, b.BackgroundTransparency =
				pay ~= nil, pay ~= nil, if pay then 0 else 0.55
		end
		table.sort(order, function(a, b)
			if byPay then
				if amounts[a] ~= amounts[b] then
					return amounts[a] > amounts[b]
				end
			elseif active[a] ~= active[b] then
				return active[a]
			elseif available[a] ~= available[b] then
				return available[a]
			end
			return a < b
		end)
		local y, selection = 0, 1
		local planVisible = false
		for _, index in order do
			local kind = kinds[index]
			local card = cards[kind]
			card.Position, card.SelectionOrder = UDim2.fromOffset(8, y), selection
			y, selection = y + 74, selection + 1
			if kind == "Repair" then
				if active[index] then
					y = doorPlan.place(y)
				else
					doorPlan.hide()
				end
				y, selection = doorAbandon.place(y, selection)
			elseif kind == "Lamp" then
				if active[index] then
					y = lampPlan.place(y)
				else
					lampPlan.hide()
				end
				y, selection = lampAbandon.place(y, selection)
			elseif kind == "Workshop" then
				if active[index] and showWorkshopPlan() then
					planVisible = true
					workshopPlan.Position = UDim2.fromOffset(8, y)
					y += planHeight + 6
				end
				y, selection = workshopAbandon.place(y, selection)
			elseif kind == "Courier" then
				if active[index] then
					y = courierPlan.place(y)
				else
					courierPlan.hide()
				end
				y, selection = courierAbandon.place(y, selection)
			elseif kind == "Moving" then
				if active[index] then
					y = movingPlan.place(y)
				else
					movingPlan.hide()
				end
				y, selection = movingAbandon.place(y, selection)
			elseif kind == "Renovation" then
				if active[index] then
					y = nookPlan.place(y)
				else
					nookPlan.hide()
				end
			elseif kind == "Atelier" then
				if active[index] then
					y = atelierPlan.place(y)
				else
					atelierPlan.hide()
				end
			end
		end
		workshopPlan.Visible = planVisible
		list.CanvasSize = UDim2.fromOffset(0, y)
	end
	sort.Activated:Connect(function()
		if jobs.Visible and page.Visible and list.Visible and eligible() then
			byPay = not byPay
			list.CanvasPosition = Vector2.zero
			render()
		end
	end)
	open.Activated:Connect(function()
		if jobs.Visible and open.Visible and eligible() and not page.Visible then
			page.Visible = true
			list.CanvasPosition = Vector2.zero
			render()
		end
	end)
	back.Activated:Connect(function()
		if not list.Visible then
			return
		end
		closeDetails(false)
		dismissConfirmation()
		page.Visible = false
		hidePlans()
	end)
	jobs:GetPropertyChangedSignal("Visible"):Connect(function()
		if not jobs.Visible then
			closeDetails(false)
			dismissConfirmation()
			page.Visible = false
			hidePlans()
		end
	end)
	return render
end
return District
