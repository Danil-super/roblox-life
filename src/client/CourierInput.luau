--!strict
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Input = {}
function Input.start(screen: ScreenGui)
	local player = Players.LocalPlayer
	local drive: RBXScriptConnection? = nil
	local seated: RBXScriptConnection? = nil
	local function stop()
		if drive then
			drive:Disconnect()
			drive = nil
		end
	end
	local function track(char: Model)
		stop()
		if seated then
			seated:Disconnect()
			seated = nil
		end
		local hum = char:WaitForChild("Humanoid", 10)
		if not hum or not hum:IsA("Humanoid") or char ~= player.Character or not screen.Parent then
			return
		end
		local function refresh()
			stop()
			local seat = hum.SeatPart
			if
				not seat
				or not seat:IsA("VehicleSeat")
				or seat:GetAttribute("CourierOwner") ~= player.UserId
			then
				return
			end
			local remote = seat:FindFirstChild("RideInput")
			if not remote or not remote:IsA("RemoteEvent") then
				return
			end
			local elapsed = 0.1
			drive = RunService.Heartbeat:Connect(function(dt)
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
		seated = hum:GetPropertyChangedSignal("SeatPart"):Connect(refresh)
		refresh()
	end
	local added = player.CharacterAdded:Connect(track)
	local removing = player.CharacterRemoving:Connect(function()
		stop()
		if seated then
			seated:Disconnect()
			seated = nil
		end
	end)
	screen.Destroying:Once(function()
		stop()
		added:Disconnect()
		removing:Disconnect()
		if seated then
			seated:Disconnect()
		end
	end)
	if player.Character then
		task.spawn(track, player.Character)
	end
end
return Input
