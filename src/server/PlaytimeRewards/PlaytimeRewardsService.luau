--[[
	PlaytimeRewardsService

	Backs the PlaytimeRewards UI. Session time and claimed tiers live only in
	memory (reset on every join). The session start is pushed to the client
	once as a replicated scalar so it can count locally; claims are validated
	against the server's own record, never the client's clock.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

--//Configs
local PlaytimeRewardsConfig = require(ReplicatedStorage.Shared.Configs.PlaytimeRewardsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)
local RewardsService

local STARTED_AT_KEY = "PlaytimeSessionStartedAt"
-- Studio only: subtracts seconds from the session start so tiers can be
-- tested without waiting. Set on the Player instance from the command bar.
local DEBUG_OFFSET_ATTRIBUTE = "PlaytimeDebugOffsetSeconds"
local CLAIM_GRACE_SECONDS = 1
local IS_STUDIO = RunService:IsStudio()

local PlaytimeRewardsService = {}

local sessionStartedAt: { [Player]: number } = {}
local claimed: { [Player]: { [number]: boolean } } = {}
-- The concrete pet each AreaPet tier will pay, decided up front
-- so the card can show exactly what is coming. Session-only like the two above:
-- a new join re-rolls everything. Only the area kinds appear here - Cash and
-- Power tiers stay scaled and are resolved client-side against PlayerProgress.
local rolled: { [Player]: { [number]: PlaytimeRewardsConfig.PlaytimeReward } } = {}

local function getStartedAt(player: Player): number?
	local startedAt = sessionStartedAt[player]
	if not startedAt then
		return nil
	end
	if IS_STUDIO then
		startedAt -= tonumber(player:GetAttribute(DEBUG_OFFSET_ATTRIBUTE)) or 0
	end
	return startedAt
end

local function getElapsed(player: Player): number
	local startedAt = getStartedAt(player)
	return startedAt and Workspace:GetServerTimeNow() - startedAt or 0
end

local function isAreaReward(reward: PlaytimeRewardsConfig.PlaytimeReward): boolean
	return reward.Type == "AreaPet"
end

-- (Re)rolls every area tier the player hasn't claimed yet, from the area they
-- are in right now. Claimed tiers keep the roll they were paid from, and a tier
-- that fails to roll is simply left out - claim() falls back to the config
-- entry, so a bad roll can never block a reward.
local function rollTiers(player: Player)
	local playerRolls = rolled[player]
	local playerClaims = claimed[player]
	if not playerRolls or not playerClaims or not DataManager.GetData(player) then
		return
	end

	local progress = RewardsService.GetProgress(player)
	for tierIndex, tier in PlaytimeRewardsConfig.Tiers do
		if isAreaReward(tier.Reward) and not playerClaims[tierIndex] then
			local ok, reward = pcall(RewardsService.RollReward, tier.Reward, progress)
			if ok then
				playerRolls[tierIndex] = reward
			else
				warn(`PlaytimeRewardsService: couldn't roll tier {tierIndex} for {player.Name}: {reward}`)
			end
		end
	end
end

local function getStatus(player: Player)
	local startedAt = getStartedAt(player)
	if not startedAt or not DataManager.GetData(player) then
		return nil
	end
	-- Sent as plain arrays; sparse numeric keys don't survive the remote.
	local claimedTiers = {}
	for tierIndex in claimed[player] or {} do
		table.insert(claimedTiers, tierIndex)
	end
	-- Only the name travels - every rolled tier is a pet.
	local rolledTiers = {}
	for tierIndex, reward in rolled[player] or {} do
		table.insert(rolledTiers, { Tier = tierIndex, Name = reward.Name })
	end
	return {
		StartedAt = startedAt,
		ElapsedSeconds = Workspace:GetServerTimeNow() - startedAt,
		ClaimedTiers = claimedTiers,
		RolledTiers = rolledTiers,
	}
end

local function claim(player: Player, tierIndex: any): boolean
	tierIndex = tonumber(tierIndex)
	if not tierIndex or tierIndex % 1 ~= 0 then
		return false
	end
	local playerClaims = claimed[player]
	if not playerClaims or not sessionStartedAt[player] or not DataManager.GetData(player) then
		return false
	end

	local tier = PlaytimeRewardsConfig.Tiers[tierIndex]
	if not tier then
		return false
	end
	if playerClaims[tierIndex] then
		Notify.Send(player, "error", "You already claimed that reward!")
		return false
	end
	if getElapsed(player) + CLAIM_GRACE_SECONDS < tier.Minutes * 60 then
		Notify.Send(player, "error", "That reward isn't ready yet!")
		return false
	end
	-- The roll the card has been showing all session is what gets paid, so the
	-- two can't disagree. Only area tiers are rolled; the rest use the config
	-- entry and stay progress-scaled at grant time.
	local reward = (rolled[player] or {})[tierIndex] or tier.Reward
	if not RewardsService.IsValid(reward) then
		warn(`PlaytimeRewardsService: Tiers[{tierIndex}] has an invalid reward - fix PlaytimeRewardsConfig`)
		Notify.Send(player, "error", "That reward isn't available yet!")
		return false
	end

	-- Marked before granting so a yielding grant can't be claimed twice.
	playerClaims[tierIndex] = true
	local label = RewardsService.Grant(player, reward)

	Notify.Send(player, "success", `{tier.Minutes} min reward claimed: {label}!`)
	Net:RemoteEvent(RemoteConfig.Notifications.Confetti.Name):FireClient(player)
	return true
end

local function pushStartedAt(player: Player)
	local startedAt = getStartedAt(player)
	if startedAt then
		DataManager.SyncToClient(player, STARTED_AT_KEY, startedAt)
	end
end

local function setupPlayer(player: Player)
	-- Recorded before the profile loads so a slow load doesn't cost playtime.
	sessionStartedAt[player] = Workspace:GetServerTimeNow()
	claimed[player] = {}
	rolled[player] = {}

	DataManager.YieldUntilLoadedOrReleased(player)
	if not player:IsDescendantOf(Players) then
		return
	end

	-- Needs the profile: the roll is made from the area the player has reached.
	rollTiers(player)
	pushStartedAt(player)
	if IS_STUDIO then
		player:GetAttributeChangedSignal(DEBUG_OFFSET_ATTRIBUTE):Connect(function()
			pushStartedAt(player)
		end)
	end
end

function PlaytimeRewardsService.Start(Services)
	RewardsService = Services.RewardsService

	for _, player in Players:GetPlayers() do
		task.spawn(setupPlayer, player)
	end
	Players.PlayerAdded:Connect(function(player)
		task.spawn(setupPlayer, player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		sessionStartedAt[player] = nil
		claimed[player] = nil
		rolled[player] = nil
	end)

	-- Reaching a new area upgrades everything still to come, so the cards never
	-- offer a reward from an area the player has already left behind.
	RewardsService.BestAreaChanged:Connect(rollTiers)

	Net:Handle(RemoteConfig.PlaytimeRewards.GetStatus.Name, getStatus)
	Net:Handle(RemoteConfig.PlaytimeRewards.Claim.Name, claim)
end

return PlaytimeRewardsService
