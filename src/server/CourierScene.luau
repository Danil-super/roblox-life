--!strict
local Scene = {}
local green = Color3.fromRGB(42, 126, 107)
local gold = Color3.fromRGB(246, 188, 72)
local steel = Color3.fromRGB(159, 171, 172)
local rubber = Color3.fromRGB(40, 47, 48)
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
function Scene.parcel(parent: Instance, frame: CFrame, weld: BasePart?): Model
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
	m.Parent = parent
	return m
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
return Scene
