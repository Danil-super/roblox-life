--!strict
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Motion = require("./StreetMotion")

local Activity = {}
local dark = Color3.fromRGB(39, 49, 54)
local glass = Color3.fromRGB(101, 156, 169)
local cream = Color3.fromRGB(240, 228, 197)
local teal = Color3.fromRGB(54, 117, 106)
local rust = Color3.fromRGB(182, 101, 75)
local red = Color3.fromRGB(230, 92, 82)
local amber = Color3.fromRGB(255, 190, 90)
local green = Color3.fromRGB(114, 226, 151)
local east = CFrame.Angles(0, -math.pi / 2, 0)
local west = CFrame.Angles(0, math.pi / 2, 0)
local north = CFrame.Angles(0, math.pi, 0)
type Actor = { model: Model, parts: { BasePart }, opacity: number }
type Walker = { actor: Actor, limbs: { BasePart } }

local function part(parent: Instance, name: string, size: Vector3, at: Vector3, color: Color3): Part
	local p = Instance.new("Part")
	p.Name, p.Size, p.CFrame, p.Color = name, size, CFrame.new(at), color
	p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow =
		true, false, false, false, false
	p.TopSurface, p.BottomSurface, p.Parent =
		Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth, parent
	return p
end

local function actor(model: Model): Actor
	local parts: { BasePart } = {}
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") then
			table.insert(parts, child)
		end
	end
	return { model = model, parts = parts, opacity = 1 }
end

local function vehicle(parent: Instance, bus: boolean): Actor
	local model = Instance.new("Model")
	model.Name, model.WorldPivot = if bus then "Bus02" else "Hatchback", CFrame.identity
	local length, width, top =
		if bus then 11 else 5.9, if bus then 3.25 else 3.1, if bus then 4.1 else 2.45
	local color = if bus then teal else rust
	part(
		model,
		"Body",
		Vector3.new(width, if bus then 2.8 else 1.05, length),
		Vector3.new(0, if bus then 1.92 else 0.98, 0),
		color
	)
	part(
		model,
		"Roof",
		Vector3.new(width - 0.35, 0.22, length - 0.88),
		Vector3.new(0, top, 0),
		if bus then cream else color
	)
	local cabin = part(
		model,
		"Windows",
		Vector3.new(width - 0.34, if bus then 0.98 else 0.88, if bus then length - 0.35 else 2.95),
		Vector3.new(0, top - 0.55, if bus then 0 else 0.1),
		glass
	)
	cabin.Reflectance = 0.09
	for _, side in { -1, 1 } do
		local front = part(
			model,
			"Headlight",
			Vector3.new(0.55, 0.27, 0.12),
			Vector3.new(side * 1.04, 1.08, -length * 0.5 - 0.035),
			cream
		)
		front.Material = Enum.Material.Neon
		part(
			model,
			"TailLight",
			Vector3.new(0.53, 0.26, 0.11),
			Vector3.new(side * 1.04, 1.05, length * 0.5 + 0.04),
			red
		)
		for _, endSide in { -1, 1 } do
			local at = Vector3.new(side * (width * 0.5 - 0.015), 0.52, endSide * length * 0.31)
			local wheel = part(model, "Wheel", Vector3.new(0.32, 1.04, 1.04), at, dark)
			wheel.Shape = Enum.PartType.Cylinder
		end
		if bus then
			part(
				model,
				"SideStripe",
				Vector3.new(0.08, 0.18, length - 0.35),
				Vector3.new(side * width * 0.5, 1.85, 0),
				cream
			)
			for _, z in { -3.2, -0.8, 1.6, 4 } do
				part(
					model,
					"WindowPost",
					Vector3.new(0.08, 1.02, 0.12),
					Vector3.new(side * (width * 0.5 - 0.14), 3.55, z),
					dark
				)
			end
		else
			part(
				model,
				"Bumper",
				Vector3.new(width - 0.2, 0.25, 0.19),
				Vector3.new(0, 0.63, side * length * 0.5),
				dark
			)
		end
	end
	model.Parent = parent
	return actor(model)
end

