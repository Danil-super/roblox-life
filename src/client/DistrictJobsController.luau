--!strict
local Sites = require("./DistrictSites")
local District = {}
function District.start(
	jobs: Frame,
	heading: TextLabel,
	player: Player,
	rates: Instance,
	t: (string) -> string,
	eligible: () -> boolean,
	choose: (string) -> ()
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
		1, 0, 4, UDim2.fromOffset(0, 370), page
	local back = button(page, "Back")
	back.Position, back.Size = UDim2.new(0, 16, 1, -54), UDim2.new(1, -32, 0, 44)
	local kinds: { Sites.Kind } = { "Workshop", "Courier", "Repair", "Moving", "Renovation" }
	local cards: { [string]: TextButton } = {}
	local function terms(kind: string): (string?, string?)
		local homes = workspace:FindFirstChild("Homes")
		local room = if homes then homes:FindFirstChild("Home_" .. player.UserId) else nil
		if not room or room:GetAttribute("OwnerUserId") ~= player.UserId then
			return nil, nil
		end
		if kind == "Courier" or kind == "Moving" or kind == "Renovation" then
			local part, stage = Sites.station(room, kind)
			local info = Sites.deliveryStep(kind, stage, part)
			local depot = room:FindFirstChild(kind)
			if kind == "Courier" and depot and part then
				local address, pay = depot:GetAttribute("Address"), depot:GetAttribute("OfferPay")
				if type(address) == "number" and type(pay) == "number" then
					return "$" .. pay .. " · №" .. address,
						if info
							then t(info.action)
							elseif depot:GetAttribute("Fragile") then t("courierCeramics")
							else nil
				end
				return nil, nil
			end
			if info and part then
				if kind == "Renovation" then
					return t("nookProject"), t(info.action)
				end
				local address = if depot then depot:GetAttribute("Address") else nil
				local pay = rates:GetAttribute(kind .. "Pay")
				if type(address) == "number" and type(pay) == "number" then
					return "$" .. pay .. " · №" .. address, t(info.action)
				end
			end
		end
		if kind == "Repair" or kind == "Workshop" then
			local station, stage = Sites.station(room, kind)
			if not station then
				return nil, nil
			end
			local nextAction = Sites.workAction(room, kind, stage)
			if not nextAction and not Sites.canStart(room, kind) then
				return nil, nil
			end
			if kind == "Repair" then
				local door = room:FindFirstChild("RepairDoor")
				local pay = if door then door:GetAttribute("OfferPay") else nil
				return if type(pay) == "number" then "$" .. pay else nil,
					if nextAction
						then t(nextAction)
						elseif door and door:GetAttribute("Paired") then t("doorPairBrief")
						else nil
			end
			if nextAction then
				local bench = room:FindFirstChild("StoolBench")
				local quote = if bench then bench:GetAttribute("Quote") else nil
				return if type(quote) == "number" then "$" .. quote else nil, t(nextAction)
			end
			local lo, hi = rates:GetAttribute("WorkshopMin"), rates:GetAttribute("WorkshopMax")
			return if type(lo) == "number" and type(hi) == "number"
				then "$" .. lo .. "–$" .. hi
				else nil,
				nil
		end
		if not Sites.canStart(room, kind) then
			return nil, nil
		end
		local pay = rates:GetAttribute(kind .. "Pay")
		return if type(pay) == "number" then "$" .. pay else nil, nil
	end
	for index, kind in kinds do
		local b = button(list, kind)
		b.Position, b.Size = UDim2.fromOffset(8, (index - 1) * 74), UDim2.new(1, -16, 0, 68)
		cards[kind] = b
		b.Activated:Connect(function()
			if jobs.Visible and page.Visible and eligible() and terms(kind) then
				choose(kind)
			end
		end)
	end
	local function render()
		local unlocked = player:GetAttribute("OnboardingStep") == "DONE"
		open.Visible = unlocked
		heading.Size = if unlocked then UDim2.new(0.5, -20, 0, 32) else UDim2.new(1, -32, 0, 32)
		open.Text = t("districtJobs")
		open.Active = unlocked and eligible()
		open.AutoButtonColor = open.Active
		if not jobs.Visible or not unlocked or not open.Active then
			page.Visible = false
		end
		if not page.Visible then
			return
		end
		title.Text, back.Text = t("districtJobs"), t("districtBack")
		for _, kind in kinds do
			local b = cards[kind]
			local pay, step = terms(kind)
			b.Text = t("districtCard" .. kind)
				.. "\n"
				.. (
					if pay
						then pay .. " · " .. (step or t("districtDirections"))
						else t("districtBusy")
				)
			b.Active, b.AutoButtonColor, b.BackgroundTransparency =
				pay ~= nil, pay ~= nil, if pay then 0 else 0.55
		end
	end
	open.Activated:Connect(function()
		if jobs.Visible and open.Visible and eligible() then
			page.Visible = true
			list.CanvasPosition = Vector2.zero
			render()
		end
	end)
	back.Activated:Connect(function()
		page.Visible = false
	end)
	jobs:GetPropertyChangedSignal("Visible"):Connect(function()
		if not jobs.Visible then
			page.Visible = false
		end
	end)
	return render
end
return District
