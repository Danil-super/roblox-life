--!strict
local Players = game:GetService("Players")
local Strings = require(game:GetService("ReplicatedStorage").Shared.Strings)
local Controller = {}
function Controller.start(screen: ScreenGui, language: () -> string): () -> ()
	local player = Players.LocalPlayer
	local homes = workspace:WaitForChild("Homes")
	local prompts: { [ProximityPrompt]: boolean } = {}
	local function paint(prompt: ProximityPrompt): ()
		prompt.Enabled = prompt:GetAttribute("Owner") == player.UserId
			and screen.Enabled
			and screen:GetAttribute("ModalOpen") ~= true
			and player:GetAttribute("ProfileStatus") == "Ready"
		local key, caption, number =
			prompt:GetAttribute("ActionKey"),
			prompt:GetAttribute("CaptionKey"),
			prompt:GetAttribute("Number")
		if type(key) == "string" and type(caption) == "string" and type(number) == "number" then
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
		screen:GetPropertyChangedSignal("Enabled"):Connect(render),
		player:GetAttributeChangedSignal("ProfileStatus"):Connect(render),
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
