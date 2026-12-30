--!strict
-- Pure saved-workshop codec. No live catalogue price, scene, Profile or storage dependency.
local Values = require("./ProfileValues")
local Config = require("./EconomyConfig")
local Codec = {}
local MAX = 9007199254740991
type Data = { [string]: unknown }

export type Quote = {
	quoteId: string,
	catalogId: string,
	templateId: string,
	templateVersion: number,
	dollars: number,
}
export type Deed = {
	ownerUserId: number,
	operationId: string,
	requestId: string,
	quoteId: string,
	catalogId: string,
	templateId: string,
	templateVersion: number,
	paidDollars: number,
	acquiredAt: number,
}
-- Keep runtime immutability compatible with both the engine LSP and CLI analyzer.
function Codec.immutable<T>(value: T): T
	table.freeze(value :: any)
	return value
end

-- Roblox static getmetatable expects tagged tables; the runtime guard accepts
-- arbitrary raw JSON-like inputs and rejects metatables before reading fields.
function Codec.fields(raw: unknown, allowed: { [string]: boolean }): Data?
	if type(raw) ~= "table" or getmetatable(raw :: any) ~= nil then
		return nil
	end
	local data: Data = {}
	for key, value in next, raw :: Data do
		if type(key) ~= "string" or allowed[key] ~= true then
			return nil
		end
		data[key] = value
	end
	return data
end

function Codec.requestIdValid(value: unknown): boolean
	return type(value) == "string" and #value <= 80 and Values.identifier(value)
end

function Codec.operationId(ownerUserId: unknown): string?
	if not Values.integer(ownerUserId, 1, MAX) then
		return nil
	end
	-- Singleton namespace: later retries or different request IDs cannot allocate a second deed.
	return "personal-workshop:" .. string.format("%.0f", ownerUserId :: number)
end

function Codec.quote(raw: unknown): Quote?
	local data = Codec.fields(raw, {
		quoteId = true,
		catalogId = true,
		templateId = true,
		templateVersion = true,
		dollars = true,
	})
	if
		not data
		or not Values.identifier(data.quoteId)
		or not Values.identifier(data.catalogId)
		or not Values.identifier(data.templateId)
		or not Values.integer(data.templateVersion, 1, 1000000)
		or not Values.integer(data.dollars, 1, Config.maxDollars)
	then
		return nil
	end
	local result: Quote = {
		quoteId = data.quoteId :: string,
		catalogId = data.catalogId :: string,
		templateId = data.templateId :: string,
		templateVersion = data.templateVersion :: number,
		dollars = data.dollars :: number,
	}
	return Codec.immutable(result)
end

-- Historical terms must be explicitly supplied by a trusted server caller.
-- The live quote may change; a previously acquired deed uses its original terms.
function Codec.deed(raw: unknown, ownerUserId: unknown, historicalQuote: unknown): Deed?
	local terms, operation = Codec.quote(historicalQuote), Codec.operationId(ownerUserId)
	local data = Codec.fields(raw, {
		ownerUserId = true,
		operationId = true,
		requestId = true,
		quoteId = true,
		catalogId = true,
		templateId = true,
		templateVersion = true,
		paidDollars = true,
		acquiredAt = true,
	})
	if
		not data
		or not terms
		or not operation
		or data.ownerUserId ~= ownerUserId
		or data.operationId ~= operation
		or not Codec.requestIdValid(data.requestId)
		or data.quoteId ~= terms.quoteId
		or data.catalogId ~= terms.catalogId
		or data.templateId ~= terms.templateId
		or data.templateVersion ~= terms.templateVersion
		or data.paidDollars ~= terms.dollars
		or not Values.integer(data.acquiredAt, 1, MAX)
	then
		return nil
	end
	local result: Deed = {
		ownerUserId = ownerUserId :: number,
		operationId = operation,
		requestId = data.requestId :: string,
		quoteId = terms.quoteId,
		catalogId = terms.catalogId,
		templateId = terms.templateId,
		templateVersion = terms.templateVersion,
		paidDollars = terms.dollars,
		acquiredAt = data.acquiredAt :: number,
	}
	return Codec.immutable(result)
end

export type Placement = {
	x: number,
	y: number,
	z: number,
	rotationY: number,
	workshopTemplateVersion: number,
}
export type Workshop = {
	deed: Deed,
	revision: number,
	placements: { [string]: Placement },
}
type HistoricalDecoration = {
	templateId: string,
	templateVersion: number,
	catalogItemId: string,
	modelVersion: number,
}
export type History = {
	quotes: { [string]: Quote },
	decorations: { HistoricalDecoration },
}
-- A structural table, even a frozen copy, is not a trusted constructed
-- context. Only this constructor registers its exact immutable result.
-- Weak keys do not retain discarded contexts; no mutable registry setter.
local constructedHistories = setmetatable({} :: { [History]: boolean }, { __mode = "k" })

-- Only trusted server code may create this immutable registry, never a request
-- or the stored deed itself. There are deliberately no production entries.
local function denseArray(raw: unknown): { unknown }?
	if type(raw) ~= "table" or getmetatable(raw :: any) ~= nil then
		return nil
	end
	local values: { unknown } = {}
	local count = 0
	for key, value in next, raw :: { [unknown]: unknown } do
		count += 1
		if not Values.integer(key, 1, Config.maxItems) or count > Config.maxItems then
			return nil
		end
		values[key :: number] = value
	end
	for index = 1, count do
		if values[index] == nil then
			return nil
		end
	end
	return values
