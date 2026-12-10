--[[
	FuseService

	Backend for the fuse station. Three backpack pets of the same species are
	consumed for one egg of that species, weighing their average weight times a
	uniform roll of FuseConfig.ROLL_MIN..ROLL_MAX.

	Weight grows with the cube of scale (WeightConfig weighs bounding-box
	volume), so the egg's scale is solved from the target weight rather than
	the roll being applied to scale directly.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local EggsConfig = require(ReplicatedStorage.Shared.Configs.EggsConfig)
local FuseConfig = require(ReplicatedStorage.Shared.Configs.FuseConfig)
local MutationsConfig = require(ReplicatedStorage.Shared.Configs.MutationsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)
local InventoryService = require(ServerScriptService.Server.Inventory.InventoryService)
local SpawnsEggsService = require(ServerScriptService.Server.Eggs.SpawnsEggsService)

local FuseService = {}

local rng = Random.new()

-- Mutation: the best mutation among the fused pets, which the egg keeps, so
-- fusing never throws a mutation away.
type FuseResult = { EggName: string, WeightKg: number, Roll: number, Mutation: string? }

local function IsAtFuseStation(player: Player): boolean
	local character = player.Character
	local openFrames = Workspace:FindFirstChild("Functional") and Workspace.Functional:FindFirstChild("OpenFrames")
	local zone = openFrames and openFrames:FindFirstChild(FuseConfig.STATION_NAME)
	if not (character and zone and zone:IsA("BasePart")) then
		return false
	end

	local reach = zone.Size.Magnitude / 2 + FuseConfig.STATION_SLACK
	return (character:GetPivot().Position - zone.Position).Magnitude <= reach
end

-- Measured at the top of the normal scale roll: at scale 1 most egg templates
-- weigh under WeightConfig.MIN_WEIGHT_KG and come back floored, which would
-- skew the solve. Capped there too, so repeated fusing can't grow an egg past
-- anything a base was sized for.
function FuseService.GetEggScaleForWeight(eggName: string, weightKg: number): number?
	local maxScale = EggsConfig.GLOBAL_SCALE_MAX
	local maxWeight = SpawnsEggsService.GetEggWeight(eggName, maxScale)
	if not maxWeight or maxWeight <= 0 then
		return nil
	end
	return math.min(maxScale * (weightKg / maxWeight) ^ (1 / 3), maxScale)
end

-- Every check runs before anything is removed, and nothing between the checks
-- and the grant yields, so a refused fuse never costs the player a pet.
local function OnFusePets(player: Player, animalIds: any): FuseResult?
	if typeof(animalIds) ~= "table" or #animalIds ~= FuseConfig.PETS_REQUIRED then
		return nil
	end

	if not IsAtFuseStation(player) then
		Notify.Send(player, "error", "Get closer to the fuse station!")
		return nil
	end

	local inventoryAnimals = DataManager.Get(player, "InventoryAnimals")
	if not inventoryAnimals or not player:FindFirstChildOfClass("Backpack") then
		return nil
	end

	local animalName: string? = nil
	local mutation: string? = nil
	local totalWeight = 0
	local seen = {}
	for _, animalId in animalIds do
		if typeof(animalId) ~= "string" or seen[animalId] then
			return nil
		end
		seen[animalId] = true

		local entry = inventoryAnimals[animalId]
		if not entry then
			Notify.Send(player, "error", "Those pets aren't in your backpack anymore!")
			return nil
		end
		if animalName and entry.AnimalName ~= animalName then
			Notify.Send(player, "error", "All 3 pets must be the same!")
			return nil
		end
		animalName = entry.AnimalName
		mutation = MutationsConfig.Best(mutation, MutationsConfig.Clean(entry.Mutation))

		local weight = InventoryService.GetAnimalWeight(entry.AnimalName, entry.Scale)
		if not weight then
			return nil
		end
		totalWeight += weight
	end

	local petConfig = animalName and AnimalsConfig.Pets[animalName]
	local eggName = petConfig and petConfig.HatchesFrom
	if not eggName then
		return nil
	end

	local roll = rng:NextNumber(FuseConfig.ROLL_MIN, FuseConfig.ROLL_MAX)
	local targetWeight = (totalWeight / FuseConfig.PETS_REQUIRED) * (1 + roll)
	local eggScale = FuseService.GetEggScaleForWeight(eggName, targetWeight)
	if not eggScale then
		return nil
	end

	for _, animalId in animalIds do
		InventoryService.RemoveAnimal(player, animalId)
	end
	InventoryService.GrantEggAfter(player, eggName, eggScale, FuseConfig.REVEAL_DURATION + FuseConfig.REVEAL_GRANT_LAG, mutation)

	return {
		EggName = eggName,
		Mutation = mutation,
		WeightKg = SpawnsEggsService.GetEggWeight(eggName, eggScale) or targetWeight,
		Roll = roll,
	}
end

function FuseService.Start(Services)
	Net:Handle(RemoteConfig.Fuse.FusePets.Name, OnFusePets)
end

return FuseService
