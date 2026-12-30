--!strict
-- Standalone original workshop asset. The returned model is unparented; this
-- module does not own, open, spawn into, or register a workshop.
local Geometry = require("./Domain/OwnWorkshopGeometry")
local Shape = require("./OwnWorkshopShape")
local Scene = {}
export type View = {
	model: Model,
	origin: Vector3,
	desk: Part,
	leaf: Part,
	entry: Part,
	exit: Part,
	insideLanding: Part,
	outsideLanding: Part,
	deskApproach: Part,
}

-- Exact actual construction provenance. Weak keys do not retain discarded Views.
type Base = {
	slot: number,
	layout: Geometry.Layout,
	origin: Vector3,
	model: Model,
	desk: Part,
	leaf: Part,
	entry: Part,
	exit: Part,
	insideLanding: Part,
	outsideLanding: Part,
	deskApproach: Part,
	shape: Shape.Signature,
}
local constructed = setmetatable({} :: { [View]: Base }, { __mode = "k" })
function Scene.verify(view: View, slot: number, layout: Geometry.Layout, owned: Folder?): boolean
	local base = constructed[view]
	return base ~= nil
		and base.slot == slot
		and base.layout == layout
		and view.model == base.model
		and view.origin == base.origin
		and view.desk == base.desk
		and view.leaf == base.leaf
		and view.entry == base.entry
		and view.exit == base.exit
		and view.insideLanding == base.insideLanding
		and view.outsideLanding == base.outsideLanding
		and view.deskApproach == base.deskApproach
		and Shape.matches(base.shape, nil, true, owned)
end

local function vector(p: Geometry.Point): Vector3
	return Vector3.new(p.x, p.y, p.z)
end

