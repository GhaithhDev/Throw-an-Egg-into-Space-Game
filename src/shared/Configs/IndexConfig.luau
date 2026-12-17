local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)

local IndexConfig = {}

-- Cash/Power granted once per animal, claimable after it's been discovered.
-- Derived from the animal's MoneyPerSecond so a new animal needs no entry
-- here: Chicken (10/s) pays 1,500 cash / 10 Power, Kraken (250,000/s) pays
-- 37.5M / 250K. Cash is 2.5 min of that animal's base income - a nice bump,
-- not a skip (at 1,000 GreenFields alone paid more than its first 40 min of
-- upgrades cost). Power is about one area ahead of where the animal lives
-- (ThrowConfig.AREA_POWER): at 10 a first Kraken reached three areas past
-- its own.
IndexConfig.CASH_PER_MPS = 150
IndexConfig.POWER_PER_MPS = 1

function IndexConfig.GetAnimalReward(animalName: string): { Cash: number, Power: number }?
	local moneyPerSecond = AnimalsConfig.GetMoneyPerSecond(animalName)
	if not moneyPerSecond then
		return nil
	end
	return {
		Cash = moneyPerSecond * IndexConfig.CASH_PER_MPS,
		Power = moneyPerSecond * IndexConfig.POWER_PER_MPS,
	}
end

-- AnimalIndex.Biomes.BiomesList's button names don't all match
-- AreasConfig.AreaOrder's keys casing-for-casing ("Wetlands" button vs
-- "WetLands" key) - this is the one translation point, so nothing else in
-- the codebase has to special-case it.
IndexConfig.BiomeButtonToArea = {
	GreenFields = "GreenFields",
	Wetlands = "WetLands",
	SandLands = "SandLands",
	WildWoods = "WildWoods",
	FrozenLands = "FrozenLands",
	LavaLands = "LavaLands",
	OceanDepths = "OceanDepths",
	AncientLands = "AncientLands",
	CosmicLands = "CosmicLands",
	CherryBlossom = "CherryBlossom",
	["Enchanted Mushroom Forest"] = "Enchanted Mushroom Forest",
	["Stormpeak Highlands"] = "Stormpeak Highlands",
}

-- The animals of a biome, weakest first - the single place both server
-- (completion/reward checks) and client (populating Content) resolve "what
-- animals live here".
function IndexConfig.GetAnimalsForArea(area: string): { string }
	return AreasConfig.AnimalsPerArea[area] or {}
end

return IndexConfig
