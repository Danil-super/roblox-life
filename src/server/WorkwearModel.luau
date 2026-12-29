--!strict
-- All geometry belongs to this game. Never alter the player's clothes,
-- HumanoidDescription, body parts, accessories, or Roblox account.
local Model = {}
local teal = Color3.fromRGB(28, 91, 87)
local binding = Color3.fromRGB(41, 118, 110)
local brass = Color3.fromRGB(234, 176, 86)

local function piece(
	parent: Instance,
	torso: BasePart,
	name: string,
	size: Vector3,
	offset: Vector3,
	color: Color3
): ()
	local part = Instance.new("Part")
	part.Name, part.Size, part.Color, part.Material = name, size, color, Enum.Material.Fabric
	part.CFrame = torso.CFrame * CFrame.new(offset)
	part.CanCollide, part.CanTouch, part.CanQuery, part.Massless, part.CastShadow =
		false, false, false, true, false
	part.Anchored = false
	part.Parent = parent
	local weld = Instance.new("WeldConstraint")
	weld.Part0, weld.Part1, weld.Parent = torso, part, part
end

function Model.attach(character: Model, torso: BasePart): Model
	local apron = Instance.new("Model")
	apron.Name = "NeighborhoodWorkwear"
	local size = torso.Size
	local w, h = size.X, size.Y
	local front = -size.Z * 0.5
	piece(
		apron,
		torso,
		"Bib",
		Vector3.new(0.7 * w, 0.68 * h, 0.065),
		Vector3.new(0, -0.08 * h, front - 0.045),
		teal
	)
	for side = -1, 1, 2 do
		piece(
			apron,
			torso,
			"ShoulderStrap",
			Vector3.new(0.08 * w, 0.27 * h, 0.05),
			Vector3.new(side * 0.25 * w, 0.36 * h, front - 0.042),
			binding
		)
		piece(
			apron,
			torso,
			"Rivet",
			Vector3.new(0.055 * w, 0.045 * h, 0.05),
			Vector3.new(side * 0.25 * w, 0.22 * h, front - 0.088),
			brass
		)
	end
	piece(
		apron,
		torso,
		"ToolPocket",
		Vector3.new(0.46 * w, 0.19 * h, 0.05),
		Vector3.new(0, -0.28 * h, front - 0.09),
		binding
	)
	piece(
		apron,
		torso,
		"TailorMark",
		Vector3.new(0.10 * w, 0.042 * h, 0.05),
		Vector3.new(0.19 * w, 0.09 * h, front - 0.09),
		brass
	)
	apron.Parent = character
	return apron
end

return table.freeze(Model)
