--!strict
local Profile = require("./Profile")
local Catalog = require("./WorkwearCatalog")
local Workwear = {}

function Workwear.buy(profile: Profile.Profile, at: number): boolean
	if
		not profile.onboarding.completed
		or profile.workwear ~= nil
		or profile.wallet.dollars < Catalog.price
		or not Profile.integer(at, 1, 9007199254740991)
	then
		return false
	end
	-- This one-SKU ownership record is also the durable purchase proof.
	-- A retry cannot debit again, even after the bounded receipts list rolls over.
	profile.wallet.dollars -= Catalog.price
	profile.workwear = {
		catalogId = Catalog.id,
		paidDollars = Catalog.price,
		acquiredAt = at,
		equipped = false,
	}
	profile.schemaVersion = math.max(profile.schemaVersion, Profile.WORKWEAR_SCHEMA_VERSION)
	return true
end

function Workwear.setEquipped(profile: Profile.Profile, equipped: boolean): boolean
	local item = profile.workwear
	if not item or not profile.onboarding.completed or item.equipped == equipped then
		return false
	end
	item.equipped = equipped
	return true
end

return table.freeze(Workwear)
