--!strict
local RS = game:GetService("ReplicatedStorage")
local Geometry = require(RS.Shared.HomePortalGeometry)
local Goals = require(RS.Shared.NavigationGoal)
local Route = {}
type Portal = { owner: number, origin: Vector3, entry: BasePart, exit: BasePart }
local function vector(a: { number }): Vector3
	return Vector3.new(a[1], a[2], a[3])
end
local function observed(homes: Instance, owner: number): Portal?
	local room = homes:FindFirstChild("Home_" .. owner)
	local folder = if room then room:FindFirstChild("PrivateHomeGate") else nil
	local origin = if folder then folder:GetAttribute("Origin") else nil
	local leaf = if folder then folder:FindFirstChild("OpaqueLeaf") else nil
	local entry = if folder then folder:FindFirstChild("Entry") else nil
	local exit = if folder then folder:FindFirstChild("Exit") else nil
	if
		not room
		or not room:IsA("Model")
		or room:GetAttribute("OwnerUserId") ~= owner
		or not folder
		or not folder:IsA("Folder")
		or folder:GetAttribute("Version") ~= Geometry.version
		or typeof(origin) ~= "Vector3"
		or not leaf
		or not leaf:IsA("BasePart")
		or not leaf.Anchored
		or not leaf.CanCollide
		or not leaf.CanQuery
		or leaf.Transparency ~= 0
		or not ((leaf.Position - (origin + vector(Geometry.leafCenter))).Magnitude <= 0.1)
		or not ((leaf.Size - vector(Geometry.leafSize)).Magnitude <= 0.1)
		or not entry
		or not entry:IsA("BasePart")
		or not exit
		or not exit:IsA("BasePart")
		or not ((entry.Position - (origin + vector(Geometry.entryMarker))).Magnitude <= 0.1)
		or not ((exit.Position - (origin + vector(Geometry.exitMarker))).Magnitude <= 0.1)
	then
		return nil
	end
	return { owner = owner, origin = origin, entry = entry, exit = exit }
end
local function inside(portal: Portal, position: Vector3): boolean
	local p = position - portal.origin
	return Geometry.contains(p.X, p.Y, p.Z)
end
function Route.project(
	homes: Instance?,
	owner: number,
	visiting: unknown,
	goal: Goals.Goal?,
	target: BasePart?,
	root: BasePart?
): (Goals.Goal?, BasePart?)
	if
		not goal
		or not root
		or not homes
		or homes:GetAttribute("PersonalHomeGateEnabled") ~= true
	then
		return goal, target
	end
	local own = observed(homes, owner)
	if not own then
		return nil, nil
	end -- Incomplete replicated gate is not an open doorway.
	local guest = if type(visiting) == "number" and visiting ~= owner
		then observed(homes, visiting)
		else nil
	if type(visiting) == "number" and visiting ~= owner and not guest then
		return nil, nil
	end
	local position = root.Position
	local destination = vector(goal.destination)
	local from = if inside(own, position)
		then own
		elseif guest and inside(guest, position) then guest
		else nil
	local portal: Portal? = nil
	local enter = false
	if from and not inside(from, destination) then
		portal = from
	elseif not from and inside(own, destination) then
		portal, enter = own, true
	elseif guest and inside(guest, destination) and not from then
		return nil, nil -- Visits are admitted by the existing bell/invite server path.
	end
	if not portal then
		return goal, target
	end
	local marker = if enter then portal.entry else portal.exit
	local approach = portal.origin
		+ vector(if enter then Geometry.entryApproach else Geometry.exitApproach)
	local action = if enter then "homePortalEnter" else "homePortalExit"
	local p = position - portal.origin
	local leg = table.clone(goal)
	leg.key = goal.key .. ":portal:" .. portal.owner .. ":" .. action
	leg.destination = { approach.X, approach.Y, approach.Z }
	leg.labelKey, leg.areaKey, leg.actionKey = "homePortalDoor", "homePortalDoor", action
	leg.address = nil
	leg.near = Geometry.approaches(enter, p.X, p.Y, p.Z)
		and (position - marker.Position).Magnitude <= 7.5
	return leg, marker
end
return Route
