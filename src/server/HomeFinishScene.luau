--!strict
local Finishes = require("./Domain/RoomFinishes")
local Scene = {}
-- Only the inward faces are dressed. The load-bearing parts retain their collision and material.
local surfaces = {
	wall = { "LeftWall", "RightWall", "BackWall", "FrontLeft", "FrontRight", "DoorLintel" },
	floor = { "Floor" },
}
function Scene.apply(room: Model, surface: "wall" | "floor", id: string?)
	local name = if surface == "wall" then "WallFinish" else "FloorFinish"
	local current = room:FindFirstChild(name)
	if current and current:GetAttribute("Sample") == id then
		return
	end
	if current then
		current:Destroy()
	end
	if not id or id == "wallLinen" or id == "floorOak" then
		return
	end
	local sample = Finishes.byId[id]
	assert(sample and sample.surface == surface, "Unknown room finish")
	local group = Instance.new("Folder")
	group.Name = name
	group:SetAttribute("Sample", id)
	local color = Color3.fromRGB(table.unpack(sample.rgb))
	for _, target in surfaces[surface] do
		local base = room:FindFirstChild(target)
		assert(base and base:IsA("BasePart"), "Room finish requires " .. target)
		local size = base.Size
		local part = Instance.new("Part")
		part.Name, part.Color = target, color
		part.Material = if sample.material == "Plaster"
			then Enum.Material.Plaster
			elseif sample.material == "Slate" then Enum.Material.Slate
			else Enum.Material.WoodPlanks
		local offset: Vector3
		if target == "Floor" then
			part.Size = Vector3.new(size.X - 1, 0.012, size.Z - 1)
			offset = Vector3.new(0, size.Y / 2 + 0.006, 0)
		elseif target == "LeftWall" or target == "RightWall" then
			part.Size = Vector3.new(0.02, size.Y, size.Z - 1)
			offset =
				Vector3.new((if target == "LeftWall" then 1 else -1) * (size.X / 2 + 0.01), 0, 0)
		else
			part.Size = Vector3.new(size.X, size.Y, 0.02)
			offset =
				Vector3.new(0, 0, (if target == "BackWall" then 1 else -1) * (size.Z / 2 + 0.01))
		end
		part.CFrame = base.CFrame * CFrame.new(offset)
		part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow =
			true, false, false, false, false
		part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		part.Parent = group
	end
	group.Parent = room
end
return Scene
