--!strict
local Move = require("./Domain/MovingJob")
local Scene = {}
local green = Color3.fromRGB(42, 126, 107)
local gold = Color3.fromRGB(246, 188, 72)
local steel = Color3.fromRGB(159, 171, 172)
local rubber = Color3.fromRGB(40, 47, 48)
function Scene.handsFree(home: Model, except: string): boolean
	for _, name in { "Courier", "Moving", "Renovation", "Atelier" } do
		local job = if name ~= except then home:FindFirstChild(name) else nil
		local phase = if job then job:GetAttribute("Phase") else nil
		if phase == "Carry" or phase == "Handover" then
			return false
		end
	end
	return true
end
local function part(
	parent: Instance,
	name: string,
	size: Vector3,
	frame: CFrame,
	color: Color3,
	material: Enum.Material,
	weld: BasePart?
): Part
	local p = Instance.new("Part")
	p.Name, p.Size, p.CFrame, p.Color, p.Material = name, size, frame, color, material
	p.Anchored, p.Massless, p.CanTouch, p.CanCollide, p.CanQuery =
		weld == nil, true, false, false, false
	p.Parent = parent
	if weld then
		local joint = Instance.new("WeldConstraint")
		joint.Part0, joint.Part1, joint.Parent = weld, p, p
	end
	return p
end
function Scene.parcel(
	parent: Instance,
	frame: CFrame,
	weld: BasePart?,
	fragile: boolean?,
	open: boolean?,
	address: number?
): Model
	local m = Instance.new("Model")
	m.Name = "Parcel"
	local box = part(
		m,
		"Carton",
		Vector3.new(1.15, 0.80, 0.9),
		frame,
		Color3.fromRGB(191, 143, 90),
		Enum.Material.Wood,
		weld
	)
	part(m, "Band", Vector3.new(0.22, 0.81, 0.92), frame, gold, Enum.Material.Fabric, box)
	part(
		m,
		"Label",
		Vector3.new(0.35, 0.018, 0.27),
		frame * CFrame.new(0.31, 0.41, 0),
		Color3.fromRGB(246, 239, 215),
		Enum.Material.SmoothPlastic,
		box
	)
	if fragile then
		if open then
			for i = 1, 3 do
				local plate = part(
					m,
					"SidePlate",
					Vector3.new(0.09, 0.76, 0.76),
					frame * CFrame.new(0, 0.40 + 0.075 * i, 0) * CFrame.Angles(0, 0, math.pi / 2),
					if i == 2 then green else Color3.fromRGB(245, 236, 209),
					Enum.Material.SmoothPlastic,
					box
				)
				plate.Shape = Enum.PartType.Cylinder
			end
		else
			for _, x in { -0.47, 0.47 } do
				part(
					m,
					"FoamGuard",
					Vector3.new(0.18, 0.88, 1),
					frame * CFrame.new(x, 0, 0),
					Color3.fromRGB(229, 233, 217),
					Enum.Material.Fabric,
					box
				)
			end
		end
	end
	if address then
		m:SetAttribute("Address", address)
		local gui = Instance.new("SurfaceGui")
		gui.Face, gui.CanvasSize, gui.Parent = Enum.NormalId.Top, Vector2.new(200, 140), box
		local label = Instance.new("TextLabel")
		label.Size, label.Position = UDim2.fromScale(0.8, 0.58), UDim2.fromScale(0.1, 0.21)
		gui.ZOffset = 0.04
		label.BackgroundColor3, label.TextColor3 = Color3.fromRGB(249, 240, 216), rubber
		label.Font, label.TextScaled, label.Text = Enum.Font.GothamBold, true, "№" .. address
		label.Parent = gui
	end
	m.PrimaryPart, m.Parent = box, parent
	return m
