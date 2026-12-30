--!strict
local Types = require("./HomeTypes")
export type Pending = { requestId: string, catalogId: string, retryAt: number }
export type Outcome = "Idle" | "Pending" | "Confirmed" | "ConfirmedWorkshop" | "Rejected"
local Flow = {}
local TIMEOUT = 8
local rejections: { [string]: boolean } = {
	GoShop = true,
	InvalidRequest = true,
	OperationConflict = true,
	UnknownProduct = true,
	InventoryConflict = true,
	LimitReached = true,
	InsufficientFunds = true,
}
function Flow.canRetry(pending: Pending, now: number): boolean
	return now >= pending.retryAt
end
function Flow.request(
	pending: Pending?,
	catalogId: string,
	requestId: string,
	now: number
): (Pending, boolean)
	if pending and (pending.catalogId ~= catalogId or not Flow.canRetry(pending, now)) then
		return pending, false
	end
	return {
		requestId = if pending then pending.requestId else requestId,
		catalogId = catalogId,
		retryAt = now + TIMEOUT,
	},
		true
end
function Flow.observe(
	pending: Pending?,
	items: { Types.Owned },
	ack: string?,
	reason: string?
): (Pending?, Outcome, string?)
	if pending == nil then
		return nil, "Idle", nil
	end
	for _, owned in items do
		if
			owned.purchaseOperationId == "purchase:" .. pending.requestId
			and owned.catalogId == pending.catalogId
		then
			return nil, "Confirmed", owned.id
		end
	end
	-- A sync/editor error cannot decide the outcome of an in-flight payment.
	if ack == pending.requestId and reason ~= nil and rejections[reason] then
		return nil, "Rejected", nil
	end
	return pending, "Pending", nil
end
local MAX = 9007199254740991
-- Historical wire envelope matches the existing server profile numeric bounds,
-- not the current catalogue price of any particular product.
local MAX_DOLLARS = 1000000000
local MAX_ITEMS = 256
type Data = { [string]: unknown }

local function integer(value: unknown, minimum: number, maximum: number): boolean
	return type(value) == "number"
		and value == value
		and value >= minimum
		and value <= maximum
		and value % 1 == 0
end

local function identifier(value: unknown): boolean
	return type(value) == "string"
		and #value > 0
		and #value <= 96
		and string.match(value, "^[%w_:%-]+$") ~= nil
end

local function fields(raw: unknown, allowed: { [string]: boolean }): Data?
	if type(raw) ~= "table" or getmetatable(raw :: any) ~= nil then
		return nil
	end
	local data: Data = {}
	for name, value in next, raw :: Data do
		if type(name) ~= "string" or allowed[name] ~= true then
			return nil
		end
		data[name] = value
	end
	return data
end

local function finitePose(n: unknown): boolean
	return type(n) == "number" and n == n and math.abs(n) <= 10000
end

-- This is deliberately limited to version-aware responses. The established
-- legacy observer above retains its original behavior and shape.
local function visibleCoherent(raw: unknown): boolean
	if type(raw) ~= "table" or getmetatable(raw :: any) ~= nil then
		return false
	end
	local ids, operations = {}, {}
	local count = 0
	for key, rawItem in next, raw :: { [unknown]: unknown } do
		count += 1
		if not integer(key, 1, MAX_ITEMS) or count > MAX_ITEMS then
			return false
		end
		local item = fields(
			rawItem,
			{ id = true, catalogId = true, purchaseOperationId = true, placed = true }
		)
		if
			not item
			or not identifier(item.id)
			or not identifier(item.catalogId)
			or not identifier(item.purchaseOperationId)
			or ids[item.id :: string]
			or operations[item.purchaseOperationId :: string]
		then
			return false
		end
		if item.placed ~= nil then
			local pose = fields(item.placed, { x = true, z = true, rotationY = true })
			if
				not pose
				or not finitePose(pose.x)
				or not finitePose(pose.z)
				or not finitePose(pose.rotationY)
			then
				return false
			end
		end
		ids[item.id :: string] = true
		operations[item.purchaseOperationId :: string] = true
	end
	for index = 1, count do
		if (raw :: { [unknown]: unknown })[index] == nil then
			return false
		end
	end
	return true
end

