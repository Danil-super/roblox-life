--!strict
local Repair = require("./Domain/DoorRepair")
local Scene = {}
function Scene.create(parent: Instance, origin: Vector3)
	local model = Instance.new("Model")
	model.Name = "RepairDoor"
	local leaf = Instance.new("Model")
	leaf.Name, leaf.Parent = "Leaf", model
	local base = CFrame.new(origin + Vector3.new(-10, 0, 20))
	local teal, oak, brass, dark =
		Color3.fromRGB(45, 112, 105),
		Color3.fromRGB(207, 152, 96),
		Color3.fromRGB(246, 191, 76),
		Color3.fromRGB(53, 66, 67)
	local function part(
		host: Model,
		name: string,
		x: number,
		y: number,
		z: number,
		sx: number,
		sy: number,
		sz: number,
		color: Color3,
		mat: Enum.Material
	): Part
		local p = Instance.new("Part")
		p.Name, p.Size, p.CFrame, p.Color, p.Material =
			name, Vector3.new(sx, sy, sz), base * CFrame.new(x, y, z), color, mat
		p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery, p.Parent = true, false, false, false, host
		return p
	end
	local wood, metal = Enum.Material.WoodPlanks, Enum.Material.Metal
	part(model, "Base", 2.1, 0.12, 0, 5.2, 0.24, 2.2, dark, metal)
	for _, x in { -0.22, 4.42 } do
		part(model, "Jamb", x, 3.45, 0, 0.42, 6.7, 0.55, teal, wood)
	end
	part(model, "Header", 2.1, 6.85, 0, 5.05, 0.4, 0.58, teal, wood)
	part(leaf, "Panel", 2.1, 3.45, 0, 4.12, 6.35, 0.28, oak, wood)
	for _, y in { 1.7, 4.85 } do
		part(leaf, "Inset", 2.1, y, 0.16, 3.3, 2.15, 0.08, teal, wood)
	end
	local hinge = part(leaf, "UpperHinge", 0.14, 5.3, 0.23, 0.42, 0.65, 0.14, dark, metal)
	part(leaf, "LowerHinge", 0.14, 1.05, 0.23, 0.42, 0.65, 0.14, dark, metal)
	local latch = part(leaf, "Latch", 3.85, 3.1, 0.23, 0.36, 0.62, 0.14, dark, metal)
	part(leaf, "Lever", 3.62, 3.12, 0.38, 0.65, 0.14, 0.19, brass, metal)
	leaf.WorldPivot = base
	local reference = part(model, "Reference", 0, 0, 0, 0.28, 0.10, 0.10, teal, metal)
	local slider = part(model, "Adjustment", 0, 0, 0, 0.30, 0.10, 0.10, brass, metal)
	local scale = {}
	for index = 1, 4 do
		scale[index] = part(model, "PrecisionMark" .. index, 0, 0, 0, 0.08, 0.06, 0.10, teal, metal)
	end
	local aim = part(model, "WorkPoint", 2.1, 3.2, 1, 0.15, 0.15, 0.15, dark, metal)
	aim.Transparency = 1
	model.Parent = parent
	local function draw(s: Repair.State)
		local broken = s.phase == "Offer"
			or s.phase == "Inspect"
			or s.phase == "Diagnose"
			or s.phase == "Parts"
			or s.phase == "Align"
		local swing = if s.phase == "Close" then -78 elseif broken and not s.hinge then -9 else 0
		leaf:PivotTo(
			base * CFrame.Angles(0, math.rad(swing), if broken and s.hinge then math.rad(-4) else 0)
		)
		hinge.Color = if s.paired and not s.hinge
			then Color3.fromRGB(181, 190, 188)
			elseif s.phase == "Diagnose" and s.novice and s.hinge then brass
			else dark
		latch.Color = if s.phase == "Diagnose" and s.novice and not s.hinge then brass else dark
		local fitting = if s.hinge then hinge.CFrame else latch.CFrame
		reference.CFrame = fitting * CFrame.new(0.20, (s.target - 2) * 0.24, 0.14)
		slider.CFrame = fitting * CFrame.new(-0.10, (s.position - 2) * 0.24, 0.14)
		reference.Transparency = if s.phase == "Align" then 0 else 1
		slider.Transparency = reference.Transparency
		for index, mark in scale do
			mark.CFrame = fitting * CFrame.new(0.36, (index - 2) * 0.24, 0.14)
			mark.Transparency = if s.phase == "Align" and s.notches == 4 then 0 else 1
		end
		model:SetAttribute("Phase", s.phase)
		model:SetAttribute("Position", s.position)
	end
	return model,
		aim,
		draw,
		function()
			return {
				Stand = model.Parent == parent and leaf.Parent == model and aim.Parent == model,
				Hinge = hinge.Parent == leaf,
				Latch = latch.Parent == leaf,
				Guide = reference.Parent == model and slider.Parent == model,
				Scale = scale[1].Parent == model
					and scale[2].Parent == model
					and scale[3].Parent == model
					and scale[4].Parent == model,
			}
		end
end
return Scene
