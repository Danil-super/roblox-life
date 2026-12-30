--!strict
local RS = game:GetService("ReplicatedStorage")
local Prop = require(RS.Assets.ClientDecorModels)
local Profiles = require("./ProfileService")
local Profile = require("./Domain/Profile")
local Economy = require("./Domain/Economy")
local Config = require("./Domain/EconomyConfig")
local Assembly = require("./Domain/StoolAssembly")
local World = require("./World")
local Cargo = require("./CourierScene")
local Bench = require("./StoolBench")
local Cabinet = require("./CabinetBench")
local OwnerPrompt = require("./OwnerPrompt")

local OfferPreview = require(RS.Shared.DistrictOfferPreview)
local Atelier = {}
function Atelier.attach(
	profiles: Profiles.API,
	owner: Player,
	home: World.Home
): (Profile.Profile) -> ()
	local site = Instance.new("Folder")
	site.Name, site.Parent = "Atelier", home.model
	local pay = Config.atelierProject
	site:SetAttribute("OfferPay", pay.dollars)
	local near, prompt = OwnerPrompt.bind(profiles, owner, home, site, "RenovationAction")
	local origin = CFrame.new(home.origin + Vector3.new(-25, 0, 65))
	local wood, blue, gold =
		Color3.fromRGB(204, 154, 105), Color3.fromRGB(55, 84, 100), Color3.fromRGB(228, 174, 96)
	local function part(
		parent: Instance,
		name: string,
		size: Vector3,
		frame: CFrame,
		color: Color3,
		material: Enum.Material,
		solid: boolean?
	): Part
		local p = Instance.new("Part")
		p.Name, p.Size, p.CFrame, p.Color, p.Material = name, size, frame, color, material
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, solid == true, solid == true, false
		p.TopSurface, p.BottomSurface, p.Parent =
			Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth, parent
		return p
	end
	local room = Instance.new("Folder")
	room.Name, room.Parent = "StudioRoom", site
	part(
		room,
		"Floor",
		Vector3.new(12, 0.4, 10),
		origin * CFrame.new(0, -0.2, 0),
		wood,
		Enum.Material.WoodPlanks,
		true
	)
	part(
		room,
		"BackWall",
		Vector3.new(12, 6, 0.28),
		origin * CFrame.new(0, 3, 4.86),
		blue,
		Enum.Material.SmoothPlastic,
		true
	)
	part(
		room,
		"SideWall",
		Vector3.new(0.28, 6, 5),
		origin * CFrame.new(-5.86, 3, 2.35),
		blue,
		Enum.Material.SmoothPlastic,
		true
	)
	part(
		room,
		"WallRail",
		Vector3.new(11.7, 0.12, 0.08),
		origin * CFrame.new(0, 4.7, 4.67),
		gold,
		Enum.Material.Metal
	)
	local easel = Prop.create("easel")
	assert(easel, "Studio easel missing")
	easel:PivotTo(origin * CFrame.new(-1.4, 0, 2.6))
	easel.Parent = room
	local brief = Cargo.post(site, "Sign", origin.Position + Vector3.new(2, 0, -4), "ART")
	brief.Parent = site
	brief.Name = "Brief"
	-- The depot sits on the opposite sidewalk and clear of the existing KIT and POST stands.
	local depot = Cargo.post(site, "Depot", home.origin + Vector3.new(-28, 0, 22), "ART")
	local desk = part(
		room,
		"AssemblyTop",
		Vector3.new(5.6, 0.18, 2.6),
		origin * CFrame.new(0, 1.9, -1) * CFrame.Angles(0, math.pi, 0),
		wood,
		Enum.Material.Wood,
		true
	)
	for _, x in { -2.4, 2.4 } do
		part(
			room,
			"BenchLeg",
			Vector3.new(0.26, 1.8, 1.9),
			origin * CFrame.new(x, 0.9, -1),
			blue,
			Enum.Material.Metal
		)
	end
	local point =
		part(site, "WorkPoint", Vector3.one * 0.16, desk.CFrame, blue, Enum.Material.Metal)
	local drop = part(site, "Delivery", Vector3.one * 0.16, origin, blue, Enum.Material.Metal)
	point.Transparency, drop.Transparency = 1, 1
	local display: Model? = nil
	local goods: Folder? = nil
	local layout: Profile.AtelierLayout = "Easel"
	local function position(chosen: Profile.AtelierLayout): CFrame
		return origin
			* CFrame.new(if chosen == "Easel" then -3.95 else 3.85, 0, 2.9)
			* CFrame.Angles(0, math.pi, 0)
	end
	local function showCabinet(chosen: Profile.AtelierLayout)
		local frame = position(chosen) * CFrame.new(-0.32, 0, 0)
		if display then
			display:PivotTo(frame)
			return
		end
		local model = Instance.new("Model")
		model.Name, model.WorldPivot = "ArtCabinet", frame
		local draw = Cabinet.create(frame, function(name, size, color, at, material)
			return part(model, name, size, frame * CFrame.new(at), color, material)
		end)
		draw(Assembly.checkStep("cabinet") + 2)
		for _, child in model:GetChildren() do
			if child.Name:match("^PlanMark") then
				child:Destroy()
			end
		end
		model.Parent, display = site, model
	end
	local function supplies(parent: Instance, frame: CFrame)
		for index, color in { gold, Color3.fromRGB(144, 186, 164), Color3.fromRGB(169, 102, 118) } do
			part(
				parent,
				"ArtTin" .. index,
				Vector3.new(0.36, 0.38 + index * 0.05, 0.36),
				frame * CFrame.new((index - 2) * 0.44, 0.23 + index * 0.025, 0),
				color,
				Enum.Material.Metal
			)
		end
	end
	local loose = Instance.new("Folder")
	loose.Name, loose.Parent = "LooseSupplies", site
	supplies(loose, origin * CFrame.new(3.2, 0, 2.3))
	local function pieces(parent: Instance)
		local list = {}
		for _, candidate in parent:GetDescendants() do
			if candidate:IsA("BasePart") and candidate.Transparency == 0 then
				local localFrame = origin:ToObjectSpace(candidate.CFrame)
				table.insert(list, {
					name = candidate.Name,
					position = localFrame.Position,
					rotation = localFrame.Rotation,
					size = candidate.Size,
					color = candidate.Color,
				})
			end
		end
		return list
	end
	local before = pieces(room)
	for _, piece in pieces(loose) do
		table.insert(before, piece)
	end
	local review = RS:WaitForChild("NookReview")
	assert(review:IsA("RemoteEvent"), "Project review event missing")
	local function result(project: Profile.Atelier)
		local proof = project.receipt
		if not proof or not project.layout or not display or not goods then
			return
		end
		local after = pieces(room)
		local additions: { Instance } = { display, goods }
		for _, objects in additions do
			for _, piece in pieces(objects) do
				table.insert(after, piece)
			end
		end
		review:FireClient(owner, {
			jobId = proof.subjectId,
			operationId = proof.operationId,
			dollars = proof.dollarsDelta,
			xp = proof.xpDelta,
		}, after, before, project.layout)
	end
	local phase = ""
	local prompts: { ProximityPrompt } = {}
	local function clear()
		for _, p in prompts do
			p:Destroy()
		end
		table.clear(prompts)
	end
	local function add(
		target: BasePart,
		action: string,
		caption: string,
		alternate: boolean,
		perform: (Humanoid) -> ()
	)
		table.insert(
			prompts,
			prompt(target, action, caption, alternate, perform, pay.dollars, pay.xp)
		)
	end
	local view: Bench.View? = nil
	local work: Assembly.State = { step = 1, kit = "cabinet", mistakes = 0 }
	local checked = Assembly.checkStep("cabinet") + 1
	local function assembly(feedback: string?)
		clear()
		local bench = view or Bench.create(desk, "cabinet")
		view = bench
		local aim = bench.draw(work.step)
		local choosing = work.step == checked
		point.Position = if choosing
			then origin:PointToWorldSpace(Vector3.new(3.95, 2.1, 0.5))
			else aim.WorldPosition
		if choosing then
			showCabinet(layout)
			local action = "atelierFit" .. layout
			point:SetAttribute("ActionKey", action)
			add(point, action, "atelierLayoutHint", false, function(hum)
				local chosen: Profile.AtelierLayout = layout
				profiles.change(owner, function(candidate)
					return Profile.fitAtelier(candidate, work, chosen)
				end, function()
					return near(point) == hum and layout == chosen
				end)
			end)
			add(point, "atelierSwitchLayout", "atelierLayoutHint", true, function()
				layout = if layout == "Easel" then "Supplies" else "Easel"
				assembly(nil)
			end)
			return
		end
		local action, wrong = Assembly.action(work.step, "cabinet")
		point:SetAttribute("ActionKey", action)
		local function choice(key: string, alternate: boolean)
			add(point, key, feedback or "atelierCabinet", alternate, function()
				if Assembly.advance(work, key) then
					assembly(
						if key ~= wrong
							then nil
							elseif key == "cabinetReversed" then "cabinetRailHint"
							elseif key == "kitHammer" then "kitNeedHex"
							else "shelfNeedPart"
					)
				end
			end)
		end
		choice(action, action == "kitHex")
		if wrong then
			choice(wrong, action ~= "kitHex")
		end
	end
	local box: Model? = nil
	local carrier: Model? = nil
	local packed = false
	local function boxAt(frame: CFrame?, root: BasePart?)
		if box then
			box:Destroy()
			box = nil
		end
		if frame then
			local kit = Cargo.parcel(site, frame, root, true, not packed)
			kit.Name, box = "ArtMaterials", kit
		end
	end
	local sync: (Profile.Profile) -> ()
	local function redraw()
		local saved = profiles.read(owner)
		if saved then
			sync(saved)
		end
	end
	sync = function(saved)
		local project = saved.atelier
		local nextPhase = if not project
			then "Offer"
			elseif project.stage == "Collect" then (if carrier
				then "Carry"
				elseif packed then "Pickup"
				else "Pack")
			else project.stage
		if not site.Parent or nextPhase == phase then
			return
		end
		local previous = phase
		phase = nextPhase
		site:SetAttribute("Phase", phase)
		local offerKey = "atelier:" .. owner.UserId
		local preview = if phase == "Offer"
				and site.Parent == home.model
				and brief:IsDescendantOf(site)
				and depot:IsDescendantOf(site)
				and point:IsDescendantOf(site)
				and drop:IsDescendantOf(site)
			then OfferPreview.encodeStation({
				kind = "Atelier",
				phase = phase,
				stage = phase,
				key = offerKey,
				quote = pay.dollars,
			})
			else nil
		site:SetAttribute("OfferPreviewKey", if preview then offerKey else nil)
		site:SetAttribute("OfferPreview", preview)
		clear()
		if project and project.layout then
			showCabinet(project.layout)
			drop.Position = position(project.layout).Position + Vector3.new(0, 1.8, -0.7)
			if view then
				view.model:Destroy()
				view = nil
			end
		end
		if phase == "Offer" then
			add(brief, "atelierAccept", "atelierBrief", false, function(hum)
				profiles.change(owner, Profile.startAtelier, function()
					return near(brief) == hum
				end)
			end)
		elseif phase == "Assemble" then
			assembly(nil)
		elseif phase == "Pack" or phase == "Pickup" then
			boxAt(depot.CFrame * CFrame.new(1.7, -2.55, 0), nil)
			if phase == "Pack" then
				add(depot, "atelierPack", "atelierFragile", false, function()
					packed = true
					redraw()
				end)
			else
				add(depot, "atelierLift", "atelierFragile", false, function(hum)
					local char = owner.Character
					local root = if char then char:FindFirstChild("HumanoidRootPart") else nil
					if
						not char
						or not root
						or not root:IsA("BasePart")
						or hum.SeatPart
						or not Cargo.handsFree(home.model, site.Name)
					then
						return
					end
					carrier = char
					boxAt(root.CFrame * CFrame.new(0, -0.5, -1.35), root)
					redraw()
				end)
			end
		elseif phase == "Carry" then
			add(drop, "atelierStock", "atelierCabinet", false, function(hum)
				profiles.change(owner, Profile.stockAtelier, function()
					local carton = if box then box.PrimaryPart else nil
					local weld = if carton
						then carton:FindFirstChildOfClass("WeldConstraint")
						else nil
					local root: BasePart? = if weld then weld.Part0 else nil
					return near(drop) == hum
						and hum.SeatPart == nil
						and packed
						and carrier ~= nil
						and carrier == owner.Character
						and weld ~= nil
						and root ~= nil
						and root:IsDescendantOf(carrier)
						and weld.Part1 == carton
				end)
			end)
		elseif project and project.layout then
			carrier = nil
			boxAt(nil, nil)
			if not goods then
				local stocked = Instance.new("Folder")
				stocked.Name, stocked.Parent = "StockedSupplies", site
				supplies(stocked, position(project.layout) * CFrame.new(0, 1.84, 0))
				goods = stocked
				loose:Destroy()
			end
			if phase == "Ready" then
				add(brief, "atelierSubmit", "atelierBrief", false, function(hum)
					profiles.change(owner, function(candidate)
						return Economy.completeAtelier(candidate, os.time())
					end, function()
						return near(brief) == hum
					end)
				end)
			else
				add(brief, "atelierReview", "atelierRoom", false, function()
					result(project)
				end)
				if previous == "Ready" then
					result(project)
				end
			end
		end
	end
	local leaving = owner.CharacterRemoving:Connect(function(char)
		if carrier == char then
			carrier, packed = nil, false
			boxAt(nil, nil)
			redraw()
		end
	end)
	site.Destroying:Once(function()
		leaving:Disconnect()
	end)
	return sync
end
return Atelier
