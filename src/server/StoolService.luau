--!strict
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Http = game:GetService("HttpService")
local Profiles = require("./ProfileService")
local Economy = require("./Domain/Economy")
local Config = require("./Domain/EconomyConfig")
local Rules = require("./Domain/RoomRules")
local Assembly = require("./Domain/StoolAssembly")
local Bench = require("./StoolBench")
local Plans = require("./Domain/DistrictPlan")
local WorkPlan = require(RS.Shared.AssemblyWorkPlan)
local OfferPreview = require(RS.Shared.DistrictOfferPreview)
local Service = {}
function Service.start(profiles: Profiles.API): ()
	local remote = RS:WaitForChild("DistrictJobCommand")
	assert(remote:IsA("RemoteEvent"), "District job command missing")
	local abandon: { [Player]: (string) -> () } = {}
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
		local attempt: string? = nil
		local commissioned = false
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
		local function draw(feedback: string?, pressed: boolean?): ()
			generation += 1
			for _, prompt in prompts do
				prompt:Destroy()
			end
			table.clear(prompts)
			local epoch = generation
			local currentProfile = profiles.read(owner)
			local hasPress = currentProfile ~= nil and Economy.assemblyKinds(currentProfile) == 3
			local current = work.kit or "stool"
			local firstJoint = current == "stool"
				and (work.step == 3 or work.step == 4)
				and currentProfile ~= nil
				and Economy.assemblyCount(currentProfile, "stool") == 0
			local aim = view.draw(work.step, hasPress, pressed, firstJoint)
			view.model:SetAttribute("Step", work.step)
			view.model:SetAttribute("Mistakes", work.mistakes)
			local check = Assembly.checkStep(work.kit)
			view.model:SetAttribute("Kit", current)
			local action, wrong = Assembly.action(work.step, work.kit)
			local offer = action == "kitAccept"
			view.model:SetAttribute(
				"Phase",
				if offer then (if work.step == 0 then "Offer" else "Paid") else "Active"
			)
			view.model:SetAttribute("CancelToken", if offer then nil else attempt)
			local featured: Assembly.Kit?, order = nil, 0
			if offer and currentProfile then
				featured, order = Economy.assemblyCommission(currentProfile)
				if
					featured
					and not Assembly.valid(featured, {
						[featured] = Config.assemblyPay[featured] ~= nil,
						Desk = home.model:FindFirstChild("Desk") == desk
							and view.model.Parent == home.model,
						Tool = view.model:FindFirstChild("HexKey") ~= nil,
					})
				then
					warn("District assembly template unavailable", featured)
					featured = nil
				end
			end
			view.model:SetAttribute("CommissionKit", featured)
			view.model:SetAttribute(
				"CommissionQuote",
				if featured then Economy.assemblyDollars(featured, 0, true) else nil
			)
			view.model:SetAttribute(
				"CommissionSeed",
				if featured then Plans.seed(owner.UserId, order) else nil
			)
			view.model:SetAttribute(
				"CommissionId",
				if featured then "assembly:" .. owner.UserId .. ":" .. order else nil
			)
			local previewKey = if offer and currentProfile then "workshop-" .. generation else nil
			local preview: string? = nil
			if previewKey and currentProfile then
				local quotes: { OfferPreview.KitQuote } = {}
				for _, kit in { "stool", "shelf", "cabinet" } do
					local pay = Config.assemblyPay[kit]
					if
						not pay
						or not Assembly.valid(kit :: Assembly.Kit, {
							[kit] = pay ~= nil,
							Desk = home.model:FindFirstChild("Desk") == desk
								and view.model.Parent == home.model,
							Tool = view.model:FindFirstChild("HexKey") ~= nil,
						})
					then
						break
					end
					table.insert(quotes, {
						kit = kit,
						base = pay.dollars,
						max = Economy.assemblyDollars(kit, 0, featured == kit),
					})
				end
				preview = OfferPreview.encodeWorkshop({
					kind = "Workshop",
					phase = if work.step == 0 then "Offer" else "Paid",
					key = previewKey,
					featured = featured,
					commissionId = if featured
						then "assembly:" .. owner.UserId .. ":" .. order
						else nil,
					commissionQuote = if featured
						then Economy.assemblyDollars(featured, 0, true)
						else nil,
				}, quotes)
			end
			view.model:SetAttribute("OfferPreviewKey", if preview then previewKey else nil)
			view.model:SetAttribute("OfferPreview", preview)
			local quote = Economy.assemblyDollars(current, work.mistakes, commissioned)
			view.model:SetAttribute("Quote", if offer then nil else quote)
			view.model:SetAttribute(
				"AssemblyPlan",
				if not offer and attempt
					then WorkPlan.encode(
						attempt,
						current,
						work.step,
						check,
						if current == "cabinet" then check - 1 else check,
						work.mistakes,
						quote
					)
					else nil
			)
			view.model:SetAttribute(
				"RouteAction",
				if offer
					then nil
					elseif firstJoint then action
					elseif wrong then (if action == "kitHex"
						then "kitSelectTool"
						else "kitSelectPart")
					else action
			)
			local choices: { string } = if offer
				then { "kitAccept", "shelfAccept", "cabinetAccept" }
				else { action }
			if wrong then
				table.insert(choices, if action == "kitHex" then 1 else 2, wrong)
			end
			if hasPress and Assembly.canPress(work) then
				table.insert(choices, "kitPress")
			end
			for i, key in choices do
				local prompt = Instance.new("ProximityPrompt")
				prompt.Name, prompt.ActionText, prompt.ObjectText = "StoolAction", key, "Stool"
				prompt:SetAttribute("ActionKey", key)
				prompt:SetAttribute("Owner", owner.UserId)
				local chosen = if offer then Assembly.offers[key] else current
				local pay = Config.assemblyPay[chosen]
				local prefix = if chosen == "stool" then "kit" else chosen
				local paid = work.step == check + 2 and chosen == current
				local special = offer and chosen == featured
				local status = feedback
					or (
						if special
							then "assemblyCommissionOffer"
							elseif paid then prefix .. "Paid"
							elseif offer then prefix .. "Offer"
							elseif work.step == check + 1 then (if current == "cabinet"
								then "cabinetInspected"
								else "kitInspected")
							elseif
								work.step >= 3
								and work.step < check
								and (current ~= "cabinet" or work.step <= 11)
							then (if current == "stool"
								then "kitSocket"
								else prefix .. "Joint")
							else prefix .. "Title"
					)
				prompt:SetAttribute("CaptionKey", status)
				prompt:SetAttribute(
					"Extra",
					if special
						then pay.cleanBonus + Config.assemblyCommission.dollars
						elseif offer and not paid then pay.cleanBonus
						else work.mistakes
				)
				prompt:SetAttribute(
					"Number",
					if special
						then pay.dollars
						elseif paid or work.step == check + 1 then quote
						elseif offer then pay.dollars
						else math.clamp(math.floor((work.step - 3) / 3) + 1, 1, 4)
				)
				prompt.KeyboardKeyCode = if i == 1
					then Enum.KeyCode.E
					elseif i == 2 then Enum.KeyCode.F
					else Enum.KeyCode.R
				prompt.GamepadKeyCode = if i == 1
					then Enum.KeyCode.ButtonX
					elseif i == 2 then Enum.KeyCode.ButtonY
					else Enum.KeyCode.ButtonR1
				prompt.UIOffset = Vector2.new(0, if offer then (i - 2) * 68 else (i - 1) * 68)
				prompt.ClickablePrompt, prompt.RequiresLineOfSight, prompt.AutoLocalize =
					true, false, false
				prompt.MaxActivationDistance = 7
				prompt.HoldDuration = if action == "kitHex"
						or key == "kitPress"
						or work.step == check
						or key == "cabinetHandover"
					then 0.55
					else 0.18
				local held: Model? = nil
				local began = 0
				prompt.PromptButtonHoldBegan:Connect(function(actor)
					if
						not busy
						and epoch == generation
						and actor:GetAttribute("ProfileStatus") == "Ready"
						and near(actor)
					then
						held, began = actor.Character, os.clock()
					end
				end)
				prompt.Triggered:Connect(function(actor: Player)
					if
						busy
						or epoch ~= generation
						or actor ~= owner
						or not held
						or held ~= actor.Character
						or os.clock() - began < prompt.HoldDuration - 0.05
						or os.clock() - began > 3
						or actor:GetAttribute("ProfileStatus") ~= "Ready"
						or not near(actor)
					then
						return
					end
					held = nil
					local p = profiles.read(actor)
					if not p or not p.onboarding.completed then
						return
					end
					if work.step == check + 1 then
						local character = actor.Character
						local submitting = attempt
						local submittedOrder = sequence
						if not submitting then
							return
						end
						busy = true
						local kit = work.kit or "stool"
						if Economy.assemblyCount(p, kit) < submittedOrder then
							profiles.change(actor, function(candidate)
								return Economy.deliverAssembly(
									candidate,
									kit,
									submittedOrder,
									work.mistakes,
									os.time(),
									commissioned
								)
							end, function()
								return attempt == submitting
									and generation == epoch
									and work.step == check + 1
									and actor.Character == character
									and near(actor)
							end)
						end
						busy = false
						local confirmed = profiles.read(actor)
						if view.model.Parent ~= home.model then
							return
						end
						if
							not confirmed
							or Economy.assemblyCount(confirmed, kit) ~= submittedOrder
						then
							draw("kitRetry")
							return
						end
						work.step, attempt = check + 2, nil
					else
						if
							special
							and (
								Economy.assemblyCommission(p) ~= chosen
								or not view.model:FindFirstChild("HexKey")
							)
						then
							draw(nil)
							return
						end
						if key == "kitPress" then
							if not Assembly.press(work, Economy.assemblyKinds(p) == 3) then
								return
							end
						elseif not Assembly.advance(work, key) then
							return
						end
						if offer then
							commissioned = special
							attempt = Http:GenerateGUID(false)
							local kit = work.kit or "stool"
							sequence = Economy.assemblyCount(p, kit) + 1
							if chosen ~= current then
								view.model:Destroy()
								view = Bench.create(desk, chosen)
							end
						end
					end
					draw(
						if not offer and key == wrong
							then (if key == "kitHammer"
								then "kitNeedHex"
								elseif key == "cabinetReversed" then "cabinetRailHint"
								elseif current ~= "stool" then "shelfNeedPart"
								else "kitNeedLeg")
							else nil,
						key == "kitPress"
					)
				end)
				table.insert(prompts, prompt)
				prompt.Parent = aim
			end
		end
		abandon[owner] = function(token)
			local kit = work.kit or "stool"
			local check = Assembly.checkStep(work.kit)
			if
				busy
				or attempt == nil
				or token ~= attempt
				or work.step < 1
				or work.step > check + 1
				or owner.Parent ~= Players
				or profiles.home(owner) ~= home
				or view.model.Parent ~= home.model
				or home.model:FindFirstChild("Desk") ~= desk
				or owner:GetAttribute("ProfileStatus") ~= "Ready"
			then
				return
			end
			local character = owner.Character
			local hum = if character and character:IsDescendantOf(workspace)
				then character:FindFirstChildOfClass("Humanoid")
				else nil
			local saved = profiles.read(owner)
			if not hum or hum.Health <= 0 or not saved or not saved.onboarding.completed then
				return
			end
			local paid = Economy.assemblyCount(saved, kit)
			if paid >= sequence then
				-- A confirmed handover is never discarded, even if its reply was lost.
				work.step, attempt = check + 2, nil
			elseif paid == sequence - 1 then
				-- Only the current unpacked kit is transient. A qualified press and the
				-- featured commission are derived from the unchanged, confirmed profile.
				attempt = nil
				work = { step = 0, mistakes = 0 }
				commissioned = false
				if kit ~= "stool" then
					generation += 1
					view.model:Destroy()
					view = Bench.create(desk)
				end
			else
				return
			end
			draw(nil)
		end
		draw(nil)
	end
	remote.OnServerEvent:Connect(function(owner: Player, action: unknown, token: unknown)
		local handler = abandon[owner]
		if handler and action == "abandonWorkshop" and type(token) == "string" and #token <= 36 then
			handler(token)
		end
	end)
	Players.PlayerRemoving:Connect(function(owner: Player)
		abandon[owner] = nil
	end)
	profiles.changed:Connect(attach)
	for _, player in Players:GetPlayers() do
		attach(player)
	end
end
return Service