function Scene.create(slot: unknown, layout: unknown): View?
	local plan = Geometry.plan(slot, layout)
	if not plan then
		return nil
	end
	local origin = vector(plan.origin)
	local model = Instance.new("Model")
	model.Name = "WorkshopCell" .. plan.slot
	model:SetAttribute("TemplateVersion", 1)
	model:SetAttribute("WorkshopLayout", plan.layout)

	-- Warm birch, teal steel, muted industrial blue, cream walls and yellow task
	-- accents follow the existing district furniture/bench visual language.
	local cream = Color3.fromRGB(228, 224, 207)
	local birch = Color3.fromRGB(222, 181, 121)
	local teal = Color3.fromRGB(53, 117, 105)
	local navy = Color3.fromRGB(46, 65, 72)
	local gold = Color3.fromRGB(237, 177, 64)
	local steel = Color3.fromRGB(153, 170, 172)
	local coral = Color3.fromRGB(184, 96, 69)
	local paper = Color3.fromRGB(246, 239, 216)
	local function part(
		parent: Instance,
		name: string,
		size: Vector3,
		frame: CFrame,
		color: Color3,
		material: Enum.Material,
		solid: boolean
	): Part
		local p = Instance.new("Part")
		p.Name, p.Size, p.CFrame, p.Color, p.Material = name, size, frame, color, material
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow =
			true, solid, solid, false, solid
		p.TopSurface, p.BottomSurface, p.Parent =
			Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth, parent
		return p
	end
	local construction: { [string]: { color: Color3, material: Enum.Material } } = {
		Foundation = { color = Color3.fromRGB(109, 119, 115), material = Enum.Material.Concrete },
		Floor = { color = Color3.fromRGB(175, 177, 164), material = Enum.Material.Concrete },
		Wall = { color = cream, material = Enum.Material.SmoothPlastic },
		Roof = { color = Color3.fromRGB(178, 191, 181), material = Enum.Material.SmoothPlastic },
		Door = { color = teal, material = Enum.Material.Metal },
		BenchTop = { color = birch, material = Enum.Material.WoodPlanks },
		Steel = { color = navy, material = Enum.Material.Metal },
		Shelf = { color = birch, material = Enum.Material.Wood },
		Cabinet = { color = teal, material = Enum.Material.Metal },
	}
	local solid: { [string]: Part } = {}
	for _, box in plan.boxes do
		local finish = construction[box.role]
		solid[box.name] = part(
			model,
			box.name,
			vector(box.size),
			CFrame.new(origin + vector(box.center)),
			finish.color,
			finish.material,
			true
		)
	end
	model.PrimaryPart = solid.Floor
	local deco = Instance.new("Folder")
	deco.Name, deco.Parent = "WorkshopDetails", model
	local function detail(
		name: string,
		x: number,
		y: number,
		z: number,
		w: number,
		h: number,
		d: number,
		color: Color3,
		material: Enum.Material,
		roll: number?
	): Part
		return part(
			deco,
			name,
			Vector3.new(w, h, d),
			CFrame.new(origin + Vector3.new(x, y, z)) * CFrame.Angles(0, 0, roll or 0),
			color,
			material,
			false
		)
	end

	-- Clean floor and restrained hazard stripes mark an actual unobstructed
	-- circulation lane, not a blocking rug or a clickable fake interaction.
	for i, x in { -3.2, 3.2 } do
		detail(
			"ClearAisle" .. i,
			x,
			0.025,
			3.5,
			0.12,
			0.04,
			13.5,
			gold,
			Enum.Material.SmoothPlastic
		)
	end
	for i, x in { -15.38, 15.38 } do
		detail("WallSkirt" .. i, x, 0.16, 0, 0.10, 0.28, 22.8, navy, Enum.Material.Metal)
	end
	detail("RearSkirt", 0, 0.16, -11.38, 31, 0.28, 0.10, navy, Enum.Material.Metal)

	-- Closed industrial entry, with visible trim on both faces. Nothing here
	-- can open the anchored opaque leaf, and no prompt is installed.
	for i, z in { 11.44, 12.56 } do
		detail("DoorBand" .. i, 0, 6.8, z, 5.65, 0.22, 0.07, navy, Enum.Material.Metal)
		detail("DoorHandle" .. i, 2.0, 3.1, z, 0.25, 0.8, 0.18, steel, Enum.Material.Metal)
	end
	detail("ExteriorDoorCanopy", 0, 8.5, 13.25, 7.2, 0.20, 2.35, navy, Enum.Material.Metal)
	detail("ExteriorTrim", 0, 8.85, 12.60, 6.4, 0.45, 0.16, gold, Enum.Material.Metal)

	local desk, rack, cabinet = plan.desk, plan.rack, plan.cabinet
	-- Keep the actual 6x3 worktop completely clear. A contrasting edge and
	-- task lamp mark the bench from the doorway, while tools hang on the wall.
	detail("BenchEdge", desk.x, 3, desk.z + 1.50, 5.95, 0.20, 0.05, gold, Enum.Material.Metal)
	detail("Pegboard", desk.x, 5.45, -11.14, 7.2, 3.65, 0.20, navy, Enum.Material.Metal)
	detail("PegboardCap", desk.x, 7.34, -11.0, 7.2, 0.18, 0.19, teal, Enum.Material.Metal)
	for row = 1, 2 do
		for col = 1, 6 do
			detail(
				"Peg" .. row .. "_" .. col,
				desk.x + (col - 3.5) * 1.0,
				4.0 + row * 0.78,
				-11.0,
				0.11,
				0.11,
				0.13,
				steel,
				Enum.Material.Metal
			)
		end
	end
	detail(
		"HungHammerGrip",
		desk.x - 2.25,
		5.05,
		-10.86,
		0.16,
		1.15,
		0.16,
		birch,
		Enum.Material.Wood
	)
	detail(
		"HungHammerHead",
		desk.x - 2.25,
		5.66,
		-10.86,
		0.86,
		0.30,
		0.26,
		steel,
		Enum.Material.Metal
	)
	for i, offset in { -0.95, -0.35, 0.35 } do
		detail(
			"ScrewdriverGrip" .. i,
			desk.x + offset,
			4.88,
			-10.86,
			0.21,
			0.57,
			0.22,
			if i == 2 then coral else gold,
			Enum.Material.SmoothPlastic
		)
		detail(
			"ScrewdriverShaft" .. i,
			desk.x + offset,
			5.47,
			-10.86,
			0.085,
			0.63,
			0.11,
			steel,
			Enum.Material.Metal
		)
	end
	detail("HexKeyLong", desk.x + 1.25, 5.38, -10.86, 0.12, 1.15, 0.12, steel, Enum.Material.Metal)
	detail("HexKeyShort", desk.x + 1.53, 5.89, -10.86, 0.68, 0.12, 0.12, steel, Enum.Material.Metal)
	detail(
		"MeasuringRule",
		desk.x + 2.35,
		5.37,
		-10.86,
		0.25,
		1.64,
		0.12,
		gold,
		Enum.Material.Wood,
		math.rad(-12)
	)
	detail("TaskLampHousing", desk.x, 7.85, -9.8, 6.3, 0.24, 0.56, navy, Enum.Material.Metal)
	local taskLamp =
		detail("TaskLamp", desk.x, 7.69, -9.8, 5.85, 0.10, 0.42, paper, Enum.Material.Neon)
	local light = Instance.new("PointLight")
	light.Brightness, light.Range, light.Shadows, light.Color = 1.15, 14, false, paper
	light.Parent = taskLamp

	-- Label tabs, covered crates and tins occupy physical shelves. The opposite
	-- wall stays a useful, organized supply area with a clear approach.
	for i, y in { 0.55, 2.35, 4.15 } do
		for j, dx in { -1.25, 1.25 } do
			local tone = if (i + j) % 3 == 0 then teal elseif (i + j) % 3 == 1 then navy else coral
			detail(
				"SupplyBin" .. i .. j,
				rack.x + dx,
				y + 0.37,
				rack.z,
				1.22,
				0.74,
				1.55,
				tone,
				Enum.Material.SmoothPlastic
			)
			detail(
				"BinLabel" .. i .. j,
				rack.x + dx,
				y + 0.32,
				rack.z + 0.79,
				0.55,
				0.19,
				0.035,
				paper,
				Enum.Material.SmoothPlastic
			)
		end
	end
	for i, dx in { -1.5, 0, 1.5 } do
		detail(
			"TopCarton" .. i,
			rack.x + dx,
			6.42,
			rack.z,
			1.28,
			0.92,
			1.48,
			birch,
			Enum.Material.Wood
		)
		detail(
			"CartonBand" .. i,
			rack.x + dx,
			6.42,
			rack.z + 0.75,
			0.20,
			0.91,
			0.04,
			gold,
			Enum.Material.Fabric
		)
	end
	for i, y in { 0.52, 1.08, 1.64, 2.20 } do
		detail(
			"CabinetDrawer" .. i,
			cabinet.x,
			y,
			cabinet.z + 1.025,
			3.76,
			0.47,
			0.05,
			if i == 4 then navy else teal,
			Enum.Material.Metal
		)
		detail(
			"DrawerPull" .. i,
			cabinet.x,
			y,
			cabinet.z + 1.08,
			0.88,
			0.10,
			0.14,
			steel,
			Enum.Material.Metal
		)
	end
	detail("CabinetCover", cabinet.x, 2.55, cabinet.z, 4.16, 0.11, 2.12, birch, Enum.Material.Wood)
	-- A second broad ceiling light illuminates the open working area.
	detail("CeilingRail", 0, 9.60, 0, 9, 0.24, 0.56, navy, Enum.Material.Metal)
	local ceiling = detail("CeilingLight", 0, 9.44, 0, 8.6, 0.10, 0.42, paper, Enum.Material.Neon)
	local ambient = Instance.new("PointLight")
	ambient.Brightness, ambient.Range, ambient.Shadows, ambient.Color = 1.2, 20, false, paper
	ambient.Parent = ceiling

	local markers = Instance.new("Folder")
	markers.Name, markers.Parent = "WorkshopMarkers", model
	local function marker(name: string, p: Geometry.Point): Part
		local m = part(
			markers,
			name,
			Vector3.one * 0.2,
			CFrame.new(origin + vector(p)),
			paper,
			Enum.Material.SmoothPlastic,
			false
		)
		m.Transparency = 1
		return m
	end
	local view: View = {
		model = model,
		origin = origin,
		desk = solid.Desk,
		leaf = solid.OpaqueLeaf,
		entry = marker("Entry", plan.entry),
		exit = marker("Exit", plan.exit),
		insideLanding = marker("InsideLanding", plan.insideLanding),
		outsideLanding = marker("OutsideLanding", plan.outsideLanding),
		deskApproach = marker("DeskApproach", plan.deskApproach),
	}
	local signature = assert(Shape.capture(model), "Unexpected workshop base hierarchy")
	assert(
		signature.count == 104,
		"Workshop base must retain 99 Parts, 2 Lights, 2 Folders and root"
	)
	local parts, lights, folders = 0, 0, 0
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("Part") then
			parts += 1
		elseif descendant:IsA("PointLight") then
			lights += 1
		elseif descendant:IsA("Folder") then
			folders += 1
		end
	end
	assert(parts == 99 and lights == 2 and folders == 2, "Unexpected workshop base composition")
	constructed[view] = {
		slot = plan.slot,
		layout = plan.layout,
		origin = origin,
		model = model,
		desk = view.desk,
		leaf = view.leaf,
		entry = view.entry,
		exit = view.exit,
		insideLanding = view.insideLanding,
		outsideLanding = view.outsideLanding,
		deskApproach = view.deskApproach,
		shape = signature,
	}
	return view
end

return table.freeze(Scene)
