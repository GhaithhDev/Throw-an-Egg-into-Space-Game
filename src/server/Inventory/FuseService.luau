--[[
	FuseService

	Backend for the fuse station. Three backpack pets of the same species are
	consumed for one pet of that species, weighing their average weight times a
	uniform roll of FuseConfig.ROLL_MIN..ROLL_MAX.

	Weight grows with the cube of scale (WeightConfig weighs bounding-box
	volume), so the new pet's scale is solved from the target weight rather
	than the roll being applied to scale directly.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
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

local FuseService = {}

local rng = Random.new()

type FuseResult = { AnimalName: string, WeightKg: number, Roll: number, Mutation: string? }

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

-- Measured at the top of the normal scale roll: at the smallest roll some
-- animals weigh under WeightConfig.MIN_WEIGHT_KG and come back floored, which
-- would skew the solve. Capped there too, so repeated fusing can't grow a pet
-- past anything a base was sized for.
function FuseService.GetScaleForWeight(animalName: string, weightKg: number): number?
	local maxScale = AnimalsConfig.GetScaleForRoll(animalName, AnimalsConfig.SCALE_ROLL_MAX)
	local maxWeight = InventoryService.GetAnimalWeight(animalName, maxScale)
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

	if not (animalName and AnimalsConfig.Pets[animalName]) then
		return nil
	end

	local roll = rng:NextNumber(FuseConfig.ROLL_MIN, FuseConfig.ROLL_MAX)
	local targetWeight = (totalWeight / FuseConfig.PETS_REQUIRED) * (1 + roll)
	local scale = FuseService.GetScaleForWeight(animalName, targetWeight)
	if not scale then
		return nil
	end

	for _, animalId in animalIds do
		InventoryService.RemoveAnimal(player, animalId)
	end
	InventoryService.GrantAnimalAfter(player, animalName, scale, FuseConfig.REVEAL_DURATION + FuseConfig.REVEAL_GRANT_LAG, mutation)

	return {
		AnimalName = animalName,
		Mutation = mutation,
		WeightKg = InventoryService.GetAnimalWeight(animalName, scale) or targetWeight,
		Roll = roll,
	}
end

function FuseService.Start(Services)
	Net:Handle(RemoteConfig.Fuse.FusePets.Name, OnFusePets)
end

return FuseService
