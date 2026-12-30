--!strict
local Geometry = require(game:GetService("ReplicatedStorage").Shared.HomePortalGeometry)
local Scene = {}
export type Portal = { folder: Folder, leaf: BasePart, entry: BasePart, exit: BasePart }
local function vector(a: { number }): Vector3
	return Vector3.new(a[1], a[2], a[3])
end
function Scene.create(model: Model, origin: Vector3): Portal
	local folder = Instance.new("Folder")
	folder.Name = "PrivateHomeGate"
	local leaf = Instance.new("Part")
	leaf.Name, leaf.Size = "OpaqueLeaf", vector(Geometry.leafSize)
	leaf.CFrame = CFrame.new(origin + vector(Geometry.leafCenter))
	leaf.Anchored, leaf.CanCollide, leaf.CanQuery, leaf.CanTouch, leaf.Transparency =
		true, true, true, false, 0
	leaf.Material, leaf.Color = Enum.Material.Wood, Color3.fromRGB(54, 100, 91)
	leaf.TopSurface, leaf.BottomSurface, leaf.Parent =
		Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth, folder
	local function marker(name: string, position: { number }): BasePart
		local p = Instance.new("Part")
		p.Name, p.Size, p.CFrame = name, Vector3.one * 0.2, CFrame.new(origin + vector(position))
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.Transparency =
			true, false, false, false, 1
		p.Parent = folder
		return p
	end
	local entry, exit = marker("Entry", Geometry.entryMarker), marker("Exit", Geometry.exitMarker)
	folder:SetAttribute("Version", Geometry.version)
	folder:SetAttribute("Origin", origin)
	folder.Parent = model
	return { folder = folder, leaf = leaf, entry = entry, exit = exit }
end
return Scene
