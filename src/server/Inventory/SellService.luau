--[[
	SellService

	Backend for the sell booth. SellAnimalsController's panel fires SellSelected
	with the ids of the eggs and pets the player ticked; each id is looked up in
	the profile, so the client only ever chooses what to sell, never its price.
	The price is the same GetAnimalValue / GetEggValue figure InventoryService
	stamps on each Tool as SellValue for the panel to show.

	Placed BaseAnimals are out of scope: only InventoryEggs and InventoryAnimals
	are looked in, so an id from the base just doesn't match anything.
]]

--//Services
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local MutationsConfig = require(ReplicatedStorage.Shared.Configs.MutationsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local SellConfig = require(ReplicatedStorage.Shared.Configs.SellConfig)
local Tags = require(ReplicatedStorage.Shared.Configs.Tags)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local AnimalsService = require(ServerScriptService.Server.NPCs.AnimalsService)
local CurrencyService = require(ServerScriptService.Server.Currency.CurrencyService)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local InventoryService = require(ServerScriptService.Server.Inventory.InventoryService)

local SellService = {}

-- Uses the raw species rate rather than AnimalsService.GetAnimalMoneyPerSecond:
-- that applies Money2x, which is confined to passive income, and this pays
-- through CurrencyService.Add. A mutated animal sells for its mutation's
-- Multiplier times as much.
function SellService.GetAnimalValue(animalName: string, scale: number, mutation: string?): number
	local petConfig = AnimalsConfig.Pets[animalName]
	if not petConfig then
		return 0
	end

	return petConfig.MoneyPerSecond
		* AnimalsService.GetSizeMoneyMultiplier(animalName, scale)
		* SellConfig.PET_SECONDS_OF_INCOME
		* MutationsConfig.GetMultiplier(mutation)
end

-- EggScale is the same roll GetSizeMoneyMultiplier recovers out of a hatched
-- animal's Scale, so it stands in for the size multiplier directly here. A
-- mutated egg sells for its mutation's Multiplier times as much, like the
-- animal it would hatch.
function SellService.GetEggValue(eggName: string, eggScale: number, mutation: string?): number
	local animalName = AnimalsConfig.PetForEgg[eggName]
	local petConfig = animalName and AnimalsConfig.Pets[animalName]
	if not petConfig then
		return 0
	end

	return petConfig.MoneyPerSecond
		* eggScale
		* SellConfig.PET_SECONDS_OF_INCOME
		* SellConfig.EGG_FRACTION_OF_PET
		* MutationsConfig.GetMultiplier(mutation)
end

-- Under Server Authority a fired remote proves nothing about where the player
-- is standing, so the booth's own hitboxes are re-checked here.
local function IsNearSellBooth(player: Player): boolean
	local character = player.Character
	if not character then
		return false
	end

	local position = character:GetPivot().Position
	for _, hitbox in CollectionService:GetTagged(Tags.SellAnimalsHitbox) do
		if not hitbox:IsA("BasePart") then
			continue
		end
		if (hitbox.Position - position).Magnitude <= SellConfig.MAX_SELL_DISTANCE then
			return true
		end
	end

	return false
end

-- Ids are checked one at a time against the profile, and RemoveEgg /
-- RemoveAnimal return nil for anything already gone, so an unknown, duplicated
-- or stale id is simply skipped rather than paid for.
local function OnSellSelected(player: Player, itemIds: any): boolean
	if typeof(itemIds) ~= "table" or #itemIds == 0 or #itemIds > SellConfig.MAX_ITEMS_PER_SELL then
		return false
	end
	if not IsNearSellBooth(player) then
		Notify.Send(player, "error", "Get closer to the sell booth!")
		return false
	end

	local inventoryEggs = DataManager.Get(player, "InventoryEggs")
	local inventoryAnimals = DataManager.Get(player, "InventoryAnimals")
	if not inventoryEggs or not inventoryAnimals then
		return false
	end

	local total = 0
	local sold = 0
	for _, itemId in itemIds do
		if typeof(itemId) ~= "string" then
			continue
		end

		if inventoryEggs[itemId] then
			local removed = InventoryService.RemoveEgg(player, itemId)
			if removed then
				total += SellService.GetEggValue(removed.EggName, removed.EggScale, removed.Mutation)
				sold += 1
			end
		elseif inventoryAnimals[itemId] then
			local removed = InventoryService.RemoveAnimal(player, itemId)
			if removed then
				total += SellService.GetAnimalValue(removed.AnimalName, removed.Scale, removed.Mutation)
				sold += 1
			end
		end
	end

	if sold == 0 then
		Notify.Send(player, "error", "Nothing to sell!")
		return false
	end

	CurrencyService.Add(player, total)
	Notify.Send(player, "success", `Sold {sold} item{sold == 1 and "" or "s"} for ${NumberFormat.Format(total)}!`)
	return true
end

function SellService.Start()
	Net:Handle(RemoteConfig.Inventory.SellSelected.Name, OnSellSelected)
end

return SellService
