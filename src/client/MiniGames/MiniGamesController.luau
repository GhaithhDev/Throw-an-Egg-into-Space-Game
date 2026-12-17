--[[
	MiniGamesController

	The Mini Games button (HUD.MiniGames) and the panels it leads to, all built
	in Studio:

	  HUD.MiniGames           - shown only while PlayerData.OnTraining is true
	  Main.Frames.MiniGames   - the three cards; opened and closed by
	                            PopupController through the frame's own
	                            ToggleButton / CloseButton ObjectValues
	  Main.Frames.FlappyBird  - the game (FlappyBirdGame); its card's Play button
	                            and the GameOver card's Back button move between
	                            the two panels here

	Stepping off the barbell closes whichever panel is open.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

--//Configs
local TrainingConfig = require(ReplicatedStorage.Shared.Configs.TrainingConfig)

--//Controllers
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local PopupController = require(script.Parent.Parent.UI.PopupController)
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local MiniGamesController = {}

local menu: Frame
local flappy: Frame
local button: GuiButton? = nil
local onTraining = false

local function showFlappyBird()
	SoundController.PlayLocalSound(SoundService.SFX.Click)
	PopupController.Close(menu)
	PopupController.Open(flappy)
end

local function showMenu()
	SoundController.PlayLocalSound(SoundService.SFX.Click)
	PopupController.Close(flappy)
	PopupController.Open(menu)
end

local function onTrainingChanged(value: boolean)
	onTraining = value
	if button then
		button.Visible = value
	end
	if not value then
		PopupController.Close(menu)
		PopupController.Close(flappy)
	end
end

function MiniGamesController.Start()
	menu = UIRef.Await({ "Main", "Frames", "MiniGames" }) :: Frame
	flappy = UIRef.Await({ "Main", "Frames", "FlappyBird" }) :: Frame

	local playButton = menu:WaitForChild("Body"):WaitForChild("Cards"):WaitForChild("FlappyBird"):WaitForChild("Play")
	local backButton = flappy:WaitForChild("Playfield"):WaitForChild("GameOver"):WaitForChild("Back")
	;(playButton :: GuiButton).Activated:Connect(showFlappyBird)
	;(backButton :: GuiButton).Activated:Connect(showMenu)

	UIRef.OnReady({ "HUD", "MiniGames" }, function(found)
		button = found :: GuiButton
		;(button :: GuiButton).Visible = onTraining
	end)

	PlayerDataClient.Observe(TrainingConfig.X2Boost.ON_TRAINING_VALUE, function(value)
		onTrainingChanged(value == true)
	end)
end

return MiniGamesController