local function walker(parent: Instance, name: string, jacket: Color3, skin: Color3): Walker
	local model = Instance.new("Model")
	model.Name, model.WorldPivot = name, CFrame.identity
	part(model, "Head", Vector3.new(0.72, 0.69, 0.68), Vector3.new(0, 3.08, 0), skin)
	part(model, "Cap", Vector3.new(0.82, 0.24, 0.83), Vector3.new(0, 3.45, -0.05), dark)
	part(model, "Jacket", Vector3.new(1.05, 1.1, 0.55), Vector3.new(0, 2.13, 0), jacket)
	part(model, "Bag", Vector3.new(0.78, 0.87, 0.23), Vector3.new(0, 2.13, 0.39), cream)
	local limbs: { BasePart } = {}
	for _, side in { -1, 1 } do
		table.insert(
			limbs,
			part(
				model,
				"Sleeve",
				Vector3.new(0.27, 0.95, 0.37),
				Vector3.new(side * 0.66, 2.08, 0),
				jacket
			)
		)
		table.insert(
			limbs,
			part(
				model,
				"Leg",
				Vector3.new(0.43, 1.43, 0.47),
				Vector3.new(side * 0.27, 0.77, 0),
				dark
			)
		)
	end
	model.Parent = parent
	return { actor = actor(model), limbs = limbs }
end

local function setOpacity(figure: Actor, opacity: number)
	if math.abs(figure.opacity - opacity) > 0.04 or opacity == 0 and figure.opacity ~= 0 then
		figure.opacity = opacity
		for _, p in figure.parts do
			p.LocalTransparencyModifier = 1 - opacity
		end
	end
end

local function shelter(parent: Instance)
	local x, z = Motion.busStopX + 1.5, 13.45
	for _, side in { -1, 1 } do
		part(
			parent,
			"ShelterPost",
			Vector3.new(0.15, 4.6, 0.15),
			Vector3.new(x + side * 3.65, 2.3, z + 1.02),
			teal
		)
	end
	part(parent, "ShelterRoof", Vector3.new(8.15, 0.34, 3.25), Vector3.new(x, 4.65, z - 0.18), teal)
	part(
		parent,
		"ShelterBench",
		Vector3.new(5.5, 0.27, 0.86),
		Vector3.new(x, 1.43, z + 0.51),
		cream
	)
	part(parent, "ShelterStand", Vector3.new(0.31, 1.42, 0.7), Vector3.new(x, 0.7, z + 0.5), teal)
	local pane = part(
		parent,
		"ShelterGlass",
		Vector3.new(7.33, 2.88, 0.13),
		Vector3.new(x, 2.74, z + 1.04),
		glass
	)
	pane.Transparency = 0.53
	local sign = part(
		parent,
		"BusStop02",
		Vector3.new(1.35, 1, 0.18),
		Vector3.new(x - 3.65, 4.08, z + 0.83),
		teal
	)
	local surface = Instance.new("SurfaceGui")
	surface.Face, surface.CanvasSize, surface.MaxDistance, surface.LightInfluence, surface.Parent =
		Enum.NormalId.Front, Vector2.new(120, 80), 90, 0, sign
	local route = Instance.new("TextLabel")
	route.BackgroundTransparency, route.Size, route.TextColor3, route.TextScaled =
		1, UDim2.fromScale(1, 1), cream, true
	route.Text, route.Font, route.Parent = "02", Enum.Font.GothamBold, surface
end

local function signals(parent: Instance): { [string]: { Part } }
	local lights: { [string]: { Part } } = { Red = {}, Amber = {}, Green = {}, Walk = {} }
	for _, side in { -1, 1 } do
		local x, z = side * 6.1, side * 9.35
		part(parent, "SignalPost", Vector3.new(0.18, 5.7, 0.18), Vector3.new(x, 2.85, z), dark)
		part(parent, "VehicleSignal", Vector3.new(0.76, 1.65, 0.61), Vector3.new(x, 5.1, z), dark)
		for i, key in { "Red", "Amber", "Green" } do
			local lamp = part(
				parent,
				key,
				Vector3.new(0.16, 0.35, 0.35),
				Vector3.new(x + side * 0.4, 5.99 - i * 0.45, z),
				dark
			)
			lamp.Shape = Enum.PartType.Cylinder
			table.insert(lights[key], lamp)
		end
		part(
			parent,
			"PedestrianSignal",
			Vector3.new(0.79, 0.78, 0.43),
			Vector3.new(x, 3.84, z),
			dark
		)
		table.insert(
			lights.Walk,
			part(
				parent,
				"Walk",
				Vector3.new(0.44, 0.44, 0.14),
				Vector3.new(x, 3.84, z + side * 0.24),
				dark
			)
		)
	end
	return lights
end

