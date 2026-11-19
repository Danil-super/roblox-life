--!strict
local Assembly = require("./Domain/StoolAssembly")
local Profile = require("./Domain/Profile")
local Profiles = require("./ProfileService")
local OwnerPrompt = require("./OwnerPrompt")
local Bench = require("./StoolBench")
local World = require("./World")

local Shelf = {}
function Shelf.attach(
	owner: Player,
	profiles: Profiles.API,
	home: World.Home,
	site: Folder,
	wall: BasePart,
	installed: boolean,
	savedLight: Profile.ReadingLight?
): ((Profile.ReadingLight?) -> ())?
	local near, prompt = OwnerPrompt.bind(profiles, owner, home, site, "RenovationAction")
	local top = wall.CFrame * CFrame.new(0, -1.6, 3.6)
	local mount = wall.CFrame * CFrame.new(-0.2, -0.55, wall.Size.Z / 2 + 0.55)
	local function board(name: string, size: Vector3, frame: CFrame): Part
		local p = Instance.new("Part")
		p.Name, p.Size, p.CFrame = name, size, frame
		p.Color, p.Material = Color3.fromRGB(172, 130, 89), Enum.Material.Wood
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
		p.Parent = site
		return p
	end
	local desk = board("ShelfBenchTop", Vector3.new(5.5, 0.18, 2.6), top * CFrame.new(0, -0.09, 0))
	local legs = {}
	for _, x in { -2.2, 2.2 } do
		table.insert(
			legs,
			board("Trestle", Vector3.new(0.22, 1.72, 2), top * CFrame.new(x, -1.04, 0))
		)
	end
	local point = board("ShelfPoint", Vector3.one * 0.15, top)
	point.Transparency = 1
	local view = Bench.create(desk, "shelf")
	view.model.Name = "ShelfKit"
	local work: Assembly.State = { step = 1, kit = "shelf", mistakes = 0 }
	local checked = Assembly.checkStep("shelf") + 1
	local tone: Profile.ReadingLight = "Warm"
	local chosen = false
	local strip = board("ReadingLight", Vector3.new(1.7, 0.09, 0.16), top)
	strip.Material, strip.Transparency, strip.Parent = Enum.Material.Neon, 1, view.model
	local lamp = Instance.new("PointLight")
	lamp.Range, lamp.Brightness, lamp.Enabled, lamp.Parent = 7, 1.2, false, strip
	local function showLight(setting: Profile.ReadingLight)
		local plank = view.model:FindFirstChild("ShelfBoard")
		assert(plank and plank:IsA("BasePart"), "Shelf board missing")
		strip.CFrame = plank.CFrame * CFrame.new(0, -(plank.Size.Y + strip.Size.Y) / 2, 0.39)
		local color = if setting == "Warm"
			then Color3.fromRGB(255, 193, 120)
			else Color3.fromRGB(172, 218, 255)
		strip.Transparency, strip.Color, lamp.Color, lamp.Enabled = 0, color, color, true
	end
	local prompts: { ProximityPrompt } = {}
	local function clear()
		for _, p in prompts do
			p:Destroy()
		end
		table.clear(prompts)
	end
	local function draw(feedback: string?)
		clear()
		local aim = view.draw(work.step)
		point.CFrame = if work.step == checked and chosen
			then mount
			else CFrame.new(aim.WorldPosition) * top.Rotation
		local action, wrong = Assembly.action(work.step, "shelf")
		if work.step == checked then
			if chosen then
				action = "nookMountShelf"
			else
				showLight(tone)
				action = if tone == "Warm" then "nookKeepWarm" else "nookKeepCool"
				wrong = "nookSwitchLight"
			end
		end
		point:SetAttribute("ActionKey", action)
		point:SetAttribute("Step", work.step)
		local function choice(key: string, alternate: boolean)
			local p = prompt(
				point,
				key,
				feedback
					or (
						if work.step == checked and not chosen
							then "nookTryLight"
							else "nookShelfKit"
					),
				alternate,
				function(hum)
					local saved = profiles.read(owner)
					if not saved or saved.renovationStage ~= "Painted" then
						return
					end
					if key == "nookSwitchLight" then
						tone = if tone == "Warm" then "Cool" else "Warm"
						draw()
					elseif key == "nookKeepWarm" or key == "nookKeepCool" then
						chosen = true
						draw()
					elseif key == "nookMountShelf" then
						profiles.change(owner, function(candidate)
							return Profile.installNookShelf(candidate, work, tone)
						end, function()
							return near(point) == hum and work.step == checked and chosen
						end)
					elseif Assembly.advance(work, key) then
						draw(
							if key ~= wrong
								then nil
								elseif key == "kitHammer" then "kitNeedHex"
								else "shelfNeedPart"
						)
					end
				end
			)
			table.insert(prompts, p)
		end
		choice(action, action == "kitHex")
		if wrong then
			choice(wrong, action ~= "kitHex")
		end
	end
	local function install(setting: Profile.ReadingLight?)
		clear()
		view.draw(checked)
		if setting then
			showLight(setting)
		end
		local shelf = Instance.new("Model")
		shelf.Name, shelf.Parent = "MountedShelf", site
		for _, piece in view.model:GetChildren() do
			if
				piece:IsA("BasePart")
				and piece.Transparency == 0
				and piece.Name ~= "Blueprint"
				and not piece.Name:match("^PlanMark")
			then
				piece.CFrame = mount * top:ToObjectSpace(piece.CFrame)
				piece.Parent = shelf
			end
		end
		view.model:Destroy()
		desk:Destroy()
		for _, leg in legs do
			leg:Destroy()
		end
		point.CFrame = mount
		point:SetAttribute("ActionKey", "nookShelfInstalled")
		point:SetAttribute("Step", checked + 1)
	end
	if installed then
		install(savedLight)
		return nil
	end
	draw(nil)
	return install
end
return Shelf
