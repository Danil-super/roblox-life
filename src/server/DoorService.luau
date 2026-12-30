--!strict
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Http = game:GetService("HttpService")
local Profiles = require("./ProfileService")
local Repair = require("./Domain/DoorRepair")
local Economy = require("./Domain/Economy")
local Scene = require("./DoorScene")
local Plans = require("./Domain/DistrictPlan")
local WorkPlan = require(RS.Shared.RepairWorkPlan)
local OfferPreview = require(RS.Shared.DistrictOfferPreview)
local Service = {}
function Service.start(profiles: Profiles.API)
	local remote = RS:WaitForChild("DistrictJobCommand")
	assert(remote:IsA("RemoteEvent"), "District job command missing")
	local abandon: { [Player]: (string) -> () } = {}
	local function attach(owner: Player)
		local home, p = profiles.home(owner), profiles.read(owner)
		if
			not home
			or not p
			or not p.onboarding.completed
			or home.model:FindFirstChild("RepairDoor")
		then
			return
		end
		local model, aim, render, assets = Scene.create(home.model, home.origin)
		local sequence = (p.doorsRepaired or 0) + 1
		local work = Repair.new(sequence)
		local attempt: string? = nil
		local busy = false
		local function offer(index: number): Repair.State?
			local available = assets()
			local generated = Repair.generated(owner.UserId, index)
			if Repair.valid(generated, available) then
				return generated
			end
			warn("District repair template unavailable", Repair.template(generated))
			local fallback = Repair.new(index)
			return if Repair.valid(fallback, available) then fallback else nil
		end
		local function near(actor: Player): boolean
			local char = actor.Character
			if
				actor ~= owner
				or owner.Parent ~= Players
				or profiles.home(owner) ~= home
				or model.Parent ~= home.model
				or not char
				or not char:IsDescendantOf(workspace)
			then
				return false
			end
			local root, hum =
				char:FindFirstChild("HumanoidRootPart"), char:FindFirstChildOfClass("Humanoid")
			if not root or not root:IsA("BasePart") or not hum or hum.Health <= 0 then
				return false
			end
			local delta = aim.Position - root.Position
			if not (delta.Magnitude <= 8) then
				return false
			end
			local ray = RaycastParams.new()
			ray.FilterType, ray.FilterDescendantsInstances =
				Enum.RaycastFilterType.Exclude, { char, model }
			return workspace:Raycast(root.Position, delta, ray) == nil
		end
		local function draw(feedback: string?)
			aim:ClearAllChildren()
			render(work)
			local phase = work.phase
			model:SetAttribute(
				"CancelToken",
				if phase == "Offer" or phase == "Paid" then nil else attempt
			)
			local nextOrder = if phase == "Paid" then sequence + 1 else sequence
			local quote = if phase == "Offer" or phase == "Paid" then offer(nextOrder) else work
			if not quote then
				model:SetAttribute("OfferPay", nil)
				model:SetAttribute("OfferPreviewKey", nil)
				model:SetAttribute("OfferPreview", nil)
				model:SetAttribute("RepairRound", nil)
				model:SetAttribute("RepairPlan", nil)
				return
			end
			local quotePay = Repair.pay(nextOrder, quote.notches == 4).dollars
			model:SetAttribute("OfferPay", quotePay)
			model:SetAttribute("Paired", quote.paired)
			model:SetAttribute("Precision", quote.notches == 4)
			model:SetAttribute("Template", Repair.template(quote))
			model:SetAttribute("OrderId", "door:" .. owner.UserId .. ":" .. nextOrder)
			model:SetAttribute("Seed", Plans.seed(owner.UserId, nextOrder))
			local offerKey = "door:" .. owner.UserId .. ":" .. nextOrder
			local preview = OfferPreview.encodeStation({
				kind = "Repair",
				phase = phase,
				stage = phase,
				key = offerKey,
				orderId = offerKey,
				token = if phase == "Offer" or phase == "Paid" then nil else attempt,
				paired = quote.paired,
				precision = quote.notches == 4,
				quote = quotePay,
			})
			model:SetAttribute("OfferPreviewKey", if preview then offerKey else nil)
			model:SetAttribute("OfferPreview", preview)
			-- A paired door returns to Diagnose after the first functional check.
			-- Publish only the round number, not the diagnosed fitting or spare.
			local round = if attempt
					and phase ~= "Offer"
					and phase ~= "Paid"
				then (if work.paired and not work.hinge then 2 else 1)
				else nil
			model:SetAttribute("RepairRound", round)
			model:SetAttribute(
				"RepairPlan",
				WorkPlan.encode({
					raw = nil,
					token = attempt,
					kind = "Door",
					phase = phase,
					round = round,
					paired = quote.paired,
					quote = quotePay,
					action = nil,
				})
			)
			local hint = feedback
				or (
					if phase == "Paid"
						then "doorNextOffer"
						elseif phase == "Offer" and work.paired then "doorPairedOffer"
						elseif phase == "Offer" and quote.notches == 4 then "doorPrecisionOffer"
						elseif phase == "Inspect" and work.paired then "doorPairedInspect"
						elseif phase == "Diagnose" then (if work.hinge
							then "doorDroops"
							else "doorSticks")
						elseif phase == "Parts" then (if work.hinge
							then "doorWornPin"
							else "doorBentPlate")
						else "doorHint" .. phase
				)
			for i, key in Repair.choices[phase] do
				local action = Instance.new("ProximityPrompt")
				action.Name, action.ActionText, action.ObjectText = "DoorAction", key, hint
				action:SetAttribute("Owner", owner.UserId)
				action:SetAttribute("ActionKey", key)
				action:SetAttribute("CaptionKey", hint)
				action:SetAttribute(
					"Number",
					if phase == "Align"
						then work.position
						elseif phase == "Offer" then quotePay
						else Repair.pay(sequence, work.notches == 4).dollars
				)
				action:SetAttribute("Extra", if phase == "Paid" then quotePay else work.target)
				action.KeyboardKeyCode = if i == 1 then Enum.KeyCode.E else Enum.KeyCode.F
				action.GamepadKeyCode = if i == 1
					then Enum.KeyCode.ButtonX
					else Enum.KeyCode.ButtonY
				action.UIOffset = Vector2.new(0, (i - 1) * 76)
				action.HoldDuration, action.MaxActivationDistance, action.RequiresLineOfSight, action.AutoLocalize =
					0.28, 7.5, false, false
				local held: Model? = nil
				local since = 0
				action.PromptButtonHoldBegan:Connect(function(actor)
					if
						not busy
						and near(actor)
						and actor:GetAttribute("ProfileStatus") == "Ready"
					then
						held, since = actor.Character, os.clock()
					end
				end)
				action.Triggered:Connect(function(actor)
					if
						busy
						or action.Parent ~= aim
						or actor ~= owner
						or not held
						or held ~= actor.Character
						or os.clock() - since < 0.20
						or os.clock() - since > 3
					then
						return
					end
					local character = held
					held = nil
					local profile = profiles.read(actor)
					if not profile or not near(actor) then
						return
					end
					local message: string? = nil
					if key == "doorSubmit" then
						busy = true
						if (profile.doorsRepaired or 0) < sequence then
							profiles.change(actor, function(candidate)
								return Economy.repairDoor(
									candidate,
									sequence,
									os.time(),
									work.notches == 4
								)
							end, function()
								return actor.Character == character and near(actor)
							end)
						end
						busy = false
						if model.Parent ~= home.model then
							return
						end
						local confirmed = profiles.read(actor)
						if confirmed and confirmed.doorsRepaired == sequence then
							work.phase = "Paid"
						else
							message = "kitRetry"
						end
					else
						if key == "doorAccept" then
							local nextIndex = (profile.doorsRepaired or 0) + 1
							local selected = offer(nextIndex)
							if
								not selected
								or nextIndex ~= nextOrder
								or Repair.template(selected) ~= Repair.template(quote)
							then
								draw(nil)
								return
							end
							sequence, work = nextIndex, selected
							attempt = Http:GenerateGUID(false)
						end
						message = Repair.advance(work, key)
					end
					draw(message)
				end)
				action.Parent = aim
			end
		end
		abandon[owner] = function(token)
			if
				busy
				or attempt == nil
				or token ~= attempt
				or work.phase == "Offer"
				or work.phase == "Paid"
				or owner.Parent ~= Players
				or profiles.home(owner) ~= home
				or model.Parent ~= home.model
				or owner:GetAttribute("ProfileStatus") ~= "Ready"
			then
				return
			end
			local character = owner.Character
			local hum = if character and character:IsDescendantOf(workspace)
				then character:FindFirstChildOfClass("Humanoid")
				else nil
			local profile = profiles.read(owner)
			if not hum or hum.Health <= 0 or not profile then
				return
			end
			-- A successful handover with a lost reply must never become an abandoned order.
			if (profile.doorsRepaired or 0) >= sequence then
				sequence = profile.doorsRepaired or sequence
				work = Repair.new(sequence)
				work.phase = "Paid"
			else
				-- The same unpaid sequence and seed are offered again, with no profile write.
				work = offer(sequence) or Repair.new(sequence)
			end
			attempt = nil
			draw(nil)
		end
		draw(nil)
	end
	remote.OnServerEvent:Connect(function(owner: Player, action: unknown, token: unknown)
		local handler = abandon[owner]
		if handler and action == "abandonDoor" and type(token) == "string" and #token <= 36 then
			handler(token)
		end
	end)
	Players.PlayerRemoving:Connect(function(owner: Player)
		abandon[owner] = nil
	end)
	profiles.changed:Connect(attach)
	for _, p in Players:GetPlayers() do
		attach(p)
	end
end
return Service
