local ServerScriptService = game:GetService("ServerScriptService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TeleportConfig = require(ReplicatedStorage.Shared.Configs.TeleportConfig)

local PlotBaseSpawner = require(ServerScriptService.Server.Plot.PlotBaseSpawner)
local PlotAssignment = require(ServerScriptService.Server.Plot.PlotAssignment)
local DataManager = require(ServerScriptService.Server.Data.Manager)
-- Injected in Start() from Services (it requires PlotAssignment itself).
local PlayerTeleportService

local PlotStart = {}

-- Assigns the joining player's plot, then drops them at their base. Only once
-- they've finished the tutorial: progress lives in memory, so anyone who hasn't
-- restarts at Steal, where TutorialController moves them to
-- Functional.StartTutorialCFrame itself - a base teleport would race it.
local function OnPlayerJoined(player: Player)
	PlotAssignment.AssignPlot(player) -- yields for the profile, builds the base
	if not player:IsDescendantOf(Players) or not PlotAssignment.GetOwnedPlotFolder(player) then
		return
	end
	if not DataManager.Get(player, "TutorialCompleted") then
		return
	end

	local character = player.Character
	if not character then
		-- Polled rather than CharacterAdded:Wait(), which never returns for a
		-- player who leaves before spawning.
		while player:IsDescendantOf(Players) and not player.Character do
			task.wait(TeleportConfig.CHARACTER_POLL_INTERVAL)
		end
		character = player.Character
		if not character then
			return
		end
		task.wait() -- let the spawn placement land first, or it overrides the move
	end
	if not character:WaitForChild("HumanoidRootPart", 5) then
		return
	end
	PlayerTeleportService.TeleportToBase(player)
end

function PlotStart.Start(Services)
	PlotBaseSpawner = Services.PlotBaseSpawner
	PlotAssignment = Services.PlotAssignment
	PlayerTeleportService = Services.PlayerTeleportService

	PlotBaseSpawner.ResetAllPlots()

	for _, player in Players:GetPlayers() do
		task.spawn(OnPlayerJoined, player)
	end

	Players.PlayerAdded:Connect(OnPlayerJoined)
	Players.PlayerRemoving:Connect(PlotAssignment.ReleasePlot)
end

return PlotStart
