--!strict
export type Mode = "Private" | "Friends" | "InviteOnly" | "Public"
local Access = {}
Access.capacity = 3

function Access.decode(value: unknown): Mode?
	if value == "Private" or value == "Friends" or value == "InviteOnly" or value == "Public" then
		return value :: Mode
	end
	return nil
end

function Access.allows(mode: Mode, friend: boolean, invited: boolean, guests: number): boolean
	return guests < Access.capacity
		and (
			mode == "Public"
			or (mode == "Friends" and friend)
			or (mode == "InviteOnly" and invited)
		)
end

return table.freeze(Access)
