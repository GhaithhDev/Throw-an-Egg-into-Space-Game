--[[
	PacksService

	Sells the Shop's one-shot Money and Speed packs (Shop.ScrollingFrame's
	PurchaseMoneyFrame / PurchaseSpeedFrame). Both sections are structurally
	identical, so one service drives both off PacksConfig, whose lists are
	positionally matched to MonetizationConfig.DevProducts.MoneyPack/SpeedPack
	the same way SpeedBoostConfig matches DevProducts.SpeedBoost.

	The client only ever sends a section name and an index - the granted amount
	is worked out server-side at fulfilment (PacksConfig.GetAmount against the
	buyer's current PlayerProgress), never taken from the request.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local ClaimShowcase = require(ReplicatedStorage.Shared.Modules.ClaimShowcase)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local PacksConfig = require(ReplicatedStorage.Shared.Configs.PacksConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local MonetizationService = require(ServerScriptService.Server.Monetization.MonetizationService)

local PacksService = {}

-- Injected in Start() from the Services table rather than require()d directly,
-- the same way IndexService takes both of these - avoids a require cycle.
local CurrencyService
local RewardsService
local TreadmillService

local function grantMoneyPack(player: Player, amount: number)
	CurrencyService.Add(player, amount)
end

local function grantSpeedPack(player: Player, amount: number)
	DataManager.Add(player, "Speed", amount)
	TreadmillService.ApplySpeed(player)
	ClaimShowcase.Speed(player, amount)
end

local SECTIONS = {
	Money = { Entries = PacksConfig.Money, ProductsKey = "MoneyPack", Grant = grantMoneyPack, Unit = "Cash" },
	Speed = { Entries = PacksConfig.Speed, ProductsKey = "SpeedPack", Grant = grantSpeedPack, Unit = "Speed" },
}

-- Pays pack `index` of `packType` ("Money" / "Speed") at this player's own
-- progress, with no toast, and returns what it paid and its unit ("Cash" /
-- "Speed"). Shared by purchases and shop gifts (ShopGiftService).
function PacksService.Grant(player: Player, packType: string, index: number): (number, string)
	local section = SECTIONS[packType]
	local amount = PacksConfig.GetAmount(packType, index, RewardsService.GetProgress(player)) or 0
	section.Grant(player, amount)
	return amount, section.Unit
end

local function onRequestPackPurchase(player: Player, packType: string, index: number)
	local section = SECTIONS[packType]
	if not section then
		return
	end

	index = tonumber(index) :: number
	local entry = index and section.Entries[index]
	if not entry then
		return
	end

	local products = MonetizationConfig.DevProducts[section.ProductsKey]
	local productId = products and products[index]
	if not productId or productId == 0 then
		warn(`PacksService: DevProducts.{section.ProductsKey} has no valid ProductId for pack {index} - replace it in MonetizationConfig before shipping`)
		Notify.Send(player, "error", "That pack isn't available yet!")
		return
	end

	MonetizationService.PromptPurchaseById(player, productId)
end

function PacksService.Start(Services)
	CurrencyService = Services.CurrencyService
	RewardsService = Services.RewardsService
	TreadmillService = Services.TreadmillService

	for packType, section in SECTIONS do
		local products = MonetizationConfig.DevProducts[section.ProductsKey]
		if not products then
			continue
		end

		for index, productId in products do
			if section.Entries[index] and productId ~= 0 then
				MonetizationService.RegisterConsumable(productId, function(player: Player)
					local amount, unit = PacksService.Grant(player, packType, index)
					Notify.Send(player, "success", `+{NumberFormat.Format(amount)} {unit}!`)
				end)
			end
		end
	end

	Net:Connect(RemoteConfig.Shop.RequestPackPurchase.Name, onRequestPackPurchase)
end

return PacksService