end
function Scene.cabinet(
	parent: Instance,
	frame: CFrame,
	weld: BasePart?,
	load: Move.Order,
	secured: boolean?
): Model
	local m = Instance.new("Model")
	m.Name = "MovingCabinet"
	local wood = Color3.fromRGB(172, 116, 75)
	local body = part(
		m,
		"Case",
		Vector3.new(load.width, load.height, load.depth),
		frame,
		wood,
		Enum.Material.WoodPlanks,
		weld
	)
	if load.tall then
		for _, side in { -1, 1 } do
			part(
				m,
				"Door",
				Vector3.new(1.39, 3.82, 0.10),
				frame * CFrame.new(side * 0.73, 0, -1.02),
				Color3.fromRGB(92, 113, 145),
				Enum.Material.Wood,
				body
			)
			part(
				m,
				"Handle",
				Vector3.new(0.09, 0.43, 0.14),
				frame * CFrame.new(side * 0.18, 0, -1.13),
				gold,
				Enum.Material.Metal,
				body
			)
		end
	else
		for row = 1, 3 do
			local y = (row - 2) * 0.88
			part(
				m,
				"Drawer",
				Vector3.new(3.72, 0.78, 0.12),
				frame * CFrame.new(0, y, -1.04),
				green,
				Enum.Material.Wood,
				body
			)
			part(
				m,
				"Pull",
				Vector3.new(0.72, 0.08, 0.12),
				frame * CFrame.new(0, y, -1.14),
				gold,
				Enum.Material.Metal,
				body
			)
		end
	end
	if secured then
		for _, side in { -1, 1 } do
			local x = side * 1.25
			part(
				m,
				"TieDown",
				Vector3.new(0.15, 0.06, 2.1),
				frame * CFrame.new(x, 1.54, 0),
				gold,
				Enum.Material.Fabric,
				body
			)
			for _, z in { -1.095, 1.02 } do
				part(
					m,
					"TieEnd",
					Vector3.new(0.15, 3.1, 0.05),
					frame * CFrame.new(x, 0, z),
					gold,
					Enum.Material.Fabric,
					body
				)
			end
		end
	end
	m.PrimaryPart, m.Parent = body, parent
	return m
end

function Scene.van(parent: Instance, frame: CFrame, compact: boolean?): (VehicleSeat, BasePart)
	local m = Instance.new("Model")
	m.Name = "CargoVan"
	local seat = Instance.new("VehicleSeat")
	seat:SetAttribute("RoadVan", true)
	seat.Name, seat.CFrame, seat.Size, seat.Color =
		"Driver", frame, Vector3.new(1.6, 0.5, 1.65), rubber
	seat.Anchored, seat.CanCollide, seat.CanTouch, seat.HeadsUpDisplay = true, false, false, false
	seat.MaxSpeed, seat.Torque, seat.Parent = 0, 0, m
	local blue = if compact then green else Color3.fromRGB(56, 104, 130)
	local cream = Color3.fromRGB(233, 222, 189)
	local function panel(name: string, size: Vector3, offset: CFrame, color: Color3): Part
		return part(m, name, size, frame * offset, color, Enum.Material.SmoothPlastic, seat)
	end
	local bed = panel(
		"Bay",
		if compact then Vector3.new(4.1, 0.20, 3.6) else Vector3.new(4.4, 0.20, 4.8),
		CFrame.new(0, -0.5, 3.25),
		blue
	)
	panel("Chassis", Vector3.new(4.85, 0.7, 8.5), CFrame.new(0, -0.8, 1.65), rubber)
	panel("Hood", Vector3.new(4.7, 1.05, 1.65), CFrame.new(0, 0.05, -1.85), blue)
	panel("CabRoof", Vector3.new(4.85, 0.22, 2.5), CFrame.new(0, 3.25, -0.1), cream)
	panel("BoxRoof", Vector3.new(4.85, 0.22, 5.05), CFrame.new(0, 3.25, 3.43), cream)
	local glass = panel(
		"Windshield",
		Vector3.new(4.3, 2.15, 0.13),
		CFrame.new(0, 1.85, -1.23),
		Color3.fromRGB(146, 205, 210)
	)
	glass.Transparency = 0.65
	for _, side in { -1, 1 } do
		if not compact then
			panel(
				"StrapAnchor",
				Vector3.new(0.24, 0.13, 0.4),
				CFrame.new(side * 2.07, -0.3, 4.6),
				gold
			)
		end
		panel("CabDoor", Vector3.new(0.18, 1.55, 2.4), CFrame.new(side * 2.27, 0.18, -0.12), blue)
		panel("Pillar", Vector3.new(0.17, 2.58, 0.17), CFrame.new(side * 2.24, 1.92, -1.22), cream)
		panel("SideWall", Vector3.new(0.18, 3.6, 4.85), CFrame.new(side * 2.32, 1.45, 3.28), cream)
		panel("Stripe", Vector3.new(0.08, 0.4, 4.55), CFrame.new(side * 2.43, 0.72, 3.28), blue)
		panel("Headlight", Vector3.new(0.9, 0.35, 0.15), CFrame.new(side * 1.5, 0.2, -2.71), gold)
		for _, z in { -1.5, 4.35 } do
			local wheel = panel(
				"Tyre",
				Vector3.new(0.45, 1.9, 1.9),
				CFrame.new(side * 2.32, -1.04, z),
				rubber
			)
			wheel.Shape = Enum.PartType.Cylinder
			local hub =
				panel("Hub", Vector3.new(0.12, 0.9, 0.9), CFrame.new(side * 2.56, -1.04, z), steel)
			hub.Shape = Enum.PartType.Cylinder
		end
	end
	m.PrimaryPart, m.Parent = seat, parent
	return seat, bed
