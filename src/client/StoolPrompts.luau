--!strict
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local Strings = require(game:GetService("ReplicatedStorage").Shared.Strings)
local Controller = {}
function Controller.start(screen: ScreenGui, language: () -> string): () -> ()
	local player = Players.LocalPlayer
	local homes = workspace:WaitForChild("Homes")
	local prompts: { [ProximityPrompt]: boolean } = {}
	local function isBikeHint(prompt: ProximityPrompt): boolean
		return prompt.Name == "CourierAction"
			and prompt:GetAttribute("ActionKey") == "courierMount"
			and prompt:GetAttribute("CaptionKey") == "courierRideHint"
	end
	local function localize(prompt: ProximityPrompt): ()
		local key, caption, number =
			prompt:GetAttribute("ActionKey"),
			prompt:GetAttribute("CaptionKey"),
			prompt:GetAttribute("Number")
		if type(key) == "string" and type(caption) == "string" and type(number) == "number" then
			if isBikeHint(prompt) then
				local input = UIS.PreferredInput
				caption = if input == Enum.PreferredInput.Touch
					then "courierRideTouchHint"
					elseif input == Enum.PreferredInput.KeyboardAndMouse then caption
					else "courierRideNeutralHint"
			end
			prompt.ActionText = Strings.text(language(), key)
			prompt.ObjectText = string.format(
				Strings.text(language(), caption),
				number,
				prompt:GetAttribute("Extra") or 0,
				prompt:GetAttribute("Gross") or 0,
				prompt:GetAttribute("Rent") or 0
			)
		end
	end
	local function paint(prompt: ProximityPrompt): ()
		local owner = prompt:GetAttribute("Owner")
		prompt.Enabled = (
			owner == player.UserId
			or (
				prompt.Name == "HomePortalExit"
				and type(owner) == "number"
				and screen:GetAttribute("VisitingOwnerId") == owner
			)
		)
			and screen.Enabled
			and screen:GetAttribute("ModalOpen") ~= true
			and player:GetAttribute("ProfileStatus") == "Ready"
		localize(prompt)
	end
	local function render(): ()
		for prompt in prompts do
			paint(prompt)
		end
	end
	local function track(instance: Instance): ()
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
			prompts[instance] = true
			paint(instance)
		end
	end
	local connections = {
		homes.DescendantAdded:Connect(track),
		homes.DescendantRemoving:Connect(function(instance)
			if instance:IsA("ProximityPrompt") then
				prompts[instance] = nil
			end
		end),
		screen:GetAttributeChangedSignal("ModalOpen"):Connect(render),
		screen:GetAttributeChangedSignal("VisitingOwnerId"):Connect(render),
		screen:GetPropertyChangedSignal("Enabled"):Connect(render),
		player:GetAttributeChangedSignal("ProfileStatus"):Connect(render),
		UIS:GetPropertyChangedSignal("PreferredInput"):Connect(function()
			for prompt in prompts do
				if prompt:GetAttribute("Owner") == player.UserId and isBikeHint(prompt) then
					localize(prompt)
				end
			end
		end),
	}
	for _, instance in homes:GetDescendants() do
		track(instance)
	end
	screen.Destroying:Once(function()
		for _, c in connections do
			c:Disconnect()
		end
		for prompt in prompts do
			prompt.Enabled = false
		end
		table.clear(prompts)
	end)
	return render
end
return Controller
