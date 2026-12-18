--[[
	AreasConfig

	The areas the egg is thrown through. They're stacked on top of each other
	above the hub: GreenFields is the ground and everything up to the second
	area's floor, and each area after it is AREA_HEIGHT studs tall. Which area a
	height is in is a lookup (GetAreaAtHeight), the same on server and client.
	Power (ThrowConfig.GetHeight) decides how high a throw gets.

	The map is built to match: each Workspace.Map.Areas.<Area> folder is a layer
	of floating decorations (no ground, no walls) the size of the hub and right
	over it, at GetAreaStart(area) above the hub with its
	Workspace.Functional.AreaFloors.<Area> part; the first area's layer floats
	FIRST_LAYER_LIFT studs up instead of on the hub. tools/StackAreas.luau lays them out;
	rerun it after changing AREA_HEIGHT or AreaOrder.

	Areas lists each area's animals weakest first, each with its Weight: a
	relative weight among what that area's egg hatches (RollAnimal), and the
	same falloff rewards hand animals out with (RollRewardAnimal). Eggs is the
	one egg of each area: what a flying egg turns into there.

	The odds a player is shown ("1 in 250" in the reveal) are the real hatch
	chance (GetHatchChance) times the area's ODDS_SHOWN_MULTIPLIER
	(GetShownOdds), so the same weight reads rarer the higher the area is.
	That is presentation only: rolls never read it.

	To add an area: an AreaOrder entry, its Areas list, its Eggs entry and egg
	model, its ODDS_SHOWN_MULTIPLIER, ThrowConfig.AREA_POWER, its map folder and
	floor, and a ThrowGui.AreaBanners frame.
]]

local AreasConfig = {}

export type AreaAnimal = { Name: string, Weight: number }

-- Bottom of the stack first.
AreasConfig.AreaOrder = {
	"GreenFields",
	"WetLands",
	"SandLands",
	"WildWoods",
	"FrozenLands",
	"LavaLands",
	"OceanDepths",
	"AncientLands",
	"CosmicLands",
	"CherryBlossom",
	"Enchanted Mushroom Forest",
	"Stormpeak Highlands",
}

