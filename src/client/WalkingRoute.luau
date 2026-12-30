--!strict
local Service = game:GetService("PathfindingService")
local RS = game:GetService("ReplicatedStorage")
local Progress = require(RS.Shared.PathProgress)
local Geometry = require(RS.Shared.HomePortalGeometry)
export type LocalScope = { origin: Vector3, current: () -> Vector3?, render: (() -> Vector3?)? }
export type API = {
	update: (Vector3, Vector3, string, number, LocalScope?) -> (Vector3?, number?, string),
	clear: () -> (),
	destroy: () -> (),
	points: () -> ({ Vector3 }, number),
}
local Route = {}
local function finite(n: number): boolean
	return n == n and math.abs(n) < 1000000
end
local function valid(v: Vector3): boolean
	return finite(v.X) and finite(v.Y) and finite(v.Z)
end
local function horizontal(a: Vector3, b: Vector3): number
	return math.sqrt((a.X - b.X) ^ 2 + (a.Z - b.Z) ^ 2)
end
local function localPoint(p: Vector3, origin: Vector3): boolean
	local v = p - origin
	return valid(p) and math.abs(v.X) < 16 and math.abs(v.Z) < 12 and v.Y >= -0.5 and v.Y <= 5
end
local function segmentDistance(p: Vector3, a: Vector3, b: Vector3): number
	local dx, dz = b.X - a.X, b.Z - a.Z
	local length = dx * dx + dz * dz
	local t = if length > 0
		then math.clamp(((p.X - a.X) * dx + (p.Z - a.Z) * dz) / length, 0, 1)
		else 0
	return math.sqrt((p.X - a.X - t * dx) ^ 2 + (p.Z - a.Z - t * dz) ^ 2)
