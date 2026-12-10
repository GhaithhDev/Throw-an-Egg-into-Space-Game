--!strict
--[[
	DailyDealService

	The daily deal: one developer product (MonetizationConfig.DevProducts.
	DailyDeal), a different deal each UTC day (OffersConfig.DealOn, the same
	in every server), one purchase per player per day.

	Buying (Offers.BuyDailyDeal) is refused if today's deal was already
	bought, or a prompt for it is still open or its receipt is on the way
	(MonetizationService.IsPurchasePending); otherwise today's day number is saved on the profile
	(DailyDealPendingDay) and the product prompted. The receipt
	(save-confirmed) pays that saved day's deal, so a receipt landing after
	midnight still pays the deal the player saw, and marks it bought
	(DailyDealBoughtDay, which replicates so the Shop's Buy button reads
	BOUGHT). A product
	left at 0 is granted free in Studio.

	Tunables: OffersConfig.DAILY_DEAL.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

--//Configs
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local OffersConfig = require(ReplicatedStorage.Shared.Configs.OffersConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)
local MonetizationService = require(ServerScriptService.Server.Monetization.MonetizationService)

local TEXT = OffersConfig.TEXT
local BOUGHT_KEY = "DailyDealBoughtDay"
local PENDING_KEY = "DailyDealPendingDay"

local DailyDealService = {}

local RewardsService

local function productId(): number
	return MonetizationConfig.DevProducts.DailyDeal or 0
end

local function today(): number
	return OffersConfig.DayOf(Workspace:GetServerTimeNow())
end

local function fulfil(player: Player)
	local pending = DataManager.Get(player, PENDING_KEY) or 0
	local day = if pending > 0 then pending else today()
	local deal = OffersConfig.DealOn(day)
	DataManager.Set(player, BOUGHT_KEY, day)
	DataManager.Set(player, PENDING_KEY, 0)
	for _, reward in deal.Rewards do
		RewardsService.Grant(player, reward)
	end
	Notify.Send(player, "success", (TEXT.THANKS:gsub("{offer}", deal.Name)))
end

local function onBuy(player: Player)
	if not DataManager.GetData(player) then
		return
	end
	local day = today()
	if DataManager.Get(player, BOUGHT_KEY) == day then
		Notify.Send(player, "error", TEXT.ALREADY_BOUGHT)
		return
	end
	-- A prompt still open, or bought with its receipt on the way: a second one
	-- would charge twice for the same day's deal.
	if productId() > 0 and MonetizationService.IsPurchasePending(player, productId()) then
		Notify.Send(player, "info", TEXT.PURCHASE_PENDING)
		return
	end
	DataManager.Set(player, PENDING_KEY, day)
	if productId() > 0 then
		MonetizationService.PromptPurchaseById(player, productId())
	elseif RunService:IsStudio() then
		fulfil(player)
	else
		Notify.Send(player, "error", TEXT.UNAVAILABLE)
	end
end

function DailyDealService.Start(Services)
	RewardsService = Services.RewardsService
	for index, deal in OffersConfig.DAILY_DEAL.Pool do
		for _, reward in deal.Rewards do
			assert(RewardsService.IsValid(reward), `OffersConfig: daily deal {index} ({deal.Name}) has an invalid reward`)
		end
	end
	if productId() > 0 then
		MonetizationService.RegisterConsumable(productId(), fulfil, true)
	end
	Net:Connect(RemoteConfig.Offers.BuyDailyDeal.Name, onBuy)
end

return DailyDealService
