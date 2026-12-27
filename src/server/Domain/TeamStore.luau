--!strict
local ProfileStore = require("./ProfileStore")
local Team = require("./TeamProject")
local Store = {}

function Store.update(
	adapter: ProfileStore.Adapter,
	id: string,
	mutate: (Team.Project?) -> Team.Project?
): (Team.Project?, boolean)
	if not Team.key(id) then
		return nil, false
	end
	local seen: Team.Project? = nil
	local valid = true
	local ran, ok, saved = pcall(adapter.update, "team:" .. id, function(raw: unknown): unknown
		seen = Team.decode(raw)
		valid = raw == nil or seen ~= nil
		if not valid then
			return nil
		end
		local candidate = mutate(Team.decode(raw))
		if candidate then
			local checked = Team.decode(candidate)
			valid = checked ~= nil
			return checked
		end
		return nil
	end)
	if not ran or not ok or not valid then
		return nil, false
	end
	if saved ~= nil then
		local result = Team.decode(saved)
		return result, result ~= nil
	end
	return seen, true
end

return table.freeze(Store)
