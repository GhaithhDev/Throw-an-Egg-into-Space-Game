--[[
	RewardsService

	Pays out the reward shape DailyRewardsService, PlaytimeRewardsService and
	FreeGiftsService share (DailyRewardsConfig.DailyReward), including the progress-scaled kinds
	(CashMinutes, PowerMinutes, AreaPet), and owns the numbers those
	kinds - and PacksConfig's Shop packs - are sized from (PlayerProgress).

	GetProgress computes them fresh for every grant. The same numbers are also
	pushed once a second as never-saved PlayerData values (only an actual change
	replicates), so a card or tile label the client draws with
	PlayerProgress.Read matches what the server pays.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local DailyRewardsConfig = require(ReplicatedStorage.Shared.Configs.DailyRewardsConfig)

--//Modules
local ClaimShowcase = require(ReplicatedStorage.Shared.Modules.ClaimShowcase)
local PlayerProgress = require(ReplicatedStorage.Shared.Modules.PlayerProgress)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)
local CurrencyService
local IndexService
local InventoryService
local MoneyBoostService
local PowerBoostService
local TrainingService

local PUSH_INTERVAL = 1 -- seconds between PlayerProgress pushes

local RewardsService = {}

-- Fires (player, newArea) when a player's BestArea moves on. GetBestArea walks
-- AreaOrder backwards over a set that only grows, so every fire is an upgrade -
-- what the daily/playtime services re-roll their unclaimed rewards from.
local bestAreaChanged = Instance.new("BindableEvent")
RewardsService.BestAreaChanged = bestAreaChanged.Event

local lastBestArea: { [Player]: string } = {}

-- Both per-second figures are deliberately the *base* rates, with timed boosts
-- left out: a reward sized off a boosted rate would pay double for as long as
-- the boost ran, and players would learn to save their claims for it.
function RewardsService.GetProgress(player: Player): PlayerProgress.Progress
	return {
		IncomePerSecond = CurrencyService.GetBaseIncomePerSecond(player),
		PowerPerSecond = TrainingService.GetBasePowerPerSecond(player),
		BestArea = IndexService.GetBestArea(player),
	}
end

-- Whether a configured reward can be paid at all - a typo'd name or a missing
-- amount is a config bug the claim should refuse rather than half-grant.
function RewardsService.IsValid(reward: DailyRewardsConfig.DailyReward): boolean
	if reward.Type == "Cash" or reward.Type == "Power" then
		return type(reward.Amount) == "number" and reward.Amount > 0
	elseif reward.Type == "CashMinutes" or reward.Type == "PowerMinutes" then
		return type(reward.Minutes) == "number" and reward.Minutes > 0 and type(reward.Amount) == "number"
	elseif reward.Type == "MoneyBoost" or reward.Type == "PowerBoost" then
		return type(reward.DurationMinutes) == "number"
			and reward.DurationMinutes > 0
			and (reward.Multiplier == nil or (type(reward.Multiplier) == "number" and reward.Multiplier > 1))
	elseif reward.Type == "Pet" then
		return reward.Name ~= nil and AnimalsConfig.Pets[reward.Name] ~= nil
	elseif reward.Type == "AreaPet" then
		return reward.RareOdds == nil or (type(reward.RareOdds) == "number" and reward.RareOdds > 0)
	end
	return false
end

-- The concrete reward an AreaPet pays if it were claimed right now, so the
-- card can show that exact animal instead of a generic area name.
-- Every other kind comes back from Resolve unchanged - CashMinutes and
-- PowerMinutes deliberately stay scaled, since their cards track income live.
--
-- The scale is deliberately not rolled here: a card only shows a name and an
-- image, so Grant still rolls it fresh at claim time.
function RewardsService.RollReward(
	reward: DailyRewardsConfig.DailyReward,
	progress: PlayerProgress.Progress
): DailyRewardsConfig.DailyReward
	local resolved = DailyRewardsConfig.Resolve(reward, progress)
	if resolved.Type ~= "AreaPet" then
		return resolved
	end
	return { Type = "Pet", Name = AreasConfig.RollRewardAnimal(resolved.Area, resolved.RareOdds) }
end

-- Pays the reward as it resolves for this player right now and returns the
-- label of what they actually got (the rolled pet by name), for the
-- claim toast.
function RewardsService.Grant(player: Player, reward: DailyRewardsConfig.DailyReward): string
	local resolved = DailyRewardsConfig.Resolve(reward, RewardsService.GetProgress(player))

	if resolved.Type == "Cash" then
		CurrencyService.Add(player, resolved.Amount)
	elseif resolved.Type == "Power" then
		DataManager.Add(player, "Power", resolved.Amount)
		ClaimShowcase.Power(player, resolved.Amount)
	elseif resolved.Type == "MoneyBoost" then
		MoneyBoostService.Grant(player, resolved.DurationMinutes, resolved.Multiplier)
	elseif resolved.Type == "PowerBoost" then
		PowerBoostService.Grant(player, resolved.DurationMinutes, resolved.Multiplier)
	elseif resolved.Type == "Pet" then
		local scale = resolved.Scale or AnimalsConfig.GetScaleForRoll(resolved.Name, AnimalsConfig.RollScale())
		InventoryService.GrantAnimal(player, resolved.Name, scale)
	elseif resolved.Type == "AreaPet" then
		local animalName = AreasConfig.RollRewardAnimal(resolved.Area, resolved.RareOdds)
		InventoryService.GrantAnimal(player, animalName, AnimalsConfig.GetScaleForRoll(animalName, AnimalsConfig.RollScale()))
		resolved = { Type = "Pet", Name = animalName }
	end

	local _, label = DailyRewardsConfig.GetDisplay(resolved)
	return label
end

local function pushProgress(player: Player)
	if not DataManager.GetData(player) then
		return -- profile not loaded yet (or already released)
	end
	local progress = RewardsService.GetProgress(player)

	-- Fired before the values replicate, and BindableEvent handlers run
	-- synchronously, so the re-rolled rewards are already in place by the time
	-- a client reacts to the new BestArea and re-asks for its status. Nothing
	-- fires on the first push: that is the area the rewards were rolled from at
	-- join, not a move.
	local previous = lastBestArea[player]
	lastBestArea[player] = progress.BestArea
	if previous and previous ~= progress.BestArea then
		bestAreaChanged:Fire(player, progress.BestArea)
	end

	for _, key in PlayerProgress.KEYS do
		DataManager.SyncToClient(player, key, (progress :: any)[key])
	end
end

function RewardsService.Start(Services)
	CurrencyService = Services.CurrencyService
	IndexService = Services.IndexService
	InventoryService = Services.InventoryService
	MoneyBoostService = Services.MoneyBoostService
	PowerBoostService = Services.PowerBoostService
	TrainingService = Services.TrainingService

	Players.PlayerRemoving:Connect(function(player)
		lastBestArea[player] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(PUSH_INTERVAL)
			for _, player in Players:GetPlayers() do
				-- One bad player (or a service still starting) mustn't stop the loop for everyone.
				local ok, err = pcall(pushProgress, player)
				if not ok then
					warn(`RewardsService: couldn't push progress for {player.Name}: {err}`)
				end
			end
		end
	end)
end

return RewardsService
