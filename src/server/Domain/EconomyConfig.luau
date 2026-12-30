--!strict
-- P0 test values from GDD §17.4, not final release balance.
local reputationPerOrder = 1
local rewards: { [string]: { dollars: number, xp: number, reputation: number } } = {
	["paint-tutorial-v1"] = { dollars = 250, xp = 50, reputation = reputationPerOrder },
	["paint-room-v1"] = { dollars = 250, xp = 50, reputation = reputationPerOrder },
	["paint-mint-v1"] = { dollars = 300, xp = 70, reputation = reputationPerOrder },
	["paint-rose-v1"] = { dollars = 350, xp = 90, reputation = reputationPerOrder },
	["paint-duo-v1"] = { dollars = 550, xp = 120, reputation = reputationPerOrder },
	["paint-sunroom-v1"] = { dollars = 600, xp = 140, reputation = reputationPerOrder },
	["paint-atelier-v1"] = { dollars = 650, xp = 160, reputation = reputationPerOrder },
}
local contracts: {
	[string]: {
		titleKey: string,
		briefKey: string,
		colorId: string,
		secondaryColorId: string?,
		minXP: number,
		offered: boolean,
		clientKey: string,
		roomStyle: string,
	},
} =
	{
		["paint-nook-v1"] = {
			titleKey = "districtCardRenovation",
			briefKey = "nookStartPaint",
			clientKey = "residentNina",
			roomStyle = "intro",
			colorId = "mint",
			minXP = 0,
			offered = false,
		},
		["paint-sunroom-v1"] = {
			titleKey = "contractSunroom",
			briefKey = "briefSunroom",
			clientKey = "residentNina",
			roomStyle = "sunroom",
			colorId = "warm-white",
			secondaryColorId = "mint",
			minXP = 330,
			offered = true,
		},
		["paint-atelier-v1"] = {
			titleKey = "contractAtelier",
			briefKey = "briefAtelier",
			clientKey = "residentLev",
			roomStyle = "atelier",
			colorId = "rose",
			secondaryColorId = "warm-white",
			minXP = 470,
			offered = true,
		},
		["paint-duo-v1"] = {
			titleKey = "contractDuo",
			briefKey = "briefDuo",
			clientKey = "residentMila",
			roomStyle = "mint",
			colorId = "mint",
			secondaryColorId = "rose",
			minXP = 210,
			offered = true,
		},
		["paint-tutorial-v1"] = {
			titleKey = "contractTutorial",
			briefKey = "briefTutorial",
			clientKey = "residentNina",
			roomStyle = "intro",
			colorId = "warm-white",
			minXP = 0,
			offered = true,
		},
		["paint-room-v1"] = {
			titleKey = "contractTutorial",
			briefKey = "briefTutorial",
			clientKey = "residentNina",
			roomStyle = "intro",
			colorId = "warm-white",
			minXP = 0,
			offered = false,
		},
		["paint-mint-v1"] = {
			titleKey = "contractMint",
			briefKey = "briefMint",
			clientKey = "residentMila",
			roomStyle = "mint",
			colorId = "mint",
			minXP = 50,
			offered = true,
		},
		["paint-rose-v1"] = {
			titleKey = "contractRose",
			briefKey = "briefRose",
			clientKey = "residentLev",
			roomStyle = "rose",
			colorId = "rose",
			minXP = 120,
			offered = true,
		},
	}
local neighborhood: { string } = {}
local commissions = {
	{
		id = "paint-local-mila-v1",
		title = "localMila",
		brief = "localMilaBrief",
		color = "rose",
		client = "residentMila",
		room = "mint",
		pay = 270,
	},
	{
		id = "paint-local-lev-v1",
		title = "localLev",
		brief = "localLevBrief",
		color = "warm-white",
		client = "residentLev",
		room = "rose",
		pay = 280,
	},
	{
		id = "paint-local-nina-v1",
		title = "localNina",
		brief = "localNinaBrief",
		color = "mint",
		client = "residentNina",
		room = "intro",
		pay = 295,
	},
}
local neighborhoodXP = 50
for _, commission in commissions do
	local id = commission.id
	table.insert(neighborhood, id)
	contracts[id] = {
		titleKey = commission.title,
		briefKey = commission.brief,
		colorId = commission.color,
		clientKey = commission.client,
		roomStyle = commission.room,
		minXP = neighborhoodXP,
		offered = false,
	}
	rewards[id] = { dollars = commission.pay, xp = 65, reputation = reputationPerOrder }
