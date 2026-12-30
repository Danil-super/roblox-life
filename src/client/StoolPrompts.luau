--!strict
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local Strings = require(game:GetService("ReplicatedStorage").Shared.Strings)
local Controller = {}
function Controller.start(screen: ScreenGui, language: () -> string): () -> ()
	local player = Players.LocalPlayer
	local homes = workspace:WaitForChild("Homes")
	type Watch = { connection: RBXScriptConnection? }
	local prompts: { [ProximityPrompt]: Watch } = {}
	local stopped = false
	local attributes: { [string]: boolean } = {
		Owner = true,
		ActionKey = true,
		CaptionKey = true,
		Number = true,
		Extra = true,
		Gross = true,
		Rent = true,
	}
	local function isBikeHint(prompt: ProximityPrompt): boolean
		return prompt.Name == "CourierAction"
			and prompt:GetAttribute("ActionKey") == "courierMount"
			and prompt:GetAttribute("CaptionKey") == "courierRideHint"
	end
	local function integer(value: unknown): boolean
		return type(value) == "number"
			and value == value
			and math.abs(value) <= 9007199254740991
			and value % 1 == 0
	end
	local function localize(prompt: ProximityPrompt): boolean
		local key, caption, number =
			prompt:GetAttribute("ActionKey"),
			prompt:GetAttribute("CaptionKey"),
			prompt:GetAttribute("Number")
		local extra, gross, rent =
			prompt:GetAttribute("Extra"), prompt:GetAttribute("Gross"), prompt:GetAttribute("Rent")
		if
			type(key) ~= "string"
			or #key == 0
			or type(caption) ~= "string"
			or #caption == 0
			or not integer(number)
			or (extra ~= nil and not integer(extra))
			or (gross ~= nil and not integer(gross))
			or (rent ~= nil and not integer(rent))
		then
			return false
		end
		if isBikeHint(prompt) then
			local input = UIS.PreferredInput
			caption = if input == Enum.PreferredInput.Touch
				then "courierRideTouchHint"
				elseif input == Enum.PreferredInput.KeyboardAndMouse then caption
				else "courierRideNeutralHint"
		end
		local locale = language()
		-- Unused optional operands may be absent. A required missing operand
		-- cannot turn into a fabricated zero payout/rent or an untranslated cue.
		local ok, localized =
			pcall(string.format, Strings.text(locale, caption), number, extra, gross, rent)
		if not ok or type(localized) ~= "string" then
			return false
		end
		prompt.ActionText = Strings.text(locale, key)
		prompt.ObjectText = localized
		return true
	end
	local function paint(prompt: ProximityPrompt): ()
		local owner = prompt:GetAttribute("Owner")
		local complete = localize(prompt)
		prompt.Enabled = complete
			and (owner == player.UserId or (prompt.Name == "HomePortalExit" and type(owner) == "number" and screen:GetAttribute(
				"VisitingOwnerId"
			) == owner))
			and screen.Enabled
			and screen:GetAttribute("ModalOpen") ~= true
			and player:GetAttribute("ProfileStatus") == "Ready"
	end
	local function render(): ()
		if stopped then
			return
		end
		for prompt in prompts do
			paint(prompt)
		end
	end
	local function untrack(prompt: ProximityPrompt): ()
		local watch = prompts[prompt]
		if not watch then
			return
		end
		prompts[prompt] = nil
		if watch.connection then
			watch.connection:Disconnect()
		end
		prompt.Enabled = false
	end
	local function track(instance: Instance): ()
		if stopped then
			return
		end
		if
			instance:IsA("ProximityPrompt")
			and (
				instance.Name == "StoolAction"
				or instance.Name == "TransportAction"
				or instance.Name == "RenovationAction"
				or instance.Name == "CourierAction"
				or instance.Name == "DoorAction"
				or instance.Name == "DividerAction"
				or instance.Name == "TeamAction"
				or instance.Name == "WorkwearAction"
				or instance.Name == "HomePortalEntry"
				or instance.Name == "HomePortalExit"
			)
		then
			if prompts[instance] then
				return
			end
			local watch: Watch = { connection = nil }
			prompts[instance] = watch
			-- DescendantAdded may precede the owner and/or caption attributes.
			-- Only the current tracked instance may react; removed/reparented
			-- prompts cannot be revived by a queued callback from an old watch.
			watch.connection = instance.AttributeChanged:Connect(function(attribute)
				if not stopped and prompts[instance] == watch and attributes[attribute] then
					paint(instance)
				end
			end)
			paint(instance)
		end
	end
	local connections = {
		homes.DescendantAdded:Connect(track),
		homes.DescendantRemoving:Connect(function(instance)
			if instance:IsA("ProximityPrompt") then
				untrack(instance)
			end
		end),
		screen:GetAttributeChangedSignal("ModalOpen"):Connect(render),
		screen:GetAttributeChangedSignal("VisitingOwnerId"):Connect(render),
		screen:GetPropertyChangedSignal("Enabled"):Connect(render),
		player:GetAttributeChangedSignal("ProfileStatus"):Connect(render),
		UIS:GetPropertyChangedSignal("PreferredInput"):Connect(function()
			if stopped then
				return
			end
			for prompt in prompts do
				if prompt:GetAttribute("Owner") == player.UserId and isBikeHint(prompt) then
					paint(prompt)
				end
			end
		end),
	}
	for _, instance in homes:GetDescendants() do
		track(instance)
	end
	screen.Destroying:Once(function()
		stopped = true
		for _, c in connections do
			c:Disconnect()
		end
		for prompt, watch in prompts do
			if watch.connection then
				watch.connection:Disconnect()
			end
			prompt.Enabled = false
		end
		table.clear(prompts)
	end)
	return render
end
return Controller
