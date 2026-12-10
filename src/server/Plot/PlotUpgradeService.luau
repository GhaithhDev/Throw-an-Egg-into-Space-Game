--[[
	PlotUpgradeService

	Validates + applies RequestBaseUpgrade: ownership, level cap, Cash cost,
	then increments PlayerData.BaseLevel and re-runs PlotAssignment's full
	base setup (respawns the ServerAssets.Plots.PlotLevel<n> model, redoes
	the player sign + pen door, restores base animals/growing eggs - the
	previous base model and everything cloned under it get destroyed by
	PlotBaseSpawner.SpawnBase's own ClearAllChildren).

	Also registers the next level's cost with AffordabilityService, which
	fires the "You can now upgrade your base!" toast and drives the "!" over
	the upgrade sign.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local BaseUpgradesConfig = require(ReplicatedStorage.Shared.Configs.BaseUpgradesConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Modules
local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Services
local AffordabilityService = require(ServerScriptService.Server.Currency.AffordabilityService)
local CurrencyService = require(ServerScriptService.Server.Currency.CurrencyService)
local DataManager = require(ServerScriptService.Server.Data.Manager)
local PainPointOffersService = require(ServerScriptService.Server.Monetization.PainPointOffersService)
local PlotAssignment = require(ServerScriptService.Server.Plot.PlotAssignment)

local PlotUpgradeService = {}

-- The next level and its cost, for the "Base Upgrade!" cue - none at
-- MAX_LEVEL so the "!" goes away for good.
local function GetNextUpgrade(player: Player): { AffordabilityService.Candidate }
	local currentLevel = DataManager.Get(player, "BaseLevel") or 1
	local nextLevel = currentLevel + 1
	local levelConfig = BaseUpgradesConfig.Levels[nextLevel]
	if currentLevel >= BaseUpgradesConfig.MAX_LEVEL or not (levelConfig and levelConfig.UpgradeCost) then
		return {}
	end
	return { { Id = tostring(nextLevel), Cost = levelConfig.UpgradeCost } }
end

local function OnRequestUpgrade(player: Player)
	local currentLevel = DataManager.Get(player, "BaseLevel") or 1
	if currentLevel >= BaseUpgradesConfig.MAX_LEVEL then
		return
	end

	local nextLevel = currentLevel + 1
	local levelConfig = BaseUpgradesConfig.Levels[nextLevel]
	if not levelConfig or not levelConfig.UpgradeCost then
		return
	end

	if not CurrencyService.TrySpend(player, BigNumber.New(levelConfig.UpgradeCost)) then
		Notify.Send(player, "error", "Not Enough Money")
		PainPointOffersService.OfferCash(player, levelConfig.UpgradeCost)
		return
	end

	DataManager.Set(player, "BaseLevel", nextLevel)
	AffordabilityService.Refresh(player, "BaseUpgrade")
	PlotAssignment.RefreshPlotBase(player)
	Notify.Send(player, "success", "Successfully Upgraded your Base!")
end

function PlotUpgradeService.Start()
	Net:Connect(RemoteConfig.Base.RequestUpgrade.Name, OnRequestUpgrade)
	AffordabilityService.Register("BaseUpgrade", GetNextUpgrade)
end

return PlotUpgradeService
