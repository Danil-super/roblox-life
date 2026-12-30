--!strict
-- Explicit detached projector only. The original resolver owns all goals.
local RS = game:GetService("ReplicatedStorage")
local Access = require(RS.Shared.OwnWorkshopAccessGeometry)
local Portal = require(RS.Shared.HomePortalGeometry)
local Goals = require(RS.Shared.NavigationGoal)
local Observation = require(script.Parent.OwnWorkshopObservation)
local Route = {}
export type Scope = { origin: Vector3, current: () -> Vector3?, render: () -> Vector3? }
export type View = {
	mode: "District" | "WorkshopLocal" | "WorkshopUnknown",
	goal: Goals.Goal?,
	target: BasePart?,
	root: BasePart?,
	origin: Vector3?,
	scope: Scope?,
	current: (() -> Vector3?)?,
	exitHint: boolean?,
}
export type API = {
	project: (Observation.Snapshot, Goals.Goal?, BasePart?) -> View,
}
local function district(p: Vector3): boolean
	return Access.district(p.X, p.Y, p.Z)
end
local function destination(g: Goals.Goal?): Vector3?
	if not g or not g.available or #g.destination ~= 3 then
		return nil
	end
	local p = Vector3.new(g.destination[1], g.destination[2], g.destination[3])
	return if district(p) then p else nil
end
local function view(
	mode: "District" | "WorkshopLocal" | "WorkshopUnknown",
	g: Goals.Goal?,
	target: BasePart?,
	root: BasePart?,
	origin: Vector3?,
	scope: Scope?,
	current: (() -> Vector3?)?,
	exitHint: boolean?
): View
	return {
		mode = mode,
		goal = g,
		target = target,
		root = root,
		origin = origin,
		scope = scope,
		current = current,
		exitHint = exitHint,
	}
end
function Route.terminalDisposition(v: View): "DistrictPass" | "WorkshopMapOnly" | "Disabled"
	if v.mode == "District" and v.current and v.current() then
		return "DistrictPass"
	end
	return if v.mode == "WorkshopLocal"
			and v.goal
			and v.scope
			and v.scope.render()
		then "WorkshopMapOnly"
		else "Disabled"
end
function Route.start(
	freshRead: () -> Observation.Snapshot,
	original: () -> (Goals.Goal?, BasePart?)
): API
	local priorDoor: Observation.Door? = nil
	local priorLive: Observation.Live? = nil
	local generation = 0
	local project: (Observation.Snapshot, Goals.Goal?, BasePart?) -> View
	project = function(s, g, target)
		local av = s.live
		local exit = s.exit
		if av and district(av.root.Position) then
			priorDoor, priorLive = nil, nil
			return view("District", g, target, av.root, nil, nil, function()
				if s.districtActive and not s.districtActive() then
					return nil
				end
				local current = Observation.live(s.player)
				return if Observation.sameLive(av, current) and district(av.root.Position)
					then av.root.Position
					else nil
			end, nil)
		end
		if not av or not s.interior or not exit or not Observation.current(s) then
			priorDoor, priorLive = nil, nil
			return view("WorkshopUnknown", nil, nil, nil, nil, nil, nil, nil)
		end
		local previous = priorDoor
		if
			not previous
			or previous.branch ~= exit.branch
			or previous.prompt ~= exit.prompt
			or previous.marker ~= exit.marker
			or previous.epoch ~= exit.epoch
			or previous.slot ~= exit.slot
			or not Observation.sameLive(priorLive, av)
		then
			generation += 1
		end
		priorDoor, priorLive = exit, av
		local trueDestination = destination(g)
		if not g or not trueDestination or not s.ready or not s.exitSafe then
			return view("WorkshopLocal", nil, nil, av.root, exit.origin, nil, function()
				return Observation.current(s)
			end, s.exitSafe)
		end
		local leg = table.clone(g)
		local to = exit.origin
			+ Vector3.new(Portal.exitApproach[1], Portal.exitApproach[2], Portal.exitApproach[3])
		leg.key = g.key
			.. ":ownWorkshopExit:"
			.. exit.slot
			.. ":"
			.. exit.epoch
			.. ":"
			.. generation
		leg.destination = { to.X, to.Y, to.Z }
		leg.areaKey, leg.labelKey, leg.actionKey =
			"ownWorkshopDoor", "ownWorkshopDoor", "ownWorkshopExit"
		leg.address = nil
		leg.near = s.exitNear
		local key, originalKind, originalAction = g.key, g.kind, g.actionKey
		local scope: Scope = {
			origin = exit.origin,
			render = function(): Vector3?
				local currentGoal, currentTarget = original()
				if
					not currentGoal
					or currentGoal.key ~= key
					or currentGoal.kind ~= originalKind
					or currentGoal.actionKey ~= originalAction
					or destination(currentGoal) ~= trueDestination
					or currentTarget ~= target
				then
					return nil
				end
				local position = Observation.current(s)
				if position and leg.near then
					local p = position - exit.origin
					if
						not Portal.approaches(false, p.X, p.Y, p.Z)
						or (position - exit.marker.Position).Magnitude > 7.5
					then
						return nil
					end
				end
				return position
			end,
			current = function(): Vector3?
				local liveSnapshot = freshRead()
				local currentGoal, currentTarget = original()
				if
					not currentGoal
					or currentGoal.key ~= key
					or currentGoal.kind ~= originalKind
					or currentGoal.actionKey ~= originalAction
					or destination(currentGoal) ~= trueDestination
					or currentTarget ~= target
				then
					return nil
				end
				local candidate = project(liveSnapshot, currentGoal, currentTarget)
				return if candidate.mode == "WorkshopLocal"
						and candidate.goal
						and candidate.goal.key == leg.key
						and candidate.goal.near == leg.near
						and candidate.target == exit.marker
						and candidate.root == av.root
					then av.root.Position
					else nil
			end,
		}
		return view(
			"WorkshopLocal",
			leg,
			exit.marker,
			av.root,
			exit.origin,
			scope,
			scope.render,
			true
		)
	end
	return { project = project }
end
return Route