end
local catalog: {
	[string]: {
		dollars: number,
		modelVersion: number,
		width: number,
		depth: number,
		height: number,
		bay: { x: number, z: number }?,
	},
} =
	{
		["oak-divider-v1"] = {
			dollars = 220,
			modelVersion = 1,
			width = 10,
			depth = 4,
			height = 8,
			bay = { x = 9, z = 1 },
		},
		["cozy-sofa-v1"] = { dollars = 480, modelVersion = 1, width = 6, depth = 3.8, height = 3.5 },
		["floor-easel-v1"] = {
			dollars = 360,
			modelVersion = 1,
			width = 3,
			depth = 2.6,
			height = 4.5,
		},
		["floor-planter-v1"] = {
			dollars = 240,
			modelVersion = 1,
			width = 3.2,
			depth = 1.6,
			height = 2.1,
		},
		["floor-plant-v1"] = { dollars = 180, modelVersion = 1, width = 2, depth = 2, height = 4 },
		["side-table-v1"] = { dollars = 120, modelVersion = 1, width = 3, depth = 2, height = 2.5 },
		["floor-lamp-v1"] = { dollars = 220, modelVersion = 1, width = 2, depth = 2, height = 6 },
		["reading-chair-v1"] = {
			dollars = 320,
			modelVersion = 1,
			width = 4,
			depth = 4,
			height = 3.8,
		},
		["bookcase-v1"] = { dollars = 280, modelVersion = 1, width = 4, depth = 1.5, height = 6 },
	}
for _, reward in rewards do
	table.freeze(reward)
end
for _, contract in contracts do
	table.freeze(contract)
end
for _, item in catalog do
	if item.bay then
		table.freeze(item.bay)
	end
	table.freeze(item)
end
catalog["floor-plant-coral-v1"] = catalog["floor-plant-v1"]
catalog["floor-plant-lagoon-v1"] = catalog["floor-plant-v1"]
catalog["reading-chair-coral-v1"] = catalog["reading-chair-v1"]
catalog["reading-chair-lagoon-v1"] = catalog["reading-chair-v1"]
catalog["cozy-sofa-coral-v1"] = catalog["cozy-sofa-v1"]
catalog["cozy-sofa-lagoon-v1"] = catalog["cozy-sofa-v1"]
local assemblyPay: { [string]: { dollars: number, cleanBonus: number, xp: number } } = {
	stool = { dollars = 60, cleanBonus = 15, xp = 15 },
	shelf = { dollars = 55, cleanBonus = 15, xp = 12 },
	cabinet = { dollars = 70, cleanBonus = 15, xp = 16 },
}
for _, pay in assemblyPay do
	table.freeze(pay)
end
local parcel = table.freeze({ dollars = 45, xp = 10, fragile = false })
local ceramics = table.freeze({ dollars = 65, xp = 15, fragile = true })
return table.freeze({
	reputationPerOrder = reputationPerOrder,
	perfectTipPercent = 20,
	neighborhood = table.freeze(neighborhood),
	neighborhoodXP = neighborhoodXP,
	proRoller = table.freeze({ xp = 210, buy = 360, rent = 45 }),
	assemblyPay = table.freeze(assemblyPay),
	assemblyCommission = table.freeze({ dollars = 18, xp = 6 }),
	nookPay = table.freeze({ dollars = 360, xp = 90 }),
	atelierProject = table.freeze({ id = "lev-studio-v1", dollars = 325, xp = 75 }),
	careerXPPerLevel = 100,
	professionXP = table.freeze({
		stool = 15,
		shelf = 12,
		cabinet = 16,
		door = 15,
		lamp = 22,
		parcel = 10,
		move = 20,
	}),
	pairedDoorPay = table.freeze({ dollars = 100, xp = 25 }),
	precisionDoorPay = table.freeze({ dollars = 85, xp = 20 }),
	lampPay = table.freeze({ dollars = 90, xp = 22 }),
	doorPay = table.freeze({ dollars = 65, xp = 15 }),
	parcelLabels = function(sequence: number, address: number): { number }?
		if sequence % 3 ~= 0 then
			return nil
		end
		return if sequence % 2 == 0 then { address, address + 1 } else { address + 1, address }
	end,
	parcelTerms = function(sequence: number)
		return if sequence % 2 == 0 then ceramics else parcel
	end,
	maxDollars = 1000000000,
	maxItems = 256,
	maxRecentOperations = 64,
	rewards = table.freeze(rewards),
	contracts = table.freeze(contracts),
	catalog = table.freeze(catalog),
})