end

function Codec.history(rawQuotes: unknown, rawDecorations: unknown): History?
	local quoteRecords, decorRecords = denseArray(rawQuotes), denseArray(rawDecorations)
	if not quoteRecords or not decorRecords then
		return nil
	end
	local quotes: { [string]: Quote } = {}
	for _, raw in quoteRecords do
		local quote = Codec.quote(raw)
		if not quote or quotes[quote.quoteId] ~= nil then
			return nil
		end
		quotes[quote.quoteId] = quote
	end
	local decorations: { HistoricalDecoration } = {}
	for _, raw in decorRecords do
		local data = Codec.fields(raw, {
			templateId = true,
			templateVersion = true,
			catalogItemId = true,
			modelVersion = true,
		})
		if
			not data
			or not Values.identifier(data.templateId)
			or not Values.integer(data.templateVersion, 1, 1000000)
			or not Values.identifier(data.catalogItemId)
			or not Values.integer(data.modelVersion, 1, 1000000)
		then
			return nil
		end
		for _, existing in decorations do
			if
				existing.templateId == data.templateId
				and existing.templateVersion == data.templateVersion
				and existing.catalogItemId == data.catalogItemId
				and existing.modelVersion == data.modelVersion
			then
				return nil
			end
		end
		local decoration: HistoricalDecoration = {
			templateId = data.templateId :: string,
			templateVersion = data.templateVersion :: number,
			catalogItemId = data.catalogItemId :: string,
			modelVersion = data.modelVersion :: number,
		}
		table.insert(decorations, Codec.immutable(decoration))
	end
	local result: History = {
		quotes = Codec.immutable(quotes),
		decorations = Codec.immutable(decorations),
	}
	local frozen = Codec.immutable(result)
	constructedHistories[frozen] = true
	return frozen
end

local function historicallyCompatible(
	history: History,
	deed: Deed,
	catalogId: string,
	version: number
): boolean
	-- An obsolete model can still be safe historical data. Reading it never
	-- creates an instance or silently substitutes today's catalogue model.
	for _, decoration in history.decorations do
		if
			decoration.templateId == deed.templateId
			and decoration.templateVersion == deed.templateVersion
			and decoration.catalogItemId == catalogId
			and decoration.modelVersion == version
		then
			return true
		end
	end
	return false
end

local function finitePose(n: unknown): boolean
	return type(n) == "number" and n == n and math.abs(n) <= 10000
end

-- Owned/housing facts are taken only from the already decoded Profile by
-- that module. These are structural checks; later writer/renderer must check
-- actual layout clearance, current asset support and authorization.
function Codec.decode(
	raw: unknown,
	owner: number,
	done: boolean,
	history: History?,
	owned: (string) -> (string?, number?, boolean),
	inHousing: (string) -> boolean
): (Workshop?, string?)
	local data = Codec.fields(raw, { deed = true, revision = true, placements = true })
	if not data or not done or not Values.integer(data.revision, 0, MAX) then
		return nil, "Corrupt"
	end
	local rawDeed = Codec.fields(data.deed, {
		ownerUserId = true,
		operationId = true,
		requestId = true,
		quoteId = true,
		catalogId = true,
		templateId = true,
		templateVersion = true,
		paidDollars = true,
		acquiredAt = true,
	})
	if not rawDeed or not Values.identifier(rawDeed.quoteId) then
		return nil, "Corrupt"
	end
	if not history or type(history) ~= "table" or constructedHistories[history] ~= true then
		return nil, "WorkshopHistoryUnavailable"
	end
	local historicalQuote = history.quotes[rawDeed.quoteId :: string]
	if not historicalQuote then
		return nil, "WorkshopHistoryUnavailable"
	end
	local deed = Codec.deed(data.deed, owner, historicalQuote)
	if
		not deed
		or type(data.placements) ~= "table"
		or getmetatable(data.placements :: any) ~= nil
	then
		return nil, "Corrupt"
	end
	local placements: { [string]: Placement } = {}
	local count = 0
	for id, rawPlacement in next, data.placements :: Data do
		count += 1
		if count > Config.maxItems or not Values.identifier(id) then
			return nil, "Corrupt"
		end
		local p = Codec.fields(
			rawPlacement,
			{ x = true, y = true, z = true, rotationY = true, workshopTemplateVersion = true }
		)
		local catalogId, modelVersion, fitted = owned(id)
		if
			not p
			or not catalogId
			or not modelVersion
			or fitted
			or inHousing(id)
			or not finitePose(p.x)
			or not finitePose(p.y)
			or not finitePose(p.z)
			or not finitePose(p.rotationY)
			or p.workshopTemplateVersion ~= deed.templateVersion
		then
			return nil, "Corrupt"
		end
		if not historicallyCompatible(history, deed, catalogId, modelVersion) then
			return nil, "WorkshopHistoryUnavailable"
		end
		placements[id] = {
			x = p.x :: number,
			y = p.y :: number,
			z = p.z :: number,
			rotationY = p.rotationY :: number,
			workshopTemplateVersion = deed.templateVersion,
		}
	end
	return { deed = deed, revision = data.revision :: number, placements = placements }, nil
end

return table.freeze(Codec)
