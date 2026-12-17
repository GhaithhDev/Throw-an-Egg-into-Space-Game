--[[
	DailyRewardsService

	Backs the DailyRewards UI: derives the player's streak state from two
	profile fields (DailyRewardStreak, DailyRewardLastClaimAt), reports it to
	the client, and validates + pays out a claim. Rewards, cooldown and reset
	windows all come from DailyRewardsConfig; the client only sends a day
	number.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local DailyRewardsConfig = require(ReplicatedStorage.Shared.Configs.DailyRewardsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)
local TutorialService = require(ServerScriptService.Server.Tutorial.TutorialService)
local RewardsService

local DailyRewardsService = {}

-- The concrete pet each AreaPet day will pay, decided up front
-- so the card can show exactly what is coming. Session-only: a new join
-- re-rolls every day still unclaimed in the cycle. Only the area kinds appear
-- here - Cash and Power days stay scaled and are resolved client-side against
-- PlayerProgress.
local rolled: { [Player]: { [number]: DailyRewardsConfig.DailyReward } } = {}

-- Single source of truth for "where is this player in the cycle", used by
-- both remotes so the UI and the claim check can never disagree.
local function getState(player: Player)
	local lastClaimAt = DataManager.Get(player, "DailyRewardLastClaimAt") or 0
	local streak = DataManager.Get(player, "DailyRewardStreak") or 0
	local now = os.time()
	local elapsed = now - lastClaimAt

	if lastClaimAt > 0 and elapsed >= DailyRewardsConfig.StreakResetSeconds and streak > 0 then
		streak = 0
		DataManager.Set(player, "DailyRewardStreak", 0)
	end

	local canClaim = lastClaimAt == 0 or elapsed >= DailyRewardsConfig.ClaimCooldownSeconds
	if canClaim and streak >= DailyRewardsConfig.DayCount then
		streak = 0
	end

	return {
		ClaimedCount = streak,
		Day = canClaim and streak + 1 or 0,
		CanClaim = canClaim,
		SecondsUntilClaim = canClaim and 0 or (lastClaimAt + DailyRewardsConfig.ClaimCooldownSeconds - now),
	}
end

local function isAreaReward(reward: DailyRewardsConfig.DailyReward): boolean
	return reward.Type == "AreaPet"
end

-- (Re)rolls every area day still ahead of the player in this cycle, from the
-- area they are in right now. Days already claimed keep the roll they were paid
-- from, and a day that fails to roll is left out - claim() falls back to the
-- config entry, so a bad roll can never block a reward.
local function rollDays(player: Player)
	local playerRolls = rolled[player]
	if not playerRolls or not DataManager.GetData(player) then
		return
	end

	local claimedCount = getState(player).ClaimedCount
	local progress = RewardsService.GetProgress(player)
	for day, reward in DailyRewardsConfig.Rewards do
		if isAreaReward(reward) and day > claimedCount then
			local ok, result = pcall(RewardsService.RollReward, reward, progress)
			if ok then
				playerRolls[day] = result
			else
				warn(`DailyRewardsService: couldn't roll day {day} for {player.Name}: {result}`)
			end
		end
	end
end

local function setupPlayer(player: Player)
	rolled[player] = {}

	DataManager.YieldUntilLoadedOrReleased(player)
	if not player:IsDescendantOf(Players) then
		return
	end

	-- Needs the profile: the roll is made from the area the player has reached,
	-- and it skips the days they've already claimed in this cycle.
	rollDays(player)
end

local function getStatus(player: Player)
	if not DataManager.GetData(player) then
		return nil
	end
	local state = getState(player)
	-- Sent as a plain array; sparse numeric keys don't survive the remote. Only
	-- the name travels - every rolled day is a pet.
	local rolledDays = {}
	for day, reward in rolled[player] or {} do
		table.insert(rolledDays, { Day = day, Name = reward.Name })
	end
	return {
		ClaimedCount = state.ClaimedCount,
		Day = state.Day,
		CanClaim = state.CanClaim,
		SecondsUntilClaim = state.SecondsUntilClaim,
		RolledDays = rolledDays,
	}
end

-- Whether a claim would succeed right now - the tutorial's DailyReward step skips
-- itself when it wouldn't (a returning player still on cooldown).
function DailyRewardsService.CanClaim(player: Player): boolean
	local state = getStatus(player)
	return state ~= nil and state.CanClaim
end

local function claim(player: Player, day: any): boolean
	day = tonumber(day)
	if not day or not DataManager.GetData(player) then
		return false
	end

	local state = getState(player)
	if not state.CanClaim then
		Notify.Send(player, "error", "Your next reward isn't ready yet!")
		return false
	end
	if day ~= state.Day then
		Notify.Send(player, "error", "That day isn't available yet!")
		return false
	end

	-- The roll the card has been showing is what gets paid, so the two can't
	-- disagree. Only area days are rolled; the rest use the config entry and
	-- stay progress-scaled at grant time.
	local reward = (rolled[player] or {})[day] or DailyRewardsConfig.Rewards[day]
	if not reward or not RewardsService.IsValid(reward) then
		warn(`DailyRewardsService: Rewards[{day}] is missing or invalid - fix DailyRewardsConfig`)
		Notify.Send(player, "error", "That reward isn't available yet!")
		return false
	end

	DataManager.Set(player, "DailyRewardStreak", state.ClaimedCount + 1)
	DataManager.Set(player, "DailyRewardLastClaimAt", os.time())
	local label = RewardsService.Grant(player, reward)

	Notify.Send(player, "success", `Day {day} reward claimed: {label}!`)
	Net:RemoteEvent(RemoteConfig.Notifications.Confetti.Name):FireClient(player)
	TutorialService.CompleteSection(player, "DailyReward")
	return true
end

function DailyRewardsService.Start(Services)
	RewardsService = Services.RewardsService

	for _, player in Players:GetPlayers() do
		task.spawn(setupPlayer, player)
	end
	Players.PlayerAdded:Connect(function(player)
		task.spawn(setupPlayer, player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		rolled[player] = nil
	end)

	-- Reaching a new area upgrades every day still to come, so the cards never
	-- offer a reward from an area the player has already left behind.
	RewardsService.BestAreaChanged:Connect(rollDays)

	Net:Handle(RemoteConfig.DailyRewards.GetStatus.Name, getStatus)
	Net:Handle(RemoteConfig.DailyRewards.Claim.Name, claim)
end

return DailyRewardsService
