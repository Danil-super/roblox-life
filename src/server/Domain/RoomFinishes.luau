--!strict
local Config = require("./EconomyConfig")
type Sample = { id: string, surface: string, rgb: { number }, material: string, unlock: string? }
local samples: { Sample } = {
	{ id = "wallLinen", surface = "wall", rgb = { 224, 219, 204 }, material = "SmoothPlastic" },
	{ id = "wallClay", surface = "wall", rgb = { 204, 150, 127 }, material = "Plaster" },
	{
		id = "wallNina",
		surface = "wall",
		rgb = { 143, 186, 163 },
		material = "Plaster",
		unlock = "nook",
	},
	{
		id = "wallIndigo",
		surface = "wall",
		rgb = { 105, 117, 166 },
		material = "Plaster",
		unlock = "level2",
	},
	{ id = "floorOak", surface = "floor", rgb = { 153, 110, 77 }, material = "WoodPlanks" },
	{ id = "floorSlate", surface = "floor", rgb = { 121, 134, 140 }, material = "Slate" },
	{
		id = "floorBirch",
		surface = "floor",
		rgb = { 212, 180, 138 },
		material = "WoodPlanks",
		unlock = "shelf",
	},
}
local byId: { [string]: Sample } = {}
for _, sample in samples do
	byId[sample.id] = sample
	table.freeze(sample.rgb)
	table.freeze(sample)
end
local Finishes = { samples = table.freeze(samples), byId = table.freeze(byId) }
function Finishes.unlocked(sample: Sample, stage: string?, shelves: number?, xp: number): boolean
	return sample.unlock == nil
		or (sample.unlock == "level2" and xp >= Config.careerXPPerLevel)
		or (sample.unlock == "nook" and stage == "Completed")
		or (sample.unlock == "shelf" and (shelves or 0) > 0)
end
return table.freeze(Finishes)
