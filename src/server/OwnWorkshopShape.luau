--!strict
-- Internal exact detached-tree fingerprints; never derive ownership from names.
local Shape = {}
type Properties = { [string]: unknown }
type Node = { class: string, parent: Instance?, name: string, attrs: Properties, props: Properties }
export type Signature = { root: Instance, nodes: { [Instance]: Node }, count: number }
local function immutable<T>(value: T): T
	table.freeze(value :: any)
	return value
end
local function properties(node: Instance): Properties?
	if node:IsA("Part") then
		local p: Properties = {
			Size = node.Size,
			CFrame = node.CFrame,
			Anchored = node.Anchored,
			CanCollide = node.CanCollide,
			CanQuery = node.CanQuery,
			CanTouch = node.CanTouch,
			CastShadow = node.CastShadow,
			Color = node.Color,
			Material = node.Material,
			MaterialVariant = node.MaterialVariant,
			Transparency = node.Transparency,
			Shape = node.Shape,
			TopSurface = node.TopSurface,
			BottomSurface = node.BottomSurface,
			LeftSurface = node.LeftSurface,
			RightSurface = node.RightSurface,
			FrontSurface = node.FrontSurface,
			BackSurface = node.BackSurface,
			Reflectance = node.Reflectance,
			CollisionGroup = node.CollisionGroup,
			LocalTransparencyModifier = node.LocalTransparencyModifier,
			PivotOffset = node.PivotOffset,
			CustomPhysicalProperties = node.CustomPhysicalProperties,
			Massless = node.Massless,
			RootPriority = node.RootPriority,
			Locked = node.Locked,
			Archivable = node.Archivable,
		}
		return p
	elseif node:IsA("PointLight") then
		local p: Properties = {
			Enabled = node.Enabled,
			Brightness = node.Brightness,
			Range = node.Range,
			Shadows = node.Shadows,
			Archivable = node.Archivable,
			Color = node.Color,
		}
		return p
	elseif node:IsA("Model") then
		local p: Properties = {
			PrimaryPart = node.PrimaryPart,
			Scale = node:GetScale(),
			Archivable = node.Archivable,
			ModelStreamingMode = node.ModelStreamingMode,
			LevelOfDetail = node.LevelOfDetail,
		}
		return p
	elseif node:IsA("Folder") then
		local p: Properties = { Archivable = node.Archivable }
		return p
	end
	return nil
end
local function same(a: Properties, b: Properties): boolean
	for k, v in a do
		if b[k] ~= v then
			return false
		end
	end
	for k in b do
		if a[k] == nil then
			return false
		end
	end
	return true
end
function Shape.capture(root: Instance): Signature?
	local nodes: { [Instance]: Node } = {}
	local all = root:GetDescendants()
	table.insert(all, root)
	for _, node in all do
		local props = properties(node)
		if not props then
			return nil
		end
		nodes[node] = immutable({
			class = node.ClassName,
			parent = node.Parent,
			name = node.Name,
			attrs = immutable(node:GetAttributes()),
			props = immutable(props),
		})
	end
	return immutable({ root = root, nodes = immutable(nodes), count = #all })
end
-- Exact tracked ancestry even if presentation properties were tampered with.
-- An unknown child anywhere makes cascade destruction/reparenting unsafe.
-- The optional extra subtree is only for the base scene, and only a direct,
-- separately validated exact owned Folder can be passed by the decorator.
function Shape.matches(
	signature: Signature,
	parent: Instance?,
	strict: boolean,
	extra: Instance?
): boolean
	local root = signature.root
	if root.Parent ~= parent or (extra and (extra.Parent ~= root or not extra:IsA("Folder"))) then
		return false
	end
	local count = 0
	local function walk(node: Instance): boolean
		local record = signature.nodes[node]
		if
			not record
			or (node ~= root and node.Parent ~= record.parent)
			or node.ClassName ~= record.class
		then
			return false
		end
		if strict then
			local props = properties(node)
			if
				not props
				or node.Name ~= record.name
				or not same(props, record.props)
				or not same(node:GetAttributes(), record.attrs)
			then
				return false
			end
		end
		count += 1
		for _, child in node:GetChildren() do
			if node == root and child == extra then
				continue
			end
			if not walk(child) then
				return false
			end
		end
		return true
	end
	return walk(root) and count == signature.count
end
-- Check the exact intended transform against the original immutable static
-- signature before capturing the staged shape. Never bless a same-count
-- recolor, collision mutation, or moved leaf introduced by a property callback.
local function frameMatches(actual: CFrame, expected: CFrame): boolean
	for _, q in { Vector3.zero, Vector3.new(1, 0, 0), Vector3.new(0, 1, 0), Vector3.new(0, 0, 1) } do
		local a, b = actual:PointToWorldSpace(q), expected:PointToWorldSpace(q)
		if
			not (
				math.abs(a.X - b.X) <= 0.002
				and math.abs(a.Y - b.Y) <= 0.002
				and math.abs(a.Z - b.Z) <= 0.002
			)
		then
			return false
		end
	end
	return true
end
function Shape.transformed(
	signature: Signature,
	frame: CFrame,
	name: string,
	attrs: Properties
): boolean
	if not Shape.matches(signature, nil, false, nil) then
		return false
	end
	for node, record in signature.nodes do
		local props = properties(node)
		if not props then
			return false
		end
		if node == signature.root then
			if
				node.Name ~= name
				or not same(node:GetAttributes(), attrs)
				or not same(props, record.props)
			then
				return false
			end
		elseif node:IsA("Part") then
			if
				node.Name ~= record.name
				or not same(node:GetAttributes(), record.attrs)
				or node.CanTouch ~= false
				or not frameMatches(node.CFrame, frame * (record.props.CFrame :: CFrame))
			then
				return false
			end
			props.CFrame = record.props.CFrame
			props.CanTouch = record.props.CanTouch
			if not same(props, record.props) then
				return false
			end
		else
			return false
		end
	end
	return true
end
return table.freeze(Shape)
