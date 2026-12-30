--!strict
local Players = game:GetService("Players")
local Profiles = require("./ProfileService")
local Profile = require("./Domain/Profile")
local Catalog = require("./Domain/WorkwearCatalog")
local Workwear = require("./Domain/Workwear")
local OwnerPrompt = require("./OwnerPrompt")
local World = require("./World")
local Model = require("./WorkwearModel")

type Locker = {
	home: World.Home,
	folder: Folder,
	panel: BasePart,
	prompt: ProximityPrompt?,
	signature: string?,
}
type Visual = { torso: BasePart, size: Vector3, model: Model }
type Entry = {
	locker: Locker?,
	character: Model?,
	visual: Visual?,
	characterChildAdded: RBXScriptConnection?,
	characterChildRemoved: RBXScriptConnection?,
	connections: { RBXScriptConnection },
}
local Service = {}

local function removeVisual(entry: Entry)
	if entry.visual then
		entry.visual.model:Destroy()
		entry.visual = nil
	end
end

local function removeLocker(entry: Entry)
	if entry.locker then
		entry.locker.folder:Destroy()
		entry.locker = nil
	end
end

local function renderOutfit(entry: Entry, character: Model?, item: Profile.Workwear?)
	local torso = if character
		then character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
		else nil
	if not item or not item.equipped or not character or not torso or not torso:IsA("BasePart") then
		removeVisual(entry)
		return
	end
	local previous = entry.visual
	if
		previous
		and previous.torso == torso
		and previous.size == torso.Size
		and previous.model.Parent == character
	then
		return
	end
	removeVisual(entry)
	entry.visual = { torso = torso, size = torso.Size, model = Model.attach(character, torso) }
end

local function createLocker(home: World.Home): Locker
	-- Flat wall-outside locker, left of the home door. No reserved passage,
	-- editable room space, or interaction collision is occupied.
	local folder = Instance.new("Folder")
	folder.Name = "WorkwearLocker"
	local panel = Instance.new("Part")
	panel.Name = "ApronLocker"
	panel.Size = Vector3.new(2.4, 3.2, 0.26)
	panel.Position = home.origin + Vector3.new(-5.4, 2.7, 12.69)
	panel.Color, panel.Material = Color3.fromRGB(32, 99, 91), Enum.Material.Metal
	panel.Anchored, panel.CanTouch, panel.CanCollide, panel.CanQuery = true, false, false, false
	panel.Parent = folder
	local handle = Instance.new("Part")
	handle.Name, handle.Size = "BrassHandle", Vector3.new(0.45, 0.08, 0.12)
	handle.Position = panel.Position + Vector3.new(0.62, 0, 0.18)
	handle.Color, handle.Material = Color3.fromRGB(234, 176, 86), Enum.Material.Metal
	handle.Anchored, handle.CanTouch, handle.CanCollide, handle.CanQuery = true, false, false, false
	handle.Parent = folder
	folder.Parent = home.model
	return { home = home, folder = folder, panel = panel }
end

local function lockerFor(entry: Entry, home: World.Home): Locker
	local previous = entry.locker
	if previous and previous.home == home and previous.folder.Parent == home.model then
		return previous
	end
	removeLocker(entry)
	local locker = createLocker(home)
	entry.locker = locker
	return locker
end

function Service.start(profiles: Profiles.API, salesEnabled: boolean)
	local entries: { [Player]: Entry } = {}

	local function changed(owner: Player)
		local entry, profile = entries[owner], profiles.read(owner)
		if not entry or not profile then
			return
		end
		local item = profile.workwear
		renderOutfit(entry, entry.character, item)
		local home = profiles.home(owner)
		if not profile.onboarding.completed or not home or (not salesEnabled and not item) then
			removeLocker(entry)
			return
		end
		local locker = lockerFor(entry, home)
		local action: string
		local caption: string
		local number = 0
		if item then
			action = if item.equipped then "workwearRemove" else "workwearWear"
			caption = "workwearLocker"
		elseif profile.wallet.dollars < Catalog.price then
			action, caption, number =
				"workwearBuy", "workwearNeed", Catalog.price - profile.wallet.dollars
		else
			action, caption, number = "workwearBuy", "workwearPrice", Catalog.price
		end
		local signature = action .. ":" .. caption .. ":" .. number
		if locker.signature == signature then
			return
		end
		if locker.prompt then
			locker.prompt:Destroy()
		end
		local near, prompt =
			OwnerPrompt.bind(profiles, owner, home, locker.folder, "WorkwearAction")
		local trigger: ProximityPrompt
		trigger = prompt(locker.panel, action, caption, false, function(hum)
			if action == "workwearBuy" and (not salesEnabled or caption == "workwearNeed") then
				return
			end
			profiles.change(owner, function(data)
				if action == "workwearBuy" then
					return Workwear.buy(data, os.time())
				end
				return Workwear.setEquipped(data, action == "workwearWear")
			end, function()
				return entries[owner] == entry
					and entry.locker == locker
					and trigger.Parent == locker.panel
					and near(locker.panel) == hum
			end)
		end, number)
		locker.prompt, locker.signature = trigger, signature
	end

	local function stopCharacter(entry: Entry)
		entry.character = nil
		if entry.characterChildAdded then
			entry.characterChildAdded:Disconnect()
			entry.characterChildAdded = nil
		end
		if entry.characterChildRemoved then
			entry.characterChildRemoved:Disconnect()
			entry.characterChildRemoved = nil
		end
		removeVisual(entry)
	end

	local function add(owner: Player)
		local entry: Entry = { connections = {} }
		entries[owner] = entry
		local function attachCharacter(character: Model)
			stopCharacter(entry)
			entry.character = character
			local function torsoChanged(child: Instance)
				if
					owner.Character == character
					and (child.Name == "UpperTorso" or child.Name == "Torso")
				then
					changed(owner)
				end
			end
			entry.characterChildAdded = character.ChildAdded:Connect(torsoChanged)
			entry.characterChildRemoved = character.ChildRemoved:Connect(torsoChanged)
			changed(owner)
		end
		entry.connections = {
			owner.CharacterAdded:Connect(attachCharacter),
			owner.CharacterRemoving:Connect(function(character)
				if entry.character == character then
					stopCharacter(entry)
				end
			end),
			owner.CharacterAppearanceLoaded:Connect(function(character)
				if entry.character == character and owner.Character == character then
					changed(owner)
				end
			end),
		}
		if owner.Character then
			attachCharacter(owner.Character)
		else
			changed(owner)
		end
	end

	profiles.changed:Connect(changed)
	Players.PlayerAdded:Connect(add)
	Players.PlayerRemoving:Connect(function(owner)
		local entry = entries[owner]
		if not entry then
			return
		end
		entries[owner] = nil
		for _, conn in entry.connections do
			conn:Disconnect()
		end
		stopCharacter(entry)
		removeLocker(entry)
	end)
	for _, owner in Players:GetPlayers() do
		add(owner)
	end
end

return table.freeze(Service)