-- Each area's animals, weakest first, with their hatch weight. The last one of
-- the later areas is Eternal: a weight far below the rest makes it a rare
-- sighting rather than never.
AreasConfig.Areas = {
	GreenFields = {
		{ Name = "Chicken", Weight = 1 },
		{ Name = "Pipi Avocado", Weight = 0.8 },
		{ Name = "Pipi Kiwi", Weight = 0.6 },
		{ Name = "CapyBara", Weight = 0.5 },
		{ Name = "Raccoon", Weight = 0.4 },
		{ Name = "Wolf", Weight = 0.2 },
	},
	WetLands = {
		{ Name = "Goose", Weight = 1 },
		{ Name = "Bombardino Crocodilo", Weight = 0.8 },
		{ Name = "Bombombini Gusini", Weight = 0.6 },
		{ Name = "Ruota Rana", Weight = 0.5 },
		{ Name = "Turtle", Weight = 0.4 },
		{ Name = "Frog", Weight = 0.2 },
	},
	SandLands = {
		{ Name = "Camel", Weight = 1 },
		{ Name = "Elephant", Weight = 0.8 },
		{ Name = "Fragilo Camilo", Weight = 0.6 },
		{ Name = "Spider", Weight = 0.5 },
		{ Name = "Lirili Larila", Weight = 0.4 },
		{ Name = "Scorpion", Weight = 0.2 },
	},
	WildWoods = {
		{ Name = "Orangutini Ananasini", Weight = 1 },
		{ Name = "Udin Din Din Dun", Weight = 0.8 },
		{ Name = "Pandaccini Bananini", Weight = 0.6 },
		{ Name = "Chimpanzini Bananini", Weight = 0.4 },
		{ Name = "Big Foot", Weight = 0.3 },
		{ Name = "Tiger", Weight = 0.05 },
	},
	FrozenLands = {
		{ Name = "Frozen Tiger", Weight = 1 },
		{ Name = "Polar Bear", Weight = 0.8 },
		{ Name = "Penguin", Weight = 0.6 },
		{ Name = "Frozen Scorpion", Weight = 0.4 },
		{ Name = "Mammoth", Weight = 0.3 },
		{ Name = "Yeti", Weight = 0.05 },
	},
	LavaLands = {
		{ Name = "Lava Frog", Weight = 1 },
		{ Name = "Lava Tiger", Weight = 0.8 },
		{ Name = "Lava Spider", Weight = 0.6 },
		{ Name = "Lava Scorpion", Weight = 0.4 },
		{ Name = "Lava Mammoth", Weight = 0.3 },
		{ Name = "Lava Turtle", Weight = 0.05 },
	},
	OceanDepths = {
		{ Name = "PufferFish", Weight = 1 },
		{ Name = "Trippi Troppie", Weight = 0.8 },
		{ Name = "Bananita Dolphinita", Weight = 0.6 },
		{ Name = "Tralalero Tralala", Weight = 0.4 },
		{ Name = "MantaRay", Weight = 0.05 },
		{ Name = "Kraken", Weight = 0.01 },
	},
	AncientLands = {
		{ Name = "Dodo", Weight = 1 },
		{ Name = "Nuclearo Dinossauro", Weight = 0.8 },
		{ Name = "Pterodactyl", Weight = 0.6 },
		{ Name = "Stegosaurus", Weight = 0.4 },
		{ Name = "Triceratops", Weight = 0.05 },
		{ Name = "T-Rex", Weight = 0.01 },
	},
	CosmicLands = {
		{ Name = "Meteor Axolotl", Weight = 1 },
		{ Name = "Nebula Owl", Weight = 0.8 },
		{ Name = "Moon Rabbit", Weight = 0.6 },
		{ Name = "Comet Fox", Weight = 0.4 },
		{ Name = "Star Whale", Weight = 0.05 },
		{ Name = "Saturn Turtle", Weight = 0.01 },
	},
	CherryBlossom = {
		{ Name = "Spring Hedgehog", Weight = 1 },
		{ Name = "Cherry Crane", Weight = 0.8 },
		{ Name = "Petal Moth", Weight = 0.6 },
		{ Name = "Sakura Red Panda", Weight = 0.4 },
		{ Name = "Blossom Deer", Weight = 0.05 },
		{ Name = "Sakura Kitsune", Weight = 0.01 },
	},
	["Enchanted Mushroom Forest"] = {
		{ Name = "Mushroom Snail", Weight = 1 },
		{ Name = "GlowCap Frog", Weight = 0.8 },
		{ Name = "Spore Beetle", Weight = 0.6 },
		{ Name = "Bluecap Salamander", Weight = 0.4 },
		{ Name = "Mushroom Bat", Weight = 0.05 },
		{ Name = "Mushroom Golem", Weight = 0.01 },
	},
	["Stormpeak Highlands"] = {
		{ Name = "Storm Eagle", Weight = 1 },
		{ Name = "Thunder Deer", Weight = 0.8 },
		{ Name = "Lightining Lizard", Weight = 0.6 },
		{ Name = "Thunder Bear", Weight = 0.4 },
		{ Name = "Cloud Lynx", Weight = 0.05 },
		{ Name = "Storm Griffin", Weight = 0.01 },
	},
} :: { [string]: { AreaAnimal } }

-- The same lists as names only, weakest first (the Index, admin pickers).
AreasConfig.AnimalsPerArea = {} :: { [string]: { string } }
for area, animals in AreasConfig.Areas do
	local names = {}
	for _, animal in animals do
		table.insert(names, animal.Name)
	end
	AreasConfig.AnimalsPerArea[area] = names
end

export type AreaEgg = {
	Model: string, -- a model in ServerStorage.ServerAssets.Eggs
	Color: Color3, -- the burst and flash as a flying egg turns into it
}