function Activity.start(screen: ScreenGui)
	local player = Players.LocalPlayer
	local display = Instance.new("Model")
	display.Name, display.WorldPivot = "StreetActivity", CFrame.identity
	local street = Instance.new("Model")
	street.Name, street.WorldPivot = "CrossingAndStop", CFrame.identity
	street.Parent = display
	shelter(street)
	local lights = signals(street)
	local bus, car = vehicle(display, true), vehicle(display, false)
	local crossing = walker(display, "CrossingWalker", rust, Color3.fromRGB(155, 110, 82))
	local sidewalk = walker(display, "SidewalkWalker", teal, Color3.fromRGB(222, 174, 136))
	local neighborhood = workspace:FindFirstChild("Neighborhood")
	local road: BasePart? = nil
	local row = 0
	local elapsed, search = 0, 1
	local lastSignal = ""

	local function move(
		figure: Actor,
		frame: CFrame,
		fade: number,
		position: Vector3,
		clearance: number
	)
		local delta = frame.Position - position
		local horizontal = Vector2.new(delta.X, delta.Z).Magnitude
		local opacity = math.min(fade, math.clamp((horizontal - clearance) / 5, 0, 1))
		setOpacity(figure, opacity)
		if opacity > 0 then
			figure.model:PivotTo(frame)
		end
	end
	local function walk(
		figure: Walker,
		frame: CFrame,
		opacity: number,
		position: Vector3,
		stride: number
	)
		move(figure.actor, frame, opacity, position, 1)
		if figure.actor.opacity == 0 then
			return
		end
		for i, limb in figure.limbs do
			local side = if i < 3 then -1 else 1
			local sleeve = i % 2 == 1
			local joint = Vector3.new(
				side * (if sleeve then 0.66 else 0.27),
				if sleeve then 2.51 else 1.48,
				0
			)
			limb.CFrame = frame
				* CFrame.new(joint)
				* CFrame.Angles(side * stride * (if sleeve then -0.37 else 0.51), 0, 0)
				* CFrame.new(0, -limb.Size.Y * 0.5, 0)
		end
	end
	local function update(dt: number)
		elapsed += dt
		search += dt
		if elapsed < (if road then 1 / 30 else 0.2) then
			return
		end
		elapsed = 0
		local char = player.Character
		local root = if char then char:FindFirstChild("HumanoidRootPart") else nil
		if not root or not root:IsA("BasePart") then
			display.Parent = nil
			road = nil
			return
		end
		local position = root.Position
		if search >= 0.25 then
			search = 0
			if not neighborhood or neighborhood.Parent ~= workspace then
				neighborhood = workspace:FindFirstChild("Neighborhood")
			end
			local best: BasePart? = nil
			local distance = 69
			if neighborhood then
				for i = 0, 3 do
					local candidate = neighborhood:FindFirstChild("Road" .. i)
					if candidate and candidate:IsA("BasePart") then
						local gap = math.abs(position.Z - candidate.Position.Z)
						if
							gap < distance
							and math.abs(position.X - candidate.Position.X)
								< candidate.Size.X * 0.5 + 35
						then
							best, distance, row = candidate, gap, i
						end
					end
				end
			end
			if best ~= road then
				road = best
				if best then
					street:PivotTo(CFrame.new(0, 0, best.Position.Z))
				end
			end
		end
		local current = road
		if not current then
			display.Parent = nil
			return
		end
		local z, asphalt = current.Position.Z, current.Position.Y + current.Size.Y / 2
		local t = Motion.phase(workspace:GetServerTimeNow(), row)
		local signal = Motion.signal(t)
		if signal ~= lastSignal then
			lastSignal = signal
			for key, group in lights do
				for _, lamp in group do
					local lit = key == signal or key == "Walk"
					lamp.Material = if lit then Enum.Material.Neon else Enum.Material.SmoothPlastic
					lamp.Color = if not lit
						then dark
						elseif key == "Red" then red
						elseif key == "Amber" then amber
						elseif key == "Green" or signal == "Red" then green
						else red
				end
			end
		end
		local x, fade = Motion.bus(t)
		move(bus, CFrame.new(x, asphalt, z + Motion.busLane) * east, fade, position, 6)
		x, fade = Motion.car(t)
		move(car, CFrame.new(x, asphalt, z + Motion.carLane) * west, fade, position, 4)
		local across, crossFade, walking = Motion.crossing(t)
		walk(
			crossing,
			CFrame.new(1.2, 0, z + across) * north,
			crossFade,
			position,
			if walking then math.sin(t * 11) else 0
		)
		x, fade = Motion.sidewalk(t)
		walk(sidewalk, CFrame.new(x, 0, z - 15.5) * east, fade, position, math.sin(t * 13))
		if display.Parent == nil then
			display.Parent = workspace
		end
	end
	local connection = RunService.Heartbeat:Connect(update)
	screen.Destroying:Once(function()
		connection:Disconnect()
		display:Destroy()
	end)
end

return Activity
