local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local ClaimShowcase = require(ReplicatedStorage.Shared.Modules.ClaimShowcase)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local GroupRewardsConfig = require(ReplicatedStorage.Shared.Configs.GroupRewardsConfig)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local GroupService = game:GetService("GroupService")
local TreadmillService = require(ServerScriptService.Server.Plot.TreadmillService)

local OWNED_CATEGORY = "GroupRewards"
local REWARD_ID = "GroupJoinLike"

local GroupRewardsService = {}

local function hasClaimed(player: Player): boolean
	return DataManager.Owns(player, OWNED_CATEGORY, REWARD_ID)
end

local function getStatus(player: Player)
	return {
		InGroup = player:IsInGroupAsync(GroupRewardsConfig.GroupId),
		Claimed = hasClaimed(player),
	}
end

local function rewardPlayer(player: Player)
	DataManager.Add(player, "Speed", GroupRewardsConfig.SpeedRewardAmount)
	ClaimShowcase.Speed(player, GroupRewardsConfig.SpeedRewardAmount)
	Notify.Send(
		player,
		"success",
		`+{NumberFormat.Format(GroupRewardsConfig.SpeedRewardAmount)} Speed! Thanks for joining the group!`
	)
	TreadmillService.ApplySpeed(player)
end

local function claimReward(player: Player)
	if hasClaimed(player) then
		Notify.Send(player, "error", "You've already claimed this reward!")
		return
	end
	if not player:IsInGroup(GroupRewardsConfig.GroupId) then
		Notify.Send(player, "error", "Join the group first!")
		GroupService:PromptJoinAsync(player, GroupRewardsConfig.GroupId)
		return
	end

	DataManager.SetOwned(player, OWNED_CATEGORY, REWARD_ID, true)
	rewardPlayer(player)
end

function GroupRewardsService.Start(Services)
	TreadmillService = Services.TreadmillService
	if GroupRewardsConfig.GroupId == 0 then
		warn(
			"GroupRewardsService: GroupId has a placeholder value (0) - replace it in GroupRewardsConfig before shipping"
		)
	end

	Net:Handle("GetStatus", getStatus)
	Net:Handle("ClaimReward", claimReward)
end

return GroupRewardsService