-- The one egg of each area.
AreasConfig.Eggs = {
	GreenFields = { Model = "Chicken Egg", Color = Color3.fromRGB(140, 230, 90) },
	WetLands = { Model = "Goose Egg", Color = Color3.fromRGB(90, 190, 160) },
	SandLands = { Model = "Scorpion Egg", Color = Color3.fromRGB(255, 205, 100) },
	WildWoods = { Model = "Tiger Egg", Color = Color3.fromRGB(255, 150, 50) },
	FrozenLands = { Model = "Yeti Egg", Color = Color3.fromRGB(150, 225, 255) },
	LavaLands = { Model = "Lava Turtle Egg", Color = Color3.fromRGB(255, 85, 40) },
	OceanDepths = { Model = "Kraken Egg", Color = Color3.fromRGB(60, 120, 255) },
	AncientLands = { Model = "T-Rex Egg", Color = Color3.fromRGB(200, 160, 90) },
	CosmicLands = { Model = "Saturn Turtle Egg", Color = Color3.fromRGB(170, 90, 255) },
	CherryBlossom = { Model = "Sakura Kitsune Egg", Color = Color3.fromRGB(255, 150, 205) },
	["Enchanted Mushroom Forest"] = { Model = "Mushroom Golem Egg", Color = Color3.fromRGB(110, 240, 215) },
	["Stormpeak Highlands"] = { Model = "Storm Griffin Egg", Color = Color3.fromRGB(255, 235, 90) },
} :: { [string]: AreaEgg }

-- How much rarer than its real hatch chance an animal is shown, per area (a
-- multiplier on the "1 in X": 1 shows the true odds). Rising with the areas,
-- so a later area's commonest animal still reads rarer than an earlier one's
-- best. Display only; it never changes what hatches.
AreasConfig.ODDS_SHOWN_MULTIPLIER = {
	GreenFields = 1,
	WetLands = 2,
	SandLands = 4,
	WildWoods = 8,
	FrozenLands = 15,
	LavaLands = 30,
	OceanDepths = 60,
	AncientLands = 120,
	CosmicLands = 250,
	CherryBlossom = 500,
	["Enchanted Mushroom Forest"] = 1_000,
	["Stormpeak Highlands"] = 2_000,
} :: { [string]: number }

-- Studs from one area's floor to the next one's. Taller than the tallest area's
-- scenery (AncientLands, 167), so there's open sky over each.
AreasConfig.AREA_HEIGHT = 400

-- Studs over the hub's floor the first area's decorations float (it can't sit
-- on the hub itself). tools/StackAreas.luau keeps a copy, and
-- ThrowConfig.MIN_HEIGHT is set to clear it.
AreasConfig.FIRST_LAYER_LIFT = 100

-- From the hub's floor to the top of the last area.
AreasConfig.TOTAL_HEIGHT = AreasConfig.AREA_HEIGHT * #AreasConfig.AreaOrder

-- The folder in Workspace.Functional of one invisible part per area lying on its
-- floor (admin teleports).
AreasConfig.FLOORS_NAME = "AreaFloors"

local areaIndex: { [string]: number } = {}
for index, area in AreasConfig.AreaOrder do
	areaIndex[area] = index
	assert(AreasConfig.ODDS_SHOWN_MULTIPLIER[area], `AreasConfig.ODDS_SHOWN_MULTIPLIER has no entry for "{area}"`)
end

local areaOfAnimal: { [string]: string } = {}
for area, animals in AreasConfig.Areas do
	for _, animal in animals do
		areaOfAnimal[animal.Name] = area
	end
end

function AreasConfig.GetAreaIndex(area: string): number?
	return areaIndex[area]
end

-- The area an animal hatches in, nil for one no area lists.
function AreasConfig.GetAreaOfAnimal(animalName: string): string?
	return areaOfAnimal[animalName]
end

-- Display name of an area key: "CherryBlossom" -> "Cherry Blossom".
function AreasConfig.DisplayName(area: string): string
	return (area:gsub("(%l)(%u)", "%1 %2"))
end

