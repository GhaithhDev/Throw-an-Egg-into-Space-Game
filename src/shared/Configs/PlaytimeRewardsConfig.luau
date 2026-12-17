--[[
	PlaytimeRewardsConfig

	Rewards unlocked by time spent in the current server session. Every tier
	is claimable independently once its Minutes have elapsed, and everything
	resets when the player joins a new server. Reward entries use the same
	shape as DailyRewardsConfig so both services grant them the same way.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DailyRewardsConfig = require(ReplicatedStorage.Shared.Configs.DailyRewardsConfig)

export type PlaytimeReward = DailyRewardsConfig.DailyReward
export type PlaytimeTier = { Minutes: number, Reward: PlaytimeReward }

local PlaytimeRewardsConfig = {}

-- Ascending by Minutes; the array index is the tier index sent over Claim.
-- Progress-scaled (see DailyRewardsConfig's reward kinds): every tier resets
-- on each join, so fixed late-game pets here were a free skip for anyone
-- willing to sit in a fresh server.
PlaytimeRewardsConfig.Tiers = {
	{ Minutes = 5, Reward = { Type = "CashMinutes", Minutes = 2, Amount = 5_000, Image = "rbxassetid://108701568917800" } },
	{ Minutes = 10, Reward = { Type = "PowerMinutes", Minutes = 3, Amount = 2_000, Image = "rbxassetid://100974275509385" } },
	{ Minutes = 15, Reward = { Type = "AreaPet" } },
	{ Minutes = 20, Reward = { Type = "CashMinutes", Minutes = 5, Amount = 10_000, Image = "rbxassetid://79110240248425" } },
	{ Minutes = 30, Reward = { Type = "PowerMinutes", Minutes = 5, Amount = 4_000, Image = "rbxassetid://100974275509385" } },
	{ Minutes = 45, Reward = { Type = "AreaPet", RareOdds = 3 } },
	{ Minutes = 60, Reward = { Type = "CashMinutes", Minutes = 10, Amount = 25_000, Image = "rbxassetid://81206330782536" } },
	{ Minutes = 90, Reward = { Type = "AreaPet", RareOdds = 5 } },
} :: { PlaytimeTier }

PlaytimeRewardsConfig.TierCount = #PlaytimeRewardsConfig.Tiers

PlaytimeRewardsConfig.Resolve = DailyRewardsConfig.Resolve
PlaytimeRewardsConfig.GetDisplay = DailyRewardsConfig.GetDisplay

return PlaytimeRewardsConfig
