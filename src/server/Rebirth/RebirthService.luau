--[[
	RebirthService

	A rebirth trades the player's Power for a permanent barbell multiplier.
	Each one needs the Power stat to have reached that rebirth's PowerRequired
	(RebirthConfig), then resets Power back to a new player's and counts up
	PlayerData.Rebirths. TrainingService.GetBasePowerPerSecond reads
	GetPowerMultiplier, so the bonus applies everywhere barbell gain does.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local RebirthConfig = require(ReplicatedStorage.Shared.Configs.RebirthConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)
local Template = require(ServerScriptService.Server.Data.Template)

local RebirthService = {}

function RebirthService.GetPowerMultiplier(player: Player): number
	return RebirthConfig.GetMultiplier(DataManager.Get(player, "Rebirths") or 0)
end

local function OnRequestRebirth(player: Player): boolean
	if not DataManager.GetData(player) then
		return false
	end

	local rebirths = DataManager.Get(player, "Rebirths") or 0
	local nextTier = RebirthConfig.GetNext(rebirths)
	if not nextTier then
		Notify.Send(player, "error", "You've reached the max rebirth!")
		return false
	end

	if (DataManager.Get(player, "Power") or 0) < nextTier.PowerRequired then
		Notify.Send(player, "error", `Reach {NumberFormat.Format(nextTier.PowerRequired)} Power to rebirth!`)
		return false
	end

	DataManager.Set(player, "Rebirths", rebirths + 1)
	DataManager.Set(player, "Power", Template.Power)

	Notify.Send(player, "success", `Rebirthed! Training Power is now x{nextTier.Multiplier}`)
	Net:RemoteEvent(RemoteConfig.Notifications.Confetti.Name):FireClient(player)
	return true
end

function RebirthService.Start(Services)

	Net:Handle(RemoteConfig.Rebirth.RequestRebirth.Name, OnRequestRebirth)
end

return RebirthService
