--!strict
local Profile = require("../../src/server/Domain/Profile")
local Codec = require("../../src/server/Domain/OwnWorkshopCodec")
local Fixture = {}
Fixture.owner = 311
Fixture.templateId = "fixture-room"
local quote = {
	quoteId = "fixture-q1",
	catalogId = "fixture-shop",
	templateId = Fixture.templateId,
	templateVersion = 1,
	dollars = 17,
}
local historyRecords: { { templateId: string, templateVersion: number, catalogItemId: string, modelVersion: number } } =
	{}
Fixture.catalog = {
	"floor-plant-v1",
	"floor-plant-coral-v1",
	"floor-plant-lagoon-v1",
	"side-table-v1",
	"bookcase-v1",
	"retired-fixture",
	"reading-chair-v1",
}
for _, catalogId in Fixture.catalog do
	table.insert(historyRecords, {
		templateId = Fixture.templateId,
		templateVersion = 1,
		catalogItemId = catalogId,
		modelVersion = if catalogId == "retired-fixture" then 7 else 1,
	})
end
Fixture.history =
	assert(Codec.history({ quote }, historyRecords), "Valid synthetic asset history refused")
function Fixture.make(owner: number?): Profile.Profile
	local p = Profile.new(owner or Fixture.owner)
	p.schemaVersion = 29
	p.revision = 10
	p.onboarding = { step = "DONE", completed = true }
	p.wallet.dollars = 0
	p.ownWorkshop = {
		deed = {
			ownerUserId = p.userId,
			operationId = assert(Codec.operationId(p.userId), "Synthetic owner invalid"),
			requestId = "fixture-buy",
			quoteId = quote.quoteId,
			catalogId = quote.catalogId,
			templateId = quote.templateId,
			templateVersion = 1,
			paidDollars = quote.dollars,
			acquiredAt = 9,
		},
		revision = 3,
		placements = {},
	}
	return p
end
function Fixture.workshop(p: Profile.Profile): Codec.Workshop
	return assert(p.ownWorkshop, "Fixture workshop missing")
end
function Fixture.item(p: Profile.Profile, id: string, catalogId: string)
	p.inventory[id] = {
		catalogItemId = catalogId,
		modelVersion = if catalogId == "retired-fixture" then 7 else 1,
		acquiredAt = 19,
		purchaseOperationId = "purchase:" .. id,
		paidDollars = 13,
	}
end
function Fixture.place(
	p: Profile.Profile,
	id: string,
	catalogId: string,
	x: number,
	z: number,
	angle: number?,
	y: number?
)
	Fixture.item(p, id, catalogId)
	Fixture.workshop(p).placements[id] =
		{ x = x, y = y or 0, z = z, rotationY = angle or 0, workshopTemplateVersion = 1 }
end
function Fixture.housing(p: Profile.Profile, id: string)
	Fixture.item(p, id, "floor-plant-v1")
	p.housing.placements[id] = { x = -7, y = 0, z = 5, rotationY = 0, roomTemplateVersion = 1 }
end
function Fixture.advance(p: Profile.Profile): Profile.Profile
	local copy = Profile.copy(p, Fixture.history)
	copy.revision += 1
	Fixture.workshop(copy).revision += 1
	return copy
end
return Fixture
