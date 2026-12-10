--[[
	IndexService

	Backs the AnimalIndex UI: reports which animals a player has ever
	discovered (hatched at least once - see InventoryService.GrantAnimal) and
	which per-animal Cash/Speed rewards they've claimed, then validates and
	pays out a claim - one animal at a time, or every unclaimed one at once
	for the header's Claim All. Biome completion (every animal in the biome
	discovered) is what unlocks that biome's bat - BatsService asks
	IsBiomeComplete, and IndexConfig.GetAnimalsForArea derives "what animals
	live in this biome" from EggsConfig's egg pools, so this service never
	needs its own copy of that list.

	DiscoveredAnimals / ClaimedIndexRewards are tables, so Manager.SyncToClient
	never replicates them and the client can only pull them through GetStatus
	when the panel opens. The LeftIcons Index badge has to light up while the
	panel is closed, so this pushes a derived PlayerData.UnclaimedIndexRewards
	count (never saved - same trick as PlaytimeSessionStartedAt) on load, after
	every discovery and after every claim. Discovery goes through
	MarkDiscovered rather than a raw SetOwned so that push can't be missed.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local EggsConfig = require(ReplicatedStorage.Shared.Configs.EggsConfig)
local IndexConfig = require(ReplicatedStorage.Shared.Configs.IndexConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local ClaimShowcase = require(ReplicatedStorage.Shared.Modules.ClaimShowcase)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Services
local CurrencyService = require(ServerScriptService.Server.Currency.CurrencyService)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local TreadmillService = require(ServerScriptService.Server.Plot.TreadmillService)

local OWNED_CATEGORY = "ClaimedIndexRewards"
local DISCOVERED_CATEGORY = "DiscoveredAnimals"
local UNCLAIMED_KEY = "UnclaimedIndexRewards"

local IndexService = {}

local function getStatus(player: Player)
	local data = DataManager.GetData(player)
	return {
		Discovered = (data and data[DISCOVERED_CATEGORY]) or {},
		Claimed = (data and data[OWNED_CATEGORY]) or {},
	}
end

-- Every discovered animal that has a reward the player hasn't taken yet.
local function getUnclaimed(player: Player): { string }
	local data = DataManager.GetData(player)
	local discovered = data and data[DISCOVERED_CATEGORY]
	if not discovered then
		return {}
	end

	local unclaimed = {}
	for animalName, isDiscovered in discovered do
		if isDiscovered and IndexConfig.GetAnimalReward(animalName) and not DataManager.Owns(player, OWNED_CATEGORY, animalName) then
			table.insert(unclaimed, animalName)
		end
	end
	return unclaimed
end

local function pushUnclaimed(player: Player)
	DataManager.SyncToClient(player, UNCLAIMED_KEY, #getUnclaimed(player))
end

-- Exported: BatsService derives which bats a player can equip from this rather
-- than storing an unlock set, so the two can never disagree.
function IndexService.IsBiomeComplete(player: Player, area: string): boolean
	local animals = IndexConfig.GetAnimalsForArea(area)
	if #animals == 0 then
		return false
	end
	for _, animalName in animals do
		if not DataManager.Owns(player, DISCOVERED_CATEGORY, animalName) then
			return false
		end
	end
	return true
end

-- Exported: the furthest EggsConfig.AreaOrder area the player has discovered
-- at least one animal from - "how far they've got", which AreaEgg / AreaPet
-- rewards roll from (PlayerProgress). The first area before any discovery.
function IndexService.GetBestArea(player: Player): string
	for index = #EggsConfig.AreaOrder, 1, -1 do
		local area = EggsConfig.AreaOrder[index]
		for _, animalName in IndexConfig.GetAnimalsForArea(area) do
			if DataManager.Owns(player, DISCOVERED_CATEGORY, animalName) then
				return area
			end
		end
	end
	return EggsConfig.AreaOrder[1]
end

-- Exported: the one way an animal gets marked discovered (InventoryService.
-- GrantAnimal on hatch, GiftingService on receiving a pet), so the badge count
-- is re-pushed whenever a new reward becomes claimable.
function IndexService.MarkDiscovered(player: Player, animalName: string)
	if DataManager.Owns(player, DISCOVERED_CATEGORY, animalName) then
		return
	end
	DataManager.SetOwned(player, DISCOVERED_CATEGORY, animalName, true)
	pushUnclaimed(player)
end

-- Both claim paths pay out through here and nothing else calls it, so the two
-- toasts live here rather than being duplicated at each call site. A claim
-- grants two different things, so it says so - a single "claimed!" line left
-- the player with no idea what they'd just got. Unthrottled on purpose:
-- claiming two animals worth the same amount back to back has to show both.
local function grantRewards(player: Player, cash: number, speed: number)
	CurrencyService.Add(player, cash)
	DataManager.Add(player, "Speed", speed)
	TreadmillService.ApplySpeed(player)
	ClaimShowcase.Speed(player, speed)

	Notify.Send(player, "success", `+{NumberFormat.Format(cash)} Cash!`)
	Notify.Send(player, "success", `+{NumberFormat.Format(speed)} Speed!`)
end

local function claimAnimalReward(player: Player, animalName: string): boolean
	local reward = typeof(animalName) == "string" and IndexConfig.GetAnimalReward(animalName)
	if not reward then
		return false
	end

	if DataManager.Owns(player, OWNED_CATEGORY, animalName) then
		Notify.Send(player, "error", "You've already claimed this reward!")
		return false
	end

	if not DataManager.Owns(player, DISCOVERED_CATEGORY, animalName) then
		Notify.Send(player, "error", "Discover this animal first!")
		return false
	end

	DataManager.SetOwned(player, OWNED_CATEGORY, animalName, true)
	grantRewards(player, reward.Cash, reward.Speed)
	pushUnclaimed(player)

	return true
end

-- Sums every unclaimed reward and pays it out in one go. Each animal is marked
-- claimed before anything is granted, so a yielding grant can't be claimed
-- twice by a second press landing mid-way (same ordering PlaytimeRewardsService
-- uses).
local function claimAllAnimalRewards(player: Player): number
	local unclaimed = getUnclaimed(player)
	if #unclaimed == 0 then
		Notify.Send(player, "error", "No rewards to claim!")
		return 0
	end

	local totalCash, totalSpeed = 0, 0
	for _, animalName in unclaimed do
		local reward = IndexConfig.GetAnimalReward(animalName)
		DataManager.SetOwned(player, OWNED_CATEGORY, animalName, true)
		totalCash += reward.Cash
		totalSpeed += reward.Speed
	end

	grantRewards(player, totalCash, totalSpeed)
	pushUnclaimed(player)

	return #unclaimed
end

local function setupPlayer(player: Player)
	DataManager.YieldUntilLoadedOrReleased(player)
	if not player:IsDescendantOf(Players) then
		return
	end
	pushUnclaimed(player)
end

function IndexService.Start(Services)
	TreadmillService = Services.TreadmillService
	CurrencyService = Services.CurrencyService

	for _, player in Players:GetPlayers() do
		task.spawn(setupPlayer, player)
	end
	Players.PlayerAdded:Connect(function(player)
		task.spawn(setupPlayer, player)
	end)

	Net:Handle(RemoteConfig.AnimalIndex.GetStatus.Name, getStatus)
	Net:Handle(RemoteConfig.AnimalIndex.ClaimAnimalReward.Name, claimAnimalReward)
	Net:Handle(RemoteConfig.AnimalIndex.ClaimAllAnimalRewards.Name, claimAllAnimalRewards)
end

return IndexService