end
function Scene.post(parent: Instance, name: string, where: Vector3, caption: string): BasePart
	local column = part(
		parent,
		name,
		Vector3.new(0.26, 2.9, 0.26),
		CFrame.new(where + Vector3.new(0, 1.45, 0)),
		green,
		Enum.Material.Metal,
		nil
	)
	local sign = part(
		column,
		"Plate",
		Vector3.new(3, 1.45, 0.2),
		CFrame.new(where + Vector3.new(0, 3, 0)),
		green,
		Enum.Material.Metal,
		nil
	)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Face, gui.CanvasSize, gui.Parent = face, Vector2.new(240, 110), sign
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency, label.Size, label.Font =
			1, UDim2.fromScale(1, 1), Enum.Font.GothamBold
		label.TextColor3, label.TextSize, label.Text, label.Parent = gold, 53, caption, gui
	end
	return sign
end
function Scene.bike(parent: Instance, frame: CFrame): (VehicleSeat, BasePart)
	local model = Instance.new("Model")
	model.Name = "CargoBike"
	local seat = Instance.new("VehicleSeat")
	seat.Name, seat.Size, seat.CFrame = "Saddle", Vector3.new(0.78, 0.28, 1.05), frame
	seat.Color, seat.Material = rubber, Enum.Material.Leather
	seat.Anchored, seat.CanTouch, seat.CanCollide, seat.HeadsUpDisplay = true, false, false, false
	seat.MaxSpeed, seat.Torque, seat.Parent = 0, 0, model
	local function rod(name: string, a: Vector3, b: Vector3, width: number, color: Color3)
		local p = part(
			model,
			name,
			Vector3.new(width, width, (a - b).Magnitude),
			frame
				* CFrame.lookAt(
					(a + b) / 2,
					b,
					if math.abs((b - a).Unit.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis
				),
			color,
			Enum.Material.Metal,
			seat
		)
		return p
	end
	local crank = Vector3.new(0, -1.2, -0.1)
	local head = Vector3.new(0, 0.12, -1.04)
	local front = Vector3.new(0, -1.23, -1.55)
	local rear = Vector3.new(0, -1.23, 1.40)
	for _, hub in { front, rear } do
		for i = 1, 16 do
			local a, b = (i - 1) * math.pi / 8, i * math.pi / 8
			local from = hub + Vector3.new(0, 0.86 * math.sin(a), 0.86 * math.cos(a))
			local to = hub + Vector3.new(0, 0.86 * math.sin(b), 0.86 * math.cos(b))
			rod("Tyre", from, to, 0.15, rubber)
			if i % 2 == 0 then
				rod("Spoke", hub, to, 0.034, steel)
			end
		end
	end
	rod("SeatTube", Vector3.zero, crank, 0.14, green)
	rod("TopTube", Vector3.zero, head, 0.14, green)
	rod("DownTube", crank, head, 0.17, green)
	for _, side in { -0.16, 0.16 } do
		local offset = Vector3.new(side, 0, 0)
		rod("ChainStay", rear + offset, crank, 0.09, green)
		rod("SeatStay", rear + offset, Vector3.zero, 0.09, green)
		rod("Fork", front + offset, head, 0.1, steel)
	end
	rod("Stem", head, head + Vector3.new(0, 0.78, 0), 0.11, steel)
	rod(
		"Handlebar",
		head + Vector3.new(-0.78, 0.78, 0),
		head + Vector3.new(0.78, 0.78, 0),
		0.12,
		rubber
	)
	rod("Crank", crank + Vector3.new(-0.48, 0, 0), crank + Vector3.new(0.48, 0, 0), 0.12, steel)
	local rack = part(
		model,
		"Rack",
		Vector3.new(1.22, 0.13, 1.26),
		frame * CFrame.new(0, -0.19, 1.47),
		green,
		Enum.Material.Metal,
		seat
	)
	model.PrimaryPart, model.Parent = seat, parent
	return seat, rack
end
function Scene.scooter(parent: Instance, frame: CFrame): VehicleSeat
	local model = Instance.new("Model")
	model.Name = "Scooter"
	local seat = Instance.new("VehicleSeat")
	seat.Name, seat.Size, seat.CFrame = "Saddle", Vector3.new(0.68, 0.24, 0.85), frame
	seat.Color, seat.Material = rubber, Enum.Material.Leather
	seat.Anchored, seat.CanTouch, seat.CanCollide, seat.HeadsUpDisplay = true, false, false, false
	seat.MaxSpeed, seat.Torque, seat.Parent = 0, 0, model
	local orange = Color3.fromRGB(224, 132, 63)
	local function panel(
		name: string,
		size: Vector3,
		x: number,
		y: number,
		z: number,
		color: Color3
	): Part
		return part(
			model,
			name,
			size,
			frame * CFrame.new(x, y, z),
			color,
			Enum.Material.Metal,
			seat
		)
	end
	panel("BatteryDeck", Vector3.new(0.77, 0.32, 2.68), 0, -1.55, 0, orange)
	panel("SeatPost", Vector3.new(0.16, 1.52, 0.16), 0, -0.8, 0.32, steel)
	panel("Stem", Vector3.new(0.2, 2.8, 0.2), 0, -0.22, -1.29, orange)
	panel("Bar", Vector3.new(1.58, 0.14, 0.18), 0, 1.12, -1.29, rubber)
	panel("Rack", Vector3.new(1.22, 0.13, 1.26), 0, -0.5, 1.4, orange)
	panel("RackSupport", Vector3.new(0.15, 0.94, 0.17), 0, -1, 1.28, steel)
	panel("Headlamp", Vector3.new(0.4, 0.24, 0.15), 0, 0.88, -1.43, gold)
	for _, z in { -1.40, 1.40 } do
		local wheel = panel("Wheel", Vector3.new(0.24, 0.92, 0.92), 0, -1.62, z, rubber)
		wheel.Shape = Enum.PartType.Cylinder
	end
	model.PrimaryPart, model.Parent = seat, parent
	return seat
end
return Scene
