--!strict
-- A pure, unbound policy. It neither owns a catalogue quote nor writes a profile.
local Profile = require("./Profile")
local Config = require("./EconomyConfig")
local Codec = require("./OwnWorkshopCodec")
local Policy = {}
local MAX = 9007199254740991
type Data = { [string]: unknown }
export type Quote = Codec.Quote
export type Deed = Codec.Deed
export type AcquisitionContext = {
	qualified: boolean?,
	now: unknown,
	currentQuote: unknown,
	existingDeed: unknown,
	historicalQuote: unknown,
}
export type Acquisition =
	{ kind: "Eligible", proposal: Deed }
	| { kind: "Replay", proof: Deed }
	| { kind: "AlreadyOwned", proof: Deed }
	| { kind: "Rejected", reason: string }
export type PlacementContext = {
	deed: unknown,
	historicalQuote: unknown,
	placementIds: unknown,
	capacity: unknown,
}
export type PlacementResult = { allowed: boolean, alreadyPlaced: boolean?, reason: string? }

Policy.operationId = Codec.operationId
Policy.quote = Codec.quote
Policy.deed = Codec.deed

local function rejected(reason: string): Acquisition
	return { kind = "Rejected", reason = reason }
end

-- actorUserId, qualification, quotes and time are supplied by the future trusted
-- adapter, not taken from a request table. Eligible is a proposal, NOT a purchase.
function Policy.acquisition(
	profile: Profile.Profile,
	actorUserId: unknown,
	rawRequest: unknown,
	context: AcquisitionContext
): Acquisition
	local operation = Policy.operationId(profile.userId)
	if not operation or actorUserId ~= profile.userId then
		return rejected("NotOwner")
	end
	local request = Codec.fields(rawRequest, {
		requestId = true,
		quoteId = true,
		catalogId = true,
		expectedDollars = true,
	})
	if
		not request
		or not Codec.requestIdValid(request.requestId)
		or not Profile.identifier(request.quoteId)
		or not Profile.identifier(request.catalogId)
		or not Profile.integer(request.expectedDollars, 1, Config.maxDollars)
	then
		return rejected("InvalidRequest")
	end
	if context.existingDeed ~= nil then
		local existing = Policy.deed(context.existingDeed, profile.userId, context.historicalQuote)
		if not existing then
			return rejected("InvalidOwnership")
		end
		if existing.requestId ~= request.requestId then
			return { kind = "AlreadyOwned", proof = existing }
		end
		if
			request.quoteId ~= existing.quoteId
			or request.catalogId ~= existing.catalogId
			or request.expectedDollars ~= existing.paidDollars
		then
			return rejected("OperationConflict")
		end
		return { kind = "Replay", proof = existing }
	end

	local terms = Policy.quote(context.currentQuote)
	if not terms then
		return rejected("Unavailable")
	end
	if
		request.quoteId ~= terms.quoteId
		or request.catalogId ~= terms.catalogId
		or request.expectedDollars ~= terms.dollars
	then
		return rejected("StaleQuote")
	end
	if
		profile.onboarding.completed ~= true
		or profile.onboarding.step ~= "DONE"
		or context.qualified ~= true
	then
		return rejected("NotQualified")
	end
	if
		not Profile.integer(context.now, 1, MAX)
		or not Profile.integer(profile.wallet.dollars, 0, Config.maxDollars)
		or not Profile.integer(profile.revision, 0, MAX - 1)
	then
		return rejected("InvalidProfileState")
	end
	if profile.wallet.dollars < terms.dollars then
		return rejected("InsufficientFunds")
	end
	local proposal: Deed = {
		ownerUserId = profile.userId,
		operationId = operation,
		requestId = request.requestId :: string,
		quoteId = terms.quoteId,
		catalogId = terms.catalogId,
		templateId = terms.templateId,
		templateVersion = terms.templateVersion,
		paidDollars = terms.dollars,
		acquiredAt = context.now :: number,
	}
	return { kind = "Eligible", proposal = Codec.immutable(proposal) }