local function validProof(
	raw: unknown,
	s: Types.Snapshot,
	owner: number,
	revision: number
): Types.HeldPurchaseProof?
	local p = fields(raw, {
		requestId = true,
		ownerUserId = true,
		location = true,
		profileRevision = true,
		workshopRevision = true,
		modelVersion = true,
		receipt = true,
	})
	if
		not p
		or not integer(owner, 1, MAX)
		or p.ownerUserId ~= owner
		or p.location ~= "Workshop"
		or p.profileRevision ~= revision
		or not integer(p.workshopRevision, 0, MAX)
		or not integer(p.modelVersion, 1, 1000000)
		or not identifier(p.requestId)
		or #(p.requestId :: string) > 80
		or s.ack ~= p.requestId
		or s.error ~= nil
	then
		return nil
	end
	local receipt = fields(p.receipt, {
		operationId = true,
		kind = true,
		subjectId = true,
		dollarsDelta = true,
		xpDelta = true,
		itemInstanceId = true,
		at = true,
	})
	if
		not receipt
		or receipt.kind ~= "Purchase"
		or receipt.operationId ~= "purchase:" .. (p.requestId :: string)
		or not identifier(receipt.subjectId)
		or not identifier(receipt.itemInstanceId)
		or not integer(receipt.dollarsDelta, -MAX_DOLLARS, 0)
		or receipt.xpDelta ~= 0
		or not integer(receipt.at, 0, MAX)
	then
		return nil
	end
	-- A simultaneous visible home item/operation contradicts held status.
	for _, item in s.items do
		if item.id == receipt.itemInstanceId or item.purchaseOperationId == receipt.operationId then
			return nil
		end
	end
	return {
		requestId = p.requestId :: string,
		ownerUserId = owner,
		location = "Workshop",
		profileRevision = revision,
		workshopRevision = p.workshopRevision :: number,
		modelVersion = p.modelVersion :: number,
		receipt = {
			operationId = receipt.operationId :: string,
			kind = "Purchase",
			subjectId = receipt.subjectId :: string,
			dollarsDelta = receipt.dollarsDelta :: number,
			xpDelta = 0,
			itemInstanceId = receipt.itemInstanceId :: string,
			at = receipt.at :: number,
		},
	}
end

-- A confirmed profile header is learned even while a replicated Ready
-- attribute is still Saving. Only fresh, available, Ready version-aware
-- snapshots can settle ANY pending outcome, including ordinary proof/errors.
function Flow.observeSnapshot(
	pending: Pending?,
	s: Types.Snapshot,
	owner: number,
	ready: boolean,
	previousRevision: number?
): (Pending?, Outcome, string?, number?)
	if previousRevision == nil and s.profileRevision == nil and s.heldPurchaseProof == nil then
		local nextPending, outcome, itemId = Flow.observe(pending, s.items, s.ack, s.error)
		return nextPending, outcome :: Outcome, itemId, nil
	end
	local revision = if integer(s.profileRevision, 0, MAX) then s.profileRevision :: number else nil
	local latest = previousRevision
	if revision and (latest == nil or revision > latest) then
		latest = revision
	end
	if not pending then
		return nil, "Idle", nil, latest
	end
	if
		revision == nil
		or (previousRevision ~= nil and revision < previousRevision)
		or s.available ~= true
		or not ready
		or not integer(owner, 1, MAX)
		or (s.ack ~= nil and not identifier(s.ack))
		or (s.error ~= nil and type(s.error) ~= "string")
		or not visibleCoherent(s.items)
	then
		return pending, "Pending", nil, latest
	end
	if s.heldPurchaseProof ~= nil then
		local proof = validProof(s.heldPurchaseProof, s, owner, revision)
		if not proof then
			return pending, "Pending", nil, latest
		end
		if proof.requestId == pending.requestId then
			if proof.receipt.subjectId ~= pending.catalogId then
				return pending, "Pending", nil, latest
			end
			return nil, "ConfirmedWorkshop", nil, latest
		end
	end
	local nextPending, outcome, itemId = Flow.observe(pending, s.items, s.ack, s.error)
	return nextPending, outcome :: Outcome, itemId, latest
end

-- Existing retry control only, never a new intent away from the shop.
-- Require the exact rendered request and current valid version watermark.
function Flow.canRetryPrior(
	pending: Pending?,
	s: Types.Snapshot,
	owner: number,
	ready: boolean,
	latest: number?,
	renderedRequestId: string?,
	catalogId: string,
	now: number
): boolean
	return pending ~= nil
		and renderedRequestId ~= nil
		and pending.requestId == renderedRequestId
		and pending.catalogId == catalogId
		and identifier(renderedRequestId)
		and #renderedRequestId <= 80
		and integer(owner, 1, MAX)
		and ready
		and s.available == true
		and latest ~= nil
		and integer(s.profileRevision, 0, MAX)
		and s.profileRevision == latest
		and visibleCoherent(s.items)
		and (s.heldPurchaseProof == nil or validProof(s.heldPurchaseProof, s, owner, latest) ~= nil)
		and Flow.canRetry(pending, now)
end

return table.freeze(Flow)
