--!strict
local Players = game:GetService("Players")
local Profiles = require("./ProfileService")
local Economy = require("./Domain/Economy")
local Config = require("./Domain/EconomyConfig")
local Rules = require("./Domain/RoomRules")
local Assembly = require("./Domain/StoolAssembly")
local Bench = require("./StoolBench")
local Service = {}
function Service.start(profiles: Profiles.API): ()
	local function attach(owner: Player): ()
		local home, profile = profiles.home(owner), profiles.read(owner)
		if
			not home
			or not profile
			or not profile.onboarding.completed
			or home.model:FindFirstChild("StoolBench")
		then
			return
		end
		local desk = home.model:FindFirstChild("Desk")
		if not desk or not desk:IsA("BasePart") then
			return
		end
		local view = Bench.create(desk)
		local work: Assembly.State = { step = 0, mistakes = 0 }
		local sequence, generation = 0, 0
		local busy = false
		local prompts: { ProximityPrompt } = {}
		local function near(actor: Player): boolean
			if
				actor ~= owner
				or actor.Parent ~= Players
				or profiles.home(actor) ~= home
				or view.model.Parent ~= home.model
			then
				return false
			end
			local char = actor.Character
			local root = if char then char:FindFirstChild("HumanoidRootPart") else nil
			local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
			if
				not char
				or not char:IsDescendantOf(workspace)
				or not root
				or not root:IsA("BasePart")
				or not hum
				or hum.Health <= 0
			then
				return false
			end
			local offset = root.Position - home.origin
			local delta = desk.Position + Vector3.new(0, 1, 0) - root.Position
			if not Rules.contains(offset.X, offset.Y, offset.Z) or not (delta.Magnitude <= 8) then
				return false
			end
			local ray = RaycastParams.new()
			ray.FilterType, ray.FilterDescendantsInstances =
				Enum.RaycastFilterType.Exclude, { char }
			local hit = workspace:Raycast(root.Position, delta, ray)
			return hit == nil or hit.Instance == desk
		end
		local function draw(feedback: string?): ()
			generation += 1
			for _, prompt in prompts do
				prompt:Destroy()
			end
			table.clear(prompts)
			local epoch, openedAt = generation, os.clock()
			local aim = view.draw(work.step)
			view.model:SetAttribute("Step", work.step)
			view.model:SetAttribute("Mistakes", work.mistakes)
			local action, wrong = Assembly.action(work.step)
			local choices: { string } = { action }
			if wrong then
				table.insert(choices, if action == "kitHex" then 1 else 2, wrong)
			end
			for i, key in choices do
				local prompt = Instance.new("ProximityPrompt")
				prompt.Name, prompt.ActionText, prompt.ObjectText = "StoolAction", key, "Stool"
				prompt:SetAttribute("ActionKey", key)
				prompt:SetAttribute("Owner", owner.UserId)
				local status = feedback
					or (
						if work.step == 17
							then "kitPaid"
							elseif work.step == 0 then "kitOffer"
							elseif work.step == 16 then "kitInspected"
							elseif work.step >= 3 and work.step <= 14 then "kitSocket"
							else "kitTitle"
					)
				prompt:SetAttribute("CaptionKey", status)
				prompt:SetAttribute(
					"Extra",
					if work.step == 0 then Config.stool.cleanBonus else work.mistakes
				)
				prompt:SetAttribute(
					"Number",
					if work.step == 17 or work.step == 16
						then Config.stool.dollars + (if work.mistakes == 0
							then Config.stool.cleanBonus
							else 0)
						elseif work.step == 0 then Config.stool.dollars
						else math.clamp(math.floor((work.step - 3) / 3) + 1, 1, 4)
				)
				prompt.KeyboardKeyCode = if i == 1 then Enum.KeyCode.E else Enum.KeyCode.F
				prompt.GamepadKeyCode = if i == 1
					then Enum.KeyCode.ButtonX
					else Enum.KeyCode.ButtonY
				prompt.UIOffset = Vector2.new(0, if i == 2 then 68 else 0)
				prompt.ClickablePrompt, prompt.RequiresLineOfSight, prompt.AutoLocalize =
					true, false, false
				prompt.MaxActivationDistance = 7
				prompt.HoldDuration = if action == "kitHex" or action == "kitCheck"
					then 0.55
					else 0.18
				prompt.Triggered:Connect(function(actor: Player)
					if
						busy
						or epoch ~= generation
						or actor ~= owner
						or os.clock() - openedAt < prompt.HoldDuration - 0.05
						or actor:GetAttribute("ProfileStatus") ~= "Ready"
						or not near(actor)
					then
						return
					end
					local p = profiles.read(actor)
					if not p or not p.onboarding.completed then
						return
					end
					if key == "kitHandover" then
						local character = actor.Character
						busy = true
						if (p.stoolsBuilt or 0) < sequence then
							profiles.change(actor, function(candidate)
								return Economy.deliverStool(
									candidate,
									sequence,
									work.mistakes,
									os.time()
								)
							end, function()
								return actor.Character == character and near(actor)
							end)
						end
						busy = false
						local confirmed = profiles.read(actor)
						if view.model.Parent ~= home.model then
							return
						end
						if not confirmed or confirmed.stoolsBuilt ~= sequence then
							draw("kitRetry")
							return
						end
						work.step = 17
					else
						if key == "kitAccept" then
							sequence = (p.stoolsBuilt or 0) + 1
						end
						if not Assembly.advance(work, key) then
							return
						end
					end
					draw(
						if key == wrong
							then (if key == "kitHammer" then "kitNeedHex" else "kitNeedLeg")
							else nil
					)
				end)
				table.insert(prompts, prompt)
				prompt.Parent = aim
			end
		end
		draw(nil)
	end
	profiles.changed:Connect(attach)
	for _, player in Players:GetPlayers() do
		attach(player)
	end
end
return Service
