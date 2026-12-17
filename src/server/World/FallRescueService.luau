--!strict
--[[
	FallRescueService

	Sends a player who fell off the map (TeleportConfig.FALL_OUT_DEPTH under the
	hub's ground) home to their base, rather than leaving them to die at
	FallenPartsDestroyHeight.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local TeleportConfig = require(ReplicatedStorage.Shared.Configs.TeleportConfig)
local WorldConfig = require(ReplicatedStorage.Shared.Configs.WorldConfig)

--//Services
local PlayerTeleportService = require(ServerScriptService.Server.World.PlayerTeleportService)

local FallRescueService = {}

-- Players being sent home: the teleport yields while their base streams in, and
-- the next check mustn't start a second one meanwhile.
local rescuing: { [Player]: true } = {}

local function HasFallen(player: Player): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not (humanoid and root) or humanoid.Health <= 0 then
		return false
	end
	return root.Position.Y < WorldConfig.GroundHeight - TeleportConfig.FALL_OUT_DEPTH
end

local function Rescue(player: Player)
	rescuing[player] = true
	PlayerTeleportService.TeleportToBase(player)
	rescuing[player] = nil
end

function FallRescueService.Start()
	while true do
		task.wait(TeleportConfig.FALL_CHECK_INTERVAL)
		for _, player in Players:GetPlayers() do
			if not rescuing[player] and HasFallen(player) then
				task.spawn(Rescue, player)
			end
		end
	end
end

return FallRescueService
