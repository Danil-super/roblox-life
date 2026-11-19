--!strict
local Players = game:GetService("Players")
local Profiles = require("./ProfileService")
local World = require("./World")
local OwnerPrompt = {}
function OwnerPrompt.bind(
	profiles: Profiles.API,
	owner: Player,
	home: World.Home,
	folder: Instance,
	promptName: string
)
	local function near(target: BasePart): Humanoid?
		local char = owner.Character
		if
			not char
			or not char:IsDescendantOf(workspace)
			or owner.Parent ~= Players
			or profiles.home(owner) ~= home
			or not target:IsDescendantOf(folder)
		then
			return nil
		end
		local hum, root =
			char:FindFirstChildOfClass("Humanoid"), char:FindFirstChild("HumanoidRootPart")
		if not hum or hum.Health <= 0 or not root or not root:IsA("BasePart") then
			return nil
		end
		local delta = target.Position - root.Position
		if not (delta.Magnitude <= 8) then
			return nil
		end
		local ray = RaycastParams.new()
		ray.FilterType, ray.FilterDescendantsInstances =
			Enum.RaycastFilterType.Exclude, { char, folder }
		return if workspace:Raycast(root.Position, delta, ray) then nil else hum
	end
	local function prompt(
		target: BasePart,
		action: string,
		caption: string,
		alternate: boolean,
		perform: (Humanoid) -> (),
		number: number?,
		extra: number?
	)
		local p = Instance.new("ProximityPrompt")
		p.Name, p.ActionText, p.ObjectText = promptName, action, caption
		p:SetAttribute("Owner", owner.UserId)
		p:SetAttribute("ActionKey", action)
		p:SetAttribute("CaptionKey", caption)
		p:SetAttribute("Number", number or 0)
		p:SetAttribute("Extra", extra)
		p.HoldDuration, p.MaxActivationDistance, p.RequiresLineOfSight, p.AutoLocalize =
			0.35, 7.5, false, false
		if alternate then
			p.KeyboardKeyCode, p.GamepadKeyCode, p.UIOffset =
				Enum.KeyCode.F, Enum.KeyCode.ButtonY, Vector2.new(0, 78)
		end
		local heldBy: Humanoid? = nil
		local began = 0
		p.PromptButtonHoldBegan:Connect(function(actor)
			if actor == owner and owner:GetAttribute("ProfileStatus") == "Ready" then
				heldBy, began = near(target), os.clock()
			end
		end)
		p.Triggered:Connect(function(actor)
			if actor ~= owner or p.Parent ~= target then
				return
			end
			local hum, elapsed = heldBy, os.clock() - began
			heldBy = nil
			if
				hum
				and elapsed >= 0.25
				and elapsed <= 3
				and hum == near(target)
				and profiles.read(owner)
			then
				perform(hum)
			end
		end)
		p.Parent = target
		return p
	end
	return near, prompt
end
return OwnerPrompt
