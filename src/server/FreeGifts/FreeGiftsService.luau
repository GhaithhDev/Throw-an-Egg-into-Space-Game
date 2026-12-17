--[[
	FreeGiftsService

	Backs Main.Frames.FreeGifts. Each FreeGiftsConfig tier can be spun once its
	IntervalMinutes of session time have passed - counted from the join, then
	from its last spin. The timers live only in memory, so every session starts
	fresh. The server picks the entry; the client only animates the strip onto
	the entry it is told.

	The prize is paid FreeGiftsConfig.SpinSeconds later, as the strip lands, so
	the inventory can't give it away mid-spin. It is saved to FreeGiftPending
	at the spin, so a player who leaves before it lands is paid on their next
	join instead of losing it.

	AreaPet entries are rolled up front, re-rolled after every spin of
	their tier and whenever the player reaches a new area, so the panel always
	shows the exact pet a spin would pay.
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local DailyRewardsConfig = require(ReplicatedStorage.Shared.Configs.DailyRewardsConfig)
local FreeGiftsConfig = require(ReplicatedStorage.Shared.Configs.FreeGiftsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)
local RewardsService

local PENDING_KEY = "FreeGiftPending"
-- The client unlocks the button off its own countdown, which can run a hair
-- ahead of the server's clock.
local SPIN_GRACE_SECONDS = 1
-- Studio only, set on the Player instance from the command bar: the first
-- makes every tier ready, the second forces the pool entry a spin lands on.
local DEBUG_READY_ATTRIBUTE = "FreeGiftsDebugReady"
local DEBUG_ENTRY_ATTRIBUTE = "FreeGiftsDebugEntry"
local IS_STUDIO = RunService:IsStudio()

local FreeGiftsService = {}

-- [player][tierIndex][entryIndex] = the Pet that area entry will pay.
local rolled: { [Player]: { [number]: { [number]: DailyRewardsConfig.DailyReward } } } = {}
-- [player][tierIndex] = os.clock() the tier's wait started: the join, then
-- each spin of it.
local countingSince: { [Player]: { [number]: number } } = {}

local function isAreaReward(reward: DailyRewardsConfig.DailyReward): boolean
	return reward.Type == "AreaPet"
end

local function getRemaining(player: Player, tierIndex: number): number
	if IS_STUDIO and player:GetAttribute(DEBUG_READY_ATTRIBUTE) then
		return 0
	end
	local since = (countingSince[player] or {})[tierIndex] or os.clock()
	return math.max(0, since + FreeGiftsConfig.Tiers[tierIndex].IntervalMinutes * 60 - os.clock())
end

-- An entry that fails to roll is left out; spin() then pays the config entry,
-- which RewardsService.Grant rolls on the spot, so a bad roll never blocks a
-- spin.
local function rollTier(player: Player, tierIndex: number)
	local playerRolls = rolled[player]
	if not playerRolls or not DataManager.GetData(player) then
		return
	end

	local progress = RewardsService.GetProgress(player)
	local tierRolls = {}
	for entryIndex, entry in FreeGiftsConfig.Tiers[tierIndex].Pool do
		if isAreaReward(entry.Reward) then
			local ok, reward = pcall(RewardsService.RollReward, entry.Reward, progress)
			if ok then
				tierRolls[entryIndex] = reward
			else
				warn(`FreeGiftsService: couldn't roll tier {tierIndex} entry {entryIndex} for {player.Name}: {reward}`)
			end
		end
	end
	playerRolls[tierIndex] = tierRolls
end

local function rollAllTiers(player: Player)
	for tierIndex in FreeGiftsConfig.Tiers do
		rollTier(player, tierIndex)
	end
end

local function pickEntry(tier: FreeGiftsConfig.Tier): number
	local total = 0
	for _, entry in tier.Pool do
		total += entry.Weight
	end
	local roll = math.random() * total
	local cumulative = 0
	for entryIndex, entry in tier.Pool do
		cumulative += entry.Weight
		if roll <= cumulative then
			return entryIndex
		end
	end
	return #tier.Pool
end

local function getStatus(player: Player)
	if not DataManager.GetData(player) or not rolled[player] then
		return nil
	end
	-- Sent as plain arrays; sparse numeric keys don't survive the remote.
	local tiers = {}
	for tierIndex in FreeGiftsConfig.Tiers do
		local rolledEntries = {}
		for entryIndex, reward in rolled[player][tierIndex] or {} do
			table.insert(rolledEntries, { Entry = entryIndex, Name = reward.Name })
		end
		tiers[tierIndex] = { RemainingSeconds = getRemaining(player, tierIndex), Rolled = rolledEntries }
	end
	return { Tiers = tiers }
end

-- Takes a saved prize out of FreeGiftPending and pays it. Removed before
-- granting, so a grant that throws can't be paid a second time on rejoin.
local function payPending(player: Player, pendingId: string)
	if not DataManager.GetData(player) then
		return -- left before it landed; still in their save, paid next join
	end
	local pending = table.clone(DataManager.Get(player, PENDING_KEY) or {})
	local reward
	for index, entry in pending do
		if entry.Id == pendingId then
			reward = entry.Reward
			table.remove(pending, index)
			break
		end
	end
	if not reward then
		return
	end
	DataManager.Set(player, PENDING_KEY, pending)

	local ok, err = pcall(RewardsService.Grant, player, reward)
	if not ok then
		warn(`FreeGiftsService: paying a free gift to {player.Name} failed: {err}`)
	end
end

local function spin(player: Player, tierIndex: any)
	tierIndex = tonumber(tierIndex)
	if not tierIndex or tierIndex % 1 ~= 0 then
		return nil
	end
	local tier = FreeGiftsConfig.Tiers[tierIndex]
	if not tier or not DataManager.GetData(player) or not rolled[player] or not countingSince[player] then
		return nil
	end
	if getRemaining(player, tierIndex) > SPIN_GRACE_SECONDS then
		Notify.Send(player, "error", "That gift isn't ready yet!")
		return nil
	end

	local forcedEntry = IS_STUDIO and tonumber(player:GetAttribute(DEBUG_ENTRY_ATTRIBUTE))
	local entryIndex = if forcedEntry and tier.Pool[forcedEntry] then forcedEntry else pickEntry(tier)
	local reward = (rolled[player][tierIndex] or {})[entryIndex] or tier.Pool[entryIndex].Reward
	-- An area entry that never got its up-front roll is rolled now, so the
	-- saved prize and the label the strip announces are the same creature.
	if isAreaReward(reward) then
		reward = RewardsService.RollReward(reward, RewardsService.GetProgress(player))
	end
	if not RewardsService.IsValid(reward) then
		warn(`FreeGiftsService: Tiers[{tierIndex}].Pool[{entryIndex}] has an invalid reward - fix FreeGiftsConfig`)
		Notify.Send(player, "error", "That gift isn't available yet!")
		return nil
	end

	-- Nothing from here to the return yields, so a second request can't slip
	-- in between the cooldown check above and the restart below.
	countingSince[player][tierIndex] = os.clock()

	local pendingId = HttpService:GenerateGUID(false)
	local pending = table.clone(DataManager.Get(player, PENDING_KEY) or {})
	table.insert(pending, { Id = pendingId, Reward = reward })
	DataManager.Set(player, PENDING_KEY, pending)
	task.delay(FreeGiftsConfig.SpinSeconds, payPending, player, pendingId)

	rollTier(player, tierIndex)
	local _, label = DailyRewardsConfig.GetDisplay(reward)
	return { Entry = entryIndex, Reward = reward, Label = label }
end

local function setupPlayer(player: Player)
	rolled[player] = {}
	-- Recorded before the profile loads so a slow load doesn't cost wait time.
	local joinedAt = os.clock()
	local since = {}
	for tierIndex in FreeGiftsConfig.Tiers do
		since[tierIndex] = joinedAt
	end
	countingSince[player] = since

	DataManager.YieldUntilLoadedOrReleased(player)
	if not player:IsDescendantOf(Players) then
		return
	end

	-- Prizes from a spin whose strip never landed last session.
	for _, entry in table.clone(DataManager.Get(player, PENDING_KEY) or {}) do
		payPending(player, entry.Id)
	end
	rollAllTiers(player)
end

function FreeGiftsService.Start(Services)
	RewardsService = Services.RewardsService

	for _, player in Players:GetPlayers() do
		task.spawn(setupPlayer, player)
	end
	Players.PlayerAdded:Connect(function(player)
		task.spawn(setupPlayer, player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		rolled[player] = nil
		countingSince[player] = nil
	end)

	RewardsService.BestAreaChanged:Connect(rollAllTiers)

	Net:Handle(RemoteConfig.FreeGifts.GetStatus.Name, getStatus)
	Net:Handle(RemoteConfig.FreeGifts.Spin.Name, spin)
end

return FreeGiftsService
