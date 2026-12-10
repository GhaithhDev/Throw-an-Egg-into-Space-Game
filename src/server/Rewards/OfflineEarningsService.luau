--[[
	OfflineEarningsService

	Pets keep earning while their owner is offline, for up to
	OfflineEarningsConfig.MAX_OFFLINE_SECONDS per absence. On join the absence is
	measured from LastOnlineAt and paid at the player's base income rate into
	PendingOfflineCash, which the OfflineEarnings popup claims.

	Pending earnings are saved, so a player who leaves without claiming keeps
	them - but they never add up past MAX_OFFLINE_SECONDS of income.

	The popup's boosted claim (OfflineEarnings.Boost) is a developer product
	(MonetizationConfig.DevProducts.OfflineEarningsBoost, save-confirmed): its
	receipt pays the waiting cash times OfflineEarningsConfig.BOOST.MULTIPLIER.
	If the popup was closed meanwhile (a plain claim), it tops that claim up
	instead; with nothing to boost at all, it saves a credit
	(OfflineBoostCredits) that boosts the next offline claim for free.
]]

--//Services
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local MonetizationConfig = require(ReplicatedStorage.Shared.Configs.MonetizationConfig)
local OfflineEarningsConfig = require(ReplicatedStorage.Shared.Configs.OfflineEarningsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local CurrencyService = require(ServerScriptService.Server.Currency.CurrencyService)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local MonetizationService = require(ServerScriptService.Server.Monetization.MonetizationService)

local BOOST = OfflineEarningsConfig.BOOST

local OfflineEarningsService = {}

-- Players whose absence has already been paid into PendingOfflineCash this
-- session. Both the join setup and the client's first GetStatus call
-- SettleAbsence, and whichever runs first does the work.
local settled: { [Player]: boolean } = {}
-- The cash each player last claimed plainly this session, which a boost
-- bought after that claim tops up.
local lastPlainClaim: { [Player]: number } = {}
local lastBoostRequestAt: { [Player]: number } = {}

local function StampOnline(player: Player)
	if DataManager.GetData(player) then
		DataManager.Set(player, "LastOnlineAt", os.time())
	end
end

-- Base income, not the boosted one: a timed x2 running at join says nothing
-- about the hours the player was away.
local function SettleAbsence(player: Player)
	if settled[player] then
		return
	end
	DataManager.YieldUntilLoadedOrReleased(player)
	if settled[player] or not player:IsDescendantOf(Players) then
		return
	end
	settled[player] = true

	local lastOnlineAt = DataManager.Get(player, "LastOnlineAt") or 0
	StampOnline(player)
	if lastOnlineAt <= 0 then
		return -- first ever join
	end

	local seconds = math.min(os.time() - lastOnlineAt, OfflineEarningsConfig.MAX_OFFLINE_SECONDS)
	if seconds < OfflineEarningsConfig.MIN_OFFLINE_SECONDS then
		return
	end

	local perSecond = CurrencyService.GetBaseIncomePerSecond(player) * OfflineEarningsConfig.OFFLINE_RATE
	if perSecond <= 0 then
		return
	end

	local maxCash = perSecond * OfflineEarningsConfig.MAX_OFFLINE_SECONDS
	local pendingCash = math.min((DataManager.Get(player, "PendingOfflineCash") or 0) + perSecond * seconds, maxCash)
	local pendingSeconds = math.min(
		(DataManager.Get(player, "PendingOfflineSeconds") or 0) + seconds,
		OfflineEarningsConfig.MAX_OFFLINE_SECONDS
	)
	DataManager.Set(player, "PendingOfflineCash", pendingCash)
	DataManager.Set(player, "PendingOfflineSeconds", pendingSeconds)
end

local function OnGetStatus(player: Player)
	SettleAbsence(player)
	local cash = DataManager.Get(player, "PendingOfflineCash") or 0
	if cash <= 0 then
		return nil
	end
	-- Boosted: a saved credit will make this claim pay BOOST.MULTIPLIER times.
	return {
		Cash = cash,
		Seconds = DataManager.Get(player, "PendingOfflineSeconds") or 0,
		Boosted = (DataManager.Get(player, "OfflineBoostCredits") or 0) > 0,
	}
end

-- Takes the waiting cash out of the profile, so two claims racing in can't
-- both pay it.
local function takePending(player: Player): number
	local cash = DataManager.Get(player, "PendingOfflineCash") or 0
	if cash <= 0 then
		return 0
	end
	DataManager.Set(player, "PendingOfflineCash", 0)
	DataManager.Set(player, "PendingOfflineSeconds", 0)
	return cash
end

-- Pays the boosted total minus whatever a plain claim already paid of it; the
-- toast shows the total.
local function payBoosted(player: Player, total: number, alreadyPaid: number)
	CurrencyService.Add(player, total - alreadyPaid)
	Notify.Send(player, "success", TextTemplate.Fill(BOOST.CLAIMED_TEXT, {
		cash = NumberFormat.Format(total),
		multiplier = BOOST.MULTIPLIER,
	}))
	Net:RemoteEvent(RemoteConfig.Notifications.Confetti.Name):FireClient(player)
	Net:RemoteEvent(RemoteConfig.OfflineEarnings.Boosted.Name):FireClient(player)
end

local function OnClaim(player: Player): boolean
	local cash = takePending(player)
	if cash <= 0 then
		return false
	end

	-- A saved boost (bought with nothing to boost) is spent here.
	if (DataManager.Get(player, "OfflineBoostCredits") or 0) > 0 then
		DataManager.Add(player, "OfflineBoostCredits", -1)
		payBoosted(player, cash * BOOST.MULTIPLIER, 0)
		return true
	end

	CurrencyService.Add(player, cash)
	lastPlainClaim[player] = cash
	Notify.Send(player, "success", `Claimed {NumberFormat.Format(cash)} offline earnings!`)
	Net:RemoteEvent(RemoteConfig.Notifications.Confetti.Name):FireClient(player)
	return true
end

-- A boosted claim, bought (the receipt) or free in Studio.
local function fulfilBoost(player: Player)
	local cash = takePending(player)
	if cash > 0 then
		payBoosted(player, cash * BOOST.MULTIPLIER, 0)
		return
	end
	-- The popup closed while the purchase prompt was up, paying it plainly.
	local plain = lastPlainClaim[player]
	if plain and plain > 0 then
		lastPlainClaim[player] = nil
		payBoosted(player, plain * BOOST.MULTIPLIER, plain)
		return
	end
	DataManager.Add(player, "OfflineBoostCredits", 1)
	Notify.Send(player, "success", TextTemplate.Fill(BOOST.CREDIT_TEXT, { multiplier = BOOST.MULTIPLIER }))
end

local function OnBoost(player: Player)
	local now = os.clock()
	if now - (lastBoostRequestAt[player] or -math.huge) < BOOST.REQUEST_GAP then
		return
	end
	lastBoostRequestAt[player] = now
	local cash = DataManager.Get(player, "PendingOfflineCash") or 0
	if cash <= 0 then
		return
	end
	local productId = MonetizationConfig.DevProducts.OfflineEarningsBoost
	-- The popup stays open until the receipt lands, so a second press must not
	-- open a second prompt (it would sell an unwanted credit).
	if productId > 0 and MonetizationService.IsPurchasePending(player, productId) then
		return
	end
	if productId > 0 then
		MonetizationService.PromptPurchaseById(player, productId)
	elseif RunService:IsStudio() then
		-- Free in Studio until the product exists, so the flow can be tested.
		fulfilBoost(player)
	end
end

function OfflineEarningsService.Start()
	for _, player in Players:GetPlayers() do
		task.spawn(SettleAbsence, player)
	end
	Players.PlayerAdded:Connect(function(player)
		task.spawn(SettleAbsence, player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		if settled[player] then
			StampOnline(player)
		end
		settled[player] = nil
		lastPlainClaim[player] = nil
		lastBoostRequestAt[player] = nil
	end)

	-- Only stamps settled players: stamping first would overwrite the
	-- LastOnlineAt the absence is measured from.
	task.spawn(function()
		while true do
			task.wait(OfflineEarningsConfig.HEARTBEAT_SECONDS)
			for player in settled do
				StampOnline(player)
			end
		end
	end)

	Net:Handle(RemoteConfig.OfflineEarnings.GetStatus.Name, OnGetStatus)
	Net:Handle(RemoteConfig.OfflineEarnings.Claim.Name, OnClaim)
	Net:Connect(RemoteConfig.OfflineEarnings.Boost.Name, OnBoost)
	local boostProduct = MonetizationConfig.DevProducts.OfflineEarningsBoost
	if boostProduct > 0 then
		-- Save-confirmed: a credit it leaves must survive.
		MonetizationService.RegisterConsumable(boostProduct, fulfilBoost, true)
	end
end

return OfflineEarningsService
