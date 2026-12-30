--!strict
-- Read-only previous ownership proof for the exact v29 workshop format.
-- No price, sale, profile mutation, scene or access to another person's data.
local Profile = require("./Profile")
local Economy = require("./Economy")
local Config = require("./EconomyConfig")
local Furniture = require("./Furniture")
local Workshop = require("./OwnWorkshopCodec")
local Held = {}
local MAX = 9007199254740991

type Receipt = {
	operationId: string,
	kind: "Purchase",
	subjectId: string,
	dollarsDelta: number,
	xpDelta: number,
	itemInstanceId: string,
	at: number,
}
export type Proof = {
	requestId: string,
	ownerUserId: number,
	location: "Workshop",
	profileRevision: number,
	workshopRevision: number,
	modelVersion: number,
	receipt: Receipt,
}
type Match = {
	receipt: Receipt,
	modelVersion: number,
	profileRevision: number,
	workshopRevision: number,
	held: boolean,
}

-- The caller obtains p exclusively from ProfileService.read for this actor.
-- The old profile-version paths intentionally have no new header or proof.
function Held.profileRevision(p: Profile.Profile, owner: number): number?
	local workshop = p.ownWorkshop
	if
		p.schemaVersion ~= Profile.OWN_WORKSHOP_SCHEMA_VERSION
		or not Profile.integer(owner, 1, MAX)
		or p.userId ~= owner
		or not p.onboarding.completed
		or not workshop
		or workshop.deed.ownerUserId ~= owner
		or workshop.deed.operationId ~= Workshop.operationId(owner)
		or not Profile.integer(workshop.revision, 0, MAX)
		or not Profile.integer(p.revision, 0, MAX)
	then
		return nil
	end
	return p.revision
end

local function find(
	p: Profile.Profile,
	owner: number,
	requestId: string,
	catalogId: string
): (Match?, string?)
	if p.schemaVersion ~= Profile.OWN_WORKSHOP_SCHEMA_VERSION then
		return nil, nil
	end
	local revision = Held.profileRevision(p, owner)
	local workshop = p.ownWorkshop
	if revision == nil or not workshop then
		return nil, "Unavailable"
	end
	if
		not Profile.identifier(requestId)
		or #requestId > 80
		or not Profile.identifier(catalogId)
	then
		return nil, nil -- Preserve the existing new/invalid request guard order.
	end
	local operation = "purchase:" .. requestId
	local id: string? = nil
	local item: Profile.Item? = nil
	for ownedId, owned in p.inventory do
		if owned.purchaseOperationId == operation then
			if item ~= nil then
				return nil, "Unavailable" -- A coherent decoded profile has unique acquisition IDs.
			end
			id, item = ownedId, owned
		end
	end
	if not item or not id or item.catalogItemId ~= catalogId then
		return nil, nil -- Existing normal guard/OperationConflict remain unchanged.
	end
	local foundId = id :: string
	if
		not Profile.identifier(foundId)
		or not Profile.integer(item.modelVersion, 1, 1000000)
		or not Profile.integer(item.paidDollars, 0, Config.maxDollars)
		or not Profile.integer(item.acquiredAt, 0, MAX)
	then
		return nil, "Unavailable"
	end
	local placed = workshop.placements[foundId]
	if placed then
		local lease = p.housing.lease
		if
			item.doorFitted == true
			or placed.workshopTemplateVersion ~= workshop.deed.templateVersion
			or p.housing.placements[foundId] ~= nil
			or (lease ~= nil and lease.archive.placements[foundId] ~= nil)
		then
			return nil, "Unavailable"
		end
	elseif not Furniture.homeEligible(p, foundId) then
		return nil, "Unavailable"
	end
	local canonical = Economy.ownedPurchaseReceipt(foundId, item)
	if canonical.kind ~= "Purchase" or canonical.itemInstanceId ~= foundId then
		return nil, "Unavailable"
	end
	return {
		-- Narrow the existing canonical receipt to the exact wire kind/id
		-- without re-deriving any of its historical economic fields.
		receipt = {
			kind = "Purchase",
			itemInstanceId = foundId,
			operationId = canonical.operationId,
			subjectId = canonical.subjectId,
			dollarsDelta = canonical.dollarsDelta,
			xpDelta = canonical.xpDelta,
			at = canonical.at,
		},
		modelVersion = item.modelVersion,
		profileRevision = revision,
		workshopRevision = workshop.revision,
		held = placed ~= nil,
	},
		nil
end

local function proof(match: Match, owner: number, requestId: string): Proof
	return {
		requestId = requestId,
		ownerUserId = owner,
		location = "Workshop",
		profileRevision = match.profileRevision,
		workshopRevision = match.workshopRevision,
		modelVersion = match.modelVersion,
		receipt = match.receipt,
	}
end

-- Positive status intent only for an existing exact workshop-held purchase.
-- No price or current catalog lookup; zero historical amount/time is preserved.
function Held.intent(
	p: Profile.Profile,
	owner: number,
	requestId: string,
	catalogId: string
): (Proof?, string?)
	local match, why = find(p, owner, requestId, catalogId)
	if match and match.held then
		return proof(match, owner, requestId), nil
	end
	return nil, why
end

-- Reconstruct from the SAME fresh confirmed profile used for the snapshot.
-- Never use the earlier intent as proof and never fall back to a writer.
-- A genuinely home-eligible identical item can use the existing home proof.
function Held.recheck(p: Profile.Profile, owner: number, expected: Proof): (Proof?, boolean)
	if expected.ownerUserId ~= owner or expected.location ~= "Workshop" then
		return nil, false
	end
	local match = find(p, owner, expected.requestId, expected.receipt.subjectId)
	if not match then
		return nil, false
	end
	local old, current = expected.receipt, match.receipt
	if
		match.profileRevision < expected.profileRevision
		or match.workshopRevision < expected.workshopRevision
		or match.modelVersion ~= expected.modelVersion
		or current.operationId ~= old.operationId
		or current.kind ~= old.kind
		or current.subjectId ~= old.subjectId
		or current.itemInstanceId ~= old.itemInstanceId
		or current.dollarsDelta ~= old.dollarsDelta
		or current.xpDelta ~= old.xpDelta
		or current.at ~= old.at
	then
		return nil, false
	end
	return if match.held then proof(match, owner, expected.requestId) else nil, not match.held
end

return table.freeze(Held)