end

-- Initial safe decor whitelist, not a workshop SKU or a new price catalogue.
local decor: { [string]: boolean } = {
	["floor-plant-v1"] = true,
	["floor-plant-coral-v1"] = true,
	["floor-plant-lagoon-v1"] = true,
	["side-table-v1"] = true,
	["bookcase-v1"] = true,
}
table.freeze(decor)
function Policy.allowedDecoration(item: Profile.Item): boolean
	local spec = Config.catalog[item.catalogItemId]
	return decor[item.catalogItemId] == true
		and spec ~= nil
		and spec.modelVersion == item.modelVersion
end

local function inHousing(profile: Profile.Profile, id: string): boolean
	local lease = profile.housing.lease
	return profile.housing.placements[id] ~= nil
		or (lease ~= nil and lease.archive.placements[id] ~= nil)
end

local function placementSet(
	profile: Profile.Profile,
	raw: unknown
): ({ [string]: boolean }?, number)
	if type(raw) ~= "table" or getmetatable(raw :: any) ~= nil then
		return nil, 0
	end
	local ids: { [string]: boolean } = {}
	local count = 0
	for key, value in next, raw :: Data do
		count += 1
		if count > Config.maxItems or not Profile.identifier(key) or value ~= true then
			return nil, 0
		end
		local item = profile.inventory[key]
		if not item or not Policy.allowedDecoration(item) or inHousing(profile, key) then
			return nil, 0
		end
		ids[key] = true
	end
	return ids, count
end

local function cannotPlace(reason: string): PlacementResult
	return { allowed = false, reason = reason }
end

-- Only a cross-context eligibility decision. A future caller must still check
-- actual geometry/revision and authorization before any placement mutation.
-- Housing and HousingArchive are alternate layouts; they may refer to the same
-- owned item. Workshop is simultaneous and must be disjoint from both.
function Policy.placement(
	profile: Profile.Profile,
	actorUserId: unknown,
	itemId: unknown,
	target: unknown,
	context: PlacementContext
): PlacementResult
	if not Policy.operationId(profile.userId) or actorUserId ~= profile.userId then
		return cannotPlace("NotOwner")
	end
	if target ~= "Workshop" and target ~= "Housing" and target ~= "HousingArchive" then
		return cannotPlace("UnknownContext")
	end
	if not Profile.identifier(itemId) then
		return cannotPlace("NotOwned")
	end
	local id = itemId :: string
	local item = profile.inventory[id]
	if not item then
		return cannotPlace("NotOwned")
	end

	if context.deed == nil then
		if context.placementIds ~= nil then
			return cannotPlace("InvalidPlacements")
		end
		if target == "Workshop" then
			return cannotPlace("WorkshopNotOwned")
		end
		-- An ordinary home does not depend on workshop quotes, capacity or unlocks.
		return { allowed = true }
	end
	if not Policy.deed(context.deed, profile.userId, context.historicalQuote) then
		return cannotPlace("InvalidOwnership")
	end
	local placed, count = placementSet(profile, context.placementIds)
	if not placed then
		return cannotPlace("InvalidPlacements")
	end
	if target ~= "Workshop" then
		if placed[id] then
			return cannotPlace("InWorkshop")
		end
		return { allowed = true }
	end
	if not Policy.allowedDecoration(item) then
		return cannotPlace("UnsupportedDecoration")
	end
	if inHousing(profile, id) then
		return cannotPlace("InHousing")
	end
	if not Profile.integer(context.capacity, 1, Config.maxItems) then
		return cannotPlace("CapacityUnavailable")
	end
	-- Moving an already placed ID does not occupy another slot. A lower future
	-- capacity must not make existing property disappear.
	if not placed[id] and count >= (context.capacity :: number) then
		return cannotPlace("Capacity")
	end
	return { allowed = true, alreadyPlaced = placed[id] == true }
end

return table.freeze(Policy)
