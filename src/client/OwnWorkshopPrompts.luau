--!strict
-- Explicit closed harness only. Do not start from client Main.
local RS = game:GetService("ReplicatedStorage")
local Strings = require(RS.Shared.Strings)
local Observation = require(script.Parent.OwnWorkshopObservation)
local Controller = {}
local active = setmetatable({} :: { [ScreenGui]: boolean }, { __mode = "k" })
export type API = {
	read: () -> Observation.Snapshot,
	snapshot: () -> Observation.Snapshot,
	render: () -> (),
	stop: () -> (),
}
function Controller.start(screen: ScreenGui, language: () -> string, enabled: boolean): API?
	if enabled ~= true or active[screen] then
		return nil
	end
	active[screen] = true
	local player = game:GetService("Players").LocalPlayer
	local service = game:GetService("ProximityPromptService")
	local run = game:GetService("RunService")
	local tracked: { [ProximityPrompt]: { branch: Instance, listeners: { RBXScriptConnection } } } =
		{}
	local connections: { RBXScriptConnection } = {}
	local stopped, busy = false, false
	local overflow = false
	local function living(): boolean
		return not stopped
	end
	local function liveTracker(): boolean
		return living() and not overflow
	end
	local function read(): Observation.Snapshot
		if not liveTracker() then
			return {
				player = player,
				screen = screen,
				observedAt = os.clock(),
				active = liveTracker,
				districtActive = living,
				live = if stopped then nil else Observation.live(player),
				entry = nil,
				exit = nil,
				interior = false,
				entrySafe = false,
				exitSafe = false,
				entryNear = false,
				exitNear = false,
				ready = false,
			}
		end
		local s = Observation.read(player, screen)
		s.active = liveTracker
		s.districtActive = living
		return s
	end
	local latest: Observation.Snapshot? = nil

	local function hide(prompt: ProximityPrompt)
		if prompt.Enabled then
			prompt.Enabled = false
		end
	end
	local function forget(prompt: ProximityPrompt)
		local list = tracked[prompt]
		if list then
			tracked[prompt] = nil
			for _, connection in list.listeners do
				connection:Disconnect()
			end
			hide(prompt)
		end
	end
	local refresh: () -> ()
	local function bind(prompt: ProximityPrompt, branch: Instance)
		if tracked[prompt] then
			if tracked[prompt].branch == branch then
				return
			end
			forget(prompt)
		end
		local list = {
			prompt:GetPropertyChangedSignal("Enabled"):Connect(function()
				if not busy then
					refresh()
				end
			end),
			prompt:GetAttributeChangedSignal("AccessStamp"):Connect(function()
				refresh()
			end),
			branch:GetAttributeChangedSignal("AccessStamp"):Connect(function()
				refresh()
			end),
			prompt.AncestryChanged:Connect(function()
				refresh()
			end),
		}
		tracked[prompt] = { branch = branch, listeners = list }
	end
	refresh = function()
		if stopped or busy then
			return
		end
		busy = true
		local found, crowded = Observation.discover()
		overflow = crowded
		local seen: { [ProximityPrompt]: boolean } = {}
		for _, prompt in found do
			local branch = Observation.branch(prompt)
			if branch then
				seen[prompt] = true
			end
		end
		for prompt in tracked do
			if not seen[prompt] then
				forget(prompt)
			end
		end
		for _, prompt in found do
			local branch = Observation.branch(prompt)
			if branch then
				bind(prompt, branch)
			end
		end
		local s = read()
		latest = s
		local safeScreen = not overflow
			and screen.Enabled
			and screen:GetAttribute("ModalOpen") ~= true
		for prompt in tracked do
			local enter = s.entry ~= nil and prompt == s.entry.prompt and s.entryNear
			local exit = s.exit ~= nil and prompt == s.exit.prompt and s.exitNear
			local desired = safeScreen and (enter or exit)
			if prompt.Enabled ~= desired then
				prompt.Enabled = desired
			end
			if desired then
				prompt.ActionText = Strings.text(
					language(),
					if enter then "ownWorkshopEnter" else "ownWorkshopExit"
				)
				prompt.ObjectText = Strings.text(language(), "ownWorkshopDoor")
			end
		end
		busy = false
	end
	local elapsed = 0
	table.insert(
		connections,
		run.Heartbeat:Connect(function(dt)
			elapsed += dt
			if elapsed >= 0.1 then
				elapsed = 0
				refresh()
			end
		end)
	)
	for _, attr in { "ModalOpen", "VisitingOwnerId", "Building" } do
		table.insert(connections, screen:GetAttributeChangedSignal(attr):Connect(refresh))
	end
	for _, attr in { "ProfileStatus", "HomePosition", "OnboardingStep" } do
		table.insert(connections, player:GetAttributeChangedSignal(attr):Connect(refresh))
	end
	table.insert(connections, screen:GetPropertyChangedSignal("Enabled"):Connect(refresh))
	table.insert(connections, player.CharacterAdded:Connect(refresh))
	table.insert(
		connections,
		service.PromptShown:Connect(function(prompt)
			if not Observation.branch(prompt) then
				return
			end
			-- Never show unresolved stock R3a prompts; this callback is not
			-- an authority signal and never changes other prompt families.
			refresh()
			if not tracked[prompt] then
				hide(prompt)
			end
		end)
	)
	local function stop()
		if stopped then
			return
		end
		stopped = true
		latest = nil
		active[screen] = nil
		for _, c in connections do
			c:Disconnect()
		end
		for prompt in tracked do
			forget(prompt)
		end
	end
	table.insert(connections, screen.Destroying:Connect(stop))
	refresh()
	return {
		read = read,
		snapshot = function()
			return if liveTracker() and latest then latest else read()
		end,
		render = refresh,
		stop = stop,
	}
end
return Controller
