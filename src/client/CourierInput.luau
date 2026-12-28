--!strict
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Input = {}
function Input.start(screen: ScreenGui)
	local player = Players.LocalPlayer
	local drive: RBXScriptConnection? = nil
	local seated: RBXScriptConnection? = nil
	local seatSignals: { RBXScriptConnection } = {}
	local seatVersion = 0

	local function stopSending()
		if drive then
			drive:Disconnect()
			drive = nil
		end
	end

	local function stopWatchingSeat()
		seatVersion += 1
		stopSending()
		for _, signal in seatSignals do
			signal:Disconnect()
		end
		table.clear(seatSignals)
	end

	local function untrack()
		stopWatchingSeat()
		if seated then
			seated:Disconnect()
			seated = nil
		end
	end

	local function track(char: Model)
		untrack()
		local hum = char:WaitForChild("Humanoid", 10)
		if not hum or not hum:IsA("Humanoid") or char ~= player.Character or not screen.Parent then
			return
		end
		local function refresh()
			stopWatchingSeat()
			local seat = hum.SeatPart
			if not seat or not seat:IsA("VehicleSeat") then
				return
			end
			local version = seatVersion
			local attached: RemoteEvent? = nil
			local function refreshInput()
				if version ~= seatVersion or char ~= player.Character or hum.SeatPart ~= seat then
					return
				end
				local child = if seat:GetAttribute("CourierOwner") == player.UserId
					then seat:FindFirstChild("RideInput")
					else nil
				local remote = if child and child:IsA("RemoteEvent") then child else nil
				if attached == remote then
					return
				end
				stopSending()
				attached = remote
				if not remote then
					return
				end
				local elapsed = 0.1
				drive = RunService.Heartbeat:Connect(function(dt)
					if version ~= seatVersion or attached ~= remote then
						return
					end
					elapsed += dt
					if elapsed < 0.1 then
						return
					end
					elapsed = 0
					local active = screen.Enabled and screen:GetAttribute("ModalOpen") ~= true
					remote:FireServer(
						if active then seat.ThrottleFloat else 0,
						if active then seat.SteerFloat else 0
					)
				end)
			end
			local function inputChanged(child: Instance)
				if child.Name == "RideInput" then
					refreshInput()
				end
			end
			-- SeatPart can be replicated before the vehicle's owner or input event.
			table.insert(
				seatSignals,
				seat:GetAttributeChangedSignal("CourierOwner"):Connect(refreshInput)
			)
			table.insert(seatSignals, seat.ChildAdded:Connect(inputChanged))
			table.insert(seatSignals, seat.ChildRemoved:Connect(inputChanged))
			refreshInput()
		end
		seated = hum:GetPropertyChangedSignal("SeatPart"):Connect(refresh)
		refresh()
	end
	local added = player.CharacterAdded:Connect(track)
	local removing = player.CharacterRemoving:Connect(untrack)
	screen.Destroying:Once(function()
		untrack()
		added:Disconnect()
		removing:Disconnect()
	end)
	if player.Character then
		task.spawn(track, player.Character)
	end
end
return Input
