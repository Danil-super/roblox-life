--!strict
local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")
local Store = require("./Domain/ProfileStore")
local Policy = require("./Domain/StoragePolicy")
local ServerStorage = game:GetService("ServerStorage")

local Storage = {}
-- These server-only settings are overridden only in an explicit QA build.
local settings = ServerStorage:WaitForChild("DevelopmentSettings")
local enabled = settings:WaitForChild("StudioDataStoreTest")
local universe = settings:WaitForChild("TestUniverseId")
local place = settings:WaitForChild("TestPlaceId")
local run = settings:FindFirstChild("TestRunId")
assert(
	enabled:IsA("BoolValue") and universe:IsA("IntValue") and place:IsA("IntValue"),
	"Invalid development settings"
)
assert(run == nil or run:IsA("StringValue"), "Invalid cloud run setting")
local config: Policy.Config = {
	enabled = enabled.Value,
	universeId = universe.Value,
	placeId = place.Value,
	runId = if run then run.Value else nil,
}
local plan = Policy.select(RunService:IsStudio(), game.GameId, game.PlaceId, config)
Storage.preview = plan.preview
Storage.name = plan.name
Storage.scope = plan.scope
Storage.blocked = plan.blocked

local function adapter(name: string, playerRecords: boolean): Store.Adapter
	local blocked = Storage.blocked
	if blocked then
		return {
			update = function(_key: string, _transform: (unknown) -> unknown): (boolean, unknown)
				return false, blocked
			end,
		}
	end
	if Storage.preview then
		local records: { [string]: unknown } = {}
		return {
			update = function(key: string, transform: (unknown) -> unknown): (boolean, unknown)
				local result = transform(records[key])
				if result ~= nil then
					records[key] = result
				end
				return true, result
			end,
		}
	end
	local store: GlobalDataStore? = nil
	return {
		update = function(key: string, transform: (unknown) -> unknown): (boolean, unknown)
			local ok, result = pcall(function(): unknown
				local active = store or DataStoreService:GetDataStore(name, Storage.scope)
				store = active
				return active:UpdateAsync(
					key,
					function(current: unknown, info: DataStoreKeyInfo?): ...unknown
						local nextValue = transform(current)
						if nextValue == nil or not playerRecords then
							return nextValue
						end
						local owner = tonumber(string.sub(key, 8))
						assert(owner ~= nil, "Expected player:<UserId> key")
						return nextValue, { owner }, if info ~= nil then info:GetMetadata() else {}
					end
				)
			end)
			return ok, result
		end,
	}
end

function Storage.create(): Store.Adapter
	return adapter(Storage.name, true)
end

function Storage.giftJournal(): Store.Adapter
	return adapter(Storage.name .. "_Gifts", false)
end

function Storage.teamJournal(): Store.Adapter
	return adapter(Storage.name .. "_Teams", false)
end

return Storage
