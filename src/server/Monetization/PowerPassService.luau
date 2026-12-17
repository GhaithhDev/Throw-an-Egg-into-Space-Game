--[[
	PowerPassService

	Purchasing/ownership for the permanent PowerPass tiers is fully handled
	by the generic ShopService (RequestGamePassPurchase/GetShopStatus already
	loop over any MonetizationConfig.GamePasses category). This service only
	provides the multiplier for XpPerPress, plus a periodic sync of that
	multiplier to PlayerData.PowerPassMultiplier so XpPerPress's client-side
	prediction stays eventually consistent after a purchase - GamePass grants
	flow through ProcessReceipt's fully generic path with no per-category
	callback of their own, so this polls to notice a change (same reasoning
	ServerBoostService's own sync loop already relies on). A purchase-time hook
	does now exist - MonetizationService.RegisterPassGrantedHandler - so this
	loop could be converted if the 3s lag ever matters.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local PowerPassConfig = require(ReplicatedStorage.Shared.Configs.PowerPassConfig)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local MonetizationService = require(ServerScriptService.Server.Monetization.MonetizationService)

local SYNC_INTERVAL = 3

local PowerPassService = {}

local lastSyncedMultiplier: { [Player]: number } = {}

function PowerPassService.GetMultiplierForPlayer(player: Player): number
	local owned = {}
	for _, tier in PowerPassConfig.Tiers do
		owned[tier.Id] = MonetizationService.OwnsPass(player, "PowerPass", tier.Id)
	end
	return PowerPassConfig.GetMultiplierForOwned(owned)
end

function PowerPassService.Start()
	Players.PlayerRemoving:Connect(function(player)
		lastSyncedMultiplier[player] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(SYNC_INTERVAL)

			for _, player in Players:GetPlayers() do
				local multiplier = PowerPassService.GetMultiplierForPlayer(player)
				if lastSyncedMultiplier[player] ~= multiplier then
					lastSyncedMultiplier[player] = multiplier
					DataManager.SyncToClient(player, "PowerPassMultiplier", multiplier)
				end
			end
		end
	end)
end

return PowerPassService
