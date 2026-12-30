--!strict
local TweenService = game:GetService("TweenService")
local Cabinet = {}
type MakePart = (string, Vector3, Color3, Vector3, Enum.Material) -> Part
local slide = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

function Cabinet.create(top: CFrame, part: MakePart): (number) -> Vector3
	local wood = Color3.fromRGB(217, 170, 113)
	local enamel = Color3.fromRGB(51, 88, 104)
	local brass = Color3.fromRGB(226, 168, 80)
	local steel = Color3.fromRGB(133, 148, 152)
	local body = {}
	local rails = {}
	local drawer = {}
	local function panel(
		group: { Part },
		name: string,
		size: Vector3,
		color: Color3,
		at: Vector3,
		material: Enum.Material
	): Part
		local piece = part(name, size, color, at, material)
		table.insert(group, piece)
		return piece
	end
	-- Face the open side toward the player, leaving a cubby below the drawer.
	for i, x in { -0.78, 1.42 } do
		panel(
			body,
			"Side" .. i,
			Vector3.new(0.14, 1.62, 1.35),
			enamel,
			Vector3.new(x, 0.89, 0),
			Enum.Material.Wood
		)
		local railX = if i == 1 then x + 0.10 else x - 0.10
		panel(
			rails,
			"Runner" .. i,
			Vector3.new(0.12, 0.12, 1.25),
			steel,
			Vector3.new(railX, 0.94, 0),
			Enum.Material.Metal
		)
		panel(
			rails,
			"Stop" .. i,
			Vector3.new(0.14, 0.16, 0.10),
			brass,
			Vector3.new(railX, 0.98, -0.55),
			Enum.Material.Metal
		)
	end
	panel(
		body,
		"Plinth",
		Vector3.new(2.34, 0.14, 1.35),
		wood,
		Vector3.new(0.32, 0.09, 0),
		Enum.Material.Wood
	)
	panel(
		body,
		"Back",
		Vector3.new(2.08, 1.48, 0.09),
		enamel,
		Vector3.new(0.32, 0.91, -0.63),
		Enum.Material.Wood
	)
	panel(
		body,
		"Top",
		Vector3.new(2.46, 0.18, 1.47),
		wood,
		Vector3.new(0.32, 1.75, 0),
		Enum.Material.Wood
	)
	panel(
		drawer,
		"DrawerFront",
		Vector3.new(2.03, 0.57, 0.12),
		enamel,
		Vector3.new(0.32, 1.28, 0.68),
		Enum.Material.Wood
	)
	panel(
		drawer,
		"DrawerFloor",
		Vector3.new(1.94, 0.08, 1.16),
		wood,
		Vector3.new(0.32, 1.04, 0.03),
		Enum.Material.Wood
	)
	panel(
		drawer,
		"DrawerBack",
		Vector3.new(1.94, 0.36, 0.08),
		wood,
		Vector3.new(0.32, 1.24, -0.53),
		Enum.Material.Wood
	)
	for i, x in { -0.61, 1.25 } do
		panel(
			drawer,
			"DrawerSide" .. i,
			Vector3.new(0.08, 0.36, 1.12),
			wood,
			Vector3.new(x, 1.24, 0.04),
			Enum.Material.Wood
		)
	end
	local handle = panel(
		drawer,
		"Pull",
		Vector3.new(0.55, 0.11, 0.16),
		brass,
		Vector3.new(0.32, 1.32, 0.80),
		Enum.Material.Metal
	)
	local rest: { [Part]: CFrame } = {}
	for _, group in { body, rails, drawer } do
		for _, piece in group do
			rest[piece] = piece.CFrame
		end
	end
	local marks = {}
	for i, z in { -0.4, 0, 0.4 } do
		marks[i] = part(
			"PlanMark" .. i,
			Vector3.new(if i == 2 then 0.56 else 0.86, 0.025, 0.075),
			brass,
			Vector3.new(-2, 0.075, z),
			Enum.Material.SmoothPlastic
		)
	end
	local previous = -1
	return function(step: number): Vector3
		for i, piece in body do
			piece.Transparency = if step >= 2 then 0 else 1
			if step >= 5 then
				piece.CFrame = rest[piece]
			else
				local lift = if step == 4 then 0.14 else 0
				local stacked = top * CFrame.new(0.3, 0.06 + i * 0.15 + lift, 0)
				piece.CFrame = stacked
					* (
						if i <= 2
							then CFrame.Angles(0, 0, math.pi / 2)
							elseif piece.Name == "Back" then CFrame.Angles(math.pi / 2, 0, 0)
							else CFrame.identity
					)
			end
		end
		for i, piece in rails do
			piece.Transparency = if step >= 3 then 0 else 1
			piece.CFrame = if step >= 8
				then rest[piece]
				else top * CFrame.new(
					1.86 + math.floor((i - 1) / 2) * 0.24,
					if step == 7 then 0.34 else 0.10,
					if i % 2 == 0 then -0.55 else 0
				)
		end
		for _, piece in drawer do
			piece.Transparency = if step >= 10 and (piece ~= handle or step >= 12) then 0 else 1
			local extension = if step == 10 then 1.18 elseif step == 13 then 0.9 else 0
			local target = rest[piece] * CFrame.new(0, 0, extension)
			if step ~= previous then
				if step == 13 or step == 14 then
					TweenService:Create(piece, slide, { CFrame = target }):Play()
				else
					piece.CFrame = target
				end
			end
		end
		for i, mark in marks do
			mark.Transparency = if step >= 3 then 0 else 1
			mark.Color = if step >= 3 + i * 3 then enamel else brass
		end
		previous = step
		return if step >= 9
			then Vector3.new(0.32, 1.42, if step == 13 then 1.55 else 0.75)
			else Vector3.new(0.32, 1.12, 0)
	end
end
return Cabinet