-- Studs above the hub's floor at which an area starts: its own floor.
function AreasConfig.GetAreaStart(area: string): number
	return ((areaIndex[area] or 1) - 1) * AreasConfig.AREA_HEIGHT
end

-- The area `height` studs above the hub's floor, clamped to the first and last.
-- A height exactly on a floor belongs to the area standing on it.
function AreasConfig.GetAreaAtHeight(height: number): string
	local index = math.floor(height / AreasConfig.AREA_HEIGHT) + 1
	return AreasConfig.AreaOrder[math.clamp(index, 1, #AreasConfig.AreaOrder)]
end

-- A weighted pick from `animals` (AreaAnimal entries). `weightOf` can scale an
-- entry's weight; returning 0 leaves it out.
local function PickWeighted(animals: { AreaAnimal }, weightOf: (AreaAnimal, number) -> number, rng: Random?): string
	local totalWeight = 0
	for index, animal in animals do
		totalWeight += weightOf(animal, index)
	end

	local roll = (if rng then rng:NextNumber() else math.random()) * totalWeight
	for index, animal in animals do
		local weight = weightOf(animal, index)
		roll -= weight
		if weight > 0 and roll <= 0 then
			return animal.Name
		end
	end
	return animals[1].Name
end

-- What `area`'s egg hatches, by weight (ThrowService).
function AreasConfig.RollAnimal(area: string, rng: Random?): string
	local animals = AreasConfig.Areas[area]
	assert(animals, `No animals configured for area "{area}"`)
	return PickWeighted(animals, function(animal)
		return animal.Weight
	end, rng)
end

-- The real chance (0..1) that `area`'s egg hatches `animalName`: its weight
-- over the area's total. 0 if the area doesn't list it.
function AreasConfig.GetHatchChance(area: string, animalName: string): number
	local animals = AreasConfig.Areas[area]
	if not animals then
		return 0
	end
	local total, weight = 0, 0
	for _, animal in animals do
		total += animal.Weight
		if animal.Name == animalName then
			weight = animal.Weight
		end
	end
	return if total > 0 then weight / total else 0
end

-- The X of the "1 in X" shown for hatching `animalName` from `area`'s egg:
-- the real odds times the area's ODDS_SHOWN_MULTIPLIER, rounded, at least 1.
-- Nil if the area doesn't list it.
function AreasConfig.GetShownOdds(area: string, animalName: string): number?
	local chance = AreasConfig.GetHatchChance(area, animalName)
	if chance <= 0 then
		return nil
	end
	return math.max(1, math.round(AreasConfig.ODDS_SHOWN_MULTIPLIER[area] / chance))
end

-- How many of an area's last (rarest) animals a reward's RareOdds boosts.
AreasConfig.RARE_ODDS_ANIMAL_COUNT = 2

-- Rewards never hand out an animal of this rarity; it only comes from a throw.
AreasConfig.REWARD_EXCLUDED_RARITY = "Eternal"

-- A weighted-random animal of `area` for a reward (daily, playtime, free gift).
-- rareOdds (optional, 1 = none) multiplies the weight of the area's
-- RARE_ODDS_ANIMAL_COUNT rarest rewardable animals.
function AreasConfig.RollRewardAnimal(area: string, rareOdds: number?): string
	local animals = AreasConfig.Areas[area]
	assert(animals, `No animals configured for area "{area}"`)

	-- Required here, not at the top: AnimalsConfig requires this module, and by
	-- the time anything rolls a reward both have finished loading.
	local AnimalsConfig = require(script.Parent.AnimalsConfig) :: any
	local rewardable = {}
	for _, animal in animals do
		if AnimalsConfig.GetRarity(animal.Name) ~= AreasConfig.REWARD_EXCLUDED_RARITY then
			table.insert(rewardable, animal)
		end
	end

	local firstBoosted = #rewardable - AreasConfig.RARE_ODDS_ANIMAL_COUNT + 1
	return PickWeighted(rewardable, function(animal, index)
		return if rareOdds and index >= firstBoosted then animal.Weight * rareOdds else animal.Weight
	end)
end

return AreasConfig
