--[[
	FlappyBirdGame

	The Flappy Bird game inside Main.Frames.FlappyBird (built in Studio): a bird,
	pipes from FlappyBirdPipes, a score and a GameOver card. It runs whenever the
	panel is visible - MiniGamesController opens it from the Mini Games card and
	PopupController closes it - so opening and closing are all it listens to.

	  Ready   - the bird bobs and waits for the first flap
	  Playing - gravity, pipes, scoring; the first flap tells the server a run
	            started (MiniGamesService), hitting a pipe or the ground ends it
	  Over    - the GameOver card, filled in with what the server paid

	Closing the panel mid-run still finishes the run, so the pipes already
	passed are paid. Controls and the jump block are FlappyBirdInput's. While
	it's open everything that would draw over the game is hidden: tutorial
	arrows and banner, and the treadmill's "+X Speed" popups and "+X" bursts.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

--//Configs
local MiniGamesConfig = require(ReplicatedStorage.Shared.Configs.MiniGamesConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Controllers
local FlappyBirdInput = require(script.Parent.FlappyBirdInput)
local FlappyBirdPipes = require(script.Parent.FlappyBirdPipes)
local ObjectiveIndicatorController = require(script.Parent.Parent.UI.ObjectiveIndicatorController)
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local SpeedCollect = require(script.Parent.Parent.UIEffects.SpeedCollect)
local SpeedIncreaseOverHeadController = require(script.Parent.Parent.UI.SpeedIncreaseOverHeadController)
local TutorialBanner = require(script.Parent.Parent.UI.Tutorial.TutorialBanner)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local Flappy = MiniGamesConfig.FlappyBird

local FlappyBirdGame = {}

type Ui = {
	Frame: Frame,
	Playfield: Frame,
	Bird: GuiObject,
	Ground: GuiObject,
	Score: TextLabel,
	StartHint: GuiObject,
	GameOver: GuiObject,
}

local ui: Ui

local state: "Ready" | "Playing" | "Over" = "Ready"
local birdY = Flappy.StartY
local velocity = 0 -- heights/s, positive is down
local clock = 0 -- seconds since the panel opened, for the Ready bob
local sinceLastPipe = 0
local score = 0
-- Bumped by every reset, so a FinishFlappyRun reply from an earlier run never
-- lands on the GameOver card of a newer one.
local runToken = 0
local stepConnection: RBXScriptConnection? = nil

------------------------------------------------------------------------
-- Run lifecycle
------------------------------------------------------------------------

local function setScore(value: number)
	score = value
	ui.Score.Text = tostring(value)
end

local function reset()
	runToken += 1
	state = "Ready"
	birdY = Flappy.StartY
	velocity = 0
	FlappyBirdPipes.Clear()
	setScore(0)
	ui.StartHint.Visible = true
	ui.GameOver.Visible = false
	ui.Bird.Rotation = 0
end

local function startRun()
	state = "Playing"
	ui.StartHint.Visible = false
	-- Primed so the first pipe spawns FirstPipeDelay after this flap.
	sinceLastPipe = Flappy.PipeInterval - Flappy.FirstPipeDelay
	Net:RemoteEvent(RemoteConfig.MiniGames.StartFlappyRun.Name):FireServer()
end

-- Reports the run and returns what the server paid ({ Reward, Best }) or nil.
local function finishRun(pipes: number)
	return Net:Invoke(RemoteConfig.MiniGames.FinishFlappyRun.Name, pipes)
end

local function showGameOver(result)
	local card = ui.GameOver :: any
	card.ScoreLabel.Text = `Score: {score}`
	card.BestLabel.Text = `Best: {if result then result.Best else score}`
	card.RewardLabel.Text = `+{NumberFormat.Format(if result then result.Reward else 0)} Speed`
end

local function endRun()
	state = "Over"
	local token = runToken
	local pipes = score
	showGameOver(nil)
	ui.GameOver.Visible = true
	task.spawn(function()
		local result = finishRun(pipes)
		if token == runToken then
			showGameOver(result)
		end
	end)
end

local function flap()
	if state == "Over" then
		return
	end
	if state == "Ready" then
		startRun()
	end
	velocity = -Flappy.FlapVelocity
end

------------------------------------------------------------------------
-- Frame step
------------------------------------------------------------------------

-- The bird's hitbox in heights, from its drawn size.
local function birdBox(heightPixels: number, width: number): FlappyBirdPipes.Box
	local size = ui.Bird.AbsoluteSize / heightPixels * Flappy.HitboxShrink
	local x = Flappy.BirdX * width
	return {
		Left = x - size.X / 2,
		Right = x + size.X / 2,
		Top = birdY - size.Y / 2,
		Bottom = birdY + size.Y / 2,
	}
end

local function stepBird(deltaTime: number)
	velocity = math.min(velocity + Flappy.Gravity * deltaTime, Flappy.MaxFallSpeed)
	birdY += velocity * deltaTime
end

local function stepPipes(deltaTime: number, width: number)
	sinceLastPipe += deltaTime
	if sinceLastPipe >= Flappy.PipeInterval then
		sinceLastPipe -= Flappy.PipeInterval
		FlappyBirdPipes.Spawn(width)
	end
	FlappyBirdPipes.Step(deltaTime)
end

-- Scores passed pipes and ends the run on a crash. The ceiling only stops the bird.
local function checkBird(box: FlappyBirdPipes.Box)
	if box.Top < 0 then
		birdY -= box.Top
		velocity = math.max(velocity, 0)
	end

	local passed = FlappyBirdPipes.CountPassed(box.Left)
	if passed > 0 then
		setScore(score + passed)
	end

	local groundTop = 1 - ui.Ground.Size.Y.Scale
	if box.Bottom >= groundTop or FlappyBirdPipes.Collides(box) then
		endRun()
	end
end

local function render(heightPixels: number)
	ui.Bird.Position = UDim2.fromScale(Flappy.BirdX, birdY)
	if state == "Playing" then
		ui.Bird.Rotation = math.clamp(velocity / Flappy.MaxFallSpeed * Flappy.MaxTilt, -Flappy.MaxTilt / 3, Flappy.MaxTilt)
	end
	FlappyBirdPipes.Render(heightPixels)
end

local function step(deltaTime: number)
	local fieldSize = ui.Playfield.AbsoluteSize
	if fieldSize.Y <= 0 then
		return
	end
	local width = fieldSize.X / fieldSize.Y
	clock += deltaTime

	if state == "Ready" then
		birdY = Flappy.StartY + math.sin(clock * Flappy.ReadyBobSpeed) * Flappy.ReadyBobHeight
	elseif state == "Playing" then
		stepBird(deltaTime)
		stepPipes(deltaTime, width)
		checkBird(birdBox(fieldSize.Y, width))
	end
	render(fieldSize.Y)
end

------------------------------------------------------------------------
-- Open / close
------------------------------------------------------------------------

local function setOverlaysHidden(value: boolean)
	ObjectiveIndicatorController.SetHidden(value)
	SpeedIncreaseOverHeadController.SetHidden(value)
	SpeedCollect.SetHidden(value)
	TutorialBanner.SetHidden(value)
end

local function onOpened()
	reset()
	setOverlaysHidden(true)
	FlappyBirdInput.Enable(ui.Playfield, flap)
	if not stepConnection then
		stepConnection = RunService.RenderStepped:Connect(step)
	end
end

local function onClosed()
	if stepConnection then
		stepConnection:Disconnect()
		stepConnection = nil
	end
	FlappyBirdInput.Disable()
	setOverlaysHidden(false)
	if state == "Playing" then
		task.spawn(finishRun, score)
	end
	reset()
end

local function awaitUi(): Ui
	local frame = UIRef.Await({ "Main", "Frames", "FlappyBird" }) :: Frame
	local playfield = frame:WaitForChild("Playfield") :: Frame
	return {
		Frame = frame,
		Playfield = playfield,
		Bird = playfield:WaitForChild("Bird") :: GuiObject,
		Ground = playfield:WaitForChild("Ground") :: GuiObject,
		Score = playfield:WaitForChild("Score") :: TextLabel,
		StartHint = playfield:WaitForChild("StartHint") :: GuiObject,
		GameOver = playfield:WaitForChild("GameOver") :: GuiObject,
	}
end

function FlappyBirdGame.Start()
	ui = awaitUi()
	FlappyBirdPipes.Setup(ui.Playfield)
	reset()

	local playAgain = ui.GameOver:WaitForChild("PlayAgain") :: GuiButton
	playAgain.Activated:Connect(function()
		SoundController.PlayLocalSound(SoundService.SFX.Click)
		reset()
	end)

	ui.Frame:GetPropertyChangedSignal("Visible"):Connect(function()
		if ui.Frame.Visible then
			onOpened()
		else
			onClosed()
		end
	end)
end

return FlappyBirdGame
