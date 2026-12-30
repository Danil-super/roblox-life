--!strict
local Players = game:GetService("Players")
local RS = game:GetService("ReplicatedStorage")
local Http = game:GetService("HttpService")
local Profiles = require("./ProfileService")
local OwnerPrompt = require("./OwnerPrompt")
local Lamp = require("./Domain/LampRepair")
local Economy = require("./Domain/Economy")
local Config = require("./Domain/EconomyConfig")
local WorkPlan = require(RS.Shared.RepairWorkPlan)
local OfferPreview = require(RS.Shared.DistrictOfferPreview)

local Service = {}
function Service.start(profiles: Profiles.API)
	local remote = RS:WaitForChild("DistrictJobCommand")
	assert(remote:IsA("RemoteEvent"), "District job command missing")
	local abandon: { [Player]: (string) -> () } = {}
	local function attach(owner: Player)
		local home, profile = profiles.home(owner), profiles.read(owner)
		if
			not home
			or not profile
			or not profile.onboarding.completed
			or (profile.doorsRepaired or 0) == 0
			or home.model:FindFirstChild("LampBench")
		then
			return
		end
		local model = Instance.new("Model")
		model.Name = "LampBench"
		model:SetAttribute("OfferPay", Config.lampPay.dollars)
		local origin = home.origin + Vector3.new(-17.5, 0, 22)
		local teal = Color3.fromRGB(49, 112, 104)
		local metal = Color3.fromRGB(59, 67, 75)
		local amber, blue = Color3.fromRGB(255, 187, 80), Color3.fromRGB(100, 184, 255)
		local function piece(name: string, size: Vector3, offset: Vector3, color: Color3): Part
			local part = Instance.new("Part")
			part.Name, part.Size, part.Position, part.Color = name, size, origin + offset, color
			part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch = true, false, false, false
			part.Material, part.Parent = Enum.Material.Metal, model
			return part
		end
		piece("Table", Vector3.new(4.2, 0.21, 2.1), Vector3.new(0, 2, 0), teal)
		for _, x in { -1.62, 1.62 } do
			piece("Trestle", Vector3.new(0.24, 2, 1.5), Vector3.new(x, 1, 0), metal)
		end
		piece("Base", Vector3.new(1.2, 0.14, 1.1), Vector3.new(0, 2.16, 0), metal)
		piece("Post", Vector3.new(0.15, 1.75, 0.15), Vector3.new(0, 3.05, 0), teal)
		piece("Shade", Vector3.new(1.4, 0.37, 1.2), Vector3.new(0, 4.05, 0), teal)
		local lens = piece("Lens", Vector3.new(1.15, 0.08, 0.95), Vector3.new(0, 3.83, 0), metal)
		local cartridge =
			piece("Module", Vector3.new(0.43, 0.18, 0.5), Vector3.new(-0.28, 2.27, 0), metal)
		local indicator =
			piece("Indicator", Vector3.new(0.2, 0.16, 0.1), Vector3.new(0, 2.23, 0.58), metal)
		local point = piece("WorkPoint", Vector3.one * 0.2, Vector3.new(0, 3, 0.75), metal)
		point.Transparency = 1
		local light = Instance.new("PointLight")
		light.Range, light.Color, light.Enabled, light.Parent =
			7, Color3.fromRGB(255, 221, 161), false, lens
		local near, prompt = OwnerPrompt.bind(profiles, owner, home, model, "DoorAction")
		local sequence = (profile.lampsRepaired or 0) + 1
		local work = Lamp.new(sequence)
		local attempt: string? = nil
		local busy = false
		local function draw(feedback: string?)
			point:ClearAllChildren()
			local stage = work.stage
			model:SetAttribute("Phase", stage)
			model:SetAttribute(
				"CancelToken",
				if stage == "Offer" or stage == "Paid" then nil else attempt
			)
			model:SetAttribute(
				"RouteAction",
				if stage == "Offer" or stage == "Paid" then nil else Lamp.actions[stage]
			)
			local offerKey = "lamp:"
				.. owner.UserId
				.. ":"
				.. (if stage == "Paid" then sequence + 1 else sequence)
			local preview = OfferPreview.encodeStation({
				kind = "Lamp",
				phase = stage,
				stage = stage,
				key = offerKey,
				token = if stage == "Offer" or stage == "Paid" then nil else attempt,
				quote = Config.lampPay.dollars,
			})
			model:SetAttribute("OfferPreviewKey", if preview then offerKey else nil)
			model:SetAttribute("OfferPreview", preview)
			local round = if attempt and stage ~= "Offer" and stage ~= "Paid" then 1 else nil
			model:SetAttribute("RepairRound", round)
			model:SetAttribute(
				"RepairPlan",
				WorkPlan.encode({
					raw = nil,
					token = attempt,
					kind = "Lamp",
					phase = stage,
					round = round,
					paired = nil,
					quote = Config.lampPay.dollars,
					action = Lamp.actions[stage],
				})
			)
			local tested = stage == "High" or stage == "Submit" or stage == "Paid"
			cartridge.Color = if stage == "Low" or tested
				then (if work.emitter then amber else blue)
				else metal
			light.Enabled = tested
			light.Brightness = if stage == "High" then 0.7 else 2
			lens.Color, lens.Material =
				if tested then light.Color else metal,
				if tested then Enum.Material.Neon else Enum.Material.Metal
			indicator.Color = if stage == "Diagnose" or stage == "Replace"
				then (if work.emitter then amber else blue)
				elseif tested then Color3.fromRGB(124, 235, 173)
				else metal
			local signal = if work.emitter then "Amber" else "Blue"
			-- Keep the written module cue available after a mistake; the indicator alone uses color.
			local caption = if feedback == "lampWrongSignal" or feedback == "lampWrongPart"
				then feedback .. signal
				elseif feedback then feedback
				elseif stage == "Diagnose" or stage == "Replace" then "lamp" .. signal
				else "lampHint" .. stage
			local function choice(key: string, alternate: boolean)
				prompt(point, key, caption, alternate, function(hum)
					local saved = profiles.read(owner)
					if busy or not saved or model.Parent ~= home.model then
						return
					end
					local message: string? = nil
					if stage == "Submit" then
						local submitting = attempt
						local order = sequence
						if not submitting then
							return
						end
						busy = true
						if (saved.lampsRepaired or 0) < order then
							profiles.change(owner, function(candidate)
								return Economy.repairLamp(candidate, order, os.time())
							end, function()
								return attempt == submitting
									and work.stage == "Submit"
									and model.Parent == home.model
									and near(point) == hum
							end)
						end
						busy = false
						if model.Parent ~= home.model then
							return
						end
						saved = profiles.read(owner)
						if saved and saved.lampsRepaired == order then
							work.stage, attempt = "Paid", nil
						else
							message = "kitRetry"
						end
					else
						if stage == "Offer" or stage == "Paid" then
							sequence = (saved.lampsRepaired or 0) + 1
							work = Lamp.new(sequence)
							attempt = Http:GenerateGUID(false)
						end
						message = Lamp.advance(work, key)
					end
					draw(message)
				end, Config.lampPay.dollars)
			end
			if stage == "Diagnose" then
				choice("lampTraceEmitter", false)
				choice("lampTraceControl", true)
			elseif stage == "Replace" then
				choice("lampFitEmitter", false)
				choice("lampFitControl", true)
			else
				choice(Lamp.actions[stage], false)
			end
		end
		abandon[owner] = function(token)
			if
				busy
				or attempt == nil
				or token ~= attempt
				or work.stage == "Offer"
				or work.stage == "Paid"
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
			local saved = profiles.read(owner)
			if not hum or hum.Health <= 0 or not saved then
				return
			end
			local paid = saved.lampsRepaired or 0
			if paid >= sequence then
				-- The payment may already be durable even if the bench missed its reply.
				sequence = paid
				work = Lamp.new(sequence)
				work.stage = "Paid"
			elseif paid == sequence - 1 then
				work = Lamp.new(sequence)
			else
				return
			end
			attempt = nil
			draw(nil)
		end
		model.Parent = home.model
		draw(nil)
	end
	remote.OnServerEvent:Connect(function(owner: Player, action: unknown, token: unknown)
		local handler = abandon[owner]
		if handler and action == "abandonLamp" and type(token) == "string" and #token <= 36 then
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
