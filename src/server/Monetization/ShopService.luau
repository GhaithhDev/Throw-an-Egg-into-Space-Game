--[[
	ShopService

	Generic Shop-side Game Pass purchasing glue - kept separate from
	MonetizationService (which stays a reusable core, not Shop-specific).
	Currently only Trainings are sold through the Shop this way, but
	RequestGamePassPurchase/GetShopStatus are written generically over
	MonetizationConfig.GamePasses categories, not hardcoded to Trainings.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local MonetizationService = require(ServerScriptService.Server.Monetization.MonetizationService)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local ShopService = {}

-- Returns { [categoryName] = { [passId] = owned } } across every
-- MonetizationConfig.GamePasses category, so a new category (e.g. Boosts) is
-- readable client-side with no change here.
local function getShopStatus(player: Player)
	local status = {}

	for categoryName, category in MonetizationConfig.GamePasses do
		local owned = {}
		for passId in category do
			owned[passId] = MonetizationService.OwnsPass(player, categoryName, passId)
		end
		status[categoryName] = owned
	end

	return status
end

local function onRequestGamePassPurchase(player: Player, category: string, passId: string)
	local categoryPasses = MonetizationConfig.GamePasses[category]
	local productId = categoryPasses and categoryPasses[passId]
	if not productId or productId == 0 then
		Notify.Send(player, "error", "That item isn't purchasable yet.")
		return
	end

	if MonetizationService.OwnsPass(player, category, passId) then
		Notify.Send(player, "error", `You already own {passId}!`)
		return
	end

	MonetizationService.PromptPurchaseById(player, productId)
end

function ShopService.Start()
	Net:Connect(RemoteConfig.Shop.RequestGamePassPurchase.Name, onRequestGamePassPurchase)
	Net:Handle(RemoteConfig.Shop.GetShopStatus.Name, getShopStatus)
end

return ShopService