end
local function localPath(
	raw: { PathWaypoint },
	start: Vector3,
	destination: Vector3,
	scope: LocalScope
): Vector3?
	if
		#raw < 2
		or horizontal(raw[1].Position, start) > 2
		or horizontal(raw[#raw].Position, destination) > 2
	then
		return nil
	end
	local distinct = false
	for i, waypoint in raw do
		local p = waypoint.Position
		if not localPoint(p, scope.origin) or waypoint.Action ~= Enum.PathWaypointAction.Walk then
			return nil
		end
		if i > 1 then
			local previous = raw[i - 1].Position
			local distance = horizontal(p, previous)
			if distance > 10 or math.abs(p.Y - previous.Y) > 3 then
				return nil
			end
			if distance > 0.01 then
				distinct = true
			end
		end
	end
	if not distinct then
		return nil
	end
	local ok, current = pcall(scope.current)
	return if ok
			and current
			and localPoint(current, scope.origin)
			and segmentDistance(current, raw[1].Position, raw[2].Position) <= 3
		then current
		else nil
end
function Route.start(ownerId: number, visiting: (() -> unknown)?): API
	local points: { Vector3 } = {}
	local flat: { Progress.Point } = {}
	local index, version, retryAt = 1, 0, 0
	local refreshAt = 0
	local goal: Vector3? = nil
	local identity, status = "", "Finding"
	local localMode = false
	local busy, dirty, closed = false, true, false
	local path: Path? = nil
	local blocked: RBXScriptConnection? = nil
	local function retire(): ()
		if blocked then
			blocked:Disconnect()
			blocked = nil
		end
		if path then
			path:Destroy()
			path = nil
		end
	end
	local function release(): ()
		version += 1
		retire()
		points, flat, index = {}, {}, 1
		dirty, status = true, "Finding"
	end
	local function clear(): ()
		if goal == nil and #points == 0 then
			return
		end
		goal, identity, localMode = nil, "", false
		release()
	end
	local function costs(position: Vector3): { [string]: number }
		local result: { [string]: number } = {}
		local guest = if visiting then visiting() else nil
		local homes = workspace:FindFirstChild("Homes")
		if homes then
			for _, room in homes:GetChildren() do
				local volume = room:FindFirstChild("NavigationVolume")
				local modifier = if volume
					then volume:FindFirstChildOfClass("PathfindingModifier")
					else nil
				if modifier then
					local propertyOwner = room:GetAttribute("OwnerUserId")
					local guestExit = false
					if
						type(guest) == "number"
						and guest == propertyOwner
						and modifier.Label == "PortalHome_" .. guest
						and volume
						and volume:IsA("BasePart")
					then
						local p = position - volume.Position
						guestExit = Geometry.contains(p.X, p.Y + 4.5, p.Z)
					end
					result[modifier.Label] = if propertyOwner == ownerId or guestExit
						then 1
						else math.huge
				end
			end
		end
		return result
	end
	return {
		clear = clear,
		destroy = function(): ()
			if closed then
				return
			end
			closed = true
			clear()
		end,
		points = function(): ({ Vector3 }, number)
			return points, index
		end,
		update = function(
			position: Vector3,
			destination: Vector3,
			key: string,
			now: number,
			localScope: LocalScope?
		): (Vector3?, number?, string)
			if closed then
				return nil, nil, "Unavailable"
			end
			if localScope then
				local safe, current = pcall(localScope.render or localScope.current)
				if
					not safe
					or not current
					or not localPoint(current, localScope.origin)
					or horizontal(current, position) > 0.1
				then
					clear()
					return nil, nil, "Unavailable"
				end
			end
			if
				not valid(position)
				or not valid(destination)
				or now ~= now
				or math.abs(now) == math.huge
				or (destination - position).Magnitude > 2048
				or (
					localScope ~= nil
					and (
						not localPoint(position, localScope.origin)
						or not localPoint(destination, localScope.origin)
					)
				)
			then
				clear()
				return nil, nil, "Unavailable"
			end
			local previous = goal
			if
				previous == nil
				or identity ~= key
				or (previous - destination).Magnitude > 1
				or localMode ~= (localScope ~= nil)
			then
				goal, identity, localMode = destination, key, localScope ~= nil
				release()
			end
			if #points > 0 then
				index = Progress.advance(flat, index, position.X, position.Z)
				if
					Progress.deviation(flat, index, position.X, position.Z)
					> (if localScope then 3 else 6)
				then
					release()
				elseif now >= refreshAt then
					-- Blocked notifications alone did not cover every local geometry update in Studio.
					dirty = true
				end
			end
			if dirty and not busy and now >= retryAt then
				busy, dirty, retryAt = true, false, now + 0.75
				local stamp = version
				local regionCosts = if localScope then {} else costs(position)
				task.spawn(function()
					local created: Path? = nil
					local raw: { PathWaypoint } = {}
					local ok = pcall(function()
						local candidate = Service:CreatePath({
							-- Six-stud doors are walkable, but a radius-2 voxel agent cannot traverse them.
							AgentRadius = 1,
							AgentHeight = 5,
							AgentCanJump = false,
							AgentCanClimb = false,
							WaypointSpacing = 8,
							Costs = regionCosts,
						})
						created = candidate
						candidate:ComputeAsync(position, destination)
						if candidate.Status == Enum.PathStatus.Success then
							raw = candidate:GetWaypoints()
						end
					end)
					busy = false
					local candidate = created
					if closed or stamp ~= version then
						if candidate then
							candidate:Destroy()
						end
						return
					end
					local usable = ok and candidate ~= nil and #raw > 0 and #raw <= 512
					local adoption: Vector3? = nil
					if usable and localScope then
						adoption = localPath(raw, position, destination, localScope)
						usable = adoption ~= nil and not closed and stamp == version
					end
					local positions: { Vector3 } = {}
					local coordinates: { Progress.Point } = {}
					if usable then
						for _, waypoint in raw do
							if
								not valid(waypoint.Position)
								or waypoint.Action ~= Enum.PathWaypointAction.Walk
							then
								usable = false
								break
							end
							table.insert(positions, waypoint.Position)
							table.insert(
								coordinates,
								{ x = waypoint.Position.X, z = waypoint.Position.Z }
							)
						end
					end
					if not usable or candidate == nil then
						if candidate then
							candidate:Destroy()
						end
						release()
						status, dirty, retryAt =
							"Unavailable", true, math.max(retryAt, os.clock() + 2)
						return
					end
					retire()
					path, points, flat, index, status =
						candidate, table.freeze(positions), coordinates, 1, "Ready"
					if adoption then
						index = Progress.advance(flat, index, adoption.X, adoption.Z)
						if Progress.deviation(flat, index, adoption.X, adoption.Z) > 3 then
							release()
							status, dirty, retryAt =
								"Unavailable", true, math.max(retryAt, os.clock() + 2)
							return
						end
					end
					refreshAt, dirty = now + 3, false
					blocked = candidate.Blocked:Connect(function(blockedIndex: number)
						if
							not closed
							and path == candidate
							and stamp == version
							and blockedIndex >= index
						then
							release()
						end
					end)
				end)
			end
			if #points > 0 then
				index = Progress.advance(flat, index, position.X, position.Z)
				return points[index],
					Progress.distance(flat, index, position.X, position.Z),
					"Ready"
			end
			return nil, nil, status
		end,
	}
end
return Route
