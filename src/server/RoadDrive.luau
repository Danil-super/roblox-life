--!strict
local RunService = game:GetService("RunService")
local VanMotion = require("./Domain/VanMotion")
local Drive = {}
function Drive.bind(
	owner: Player,
	seat: VehicleSeat,
	base: Vector3,
	minX: number,
	maxX: number,
	speed: number,
	canDrive: () -> boolean,
	moved: ((number) -> ())?,
	seatingChanged: (() -> ())?
)
	seat:SetAttribute("CourierOwner", owner.UserId)
	-- VehicleSeat.Occupant itself is not replicated. Publish only a
	-- presentation hint for the optional personal transport quote.
	seat:SetAttribute("OfferSeatUnoccupied", seat.Occupant == nil)
	local input = Instance.new("RemoteEvent")
	input.Name, input.Parent = "RideInput", seat
	local throttle, steer, lastInput = 0, 0, -math.huge
	local isVan = seat:GetAttribute("RoadVan") == true
	local ride: RBXScriptConnection? = nil
	local function allowed(): boolean
		local hum = seat.Occupant
		return hum ~= nil and hum.Health > 0 and hum.Parent == owner.Character and canDrive()
	end
	input.OnServerEvent:Connect(function(actor, forward, turn)
		if actor ~= owner or not allowed() or os.clock() - lastInput < 0.045 then
			return
		end
		if
			typeof(forward) ~= "number"
			or typeof(turn) ~= "number"
			or not (math.abs(forward) <= 1 and math.abs(turn) <= 1)
		then
			return
		end
		throttle, steer, lastInput = forward, turn, os.clock()
	end)
	local function stop()
		if ride then
			ride:Disconnect()
			ride = nil
		end
		throttle, steer = 0, 0
	end
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		seat:SetAttribute("OfferSeatUnoccupied", seat.Occupant == nil)
		stop()
		if allowed() then
			local forward = seat.CFrame.LookVector
			local angle = math.atan2(-forward.X, -forward.Z)
			local elapsed = 0
			local velocity = 0
			ride = RunService.Heartbeat:Connect(function(dt)
				elapsed += dt
				if elapsed < 0.04 then
					return
				end
				local step = math.min(elapsed, 0.1)
				elapsed = 0
				if
					not allowed()
					or owner:GetAttribute("ProfileStatus") ~= "Ready"
					or os.clock() - lastInput > 0.5
				then
					velocity = 0
					return
				end
				local distance, rotation
				if isVan then
					velocity, distance, rotation =
						VanMotion.step(velocity, throttle, steer, speed, step)
				elseif throttle ~= 0 then
					distance, rotation = speed * throttle * step, steer * throttle * 2.2 * step
				else
					return
				end
				if distance == 0 then
					return
				end
				angle -= rotation
				local direction = CFrame.Angles(0, angle, 0)
				local pos = seat.Position - base + direction.LookVector * distance
				pos = Vector3.new(math.clamp(pos.X, minX, maxX), 2.02, math.clamp(pos.Z, 33, 43))
				local previous = seat.Position
				seat.CFrame = CFrame.new(base + pos) * direction
				if moved then
					moved((seat.Position - previous).Magnitude)
				end
			end)
		elseif seat.Occupant then
			seat.Occupant.Sit = false
		end
		if seatingChanged then
			seatingChanged()
		end
	end)
	seat.Destroying:Once(stop)
end
return Drive
