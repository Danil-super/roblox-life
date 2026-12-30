--!strict
local Preview = require("../src/shared/DistrictOfferPreview")
local Door = require("../src/server/Domain/DoorRepair")
local Lamp = require("../src/server/Domain/LampRepair")
local Config = require("../src/server/Domain/EconomyConfig")
local function valid(o: Preview.Observation): Preview.Details
	o.raw = Preview.encodeStation(o)
	return assert(Preview.evaluate(o), "Authoritative stationary offer did not decode")
end
local seen: { [string]: boolean } = {}
for n = 1, 20 do
	local door = Door.generated(9, n)
	local key = "door:9:" .. n
	for _, phase in { "Offer", "Paid" } do
		local o: Preview.Observation = {
			kind = "Repair",
			phase = phase,
			stage = phase,
			key = key,
			orderId = key,
			quote = Door.pay(n, door.notches == 4).dollars,
			paired = door.paired,
			precision = door.notches == 4,
		}
		local p = valid(o)
		seen[p.variant or "nil"] = true
		assert(
			p.quote == o.quote and p.steps[#p.steps] == "doorPlanSubmit",
			"Door offer lost quote or separate handover"
		)
		assert(
			(table.find(p.steps, "offerDoorRepeat") ~= nil) == door.paired,
			"Paired round preview inaccurate"
		)
		assert(
			not string.find(p.raw, "hinge", 1, true)
				and not string.find(p.raw, "latch", 1, true)
				and not string.find(p.raw, "target", 1, true),
			"Door offer disclosed hidden diagnosis"
		)
		local secret = table.clone(o)
		secret.template = if door.hinge then "door-hinge-v1" else "door-latch-v1"
		assert(
			Preview.encodeStation(secret) == o.raw,
			"Hidden template influenced public prospective payload"
		)
		local mixed = table.clone(o)
		mixed.paired = not o.paired
		assert(not Preview.evaluate(mixed), "Mixed paired variant decoded")
		mixed = table.clone(o)
		mixed.orderId = "door:9:999"
		assert(not Preview.evaluate(mixed), "Stale door order decoded")
		mixed = table.clone(o)
		mixed.phase = "Diagnose"
		mixed.stage = "Diagnose"
		assert(not Preview.evaluate(mixed), "Accepted repair kept prospective details")
	end
end
assert(seen.normal and seen.paired and seen.precision, "All real door types required")
for i = 1, 2 do
	local hidden = Lamp.new(i)
	local p = valid({
		kind = "Lamp",
		phase = "Offer",
		stage = "Offer",
		key = "lamp:9",
		quote = Config.lampPay.dollars,
	})
	assert(
		p.steps[4] == "lampPlanLow"
			and p.steps[5] == "lampPlanHigh"
			and p.steps[6] == "lampPlanSubmit",
		"Lamp requires independent tests then handover"
	)
	assert(
		not p.raw:find("emitter", 1, true)
			and not p.raw:find("control", 1, true)
			and type(hidden.emitter) == "boolean",
		"Offer disclosed hidden lamp fault"
	)
end
for _, kind in { "Renovation", "Atelier" } do
	local quote = if kind == "Renovation"
		then Config.nookPay.dollars
		else Config.atelierProject.dollars
	local o: Preview.Observation =
		{ kind = kind, phase = "Offer", stage = "Offer", key = kind .. ":9", quote = quote }
	local p = valid(o)
	assert(
		p.quote == quote
			and p.steps[#p.steps]
				== (if kind == "Renovation" then "nookSubmit" else "atelierSubmit"),
		"Whole project offer lost actual final handover"
	)
	if kind == "Renovation" then
		assert(
			table.find(p.steps, "offerNookToneMount")
				and table.find(p.steps, "lampPlanLow")
				and table.find(p.steps, "lampPlanHigh")
				and table.find(p.steps, "nookConfirmLight"),
			"Nina project omitted real mounted light checks"
		)
	else
		assert(
			table.find(p.steps, "assemblyPlanCheck-cabinet")
				and table.find(p.steps, "offerAtelierLayout")
				and table.find(p.steps, "atelierPack")
				and table.find(p.steps, "offerAtelierDeliverStock"),
			"Lev project omitted functional check, layout or fragile delivery"
		)
	end
	for _, terminal in { "Paid", "Completed", "Ready", "Assemble", "Collect" } do
		local stale = table.clone(o)
		stale.phase = terminal
		stale.stage = terminal
		assert(
			not Preview.encodeStation(stale) and not Preview.evaluate(stale),
			"Non-offered single-use project became prospective"
		)
	end
	local mixed = table.clone(o)
	mixed.quote = quote + 1
	assert(not Preview.evaluate(mixed), "Mixed project payout decoded")
	mixed = table.clone(o)
	mixed.stage = nil
	assert(not Preview.evaluate(mixed), "Partial project phase decoded")
	mixed = table.clone(o)
	mixed.key = "other"
	assert(not Preview.evaluate(mixed), "Old project identity decoded")
end
print(
	"PASS stationary previews: actual repair variants, neutral diagnosis, independent tests, one-shot project handover, mixed guards"
)
