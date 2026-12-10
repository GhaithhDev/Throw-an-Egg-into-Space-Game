local BaseUpgradesConfig = {}

BaseUpgradesConfig.MAX_LEVEL = 15 -- matches ServerAssets.Plots.PlotLevel1..15

-- Player attribute holding how many entries PlayerData.BaseAnimals has - the
-- number AnimalCapacity is checked against. The table itself never replicates,
-- and the plot's BaseAnimals folder undercounts while a base pet is ridden
-- (its model leaves the base, its slot doesn't), so this is the client's only
-- exact copy. Written by AnimalsService.SyncBaseAnimalCount.
BaseUpgradesConfig.BASE_ANIMAL_COUNT_ATTRIBUTE = "BaseAnimalCount"

-- UpgradeCost = Cash cost to upgrade INTO that level (level 1 has none - it's
-- the starting level). AnimalCapacity = max entries PlayerData.BaseAnimals
-- can hold at that level (enforced in AnimalsService.ValidatePlaceAnimal).
-- Costs are spread so about two levels land in each area (comment = the area
-- a player is usually in when they buy it), keeping a cash sink all game.
BaseUpgradesConfig.Levels = {
	[1] = { AnimalCapacity = 5 },
	[2] = { UpgradeCost = 12_000, AnimalCapacity = 8 }, -- GreenFields
	[3] = { UpgradeCost = 50_000, AnimalCapacity = 9 }, -- GreenFields
	[4] = { UpgradeCost = 150_000, AnimalCapacity = 10 }, -- WetLands
	[5] = { UpgradeCost = 400_000, AnimalCapacity = 11 }, -- WetLands
	[6] = { UpgradeCost = 1_000_000, AnimalCapacity = 13 }, -- SandLands
	[7] = { UpgradeCost = 2_500_000, AnimalCapacity = 14 }, -- SandLands
	[8] = { UpgradeCost = 6_000_000, AnimalCapacity = 15 }, -- WildWoods
	[9] = { UpgradeCost = 15_000_000, AnimalCapacity = 16 }, -- WildWoods
	[10] = { UpgradeCost = 50_000_000, AnimalCapacity = 17 }, -- FrozenLands
	[11] = { UpgradeCost = 150_000_000, AnimalCapacity = 18 }, -- FrozenLands
	[12] = { UpgradeCost = 400_000_000, AnimalCapacity = 19 }, -- LavaLands
	[13] = { UpgradeCost = 1_200_000_000, AnimalCapacity = 20 }, -- LavaLands
	[14] = { UpgradeCost = 4_000_000_000, AnimalCapacity = 22 }, -- OceanDepths
	[15] = { UpgradeCost = 12_000_000_000, AnimalCapacity = 24 }, -- AncientLands
}

return BaseUpgradesConfig
