--[[
	MiniGamesService

	Pays out the mini games played from the barbell (MiniGamesController /
	FlappyBirdGame on the client). Flappy Bird is played entirely on the client,
	so the server only sees a run start and a run finish with a pipe count:

	  StartFlappyRun   - the run's first flap. Only accepted while the player is
	                     locked on their barbell (TrainingService.IsLocked);
	                     stamps when it started.
	  FinishFlappyRun  - the run ended with `pipes` passed. The count is capped at
	                     what was possible in the time since the start (see
	                     MiniGamesConfig.FlappyBird.FirstPipeTime), paid as Power
	                     sized from the barbell rate, and saved as FlappyBest if
	                     it beats it.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local MiniGamesConfig = require(ReplicatedStorage.Shared.Configs.MiniGamesConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Modules
local ClaimShowcase = require(ReplicatedStorage.Shared.Modules.ClaimShowcase)

--//Services
local DataManager = require(ServerScriptService.Server.Data.Manager)
local TrainingService = require(ServerScriptService.Server.Plot.TrainingService)

local Flappy = MiniGamesConfig.FlappyBird

local MiniGamesService = {}

-- os.clock() of each player's Flappy Bird run in progress.
local flappyRunStartedAt: { [Player]: number } = {}

-- The most pipes anyone could have passed in `elapsed` seconds of a run.
local function maxPossiblePipes(elapsed: number): number
	if elapsed < Flappy.FirstPipeTime then
		return 0
	end
	return math.floor((elapsed - Flappy.FirstPipeTime) / Flappy.PipeInterval) + 1
end

local function speedPerPipe(player: Player): number
	local fromTraining = Flappy.SecondsOfPowerPerPipe * TrainingService.GetBasePowerPerSecond(player)
	return math.max(Flappy.MinSpeedPerPipe, math.floor(fromTraining))
end

-- Same calls as RewardsService.Grant's Power branch.
local function grantSpeed(player: Player, amount: number)
	if amount <= 0 then
		return
	end
	DataManager.Add(player, "Power", amount)
	ClaimShowcase.Power(player, amount)
end

local function saveBest(player: Player, pipes: number): number
	local best = DataManager.Get(player, "FlappyBest") or 0
	if pipes > best then
		DataManager.Set(player, "FlappyBest", pipes)
		return pipes
	end
	return best
end

local function onStartFlappyRun(player: Player)
	if TrainingService.IsLocked(player) then
		flappyRunStartedAt[player] = os.clock()
	end
end

local function onFinishFlappyRun(player: Player, pipes: any)
	local startedAt = flappyRunStartedAt[player]
	flappyRunStartedAt[player] = nil
	-- A run only pays while the player is still on the barbell it started on.
	if not startedAt or not TrainingService.IsLocked(player) or typeof(pipes) ~= "number" or pipes ~= pipes then
		return nil
	end

	local cap = math.min(Flappy.MaxPipesPerRun, maxPossiblePipes(os.clock() - startedAt))
	local counted = math.clamp(math.floor(pipes), 0, cap)
	local reward = counted * speedPerPipe(player)
	grantSpeed(player, reward)

	return {
		Reward = reward,
		Best = saveBest(player, counted),
	}
end

function MiniGamesService.Start()
	Net:Connect(RemoteConfig.MiniGames.StartFlappyRun.Name, onStartFlappyRun)
	Net:Handle(RemoteConfig.MiniGames.FinishFlappyRun.Name, onFinishFlappyRun)

	Players.PlayerRemoving:Connect(function(player)
		flappyRunStartedAt[player] = nil
	end)
end

return MiniGamesService
