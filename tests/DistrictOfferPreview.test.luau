--!strict
local Preview = require("../src/shared/DistrictOfferPreview")
local RoutePlan = require("../src/shared/RouteWorkPlan")
local Config = require("../src/server/Domain/EconomyConfig")
local Move = require("../src/server/Domain/MovingJob")
local Economy = require("../src/server/Domain/Economy")
local function route(kind: string, phase: string, order: number): Preview.Observation
	local o: Preview.Observation =
		{ kind = kind, phase = phase, stage = phase, key = kind .. "-" .. order }
	if kind == "Courier" then
		local terms = Config.parcelTerms(order)
		o.quote, o.fragile, o.sorted, o.across =
			terms.dollars, terms.fragile, order % 3 == 0, order % 4 == 0
		o.address, o.own = if o.across then 304 else 104, order % 2 == 0
		o.personalKind = if o.own then (if order % 4 == 0 then "Scooter" else "Bike") else nil
	else
		local terms = Move.generated(5, order)
		o.quote, o.address, o.rent, o.tall, o.straps, o.template, o.own =
			terms.dollars,
			201,
			Move.rent,
			terms.tall,
			terms.straps,
			terms.id,
			Move.canUseCompact(terms)
		o.personalKind = if o.own then "Compact" else nil
	end
	return o
end
for n = 1, 12 do
	for _, kind in { "Courier", "Moving" } do
		for _, phase in { "Offer", "Paid" } do
			local o = route(kind, phase, n)
			o.raw = Preview.encodeRoute(o)
			local p = assert(Preview.evaluate(o), "Authoritative offer did not decode")
			assert(
				p.kind == kind
					and p.phase == phase
					and p.address == o.address
					and p.quote == o.quote,
				"Offer returned wrong public facts"
			)
			assert(
				#p.steps >= 5
					and p.steps[#p.steps]
						== (if kind == "Courier" then "courierSubmit" else "moveSubmit"),
				"Future plan lost explicit handover"
			)
			if kind == "Courier" then
				assert(
					(table.find(p.steps, "courierPack") ~= nil) == o.fragile,
					"Unexpected packing milestone"
				)
				assert(
					(
						table.find(p.steps, "courierSort") ~= nil
						or table.find(p.steps, "courierPlanSortLift") ~= nil
					) == o.sorted,
					"Unexpected sorting milestone"
				)
			else
				assert(
					(table.find(p.steps, "moveTilt") ~= nil) == o.tall,
					"Unexpected tilt milestone"
				)
				assert(
					(table.find(p.steps, "moveSecure") ~= nil) == o.straps,
					"Unexpected securing milestone"
				)
				assert(
					p.ownQuote == (if o.own then (o.quote :: number) + Move.rent else nil),
					"Wrong van payment option"
				)
			end
			local first = if kind == "Moving"
				then "Rent"
				elseif o.sorted then "Sort"
				elseif o.fragile then "Pack"
				else "Pickup"
			local activeObservation: RoutePlan.Observation = {
				raw = nil,
				token = "started",
				kind = kind,
				phase = first,
				stage = first,
				address = o.address,
				quote = o.quote,
				rent = o.rent,
				across = o.across,
				sortRequired = o.sorted,
				fragile = o.fragile,
				tall = o.tall,
				strapsRequired = o.straps,
				template = o.template,
			}
			activeObservation.raw = RoutePlan.encode(activeObservation)
			local activePlan = assert(
				RoutePlan.evaluate(activeObservation),
				"Actual first milestone did not decode"
			)
			assert(
				table.concat(p.steps, "|") == table.concat(activePlan.keys, "|"),
				"Offer promised a different physical route"
			)
			if o.own then
				assert(p.personalKind == o.personalKind, "Known owned transport lost provenance")
				local mixedKind = table.clone(o)
				mixedKind.personalKind = if kind == "Moving" then "Scooter" else "Compact"
				assert(not Preview.evaluate(mixedKind), "Wrong owned transport kind decoded")
				local missingKind = table.clone(o)
				missingKind.personalKind = nil
				assert(
					not Preview.evaluate(missingKind),
					"Own quote without bound transport kind decoded"
				)
			end
			local missing = table.clone(o)
			missing.address = nil
			assert(not Preview.evaluate(missing), "Missing destination interpreted as valid")
			local stale = table.clone(o)
			stale.key = "different"
			assert(not Preview.evaluate(stale), "Old offer key decoded")
			local mixed = table.clone(o)
			mixed.quote = (o.quote :: number) + 1
			assert(not Preview.evaluate(mixed), "Mixed quote decoded")
			local active = table.clone(o)
			active.phase = "Carry"
			assert(not Preview.evaluate(active), "Offer remained visible after acceptance")
			local token = table.clone(o)
			token.token = "accepted"
			assert(not Preview.evaluate(token), "Offer visible for an active attempt")
		end
	end
end
local w: Preview.Observation = {
	kind = "Workshop",
	phase = "Offer",
	key = "workshop-1",
	featured = "shelf",
	commissionId = "assembly:5:4",
	commissionQuote = 88,
}
local quotes: { Preview.KitQuote } = {}
for _, k in { "stool", "shelf", "cabinet" } do
	local quote = {
		kit = k,
		base = Config.assemblyPay[k].dollars,
		max = Economy.assemblyDollars(k, 0, k == "shelf"),
	}
	table.insert(quotes, quote)
end
w.raw = Preview.encodeWorkshop(w, quotes)
local p = assert(Preview.evaluate(w), "Workshop choices missing")
assert(
	p.kits and #p.kits == 3 and p.kits[2].base == 55 and p.kits[2].max == 88 and p.kits[3].max == 85,
	"Commission maximum applied to wrong kit"
)
local old = table.clone(w)
old.commissionQuote = 89
assert(not Preview.evaluate(old), "Mixed commission quote decoded")
old = table.clone(w)
old.featured = nil
assert(not Preview.evaluate(old), "Old commission used after feature gone")
local invalid = route("Moving", "Offer", 3)
invalid.own = true
invalid.personalKind = "Compact"
assert(not Preview.encodeRoute(invalid), "Strapped cargo allowed compact vehicle")
local bad = route("Courier", "Offer", 1)
bad.quote = 0 / 0
assert(not Preview.encodeRoute(bad), "NaN accepted")
print(
	"PASS district offer preview: server terms, all actual variants, non-progress milestones, stale/mixed guards"
)
