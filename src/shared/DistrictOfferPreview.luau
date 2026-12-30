--!strict
-- Read-only offer facts. Never accept, pay, or convert an offer to active work.
local Preview = {}
export type KitQuote = { kit: string, base: number, max: number }
export type Observation = {
	raw: unknown?,
	kind: unknown?,
	phase: unknown?,
	stage: unknown?,
	key: unknown?,
	token: unknown?,
	quote: unknown?,
	address: unknown?,
	rent: unknown?,
	across: unknown?,
	sorted: unknown?,
	fragile: unknown?,
	tall: unknown?,
	straps: unknown?,
	template: unknown?,
	own: unknown?,
	personalKind: unknown?,
	featured: unknown?,
	commissionId: unknown?,
	commissionQuote: unknown?,
	orderId: unknown?,
	paired: unknown?,
	precision: unknown?,
}
export type Details = {
	raw: string,
	kind: string,
	phase: string,
	key: string,
	steps: { string },
	address: number?,
	quote: number?,
	rent: number?,
	ownQuote: number?,
	ownRide: boolean?,
	personalKind: string?,
	variant: string?,
	kits: { KitQuote }?,
	featured: string?,
}
local MAX = 9007199254740991
local function int(n: unknown): number?
	return if type(n) == "number" and n >= 1 and n <= MAX and n % 1 == 0 then n else nil
end
local function identifier(n: unknown): string?
	return if type(n) == "string" and #n <= 80 and string.match(n, "^[%w_:%-]+$") then n else nil
end
local function base(o: Observation): (string?, string?)
	if o.token ~= nil or (o.phase ~= "Offer" and o.phase ~= "Paid") then
		return nil, nil
	end
	return o.phase, identifier(o.key)
end
local courierRows: { [string]: { string } } = {
	parcel = { "courierPickup", "courierStrap", "courierPedal", "courierUnload", "courierSubmit" },
	ceramic = {
		"courierPack",
		"courierPickup",
		"courierStrap",
		"courierPedal",
		"courierUnload",
		"courierSubmit",
	},
	sorted = {
		"courierPlanSortLift",
		"courierStrap",
		"courierPedal",
		"courierUnload",
		"courierSubmit",
	},
	sortedCeramic = {
		"courierSort",
		"courierPack",
		"courierPickup",
		"courierStrap",
		"courierPedal",
		"courierUnload",
		"courierSubmit",
	},
}
local movingRows: { [string]: { string } } = {
	cabinet = { "moveSelect", "movePickup", "moveLoad", "moveRide", "moveUnload", "moveSubmit" },
	wardrobe = {
		"moveSelect",
		"movePickup",
		"moveTilt",
		"moveLoad",
		"moveRide",
		"moveUnload",
		"moveSubmit",
	},
	securedCabinet = {
		"moveSelect",
		"movePickup",
		"moveLoad",
		"moveSecure",
		"moveRide",
		"moveUnload",
		"moveSubmit",
	},
}
local personalKinds: { [string]: { [string]: boolean } } = {
	Courier = { Bike = true, Scooter = true },
	Moving = { Compact = true },
}
local function route(o: Observation): Details?
	local phase, key = base(o)
	local quote, address = int(o.quote), int(o.address)
	if
		not phase
		or not key
		or not quote
		or not address
		or o.stage ~= phase
		or type(o.own) ~= "boolean"
	then
		return nil
	end
	local kind = o.kind
	local personalKind = o.personalKind
	if o.own then
		local allowed = if type(kind) == "string" then personalKinds[kind] else nil
		if not allowed or type(personalKind) ~= "string" or not allowed[personalKind] then
			return nil
		end
	elseif personalKind ~= nil then
		return nil
	end
	local rideKind = if type(personalKind) == "string" then personalKind else nil
	local variant, steps, raw
	if kind == "Courier" then
		if
			type(o.across) ~= "boolean"
			or type(o.sorted) ~= "boolean"
			or type(o.fragile) ~= "boolean"
		then
			return nil
		end
		variant = if o.sorted
			then (if o.fragile then "sortedCeramic" else "sorted")
			else (if o.fragile then "ceramic" else "parcel")
		steps = courierRows[variant]
		raw = string.format(
			"2|Courier|%s|%s|%d|%d|%d|%s|%s",
			phase,
			key,
			address,
			quote,
			if o.across then 1 else 0,
			variant,
			rideKind or "-"
		)
		return {
			raw = raw,
			kind = kind :: string,
			phase = phase,
			key = key,
			steps = table.clone(steps),
			address = address,
			quote = quote,
			variant = variant,
			ownRide = o.own,
			personalKind = rideKind,
		}
	elseif kind == "Moving" then
		local rent = int(o.rent)
		if
			not rent
			or quote + rent > MAX
			or type(o.tall) ~= "boolean"
			or type(o.straps) ~= "boolean"
			or (o.tall and o.straps)
			or (o.straps and o.own)
		then
			return nil
		end
		local expected = if o.tall
			then "move-wardrobe-v1"
			elseif o.straps then "move-secured-v1"
			else "move-cabinet-v1"
		if o.template ~= expected then
			return nil
		end
		variant = if o.tall then "wardrobe" elseif o.straps then "securedCabinet" else "cabinet"
		steps = movingRows[variant]
		raw = string.format(
			"2|Moving|%s|%s|%d|%d|%d|%s|%s",
			phase,
			key,
			address,
			quote,
			rent,
			variant,
			rideKind or "-"
		)
		return {
			raw = raw,
			kind = kind :: string,
			phase = phase,
			key = key,
			steps = table.clone(steps),
			address = address,
			quote = quote,
			rent = rent,
			variant = variant,
			ownQuote = if o.own then quote + rent else nil,
			personalKind = rideKind,
		}
	end
	return nil
