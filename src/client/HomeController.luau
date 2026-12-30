--!strict
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Http = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local Strings = require(RS.Shared.Strings)
local Models = require(RS.Assets.FurnitureModels)
local Types = require(RS.Shared.HomeTypes)
local PurchaseFlow = require(RS.Shared.PurchaseFlow)
local StoreFlow = require(RS.Shared.StoreFlow)
local Inventory = require(RS.Shared.FurnitureInventory)
local Finishes = require(RS.Shared.FurnitureFinishes)
local Goals = require(RS.Shared.NavigationGoal)
local Build = require("./BuildController")
local RoomPlanner = require("./HomePlannerController")
local Objective = require(RS.Shared.HomeObjective)
local Sites = require("./DistrictSites")
local Controller = {}
function Controller.start(
	screen: ScreenGui,
	homePanel: Frame,
	language: () -> string,
	exclusive: () -> (),
	openJobs: () -> ()
)
	local player = Players.LocalPlayer
	local command = RS:WaitForChild("HomeCommand")
	local event = RS:WaitForChild("HomeState")
	local returnHome = RS:WaitForChild("ReturnHome")
	assert(
		command:IsA("RemoteEvent") and event:IsA("RemoteEvent") and returnHome:IsA("RemoteEvent"),
		"Home events missing"
	)
	local state: Types.Snapshot? = nil
	local lastError: string? = nil
	local errorUntil = 0
	local purchase: PurchaseFlow.Pending? = nil
	local purchaseRevision: number? = nil
	local storing: StoreFlow.Pending? = nil
	local purchasedItem: string? = nil
	local routeTarget: ("Home" | "Shop" | Sites.Kind)? = nil
	local workshopStep: (number | string)? = nil
	local workshopGoal: Goals.Goal? = nil
	local syncAt = 0
	local listKey = ""
	local focus: { tab: string, id: string }? = nil
	local inventoryFilter: Inventory.Filter = "All"
	local shopSelection: { [string]: string } = {}
	local planner: RoomPlanner.API
	local function firstProduct(s: Types.Snapshot): string?
		local best: Types.Product? = nil
		for _, product in s.catalog do
			if Finishes.variants[product.id] == nil and product.dollars <= s.dollars then
				if product.id == "floor-plant-v1" then
					return product.id
				end
				if
					best == nil
					or product.dollars < best.dollars
					or (product.dollars == best.dollars and product.id < best.id)
				then
					best = product
				end
			end
		end
		return if best then best.id else nil
	end
	local function shopCatalog(s: Types.Snapshot): { Types.Product }
		if s.onboarding == "BUY" then
			local first = firstProduct(s)
			for index, product in s.catalog do
				if product.id == first and index > 1 then
					local ordered = table.clone(s.catalog)
					table.remove(ordered, index)
					table.insert(ordered, 1, product)
					return ordered
				end
			end
		end
		return s.catalog
	end
	local function t(key: string): string
		return Strings.text(language(), key)
	end
	local function round(p: GuiObject): ()
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, 10)
		c.Parent = p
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
		l.TextWrapped = true
		l.Font = Enum.Font.GothamMedium
		l.TextSize = size
		l.Parent = parent
		return l
	end
	local rentalNotice = text(screen, "RentalNotice", 88, 44, 14)
	rentalNotice.AnchorPoint = Vector2.new(0.5, 0)
	rentalNotice.Position, rentalNotice.Size = UDim2.new(0.5, 0, 0, 88), UDim2.new(0.8, 0, 0, 44)
	local noticeLimit = Instance.new("UISizeConstraint")
	noticeLimit.MaxSize, noticeLimit.Parent = Vector2.new(340, 44), rentalNotice
	rentalNotice.BackgroundColor3, rentalNotice.BackgroundTransparency =
		Color3.fromRGB(26, 43, 43), 0.08
	rentalNotice.ZIndex, rentalNotice.Visible = 9, false
	round(rentalNotice)
	local rentalObservation: string? = nil
	local noticeRemaining, rentalPhase = 0, ""
	local noticeVisibleAt: number? = nil
	local function button(parent: Instance, name: string): TextButton
		local b = Instance.new("TextButton")
		b.Name = name
		b.TextColor3 = Color3.fromRGB(244, 239, 224)
		b.BackgroundColor3 = Color3.fromRGB(55, 120, 102)
		b.TextSize = 14
		b.TextWrapped = true
		b.Font = Enum.Font.GothamBold
		b.Parent = parent
		round(b)
		return b
	end
	local workToast = button(screen, "DistrictReward")
	workToast.AnchorPoint, workToast.Position, workToast.Size =
		rentalNotice.AnchorPoint, rentalNotice.Position, rentalNotice.Size
	local toastLimit = Instance.new("UISizeConstraint")
	toastLimit.MaxSize, toastLimit.Parent = noticeLimit.MaxSize, workToast
	workToast.ZIndex, workToast.Visible = 9, false
	local seenCareer, toastUntil = false, 0
	local lastWorkId: string? = nil
	local function panel(name: string): (Frame, TextLabel, TextLabel, ScrollingFrame, TextButton)
		local f = Instance.new("Frame")
		f.Name = name
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale(0.5, 0.5)
		f.Size = UDim2.new(1, -24, 1, -24)
		f.BackgroundColor3 = Color3.fromRGB(26, 43, 43)
		f.ZIndex = 10
		f.Visible = false
		f.Parent = screen
		round(f)
		local limit = Instance.new("UISizeConstraint")
		limit.MaxSize = Vector2.new(600, 488)
		limit.Parent = f
		local title = text(f, "Title", 8, 36, 22)
		local info = text(f, "Info", 48, 54, 14)
		local body = Instance.new("ScrollingFrame")
		body.Name = "Body"
		body.Position = UDim2.fromOffset(8, 110)
		body.Size = UDim2.new(1, -16, 1, -182)
		body.BackgroundTransparency = 1
		body.BorderSizePixel = 0
		body.ScrollBarThickness = 4
		body.Parent = f
		local back = button(f, "Back")
		back.Position = UDim2.new(0, 16, 1, -60)
		back.Size = UDim2.new(1, -32, 0, 48)
		return f, title, info, body, back
	end
	local shop, shopTitle, shopInfo, shopBody, shopBack = panel("ShopPanel")
	local inventory, inventoryTitle, inventoryInfo, inventoryBody, inventoryBack =
		panel("InventoryPanel")
	local career, careerTitle, careerInfo, careerBody, careerBack = panel("CareerPanel")
	local paintRecord = text(careerBody, "Paint", 0, 40, 16)
	local assemblyRecord = text(careerBody, "Assembly", 98, 70, 16)
	local repairRecord = text(careerBody, "Repair", 226, 70, 16)
	local transportRecord = text(careerBody, "Transport", 354, 76, 16)
	local projectRecord = text(careerBody, "Project", 488, 44, 16)
	local finishRecord = text(careerBody, "Finish", 588, 60, 14)
	local careerActions: { [string]: TextButton } = {}
	for _, row in
		{
			{ y = 42, actions = { "Painting" } },
			{ y = 172, actions = { "Workshop" } },
			{ y = 300, actions = { "Repair", "Lamp" } },
			{ y = 434, actions = { "Courier", "Moving" } },
			{ y = 536, actions = { "Renovation", "Atelier" } },
		}
	do
		for index, action in row.actions do
			local b = button(careerBody, "Go" .. action)
			b.Position = if index == 1
				then UDim2.fromOffset(16, row.y)
				else UDim2.new(0.5, 4, 0, row.y)
			b.Size = if #row.actions == 1
				then UDim2.new(1, -32, 0, 44)
				else UDim2.new(0.5, -20, 0, 44)
			b.ZIndex = 11
			careerActions[action] = b
		end
	end
	careerBody.CanvasSize = UDim2.fromOffset(0, 656)
	local careerPositions: { [GuiObject]: UDim2 } = {}
	for _, row in careerBody:GetChildren() do
		if row:IsA("GuiObject") then
			careerPositions[row] = row.Position
		end
	end
	local garageSnapshot: Types.Snapshot? = nil
	local garageRecord = text(careerBody, "GarageGoal", 488, 84, 14)
	garageRecord.Visible, garageRecord.Active, garageRecord.Selectable = false, false, false
	local receiptLabel = text(careerBody, "LastDistrict", 0, 52, 14)
	receiptLabel.ZIndex, receiptLabel.Visible = 11, false
	local nextWork = button(careerBody, "NextDistrict")
	nextWork.Position, nextWork.Size = UDim2.fromOffset(16, 54), UDim2.new(1, -32, 0, 44)
	nextWork.ZIndex, nextWork.Visible = 11, false
	local nextAlternative = button(careerBody, "NextAlternative")
	local splitRouteSize = UDim2.new(0.5, -20, 0, 44)
	nextAlternative.Position, nextAlternative.Size = UDim2.new(0.5, 4, 0, 54), splitRouteSize
	nextAlternative.ZIndex, nextAlternative.Visible, nextAlternative.Selectable = 11, false, false
	nextWork.SelectionOrder, nextAlternative.SelectionOrder = 0, 1
	local fullRouteSize = nextWork.Size
	local alternativeRoute: ("Courier" | "Renovation")? = nil
	local receiptOffset, garageOffset = 0, 0
	inventoryTitle.Visible = false
	inventoryInfo.Position, inventoryInfo.Size = UDim2.fromOffset(16, 52), UDim2.new(1, -32, 0, 54)
	local filters = Instance.new("Frame")
	filters.Name, filters.Position, filters.Size =
		"Filters", UDim2.fromOffset(8, 8), UDim2.new(1, -16, 0, 44)
	filters.BackgroundTransparency, filters.Parent = 1, inventory
	local filterButtons: { [string]: TextButton } = {}
	local sections: { { id: Inventory.Filter } } =
		{ { id = "All" }, { id = "Stored" }, { id = "Placed" } }
	for index, entry in sections do
		local section: Inventory.Filter = entry.id
		local b = button(filters, section)
		b.Position, b.Size = UDim2.new((index - 1) / 3, 4, 0, 0), UDim2.new(1 / 3, -8, 1, 0)
		b.TextSize = 13
		filterButtons[section] = b
	end
	local returnButton = button(inventory, "ReturnHome")
	local routeButton = button(shop, "Route")
	local apps = homePanel:FindFirstChild("Apps")
	local homeRouteButton = if apps then apps:FindFirstChild("WalkHome") else nil
	assert(homeRouteButton and homeRouteButton:IsA("TextButton"), "Home route button missing")
	for _, back in { shopBack, inventoryBack } do
		back.Size = UDim2.new(0.5, -24, 0, 48)
	end
	for _, action in { returnButton, routeButton } do
		action.Position, action.Size = UDim2.new(0.5, 8, 1, -60), UDim2.new(0.5, -24, 0, 48)
	end

	local function send(action: string, fields: { [string]: unknown }?): ()
		local data: { [string]: unknown } = fields or {}
		data.action = action
		if state then
			data.editorId = state.editorId
		end
		command:FireServer(data)
	end
	local function hidePanels(): ()
		shop.Visible = false
		inventory.Visible = false
		planner.hide()
		career.Visible = false
	end
	local function show(tab: string): ()
		if tab ~= "Shop" and tab ~= "Career" then
			routeTarget = nil
		end
		exclusive()
		homePanel.Visible = false
		hidePanels()
		career.Visible = tab == "Career"
		shop.Visible = tab == "Shop"
		inventory.Visible = tab == "Furniture"
		if tab == "Room" then
			planner.show()
		end
		if
			tab == "Shop"
			and focus == nil
			and (
				player:GetAttribute("OnboardingStep") == "BUY"
				or (state and state.onboarding == "BUY")
			)
		then
			shopBody.CanvasPosition = Vector2.zero
		end
		listKey = ""
		send("sync", nil)
	end
	local builder = Build.start(screen, send, language, function(returnToInventory: boolean)
		if returnToInventory then
			show("Furniture")
		else
			hidePanels()
			homePanel.Visible = false
		end
	end)
	local function planBlocked(): boolean
		return purchase ~= nil
			or storing ~= nil
			or builder.isActive()
			or player:GetAttribute("ProfileStatus") ~= "Ready"
	end
	-- Only a newly confirmed HomeState can replace the last rental phase.
	-- A missing snapshot, loading profile or hidden HUD is not a new lease.
	local function observeRental(s: Types.Snapshot)
		rentalObservation = nil
		if
			not s.available
			or s.onboarding ~= "DONE"
			or player:GetAttribute("ProfileStatus") ~= "Ready"
		then
			return
		end
		local rental = s.rental
		if not rental then
			return
		end
		local remaining, grace, returned = rental.remaining, rental.grace, rental.returned
		if
			type(remaining) ~= "number"
			or not (remaining >= 0 and remaining < math.huge and remaining % 1 == 0)
			or type(grace) ~= "number"
			or not (grace > 0 and grace < math.huge and grace % 1 == 0)
			or type(returned) ~= "boolean"
			or (returned and remaining > 0)
		then
			return
		end
		rentalObservation = if remaining > grace
			then "Active"
			elseif remaining > 0 then "Grace"
			elseif returned then "Returned"
			else "None"
	end
	local function renderRentalNotice()
		local now = os.clock()
		if noticeVisibleAt then
			noticeRemaining = math.max(0, noticeRemaining - math.max(0, now - noticeVisibleAt))
			noticeVisibleAt = nil
		end
		local phase = rentalObservation
		if phase and phase ~= rentalPhase then
			rentalPhase = phase
			noticeRemaining = if phase == "Grace" or phase == "Returned" then 12 else 0
		end
		local visible = (phase == "Grace" or phase == "Returned")
			and screen.Enabled
			and screen:GetAttribute("ModalOpen") ~= true
			and not planBlocked()
			and noticeRemaining > 0
		rentalNotice.Visible = visible
		if visible then
			noticeVisibleAt = now
			rentalNotice.Text = t("rentNotice" .. (phase :: string))
		end
	end
	local function homeObjective(): Objective.Cue?
		return Objective.evaluate(state, planBlocked() or routeTarget ~= nil)
	end
	local function thumbnail(parent: Instance): (string) -> ()
		local viewport = Instance.new("ViewportFrame")
		viewport.Name = "Preview"
		viewport.Position = UDim2.fromOffset(6, 8)
		viewport.Size = UDim2.fromOffset(72, 80)
		viewport.BackgroundTransparency = 1
		viewport.Ambient = Color3.fromRGB(190, 190, 190)
		viewport.LightColor = Color3.new(1, 1, 1)
		viewport.Parent = parent
		local camera = Instance.new("Camera")
		camera.FieldOfView, camera.Parent = 35, viewport
		viewport.CurrentCamera = camera
		local currentModel: Model? = nil
		return function(catalogId: string): ()
			if currentModel and currentModel.Name == catalogId then
				return
			end
			if currentModel then
				currentModel:Destroy()
			end
			local model = Models.create(catalogId)
			currentModel = model
			if model == nil then
				return
			end
			local bounds, size = model:GetBoundingBox()
			local distance = size.Magnitude * 0.55 / math.sin(math.rad(camera.FieldOfView / 2))
			camera.CFrame = CFrame.lookAt(
				bounds.Position + Vector3.new(1, 0.7, 1).Unit * distance,
				bounds.Position
			)
			model.Parent = viewport
		end
	end
	local function row(
		parent: ScrollingFrame,
		name: string,
		offsetY: number,
		catalogId: string,
		height: number
	): (Frame, (string) -> ())
		local f = Instance.new("Frame")
		f.Name = name
		f.Size = UDim2.new(1, -8, 0, height)
		f.Position = UDim2.fromOffset(4, offsetY)
		f.BackgroundColor3 = Color3.fromRGB(41, 62, 60)
		f.BorderSizePixel = 0
		f.Parent = parent
		round(f)
		local preview = thumbnail(f)
		preview(catalogId)
		return f, preview
	end
	local function buy(
		product: Types.Product,
		renderedRequestId: string?,
		renderedAway: boolean?
	): ()
		if storing then
			return
		end
		local s = state
		if
			s == nil
			or not s.available
			or (
				(not s.nearShop or renderedAway == true)
				and not PurchaseFlow.canRetryPrior(
					purchase,
					s,
					player.UserId,
					player:GetAttribute("ProfileStatus") == "Ready",
					purchaseRevision,
					renderedRequestId,
					product.id,
					os.clock()
				)
			)
		then
			lastError = "GoShop"
			errorUntil = os.clock() + 4
			return
		end
		local nextPurchase, shouldSend = PurchaseFlow.request(
			purchase,
			product.id,
			if purchase then purchase.requestId else Http:GenerateGUID(false),
			os.clock()
		)
		if not shouldSend then
			return
		end
		purchase = nextPurchase
		listKey = ""
		local packet: { [string]: unknown } =
			{ catalogId = product.id, requestId = nextPurchase.requestId }
		send("buy", packet)
	end
	local function renderShop(s: Types.Snapshot, refresh: () -> ()): ()
		shopBody:ClearAllChildren()
		local products: { [string]: Types.Product } = {}
		for _, product in s.catalog do
			products[product.id] = product
		end
		local offset = 0
		for _, base in shopCatalog(s) do
			if Finishes.variants[base.id] then
				continue
			end
			local pending = purchase
			local selected = if pending and Finishes.baseId(pending.catalogId) == base.id
				then pending.catalogId
				else shopSelection[base.id]
			local product = products[selected or base.id] or base
			local variants = Finishes.options[base.id]
			local coral = if variants then products[variants.Coral] else nil
			local lagoon = if variants then products[variants.Lagoon] else nil
			local extra = if coral and lagoon then 52 else 0
			local card, preview = row(shopBody, base.id, offset, product.id, 156 + extra)
			offset += 164 + extra
			local title = text(card, "Name", 4, 46, 15)
			title.Position, title.Size = UDim2.fromOffset(84, 4), UDim2.new(1, -92, 0, 32)
			title.Text = t(base.id)
			local description = text(card, "Description", 38, 42, 12)
			description.Position, description.Size =
				UDim2.fromOffset(84, 38), UDim2.new(1, -92, 0, 42)
			description.Text = t(base.id .. "Description")
			local dimensions = text(card, "Dimensions", 80, 24, 12)
			dimensions.Position, dimensions.Size =
				UDim2.fromOffset(84, 80), UDim2.new(1, -92, 0, 24)
			dimensions.Text = string.format(t("productSize"), base.width, base.depth)
			local price = text(card, "Price", 108 + extra, 36, 16)
			price.Position, price.Size = UDim2.fromOffset(12, 108 + extra), UDim2.fromOffset(72, 36)
			local buyButton = button(card, "Buy")
			buyButton.Position, buyButton.Size =
				UDim2.new(1, -132, 0, 104 + extra), UDim2.fromOffset(124, 44)
			local choices: { { id: string, label: string, control: TextButton } } = {}
			local function updateChoice(): ()
				preview(product.id)
				price.Text = "$" .. product.dollars
				local retry = pending ~= nil and PurchaseFlow.canRetry(pending, os.clock())
				buyButton.Text = t(
					if pending and pending.catalogId == product.id
						then (if retry then "retryPurchase" else "purchaseBusy")
						else "buyItem"
				)
				buyButton.Active = storing == nil
					and s.available
					and (s.nearShop or PurchaseFlow.canRetryPrior(
						purchase,
						s,
						player.UserId,
						player:GetAttribute("ProfileStatus") == "Ready",
						purchaseRevision,
						if pending then pending.requestId else nil,
						product.id,
						os.clock()
					))
					and (
						if pending
							then pending.catalogId == product.id and retry
							else s.dollars >= product.dollars
					)
				buyButton.AutoButtonColor = buyButton.Active
				buyButton.BackgroundTransparency = if buyButton.Active then 0 else 0.6
				for _, choice in choices do
					local checked = choice.id == product.id
					choice.control.Text = (if checked then "✓ " else "") .. t(choice.label)
					choice.control.BackgroundTransparency = if checked then 0 else 0.22
				end
			end
			if coral and lagoon then
				for index, option in
					{
						{ product = base, key = "Original", color = Color3.fromRGB(226, 216, 188) },
						{
							product = coral,
							key = "Coral",
							color = Color3.fromRGB(table.unpack(Finishes.colors.Coral)),
						},
						{
							product = lagoon,
							key = "Lagoon",
							color = Color3.fromRGB(table.unpack(Finishes.colors.Lagoon)),
						},
					}
				do
					local swatch = button(card, "Finish" .. option.key)
					swatch.Position, swatch.Size =
						UDim2.new((index - 1) / 3, 6, 0, 108), UDim2.new(1 / 3, -12, 0, 44)
					swatch.BackgroundColor3 = option.color
					swatch.TextColor3, swatch.TextSize = Color3.fromRGB(15, 30, 30), 12
					swatch.Active = pending == nil and storing == nil and s.available
					swatch.AutoButtonColor = swatch.Active
					table.insert(
						choices,
						{ id = option.product.id, label = "finish" .. option.key, control = swatch }
					)
					swatch.Activated:Connect(function()
						if
							shop.Visible
							and swatch.Active
							and purchase == nil
							and storing == nil
						then
							product = option.product
							shopSelection[base.id] = product.id
							updateChoice()
						end
					end)
				end
			end
			updateChoice()
			buyButton.Activated:Connect(function()
				if shop.Visible and buyButton.Active then
					buy(product, if pending then pending.requestId else nil, not s.nearShop)
					refresh()
				end
			end)
		end
		shopBody.CanvasSize = UDim2.fromOffset(0, offset)
	end
	local function storeItem(owned: Types.Owned): ()
		local s = state
		if s == nil or not s.available or not s.nearHome or purchase ~= nil then
			return
		end
		if storing == nil and owned.placed == nil then
			return
		end
		local nextStore, shouldSend = StoreFlow.request(
			storing,
			owned.id,
			s.editorId,
			s.revision,
			if storing then storing.requestId else "store:" .. Http:GenerateGUID(false),
			os.clock()
		)
		if not shouldSend then
			return
		end
		storing = nextStore
		listKey = ""
		focus = { tab = "Furniture", id = owned.id }
		local packet: { [string]: unknown } = {
			requestId = nextStore.requestId,
			itemId = nextStore.itemId,
			revision = nextStore.revision,
		}
		send("store", packet)
	end

	local function ownedRoom(s: Types.Snapshot?): Instance?
		local homes = workspace:FindFirstChild("Homes")
		local room = if homes and s then homes:FindFirstChild(s.homeName) else nil
		return if room and room:GetAttribute("OwnerUserId") == player.UserId then room else nil
	end
	-- This is a voluntary investment cue, not another purchase entry point.
	-- The confirmed profile and actual owner-only sale/model must agree.
	local function garageGoal(s: Types.Snapshot?): string?
		local record = if s then s.career else nil
		if
			not s
			or s ~= garageSnapshot
			or not s.available
			or s.onboarding ~= "DONE"
			or planBlocked()
			or not record
			or type(record.move) ~= "number"
			or not (record.move >= 1 and record.move <= 9007199254740991 and record.move % 1 == 0)
			or type(record.ownsCompact) ~= "boolean"
			or type(s.dollars) ~= "number"
			or not (s.dollars >= 0 and s.dollars <= 9007199254740991 and s.dollars % 1 == 0)
		then
			return nil
		end
		local room = ownedRoom(s)
		local garage = if room then room:FindFirstChild("PersonalGarage") else nil
		if not room or not garage or not garage:IsA("Folder") then
			return nil
		end
		local ready = room:GetAttribute("CompactVanReady")
		local sale = garage:FindFirstChild("Sale")
		local van = garage:FindFirstChild("CompactVan")
		if record.ownsCompact then
			local driver = if van and van:IsA("Model") then van:FindFirstChild("Driver") else nil
			if
				ready ~= true
				or sale
				or not van
				or van:GetAttribute("Kind") ~= "Compact"
				or not driver
				or not driver:IsA("VehicleSeat")
				or driver:GetAttribute("CourierOwner") ~= player.UserId
			then
				return nil
			end
			return t("careerGarageOwned") .. "\n" .. t("careerGarageBenefit")
		end
		if (ready ~= nil and ready ~= false) or van or not sale or not sale:IsA("BasePart") then
			return nil
		end
		-- The location hint names MOVE, so do not advertise a missing reference marker.
		local moving = room:FindFirstChild("Moving")
		local depot = if moving then moving:FindFirstChild("Pickup") else nil
		local movePlate = if depot then depot:FindFirstChild("Plate") else nil
		if not movePlate or not movePlate:IsA("BasePart") then
			return nil
		end
		local plate = sale:FindFirstChild("Plate")
		local prompt = if plate and plate:IsA("BasePart")
			then plate:FindFirstChild("TransportAction")
			else nil
		if
			not prompt
			or not prompt:IsA("ProximityPrompt")
			or prompt:GetAttribute("Owner") ~= player.UserId
			or prompt:GetAttribute("ActionKey") ~= "garageBuy"
			or prompt:GetAttribute("CaptionKey") ~= "garagePrice"
		then
			return nil
		end
		local price = prompt:GetAttribute("Number")
		if
			type(price) ~= "number"
			or not (price >= 1 and price <= 9007199254740991 and price % 1 == 0)
		then
			return nil
		end
		local balance = if s.dollars >= price
			then t("careerGarageAffordable")
			else string.format(t("careerGarageNeed"), price - s.dollars)
		return string.format(t("garagePrice"), price)
			.. "\n"
			.. balance
			.. "\n"
			.. t("careerGarageLocation")
	end
	local function districtAvailable(s: Types.Snapshot?, kind: string): boolean
		if not s or not s.available or s.onboarding ~= "DONE" then
			return false
		end
		local room = ownedRoom(s)
		if not room then
			return false
		end
		local station, step = Sites.station(room, kind)
		return station ~= nil and step ~= nil and (kind ~= "Renovation" or step ~= "Painting")
	end
	local function receiptOffer(
		room: Instance,
		kind: "Courier" | "Moving" | "Renovation"
	): Instance?
		local station, step = Sites.station(room, kind)
		local depot = room:FindFirstChild(kind)
		-- A paid route advertises the next offer before a new order is accepted.
		if
			not station
			or not depot
			or (step ~= "Offer" and not (kind ~= "Renovation" and step == "Paid"))
			or depot:GetAttribute("Phase") ~= step
		then
			return nil
		end
		local pay = depot:GetAttribute("OfferPay")
		return if type(pay) == "number" and pay > 0 and pay < math.huge then depot else nil
	end
	local function firstReceiptAlternative(s: Types.Snapshot?): ("Courier" | "Renovation")?
		if
			not s
			or not s.available
			or s.onboarding ~= "DONE"
			or player:GetAttribute("ProfileStatus") ~= "Ready"
		then
			return nil
		end
		local record = s.career
		local receipt = if record then record.lastDistrict else nil
		if not record or not receipt then
			return nil
		end
		local firstCourier = receipt.kind == "Courier"
			and receipt.next == "Moving"
			and record.parcel == 1
		local firstAssembly = receipt.kind == "Workshop"
			and receipt.next == "Workshop"
			and record.assembly == 1
			and not record.nook
		local room = if firstCourier or firstAssembly then ownedRoom(s) else nil
		if not room then
			return nil
		end
		if firstCourier then
			local courier = receiptOffer(room, "Courier")
			return if courier
					and courier:GetAttribute("Fragile") == true
					and receiptOffer(room, "Moving")
				then "Courier"
				else nil
		end
		return if Sites.canStart(room, "Workshop") and receiptOffer(room, "Renovation")
			then "Renovation"
			else nil
	end
	local function closeForDistrict(): ()
		exclusive()
		hidePanels()
		homePanel.Visible = false
	end
	local function followDistrict(kind: Sites.Kind): boolean
		if planBlocked() or not districtAvailable(state, kind) then
			return false
		end
		routeTarget, workshopStep = kind, nil
		closeForDistrict()
		return true
	end
	local function updateWorkshop(s: Types.Snapshot?): ()
		workshopGoal = nil
		local kind = routeTarget
		if
			kind ~= "Workshop"
			and kind ~= "Courier"
			and kind ~= "Repair"
			and kind ~= "Lamp"
			and kind ~= "Moving"
			and kind ~= "Renovation"
			and kind ~= "Atelier"
		then
			return
		end
		local room = ownedRoom(s)
		if not s or not s.available or not room then
			routeTarget = nil
			return
		end
		local station, step, offset = Sites.station(room, kind)
		local courierStep = Sites.deliveryStep(kind, step, station)
		local workAction = Sites.workAction(room, kind, step)
		if
			(kind == "Renovation" and step == "Painting")
			or not station
			or not step
			or not offset
			or (workshopStep ~= nil and step ~= workshopStep and not courierStep and not workAction)
		then
			routeTarget = nil
			return
		end
		workshopStep = step
		local point = station.CFrame:PointToWorldSpace(offset)
		local labelKey = if kind == "Workshop"
			then "workshopDesk"
			elseif courierStep then courierStep.label
			elseif kind == "Courier" then "districtCourier"
			elseif kind == "Moving" then "districtMoving"
			elseif kind == "Lamp" then "districtLamp"
			else "districtRepair"
		local root = if player.Character
			then player.Character:FindFirstChild("HumanoidRootPart")
			else nil
		local depot = if courierStep and courierStep.group == "Recipient"
			then room:FindFirstChild(kind)
			else nil
		local address = if depot then depot:GetAttribute("Address") else nil
		local goal: Goals.Goal = {
			address = if type(address) == "number" then address else nil,
			key = kind .. ":" .. s.homeName .. (if courierStep then ":" .. tostring(step) else ""),
			kind = kind,
			roomName = s.homeName,
			destination = { point.X, point.Y, point.Z },
			labelKey = labelKey,
			areaKey = labelKey,
			actionKey = if courierStep
				then courierStep.action
				elseif workAction then workAction
				elseif kind == "Workshop" then "workshopPrompt"
				else "districtPrompt",
			available = true,
			near = (kind ~= "Workshop" or s.nearHome)
				and root ~= nil
				and root:IsA("BasePart")
				and step ~= "Ride"
				and (root.Position - point).Magnitude
					<= (if step == "Unload" or step == "Handover" then 7 else 3.5),
		}
		workshopGoal = goal
	end
	local function render(): ()
		local s = state
		updateWorkshop(s)
		local selected = routeTarget
		screen:SetAttribute(
			"TravelState",
			if selected
				then selected .. ":" .. tostring(s ~= nil and s.available) .. ":" .. tostring(
					if Goals.isDistrict(selected)
						then workshopGoal ~= nil and workshopGoal.near
						else s ~= nil and (if selected == "Home"
							then s.nearHome
							else s.nearShop)
				)
				else ""
		)
		local cue = homeObjective()
		screen:SetAttribute("HomeObjectiveState", if cue then cue.key else "")
		planner.render(s, planBlocked())
		renderRentalNotice()
		if storing or (focus and focus.tab == "Furniture") then
			inventoryFilter = "All"
		end
		local inventoryView = Inventory.project(if s then s.items else {}, inventoryFilter)
		local ready = s ~= nil and s.available and player:GetAttribute("ProfileStatus") == "Ready"
		local record = if ready and s then s.career else nil
		local receipt = if record then record.lastDistrict else nil
		if record then
			local id = if receipt then receipt.id else nil
			if seenCareer and receipt and id ~= lastWorkId then
				toastUntil = os.clock() + 10
			end
			seenCareer, lastWorkId = true, id
		end
		workToast.Visible = receipt ~= nil
			and screen.Enabled
			and workToast:GetAttribute("Fits") == true
			and not planBlocked()
			and screen:GetAttribute("ModalOpen") ~= true
			and not rentalNotice.Visible
			and os.clock() < toastUntil
		if workToast.Visible and receipt then
			local key = if record
					and record.door == 1
					and receipt.kind == "Repair"
					and receipt.next == "Lamp"
					and districtAvailable(s, "Lamp")
				then "districtReceiptFirstLampToast"
				else "districtReceiptToast"
			workToast.Text = string.format(t(key), receipt.dollars, receipt.xp)
		end
		if career.Visible then
			careerTitle.Text, careerBack.Text = t("careerTitle"), t("backHome")
			careerBody.Visible = record ~= nil
			receiptLabel.Visible, nextWork.Visible = receipt ~= nil, receipt ~= nil
			alternativeRoute = if not planBlocked() then firstReceiptAlternative(s) else nil
			local choose = alternativeRoute ~= nil
			nextAlternative.Visible, nextAlternative.Active, nextAlternative.Selectable =
				choose, choose, choose
			nextAlternative.Text = t(
				if alternativeRoute == "Renovation"
					then "careerFirstNookRoute"
					else "careerFirstCeramicsRoute"
			)
			nextWork.Size = if choose then splitRouteSize else fullRouteSize
			local offset = if receipt then 108 else 0
			local garageCaption = if record then garageGoal(s) else nil
			local expandedGarage = if garageCaption then 94 else 0
			garageRecord.Visible = garageCaption ~= nil
			if garageCaption then
				garageRecord.Text = garageCaption
			end
			if record and (receiptOffset ~= offset or garageOffset ~= expandedGarage) then
				for entry, position in careerPositions do
					entry.Position = UDim2.new(
						position.X.Scale,
						position.X.Offset,
						position.Y.Scale,
						position.Y.Offset
							+ offset
							+ (if position.Y.Offset >= 488 then expandedGarage else 0)
					)
				end
				garageRecord.Position = UDim2.fromOffset(16, 488 + offset)
				receiptOffset, garageOffset = offset, expandedGarage
				careerBody.CanvasSize = UDim2.fromOffset(0, 656 + offset + expandedGarage)
			end
			if receipt then
				receiptLabel.Text = string.format(
					t("districtReceipt"),
					t("districtReceipt" .. receipt.kind),
					receipt.dollars,
					receipt.xp
				)
				nextWork.Text = t(
					if alternativeRoute == "Courier"
						then "careerFirstMoveRoute"
						else "careerGo" .. receipt.next
				)
			end
			nextWork.Active = receipt ~= nil
				and not planBlocked()
				and districtAvailable(s, receipt.next)
			nextWork.AutoButtonColor, nextWork.BackgroundTransparency =
				nextWork.Active, if nextWork.Active then 0 else 0.55
			if record then
				careerInfo.Text = string.format(
					t("careerLevel"),
					record.level,
					record.xp,
					record.toNext,
					record.reputation
				)
				paintRecord.Text = string.format(t("careerPaint"), record.paint, record.paintingXP)
				assemblyRecord.Text =
					string.format(t("careerAssembly"), record.assemblyXP, record.assembly)
				if record.assemblyKinds ~= nil then
					assemblyRecord.Text ..= "\n" .. (if record.assemblyKinds == 3
						then t("careerPressEarned")
						else string.format(t("careerPressGoal"), record.assemblyKinds))
				end
				repairRecord.Text = if record.lamps ~= nil and record.door > 0
					then string.format(
						t("careerRepairAndLamp"),
						record.repairXP,
						record.door,
						record.lamps
					)
					else string.format(t("careerRepair"), record.repairXP, record.door)
				transportRecord.Text = string.format(
					t("careerTransport"),
					record.transportXP,
					record.parcel,
					record.move
				)
				repairRecord.Text ..= if record.door == 0 then "\n" .. t("lampUnlock") else ""
				transportRecord.Text ..= if record.parcel > 0 and record.move == 0
					then "\n" .. t("careerTryMoving")
					else ""
				for kind, actionButton in careerActions do
					actionButton.Text = t(
						if kind == "Renovation" and record.nook
							then "careerSeeProject"
							elseif kind == "Atelier" and record.atelier then "careerSeeAtelier"
							else "careerGo" .. kind
					)
					actionButton.Active = not planBlocked()
						and (kind == "Painting" or districtAvailable(s, kind))
					actionButton.AutoButtonColor = actionButton.Active
					actionButton.BackgroundTransparency = if actionButton.Active then 0 else 0.55
				end
				projectRecord.Text = t(if record.nook then "careerNookDone" else "careerNookOpen")
				finishRecord.Text =
					t(if record.level >= 2 then "careerFinishEarned" else "careerFinishGoal")
			else
				careerInfo.Text = t("offerWaiting")
			end
		end
		for _, entry in sections do
			local section: Inventory.Filter = entry.id
			local b = filterButtons[section]
			b.Text = (if section == inventoryFilter then "✓ " else "")
				.. string.format(
					t("inventory" .. section),
					if ready
						then tostring(Inventory.count(inventoryView.counts, section))
						else "—"
				)
			b.Active, b.AutoButtonColor = ready and not planBlocked(), ready and not planBlocked()
			b.BackgroundTransparency = if b.Active then 0 else 0.6
		end
		shopTitle.Text = t("shopTitle") .. (if s then " · $" .. s.dollars else "")
		inventoryTitle.Text = t("inventoryTitle")
		shopBack.Text = t(if purchasedItem then "openInventory" else "backHome")
		inventoryBack.Text = t("backHome")
		returnButton.Text = t("returnHome")
		routeButton.Text = t(if routeTarget == "Shop" then "stopShopRoute" else "showShopRoute")
		local routeReady = routeTarget == "Shop"
			or (s ~= nil and s.available and player:GetAttribute("ProfileStatus") == "Ready")
		routeButton.Active, routeButton.AutoButtonColor = routeReady, routeReady
		routeButton.BackgroundTransparency = if routeReady then 0 else 0.5
		homeRouteButton.Text = t(
			if routeTarget == "Home"
				then "stopHomeRoute"
				elseif s and s.nearHome then "alreadyHome"
				else "walkHome"
		)
		local homeRouteReady = s ~= nil
			and s.available
			and not planBlocked()
			and (routeTarget == "Home" or not s.nearHome)
		homeRouteButton.Active, homeRouteButton.AutoButtonColor = homeRouteReady, homeRouteReady
		homeRouteButton.BackgroundTransparency = if homeRouteReady then 0 else 0.5
		local errorText = if lastError and os.clock() < errorUntil
			then t("homeError" .. lastError)
			else nil
		local storeText = if storing
			then t(
				if StoreFlow.canRetry(storing, os.clock()) then "storeUncertain" else "storePending"
			)
			else nil
		shopInfo.Text = if storeText
			then storeText
			elseif purchase then t(
				if PurchaseFlow.canRetry(purchase, os.clock())
					then "purchaseUncertain"
					else "purchasePending"
			)
			else errorText or t(if s and s.nearShop then "shopReady" else "shopTravel")
		inventoryInfo.Text = storeText
			or errorText
			or t(
				if not ready
					then "offerWaiting"
					elseif s and s.nearHome then "inventoryHint"
					else "inventoryGoHome"
			)
		builder.render()
		if s == nil then
			return
		end
		local key = language()
			.. inventoryFilter
			.. tostring(ready)
			.. tostring(s.available)
			.. tostring(s.nearHome)
			.. tostring(s.nearShop)
			.. s.onboarding
			.. s.dollars
			.. s.revision
			.. (
				if purchase
					then purchase.requestId .. tostring(PurchaseFlow.canRetry(purchase, os.clock()))
					else ""
			)
		if storing then
			key ..= storing.requestId .. tostring(StoreFlow.canRetry(storing, os.clock()))
		end
		-- An away-retry control depends on the full profile revision/status,
		-- not only the housing revision used by the rest of the shop list.
		if purchase and not s.nearShop then
			key ..= tostring(
				PurchaseFlow.canRetryPrior(
					purchase,
					s,
					player.UserId,
					player:GetAttribute("ProfileStatus") == "Ready",
					purchaseRevision,
					purchase.requestId,
					purchase.catalogId,
					os.clock()
				)
			)
		end
		for _, owned in s.items do
			key ..= owned.id .. (if owned.placed then "placed" else "stored")
		end
		if key == listKey then
			return
		end
		listKey = key
		inventoryBody:ClearAllChildren()
		renderShop(s, render)
		for index, owned in inventoryView.items do
			local card = row(inventoryBody, owned.id, (index - 1) * 108, owned.catalogId, 100)
			local title = text(card, "Name", 4, 40, 15)
			title.Position = UDim2.fromOffset(84, 4)
			title.Size = UDim2.new(1, -92, 0, 40)
			title.Text = Strings.furnitureName(language(), owned.catalogId)
				.. " · "
				.. t(if owned.placed then "itemPlaced" else "itemStored")
			local b = button(card, "Place")
			b.Position = UDim2.new(0.3, 0, 0, 48)
			b.Size = UDim2.new(0.35, -6, 0, 44)
			b.Text = t(if owned.placed then "moveItem" else "placeItem")
			b.Active = s.available and s.nearHome and storing == nil and purchase == nil
			b.AutoButtonColor = b.Active
			b.BackgroundTransparency = if b.Active then 0 else 0.6
			b.Activated:Connect(function()
				local current = state
				if
					inventory.Visible
					and not builder.isActive()
					and current
					and current.available
					and current.nearHome
					and storing == nil
					and purchase == nil
				then
					hidePanels()
					builder.enter(owned, current)
				end
			end)
			local store = button(card, "Store")
			store.Position = UDim2.new(0.65, 0, 0, 48)
			store.Size = UDim2.new(0.35, -8, 0, 44)
			local storeIntent = storing
			local pendingItem = storeIntent ~= nil and storeIntent.itemId == owned.id
			local retryStore = storeIntent ~= nil and StoreFlow.canRetry(storeIntent, os.clock())
			store.Text = t(
				if pendingItem
					then (if retryStore then "retryStore" else "storeBusy")
					else "storeItem"
			)
			store.Visible = owned.placed ~= nil or pendingItem
			store.Active = s.available
				and s.nearHome
				and purchase == nil
				and (storeIntent == nil or (pendingItem and retryStore))
			store.AutoButtonColor = store.Active
			store.BackgroundTransparency = if store.Active then 0 else 0.6
			store.Activated:Connect(function()
				storeItem(owned)
				render()
			end)
		end
		if #inventoryView.items == 0 then
			local empty = text(inventoryBody, "Empty", 8, 70, 17)
			empty.Text = t(
				if not ready
					then "offerWaiting"
					elseif inventoryFilter == "All" then "emptyInventory"
					else "emptyInventory" .. inventoryFilter
			)
		end
		inventoryBody.CanvasSize = UDim2.fromOffset(0, math.max(90, #inventoryView.items * 108))
		local target = focus
		if target then
			local body = if target.tab == "Shop" then shopBody else inventoryBody
			local card = body:FindFirstChild(target.id)
			if card and card:IsA("Frame") then
				body.CanvasPosition = Vector2.new(0, card.Position.Y.Offset)
				focus = nil
			end
		end
		for _, rootPanel in { shop, inventory } do
			for _, gui in rootPanel:GetDescendants() do
				if gui:IsA("GuiObject") then
					gui.ZIndex = 11
				end
			end
		end
	end
	for _, entry in sections do
		local section: Inventory.Filter = entry.id
		local b = filterButtons[section]
		b.Activated:Connect(function()
			local current = state
			if
				not inventory.Visible
				or current == nil
				or not current.available
				or planBlocked()
			then
				return
			end
			if inventoryFilter ~= section then
				inventoryFilter, focus, listKey = section, nil, ""
				inventoryBody.CanvasPosition = Vector2.zero
				render()
			end
		end)
	end
	for kind, action in careerActions do
		action.Activated:Connect(function()
			if
				not screen.Enabled
				or not career.Visible
				or not careerBody.Visible
				or not action.Active
			then
				return
			end
			local s = state
			if not s or not s.available or not s.career or planBlocked() then
				return
			end
			if kind == "Painting" then
				routeTarget = nil
				hidePanels()
				homePanel.Visible = false
				openJobs()
			elseif followDistrict(kind :: Sites.Kind) then
				render()
			end
		end)
	end
	workToast.Activated:Connect(function()
		if
			workToast.Visible
			and screen.Enabled
			and screen:GetAttribute("ModalOpen") ~= true
			and not planBlocked()
		then
			toastUntil = 0
			show("Career")
			careerBody.CanvasPosition = Vector2.zero
			render()
		end
	end)
	nextWork.Activated:Connect(function()
		local s = state
		local receipt = if s and s.career then s.career.lastDistrict else nil
		if
			screen.Enabled
			and career.Visible
			and nextWork.Active
			and receipt
			and (alternativeRoute == nil or firstReceiptAlternative(s) == alternativeRoute)
			and followDistrict(receipt.next :: Sites.Kind)
		then
			render()
		end
	end)
	nextAlternative.Activated:Connect(function()
		local kind = alternativeRoute
		if
			screen.Enabled
			and career.Visible
			and nextAlternative.Visible
			and nextAlternative.Active
			and kind ~= nil
			and firstReceiptAlternative(state) == kind
			and followDistrict(kind)
		then
			render()
		end
	end)
	planner = RoomPlanner.start(screen, language, function(catalogId: string, itemId: string?)
		local current = state
		if current == nil or not current.available or planBlocked() then
			return
		end
		local tab, id = "Shop", Finishes.baseId(catalogId)
		for _, owned in current.items do
			if owned.id == itemId and Finishes.baseId(owned.catalogId) == id then
				tab, id = "Furniture", owned.id
				break
			end
		end
		if tab == "Shop" and id ~= catalogId then
			for _, product in current.catalog do
				if product.id == catalogId then
					shopSelection[id] = catalogId
					break
				end
			end
		end
		focus = { tab = tab, id = id }
		show(tab)
		render()
	end, function()
		local current = state
		if current == nil or not current.available or planBlocked() then
			return
		end
		routeTarget = nil
		hidePanels()
		homePanel.Visible = false
		openJobs()
	end, function(id: string)
		local s = state
		if s and s.available and s.nearHome and not planBlocked() then
			local packet: { [string]: unknown } = { finishId = id, revision = s.revision }
			send("finish", packet)
		end
	end, function()
		local s = state
		local rental = if s then s.rental else nil
		if
			s
			and rental
			and planner.isVisible()
			and s.available
			and s.nearHome
			and not planBlocked()
			and rental.remaining <= rental.grace
			and s.dollars >= rental.price
		then
			local packet: { [string]: unknown } = { revision = s.revision }
			send("rent", packet)
		end
	end)
	for _, back in { shopBack, inventoryBack, careerBack } do
		back.Activated:Connect(function()
			if back == shopBack and purchasedItem then
				focus = { tab = "Furniture", id = purchasedItem }
				purchasedItem = nil
				show("Furniture")
				render()
			else
				hidePanels()
				homePanel.Visible = true
			end
		end)
	end
	returnButton.Activated:Connect(function()
		returnHome:FireServer()
		task.delay(0.8, function()
			send("sync", nil)
		end)
	end)
	homeRouteButton.Activated:Connect(function()
		local current = state
		if not homePanel.Visible or current == nil or not current.available or planBlocked() then
			return
		end
		if routeTarget == "Home" then
			routeTarget = nil
		elseif not current.nearHome then
			routeTarget = "Home"
			hidePanels()
			homePanel.Visible = false
		end
		render()
	end)
	routeButton.Activated:Connect(function()
		if routeTarget == "Shop" then
			routeTarget = nil
			render()
		elseif state and state.available and player:GetAttribute("ProfileStatus") == "Ready" then
			routeTarget = "Shop"
			hidePanels()
			homePanel.Visible = false
			render()
		end
	end)
	event.OnClientEvent:Connect(function(s: Types.Snapshot)
		state = s
		garageSnapshot = if s.available and player:GetAttribute("ProfileStatus") == "Ready"
			then s
			else nil
		observeRental(s)
		local nextStore, storeOutcome = StoreFlow.observe(storing, s)
		storing = nextStore
		if storeOutcome == "Confirmed" then
			lastError, errorUntil = "Stored", os.clock() + 4
		elseif storeOutcome == "Expired" then
			lastError, errorUntil = "Restart", os.clock() + 4
		end
		if s.error then
			lastError = s.error
			errorUntil = os.clock() + 4
		end
		local nextPurchase, outcome, itemId, observedRevision = PurchaseFlow.observeSnapshot(
			purchase,
			s,
			player.UserId,
			player:GetAttribute("ProfileStatus") == "Ready",
			purchaseRevision
		)
		purchaseRevision = observedRevision
		purchase = nextPurchase
		if outcome == "ConfirmedWorkshop" then
			purchasedItem = nil
			lastError, errorUntil = "AlreadyInWorkshop", os.clock() + 4
		elseif outcome == "Confirmed" then
			purchasedItem = itemId
			lastError, errorUntil = "Bought", os.clock() + 4
			routeTarget = nil
		end
		if s.openShop then
			show("Shop")
		end
		builder.update(s)
		render()
	end)
	local rentalStatus = player:GetAttributeChangedSignal("ProfileStatus"):Connect(function()
		garageSnapshot = nil
		garageRecord.Visible = false
		rentalObservation = nil
		renderRentalNotice()
		if player:GetAttribute("ProfileStatus") == "Ready" then
			send("sync", nil)
		end
	end)
	-- Stop counting display time at the visibility boundary, not the next sync.
	local rentalModal = screen:GetAttributeChangedSignal("ModalOpen"):Connect(renderRentalNotice)
	local rentalEnabled = screen:GetPropertyChangedSignal("Enabled"):Connect(renderRentalNotice)
	local homeSync = RunService.RenderStepped:Connect(function()
		-- Expire at the next visible frame, independent of the existing sync throttle.
		if noticeVisibleAt and os.clock() - noticeVisibleAt >= noticeRemaining then
			renderRentalNotice()
		end
		local inBuild = builder.isActive()
		if
			(
				shop.Visible
				or inventory.Visible
				or planner.isVisible()
				or inBuild
				or routeTarget ~= nil
				or (state ~= nil and state.onboarding == "DONE")
			) and os.clock() - syncAt > 1
		then
			syncAt = os.clock()
			send("sync", nil)
			render()
		end
	end)
	screen.Destroying:Once(function()
		homeSync:Disconnect()
		rentalStatus:Disconnect()
		rentalModal:Disconnect()
		rentalEnabled:Disconnect()
	end)
	send("sync", nil)
	return {
		objective = homeObjective,
		travel = function(): Goals.Goal?
			if Goals.isDistrict(routeTarget) then
				return workshopGoal
			end
			if routeTarget == "Home" then
				return Goals.home(true, state)
			end
			if routeTarget ~= "Shop" then
				return nil
			end
			local shopModel = workspace:FindFirstChild("NeighborhoodShop")
			local counter = if shopModel then shopModel:FindFirstChild("Counter") else nil
			if counter == nil or not counter:IsA("BasePart") then
				return nil
			end
			local position = counter.Position + Vector3.new(0, 1.5, 6)
			return Goals.shop(true, state, { position.X, position.Y, position.Z })
		end,
		stopRoute = function(): ()
			routeTarget = nil
			render()
		end,
		render = render,
		routeDistrict = function(kind: string): boolean
			if
				not Goals.isDistrict(kind)
				or planBlocked()
				or not districtAvailable(state, kind)
			then
				return false
			end
			-- A directory click is acknowledged only after the actual route resolves.
			-- Do not hide its offer page, or replace a previous goal, on a failed handoff.
			local previousTarget: ("Home" | "Shop" | Sites.Kind)? = routeTarget
			local previousStep, previousGoal = workshopStep, workshopGoal
			routeTarget, workshopStep = kind :: Sites.Kind, nil
			updateWorkshop(state)
			if routeTarget ~= kind or not workshopGoal then
				routeTarget, workshopStep, workshopGoal = previousTarget, previousStep, previousGoal
				return false
			end
			render()
			if routeTarget ~= kind or not workshopGoal then
				routeTarget, workshopStep, workshopGoal = previousTarget, previousStep, previousGoal
				render()
				return false
			end
			closeForDistrict()
			return true
		end,
		show = function(tab: string): ()
			if
				tab == "Workshop"
				or tab == "Courier"
				or tab == "Repair"
				or tab == "Lamp"
				or tab == "Moving"
				or tab == "Renovation"
				or tab == "Atelier"
			then
				if followDistrict(tab) then
					render()
				end
				return
			end
			builder.stop()
			show(tab)
			render()
		end,
		hide = function(): ()
			builder.stop()
			hidePanels()
		end,
	}
end
return Controller
