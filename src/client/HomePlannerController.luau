--!strict
local RS = game:GetService("ReplicatedStorage")
local Strings = require(RS.Shared.Strings)
local Types = require(RS.Shared.HomeTypes)
local Theme = require(RS.Shared.Theme)
local Budget = require(RS.Shared.HomeBudget)
local Plan = require(RS.Shared.HomePlan)
local Layout = require(RS.Shared.FurnitureLayout)
export type API = {
	render: (Types.Snapshot?, boolean) -> (),
	show: () -> (),
	hide: () -> (),
	isVisible: () -> boolean,
}
local Planner = {}
local function goals(s: Types.Snapshot): { Plan.Goal }
	return if s.plan then Plan.displayGoals(s.plan, s.items) else {}
end
function Planner.start(
	screen: ScreenGui,
	language: () -> string,
	navigate: (string, string?) -> (),
	earn: () -> (),
	chooseFinish: (string) -> (),
	payRent: () -> ()
): API
	local state: Types.Snapshot? = nil
	local stateBlocked = true
	local expanded = false
	local comparing = false
	local key = ""
	local function color(rgb: { number }): Color3
		return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
	end
	local panel = Instance.new("Frame")
	panel.Name, panel.AnchorPoint, panel.Position =
		"RoomPlanPanel", Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.5)
	panel.Size, panel.BackgroundColor3 = UDim2.new(1, -24, 1, -24), color(Theme.colors.ink)
	panel.ZIndex, panel.Visible, panel.Parent = 10, false, screen
	local constraint = Instance.new("UISizeConstraint")
	constraint.MaxSize, constraint.Parent = Vector2.new(600, 488), panel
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
		l.Font, l.TextColor3, l.ZIndex, l.Parent =
			Enum.Font.GothamMedium, color(Theme.colors.paper), 11, parent
		return l
	end
	local function button(parent: Instance, name: string, y: number): TextButton
		local b = Instance.new("TextButton")
		b.Name, b.Position, b.Size = name, UDim2.fromOffset(16, y), UDim2.new(1, -32, 0, 48)
		b.Font, b.TextSize, b.TextWrapped = Enum.Font.GothamMedium, 14, true
		b.BackgroundColor3, b.TextColor3 = color(Theme.colors.accent), color(Theme.colors.paper)
		b.ZIndex, b.Parent = 11, parent
		return b
	end
	local title = label(panel, "Title", 8, 36, 22)
	local summary = label(panel, "Summary", 48, 54, 14)
	local body = Instance.new("ScrollingFrame")
	body.Name, body.Position, body.Size =
		"Body", UDim2.fromOffset(8, 110), UDim2.new(1, -16, 1, -182)
	body.BackgroundTransparency, body.BorderSizePixel, body.ScrollBarThickness = 1, 0, 4
	body.ZIndex, body.Parent = 11, panel
	local back = button(panel, "Back", 0)
	back.Position = UDim2.new(0, 16, 1, -60)
	back.Activated:Connect(function()
		panel.Visible = false
		local home = screen:FindFirstChild("HomePanel")
		if home and home:IsA("Frame") then
			home.Visible = true
		end
	end)
	local work = button(panel, "Jobs", 0)
	work.Position, work.Size = UDim2.new(0.5, 8, 1, -60), UDim2.new(0.5, -24, 0, 48)
	work.Visible = false
	work.Activated:Connect(function()
		local current = state
		if
			not panel.Visible
			or stateBlocked
			or current == nil
			or not current.available
			or not Plan.isComplete(current.plan)
		then
			return
		end
		earn()
	end)
	local function t(name: string): string
		return Strings.text(language(), name)
	end
	local function layoutDiagram(
		pair: Frame,
		layout: Layout.Plan,
		apartment: boolean,
		niche: Layout.Region?
	): ()
		local card = Instance.new("Frame")
		card.Name = if apartment then "Apartment" else "Dorm"
		card.Size, card.Position =
			UDim2.new(0.5, -4, 1, 0),
			UDim2.new(if apartment then 0.5 else 0, if apartment then 4 else 0, 0, 0)
		card.BackgroundColor3, card.BorderSizePixel, card.ZIndex =
			color(Theme.colors.surface), 0, 11
		card.Parent = pair
		local caption = label(card, "Caption", 3, 32, 13)
		caption.Position, caption.Size = UDim2.fromOffset(4, 3), UDim2.new(1, -8, 0, 32)
		caption.Text = t(if apartment then "rentApartmentPlan" else "rentDormPlan")
		local field = Instance.new("Frame")
		field.Name, field.AnchorPoint, field.Position =
			"Floor", Vector2.new(0.5, 0), UDim2.new(0.5, 0, 0, 38)
		field.Size, field.ClipsDescendants = UDim2.new(1, -12, 0, 84), true
		field.BackgroundColor3, field.BorderSizePixel, field.ZIndex =
			color(Theme.colors.accent), 0, 12
		field.Parent = card
		local aspect = Instance.new("UIAspectRatioConstraint")
		aspect.AspectType = Enum.AspectType.FitWithinMaxSize
		aspect.AspectRatio, aspect.Parent = layout.halfWidth / layout.halfDepth, field
		local width, depth = 2 * layout.halfWidth, 2 * layout.halfDepth
		local function region(box: Layout.Region, free: boolean): ()
			local tile = Instance.new("Frame")
			tile.Name = if free then "Niche" else box.id
			tile.AnchorPoint = Vector2.new(0.5, 0.5)
			tile.Position = UDim2.fromScale(0.5 + box.x / width, 0.5 + box.z / depth)
			tile.Size = UDim2.fromScale(box.w / width, box.d / depth)
			tile.BackgroundColor3 = color(if free then Theme.colors.paper else Theme.colors.ink)
			tile.BorderSizePixel, tile.ZIndex, tile.Parent = 0, 13, field
		end
		for _, box in layout.fixed do
			region(box, false)
		end
		if niche then
			region(niche, true)
		end
	end
	local function render(s: Types.Snapshot?, blocked: boolean): ()
		state, stateBlocked = s, blocked
		title.Text, back.Text = t("roomPlan"), t("backHome")
		local plan = if s and s.available then s.plan else nil
		local finishes = if s and s.available then s.finishes else nil
		local rental = if s and s.available and not expanded then s.rental else nil
		local rented = rental ~= nil and rental.remaining > 0
		local currentLayout = if s and rental then s.layout else nil
		local otherLayout = if rental then rental.otherLayout else nil
		local hasComparison = currentLayout ~= nil and otherLayout ~= nil
		local grace = rental ~= nil and rented and rental.remaining <= rental.grace
		local minutes = if rental
			then math.ceil(math.max(0, rental.remaining - (if grace then 0 else rental.grace)) / 60)
			else 0
		if s and s.available and not finishes then
			expanded = false
		end
		local complete = Plan.isComplete(plan) and not expanded
		work.Text, work.Visible, work.Active = t("openJobs"), complete, complete and not blocked
		work.AutoButtonColor, work.BackgroundTransparency =
			work.Active, if work.Active then 0 else 0.6
		back.Size = if complete then UDim2.new(0.5, -24, 0, 48) else UDim2.new(1, -32, 0, 48)
		summary.Text = if plan
			then string.format(t("roomPlanProgress"), plan.placed, plan.total) .. "\n" .. t(
				if complete then "roomPlanFinished" else "roomPlanOptional"
			)
			else t("offerWaiting")
		local nextKey = language() .. tostring(s ~= nil and s.available) .. tostring(blocked)
		if expanded then
			title.Text = t("roomFinishes")
			summary.Text = t(if s and s.nearHome then "finishChoose" else "homeErrorGoHome")
		end
		nextKey ..= tostring(expanded) .. tostring(comparing) .. tostring(hasComparison)
		if rental and s then
			nextKey ..= tostring(rented) .. tostring(grace) .. tostring(minutes) .. tostring(
				rental.returned
			) .. tostring(s.nearHome) .. rental.price .. ":" .. rental.minutes
		end
		if finishes and s then
			nextKey ..= tostring(s.nearHome)
			for _, sample in finishes do
				nextKey ..= sample.id .. tostring(sample.selected) .. tostring(sample.locked)
			end
		end
		if s then
			nextKey ..= s.dollars
			for _, product in s.catalog do
				nextKey ..= product.id .. product.dollars
			end
		end
		if plan and s then
			for _, goal in goals(s) do
				for _, r in goal.requirements do
					nextKey ..= r.catalogId .. (r.itemId or "") .. tostring(r.placed)
				end
			end
		end
		if nextKey == key then
			return
		end
		key = nextKey
		body:ClearAllChildren()
		local y = 0
		if finishes then
			local toggle = button(body, "Finishes", y)
			toggle.Text = t(if expanded then "roomPlan" else "roomFinishes")
			toggle.Activated:Connect(function()
				if panel.Visible then
					expanded = not expanded
					render(state, stateBlocked)
					body.CanvasPosition = Vector2.new(0, 0)
				end
			end)
			y += 56
		end
		if rental and s then
			local detail = label(body, "Rental", y, 64, 14)
			detail.Text = if grace
				then string.format(t("rentGrace"), minutes)
				elseif rented then string.format(t("rentTime"), minutes)
				elseif rental.returned then t("rentReturned")
				else t("rentApartment")
			y += 68
			if currentLayout and otherLayout then
				local compare = button(body, "CompareLayouts", y)
				local compareY = y
				compare.Text = t(if comparing then "rentCloseComparison" else "rentCompare")
				compare.Activated:Connect(function()
					if panel.Visible and compare.Parent == body then
						comparing = not comparing
						render(state, stateBlocked)
						body.CanvasPosition = Vector2.new(0, compareY)
					end
				end)
				y += 56
				if comparing then
					local dorm = if rented then otherLayout else currentLayout
					local apartment = if rented then currentLayout else otherLayout
					local niche: Layout.Region? = nil
					for _, zone in dorm.fixed do
						if zone.id == "Bed" then
							niche = zone
						end
					end
					local pair = Instance.new("Frame")
					pair.Name, pair.Position, pair.Size =
						"RentalLayouts", UDim2.fromOffset(16, y), UDim2.new(1, -32, 0, 130)
					pair.BackgroundTransparency, pair.ZIndex, pair.Parent = 1, 11, body
					layoutDiagram(pair, dorm, false, nil)
					layoutDiagram(pair, apartment, true, niche)
					label(body, "RentalNiche", y + 134, 48, 13).Text = t("rentNiche")
					y += 188
				end
			end
			if not rented or grace then
				if not s.nearHome or s.dollars < rental.price then
					label(body, "RentalTerms", y, 34, 14).Text =
						string.format(t("rentOffer"), rental.price, rental.minutes)
					y += 38
				end
				local pay = button(body, "PayRent", y)
				pay.Text = if not s.nearHome
					then t("homeErrorGoHome")
					elseif s.dollars < rental.price then string.format(
						t("rentNeed"),
						rental.price - s.dollars
					)
					else string.format(
						t(if grace then "rentRenew" else "rentPay"),
						rental.price,
						rental.minutes
					)
				pay.Active = not blocked and s.nearHome and s.dollars >= rental.price
				pay.AutoButtonColor, pay.BackgroundTransparency =
					pay.Active, if pay.Active then 0 else 0.55
				pay.Activated:Connect(function()
					if pay.Active and pay.Parent == body and panel.Visible then
						payRent()
					end
				end)
				y += 56
			end
		end
		if expanded and finishes and s then
			local surface = ""
			for _, sample in finishes do
				if sample.surface ~= surface then
					surface = sample.surface
					label(body, surface, y, 32, 16).Text =
						t(if surface == "wall" then "finishWalls" else "finishFloor")
					y += 36
				end
				local b = button(body, sample.id, y)
				b.Position, b.Size = UDim2.fromOffset(60, y), UDim2.new(1, -76, 0, 48)
				local swatch = Instance.new("Frame")
				swatch.Name, swatch.BackgroundColor3 = "Swatch", color(sample.rgb)
				swatch.Position, swatch.Size = UDim2.fromOffset(16, y + 6), UDim2.fromOffset(36, 36)
				swatch.BorderSizePixel, swatch.ZIndex, swatch.Parent = 0, 11, body
				b.Text = t(sample.id)
				if sample.selected then
					b.Text ..= " · " .. t("finishSelected")
				elseif sample.locked then
					b.Text ..= "\n" .. t(
						if sample.id == "wallIndigo"
							then "finishUnlockLevel"
							elseif sample.id == "wallNina" then "finishUnlockNina"
							else "finishUnlockShelf"
					)
				end
				b.Active = s.nearHome and not blocked and not sample.selected and not sample.locked
				b.AutoButtonColor = b.Active
				if not b.Active then
					b.BackgroundColor3 = color(Theme.colors.surface)
				end
				b.Activated:Connect(function()
					local current = state
					if
						panel.Visible
						and expanded
						and b.Parent == body
						and b.Active
						and current
						and current.available
						and current.nearHome
						and not stateBlocked
					then
						chooseFinish(sample.id)
					end
				end)
				y += 56
			end
		elseif plan and s then
			for _, goal in goals(s) do
				local budget = Budget.evaluate(goal, s.catalog, s.dollars, not blocked)
				local needsWork = budget.ready and budget.action == "Earn"
				local startY = if needsWork then 160 else 104
				local card = Instance.new("Frame")
				card.Name, card.Position, card.Size =
					goal.id,
					UDim2.fromOffset(4, y),
					UDim2.new(1, -8, 0, startY + 4 + #goal.requirements * 56)
				card.BackgroundColor3, card.BorderSizePixel, card.ZIndex, card.Parent =
					color(Theme.colors.surface), 0, 11, body
				local heading = label(card, "Heading", 4, 44, 16)
				heading.Text = t(goal.id)
					.. (if goal.complete then " · " .. t("roomGoalComplete") else "")
				local cost = label(card, "Budget", 48, 48, 13)
				cost.Text = Budget.text(budget, language())
				if needsWork then
					local findWork = button(card, "Earn", 104)
					findWork.Text = t("roomBudgetEarn")
					findWork.Activated:Connect(function()
						local current = state
						if
							not panel.Visible
							or stateBlocked
							or current == nil
							or not current.available
							or current.plan == nil
						then
							return
						end
						for _, currentGoal in goals(current) do
							if
								currentGoal.id == goal.id
								and Budget.evaluate(
										currentGoal,
										current.catalog,
										current.dollars,
										true
									).action
									== "Earn"
							then
								earn()
								return
							end
						end
					end)
				end
				for index, requirement in goal.requirements do
					local b = button(card, requirement.catalogId, startY + (index - 1) * 56)
					b.Active, b.AutoButtonColor = not blocked, not blocked
					b.BackgroundTransparency = if blocked then 0.6 else 0
					b.Text = t(requirement.catalogId)
						.. " · "
						.. t(
							if requirement.placed
								then "itemPlaced"
								elseif requirement.itemId then "placeItem"
								else "buyItem"
						)
					b.Activated:Connect(function()
						local current = state
						if panel.Visible and not stateBlocked and current and current.available then
							navigate(requirement.catalogId, requirement.itemId)
						end
					end)
				end
				y += card.Size.Y.Offset + 8
			end
		end
		body.CanvasSize = UDim2.fromOffset(0, y)
	end
	return {
		render = render,
		show = function(): ()
			panel.Visible = true
		end,
		hide = function(): ()
			panel.Visible = false
		end,
		isVisible = function(): boolean
			return panel.Visible
		end,
	}
end
return Planner
