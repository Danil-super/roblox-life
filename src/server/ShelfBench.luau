--!strict
local Shelf = {}
type MakePart = (string, Vector3, Color3, Vector3, Enum.Material) -> Part

function Shelf.create(top: CFrame, part: MakePart): (number) -> Vector3
	local birch = Color3.fromRGB(228, 187, 134)
	local enamel = Color3.fromRGB(51, 110, 99)
	local brass = Color3.fromRGB(229, 178, 83)
	local paper = Color3.fromRGB(242, 226, 194)
	local sizes = {
		Vector3.new(0.22, 1.10, 0.96),
		Vector3.new(0.22, 1.10, 0.96),
		Vector3.new(2.55, 0.16, 1.08),
	}
	local fitted =
		{ Vector3.new(-0.8, 0.55, 0), Vector3.new(1.23, 0.55, 0), Vector3.new(0.215, 1.18, 0) }
	local loose = {
		Vector3.new(1.76, 0.11, -0.48),
		Vector3.new(2.32, 0.11, 0.42),
		Vector3.new(0.15, 0.085, -0.87),
	}
	local parts, guides, screws, marks = {}, {}, {}, {}
	for i, name in { "LeftSupport", "RightSupport", "ShelfBoard" } do
		local panel = i < 3
		parts[i] = part(
			name,
			sizes[i],
			if panel then enamel else birch,
			fitted[i],
			if panel then Enum.Material.Metal else Enum.Material.Wood
		)
		guides[i] = part(
			"Guide" .. i,
			Vector3.new(if panel then 0.32 else 2.32, 0.035, 0.98),
			brass,
			Vector3.new(fitted[i].X, if panel then 0.025 else 1.11, 0),
			Enum.Material.Metal
		)
		screws[i] = part(
			"Fastener" .. i,
			Vector3.new(0.10, 0.08, 0.09),
			brass,
			Vector3.new(fitted[i].X, if panel then 0.88 else 1.26, if panel then 0.48 else 0.32),
			Enum.Material.Metal
		)
		marks[i] = part(
			"PlanMark" .. i,
			if panel then Vector3.new(0.06, 0.025, 0.62) else Vector3.new(0.84, 0.025, 0.06),
			paper,
			Vector3.new(
				if i == 1 then -2.36 elseif i == 2 then -1.64 else -2,
				0.074,
				if panel then 0 else -0.28
			),
			Enum.Material.SmoothPlastic
		)
	end
	local books = {}
	for i, color in { Color3.fromRGB(176, 88, 62), paper, enamel } do
		books[i] = part(
			"LoadBook" .. i,
			Vector3.new(1.02, 0.15, 0.7),
			color,
			Vector3.new(0.22 + (i % 2) * 0.08, 1.26 + (i - 0.5) * 0.15, 0),
			Enum.Material.Fabric
		)
	end
	return function(step: number): Vector3
		local target = Vector3.new(0, 0.9, 0)
		for i, piece in parts do
			local start = 3 + (i - 1) * 3
			local inserted, fastened = step >= start + 2, step >= start + 3
			piece.Transparency = if step < 2 then 1 else 0
			if step >= start + 1 then
				local lift = if inserted then 0 else 0.45
				piece.CFrame = top * CFrame.new(fitted[i] + Vector3.new(0, lift, 0))
			else
				piece.CFrame = top
					* CFrame.new(loose[i])
					* CFrame.Angles(0, 0, if i < 3 then math.pi / 2 else 0)
			end
			guides[i].Transparency = if step == start or step == start + 1 then 0.25 else 1
			screws[i].Transparency = if fastened then 0 else 1
			marks[i].Transparency = if step >= 3 then 0 else 1
			marks[i].Color = if fastened then enamel elseif step >= start then brass else paper
			if step >= start and step < start + 3 then
				target = fitted[i] + Vector3.new(0, 0.35, 0)
			end
		end
		for _, book in books do
			book.Transparency = if step >= 13 then 0 else 1
		end
		return target
	end
end
return Shelf
