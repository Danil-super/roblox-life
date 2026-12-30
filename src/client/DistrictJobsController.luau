--!strict
local Sites = require("./DistrictSites")
local AssemblyPlan = require(game:GetService("ReplicatedStorage").Shared.AssemblyWorkPlan)
local RoutePlan = require(game:GetService("ReplicatedStorage").Shared.RouteWorkPlan)
local RepairPlan = require(game:GetService("ReplicatedStorage").Shared.RepairWorkPlan)
local ProjectPlan = require(game:GetService("ReplicatedStorage").Shared.ProjectWorkPlan)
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
	choose: (string) -> (),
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
			if jobs.Visible and page.Visible and eligible() and not confirmation then
				confirmation = currentToken()
				sentAt = nil
				render()
			end
		end)
		keep.Activated:Connect(function()
			if jobs.Visible and page.Visible and confirmation then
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
	for index, kind in kinds do
		order[index] = index
		local b = button(list, kind)
		b.Size = UDim2.new(1, -16, 0, 68)
		cards[kind] = b
		b.Activated:Connect(function()
			if jobs.Visible and page.Visible and eligible() and terms(kind) then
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
			hidePlans()
			return
		end
		title.Text, back.Text = t("districtJobs"), t("districtBack")
		sort.Text = t(if byPay then "offersByPay" else "districtByWork")
		for index, kind in kinds do
			local b = cards[kind]
			local pay, step, amount, working = terms(kind)
			amounts[index] = amount or -1
			available[index], active[index] = pay ~= nil, pay ~= nil and working
			b.Text = (if active[index] then t("districtResume") .. " · " else "")
				.. t("districtCard" .. kind)
				.. "\n"
				.. (
					if pay
						then pay .. " · " .. (step or t("districtDirections"))
						elseif kind == "Lamp" then t("lampUnlock")
						else t("districtBusy")
				)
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
		if jobs.Visible and page.Visible and eligible() then
			byPay = not byPay
			list.CanvasPosition = Vector2.zero
			render()
		end
	end)
	open.Activated:Connect(function()
		if jobs.Visible and open.Visible and eligible() then
			page.Visible = true
			list.CanvasPosition = Vector2.zero
			render()
		end
	end)
	back.Activated:Connect(function()
		dismissConfirmation()
		page.Visible = false
		hidePlans()
	end)
	jobs:GetPropertyChangedSignal("Visible"):Connect(function()
		if not jobs.Visible then
			dismissConfirmation()
			page.Visible = false
			hidePlans()
		end
	end)
	return render
end
return District