end
local kits = { "stool", "shelf", "cabinet" }
local workshopRows = {
	"assemblyPlanUnpack",
	"assemblyPlanRead",
	"offerAssembleChoices",
	"offerCheckChoices",
	"assemblyPlanHandover",
}
local function workshop(o: Observation, quotes: { KitQuote }): Details?
	local phase, key = base(o)
	if o.kind ~= "Workshop" or not phase or not key or #quotes ~= 3 then
		return nil
	end
	local featured, id, maximum = o.featured, identifier(o.commissionId), int(o.commissionQuote)
	if featured == nil then
		if o.commissionId ~= nil or o.commissionQuote ~= nil then
			return nil
		end
	elseif
		type(featured) ~= "string"
		or not table.find(kits, featured)
		or not id
		or not maximum
	then
		return nil
	end
	local fields = {
		"1",
		"Workshop",
		phase,
		key,
		if type(featured) == "string" then featured else "-",
		id or "-",
	}
	local result: { KitQuote } = {}
	for i, kit in kits do
		local q = quotes[i]
		local low, high = int(q.base), int(q.max)
		if
			q.kit ~= kit
			or not low
			or not high
			or high < low
			or (featured == kit and high ~= maximum)
		then
			return nil
		end
		table.insert(fields, string.format("%d", low))
		table.insert(fields, string.format("%d", high))
		table.insert(result, { kit = kit, base = low, max = high })
	end
	return {
		raw = table.concat(fields, "|"),
		kind = "Workshop",
		phase = phase,
		key = key,
		steps = table.clone(workshopRows),
		kits = result,
		featured = if type(featured) == "string" then featured else nil,
	}
end
-- Only neutral task descriptions, never a diagnosis, selected part,
-- target notch, generated template or hidden lamp signal.
local stationRows: { [string]: { string } } = {
	Repair = {
		"doorPlanInspect",
		"doorPlanDiagnose",
		"doorPlanPart",
		"doorPlanFasten",
		"doorPlanOpen",
		"doorPlanClose",
		"doorPlanSubmit",
	},
	Lamp = {
		"lampPlanInspect",
		"lampPlanDiagnose",
		"lampPlanReplace",
		"lampPlanLow",
		"lampPlanHigh",
		"lampPlanSubmit",
	},
	Renovation = {
		"offerNookSupplies",
		"offerNookPaint",
		"offerNookShelfBuild",
		"offerNookToneMount",
		"offerNookLightRepair",
		"lampPlanLow",
		"lampPlanHigh",
		"nookConfirmLight",
		"nookSubmit",
	},
	Atelier = {
		"offerAtelierBuild",
		"assemblyPlanCheck-cabinet",
		"offerAtelierLayout",
		"atelierPack",
		"atelierLift",
		"offerAtelierDeliverStock",
		"atelierSubmit",
	},
}
local function stationary(o: Observation): Details?
	local phase, key = base(o)
	local quote = int(o.quote)
	local kind = o.kind
	local rows = if type(kind) == "string" then stationRows[kind] else nil
	if
		not phase
		or not key
		or not quote
		or not rows
		or type(kind) ~= "string"
		or o.stage ~= phase
	then
		return nil
	end
	if (kind == "Renovation" or kind == "Atelier") and phase ~= "Offer" then
		return nil -- one completed project is a receipt, never another offer
	end
	local variant: string? = nil
	local steps = table.clone(rows)
	if kind == "Repair" then
		if
			o.orderId ~= key
			or type(o.paired) ~= "boolean"
			or type(o.precision) ~= "boolean"
			or (o.paired and o.precision)
		then
			return nil
		end
		variant = if o.paired then "paired" elseif o.precision then "precision" else "normal"
		if o.paired then
			steps[#steps] = "offerDoorRepeat"
			table.insert(steps, "doorPlanSubmit")
		end
	elseif o.orderId ~= nil or o.paired ~= nil or o.precision ~= nil then
		return nil
	end
	local raw = string.format("1|%s|%s|%s|%d|%s", kind, phase, key, quote, variant or "-")
	return {
		raw = raw,
		kind = kind :: string,
		phase = phase :: string,
		key = key,
		steps = steps,
		quote = quote,
		variant = variant,
	}
end

function Preview.encodeStation(o: Observation): string?
	local p = stationary(o)
	return if p then p.raw else nil
end
function Preview.encodeRoute(o: Observation): string?
	local p = route(o)
	return if p then p.raw else nil
end
function Preview.encodeWorkshop(o: Observation, quotes: { KitQuote }): string?
	local p = workshop(o, quotes)
	return if p then p.raw else nil
end
function Preview.evaluate(o: Observation): Details?
	local raw = o.raw
	if type(raw) ~= "string" or #raw > 320 then
		return nil
	end
	local p: Details?
	if o.kind == "Workshop" then
		local f = string.split(raw, "|")
		if #f ~= 12 or f[1] ~= "1" or f[2] ~= "Workshop" then
			return nil
		end
		local q: { KitQuote } = {}
		for i, kit in kits do
			local low, high = tonumber(f[5 + 2 * i]), tonumber(f[6 + 2 * i])
			if not low or not high then
				return nil
			end
			table.insert(q, { kit = kit, base = low, max = high })
		end
		p = workshop(o, q)
	elseif o.kind == "Courier" or o.kind == "Moving" then
		p = route(o)
	else
		p = stationary(o)
	end
	return if p and p.raw == raw then p else nil
end
return table.freeze(Preview)
