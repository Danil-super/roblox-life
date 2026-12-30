--!strict
local Cabinet = require("./CabinetBench")
local Shelf = require("./ShelfBench")
local Bench = {}
export type View = { model: Model, draw: (number, boolean?, boolean?, boolean?) -> Attachment }
function Bench.create(desk: BasePart, kit: string?): View
	local model = Instance.new("Model")
	model.Name = "StoolBench"
	local top = desk.CFrame * CFrame.new(0, desk.Size.Y / 2, 0)
	local wood = Color3.fromRGB(208, 158, 100)
	local teal = Color3.fromRGB(44, 112, 103)
	local gold = Color3.fromRGB(251, 193, 77)
	local metal = Color3.fromRGB(71, 76, 72)
	local function part(
		name: string,
		size: Vector3,
		color: Color3,
		at: Vector3,
		material: Enum.Material
	): Part
		local p = Instance.new("Part")
		p.Name, p.Size, p.Color, p.Material = name, size, color, material
		p.CFrame = top * CFrame.new(at)
		p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery = true, false, false, false
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end
	local box = part(
		"KitBox",
		Vector3.new(2.4, 0.85, 1.8),
		wood,
		Vector3.new(0, 0.43, 0),
		Enum.Material.Wood
	)
	local band = part(
		"KitBand",
		Vector3.new(0.36, 0.87, 1.82),
		teal,
		Vector3.new(0, 0.43, 0),
		Enum.Material.Fabric
	)
	local plan = part(
		"Blueprint",
		Vector3.new(1.18, 0.05, 1.5),
		teal,
		Vector3.new(-2, 0.03, 0),
		Enum.Material.SmoothPlastic
	)
	local offcut = part(
		"Offcut",
		Vector3.new(0.36, 0.18, 0.65),
		wood,
		Vector3.new(2.48, 0.09, 0.85),
		Enum.Material.Wood
	)
	local keyArm = part(
		"HexKey",
		Vector3.new(0.1, 0.10, 0.72),
		metal,
		Vector3.new(-1.5, 0.09, 0.85),
		Enum.Material.Metal
	)
	local keyEnd = part(
		"KeyHandle",
		Vector3.new(0.30, 0.10, 0.10),
		metal,
		Vector3.new(-1.4, 0.09, 1.16),
		Enum.Material.Metal
	)
	local hammer = part(
		"HammerGrip",
		Vector3.new(0.13, 0.13, 0.8),
		wood,
		Vector3.new(-2.37, 0.1, 1),
		Enum.Material.Wood
	)
	local head = part(
		"HammerHead",
		Vector3.new(0.47, 0.24, 0.2),
		metal,
		Vector3.new(-2.37, 0.14, 0.64),
		Enum.Material.Metal
	)
	local aim = Instance.new("Attachment")
	aim.Name, aim.Parent = "WorkPoint", desk
	model.Destroying:Once(function()
		aim:Destroy()
	end)
	local function view(render: (number) -> Vector3, inspected: number): View
		local ram: Part? = nil
		local function draw(
			step: number,
			unlocked: boolean?,
			pressed: boolean?,
			_guideFirstJoint: boolean?
		): Attachment
			if unlocked then
				local at = Vector3.new(2.15, 0, -1)
				if not ram then
					part(
						"PressBase",
						Vector3.new(0.92, 0.13, 0.7),
						teal,
						at + Vector3.new(0, 0.065, 0),
						Enum.Material.Metal
					)
					part(
						"PressColumn",
						Vector3.new(0.16, 1, 0.24),
						metal,
						at + Vector3.new(0.33, 0.5, 0),
						Enum.Material.Metal
					)
					part(
						"PressHead",
						Vector3.new(0.74, 0.2, 0.35),
						teal,
						at + Vector3.new(0.04, 0.9, 0),
						Enum.Material.Metal
					)
					ram = part(
						"PressRam",
						Vector3.new(0.16, 0.53, 0.16),
						gold,
						at,
						Enum.Material.Metal
					)
				end
				if ram then
					ram.CFrame = top
						* CFrame.new(at + Vector3.new(-0.19, if pressed then 0.42 else 0.64, 0))
				end
			end
			local packed = step <= 1
			box.Transparency = if packed then 0 else 1
			band.Transparency = box.Transparency
			plan.Transparency = if step >= 3 then 0 else 1
			for _, tool in { keyArm, keyEnd, hammer, head, offcut } do
				tool.Transparency = if packed or step >= inspected then 1 else 0
			end
			aim.WorldPosition = top:PointToWorldSpace(render(step))
			return aim
		end
		draw(0)
		model.Parent = desk.Parent
		return { model = model, draw = draw }
	end
	if kit == "cabinet" then
		return view(Cabinet.create(top, part), 12)
	end
	if kit == "shelf" then
		return view(Shelf.create(top, part), 13)
	end
	local sockets: { Part } = {}
	local legs: { Part } = {}
	local bolts: { Part } = {}
	local marks: { Part } = {}
	local seat = part("Seat", Vector3.new(1.9, 0.22, 1.9), wood, Vector3.zero, Enum.Material.Wood)
	-- An upside-down seat exposes its four sockets. Turn the whole piece upright at inspection.
	local base = top * CFrame.new(0.36, 0.13, 0)
	local feet = {
		Vector3.new(-0.67, 0, 0.67),
		Vector3.new(0.67, 0, 0.67),
		Vector3.new(0.67, 0, -0.67),
		Vector3.new(-0.67, 0, -0.67),
	}
	for i, foot in feet do
		sockets[i] =
			part("Socket" .. i, Vector3.new(0.38, 0.05, 0.38), gold, foot, Enum.Material.Metal)
		legs[i] = part("Leg" .. i, Vector3.new(0.25, 1.45, 0.25), teal, foot, Enum.Material.Wood)
		bolts[i] =
			part("Fastener" .. i, Vector3.new(0.35, 0.12, 0.35), metal, foot, Enum.Material.Metal)
		marks[i] = part(
			"PlanMark" .. i,
			Vector3.new(0.17, 0.025, 0.17),
			gold,
			Vector3.new(-2 + foot.X * 0.52, 0.07, foot.Z * 0.72),
			Enum.Material.SmoothPlastic
		)
	end
	local function drawStool(step: number): Vector3
		local packed, openedPlan, upright = step <= 1, step >= 3, step >= 16
		local frame = if upright
			then top * CFrame.new(0.36, 1.68, 0) * CFrame.Angles(math.pi, 0, 0)
			else base
		seat.CFrame, seat.Transparency = frame, if packed then 1 else 0
		local target = Vector3.new(0, 0.95, 0)
		for i, foot in feet do
			local start = 3 + (i - 1) * 3
			local inserted, fastened = step >= start + 2, step >= start + 3
			legs[i].CFrame = if inserted
				then frame * CFrame.new(foot + Vector3.new(0, 0.835, 0))
				elseif step == start + 1 then frame * CFrame.new(
					foot + Vector3.new(0, 1.22, 0)
				)
				else top * CFrame.new(1.62 + (i - 1) * 0.3, 0.13, -0.35) * CFrame.Angles(
					math.pi / 2,
					0,
					0
				)
			bolts[i].CFrame = frame * CFrame.new(foot + Vector3.new(0, 0.18, 0))
			sockets[i].CFrame = frame * CFrame.new(foot + Vector3.new(0, 0.13, 0))
			legs[i].Transparency = if packed then 1 else 0
			bolts[i].Transparency = if fastened then 0 else 1
			sockets[i].Transparency = if openedPlan and not inserted then 0 else 1
			sockets[i].Color = if step >= start and step < start + 3 then gold else metal
			marks[i].Transparency = plan.Transparency
			marks[i].Color = if fastened then wood else gold
			if step >= start and step < start + 3 then
				target = Vector3.new(0.36, 0.45, 0) + foot
			end
		end
		return target
	end
	local result = view(drawStool, 16)
	local draw = result.draw
	local guide: Highlight? = nil
	result.draw = function(step, unlocked, pressed, guideFirstJoint)
		local point = draw(step, unlocked, pressed)
		local guidePart = if not guideFirstJoint
			then nil
			elseif step == 3 then legs[1]
			elseif step == 4 then sockets[1]
			else nil
		if guidePart then
			if not guide then
				local outline = Instance.new("Highlight")
				outline.Name = "FirstJointGuide"
				outline.DepthMode = Enum.HighlightDepthMode.Occluded
				outline.FillTransparency = 1
				outline.OutlineColor = Color3.fromRGB(255, 242, 206)
				outline.Adornee, outline.Parent = guidePart, model
				guide = outline
			else
				guide.Adornee = guidePart
			end
		elseif guide then
			guide:Destroy()
			guide = nil
		end
		return point
	end
	return result
end
return Bench
