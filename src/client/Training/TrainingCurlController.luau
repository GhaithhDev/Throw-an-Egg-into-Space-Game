--!strict
--[[
	TrainingCurlController

	What the player sees while training: they curl the barbell over and over
	(TrainingConfig.CURL_ANIMATION, on their own character so everyone sees it),
	each rep clinking and buzzing at the top. The barbell's level sets the pace
	(Levels[level].RepsPerSecond) and the x2 boost doubles it. The barbell in
	their hands is the server's (HeldBarbell), so the one on their rack hides
	meanwhile. The Power itself comes from the server (TrainingService).

	The Leave button (Main.Frames.TrainingLeave) shows while training and steps
	off (Training.RequestLeave); jumping does too.

	Reads PlayerData.OnTraining, TrainingX2Active and TrainingLevel, and the
	rack from TrainingController.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local TrainingConfig = require(ReplicatedStorage.Shared.Configs.TrainingConfig)

--//Packages
local HapticUtils = require(ReplicatedStorage.Shared.Packages.HapticUtils)
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Controllers
local AnimationController = require(script.Parent.Parent.Animation.AnimationController)
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local TrainingController = require(script.Parent.Parent.Plot.TrainingController)
local UIRef = require(script.Parent.Parent.UI.UIRef)

--//Modules
local ThrowSounds = require(script.Parent.Parent.Throw.ThrowSounds)

local localPlayer = Players.LocalPlayer
local X2Boost = TrainingConfig.X2Boost
local random = Random.new()

local TrainingCurlController = {}

local onTraining: BoolValue
local x2Active: BoolValue
local trainingLevel: NumberValue
-- The curl's "top of the rep" listener, while training.
local topConnection: RBXScriptConnection? = nil

local function RepsPerSecond(): number
	local config = TrainingConfig.Levels[trainingLevel.Value] or TrainingConfig.Levels[1]
	return config.RepsPerSecond * (if x2Active.Value then X2Boost.MULTIPLIER else 1)
end

local function OnTop()
	ThrowSounds.Play(
		TrainingConfig.REP_SOUND,
		random:NextNumber(TrainingConfig.REP_PITCH.Min, TrainingConfig.REP_PITCH.Max),
		TrainingConfig.REP_VOLUME
	)
	HapticUtils.Play(TrainingConfig.REP_HAPTIC)
end

local function StopCurl()
	if topConnection then
		topConnection:Disconnect()
		topConnection = nil
	end
	AnimationController.Stop(localPlayer.Character, TrainingConfig.CURL_ANIMATION)
end

local function StartCurl()
	StopCurl()
	local track = AnimationController.Play(
		localPlayer.Character,
		TrainingConfig.CURL_ANIMATION,
		true,
		Enum.AnimationPriority.Action,
		nil,
		nil,
		RepsPerSecond()
	)
	if track then
		topConnection = track:GetMarkerReachedSignal(TrainingConfig.CURL_TOP_MARKER):Connect(OnTop)
	end
end

-- The rack stands empty while its barbell is in the player's hands.
local function RefreshRack()
	local rack = TrainingController.GetTrainingModel()
	local barbell = rack and rack:FindFirstChild(TrainingConfig.BARBELL_NAME)
	if not barbell then
		return
	end
	for _, part in barbell:GetDescendants() do
		if part:IsA("BasePart") then
			part.LocalTransparencyModifier = if onTraining.Value then 1 else 0
		end
	end
end

local function RefreshSpeed()
	if onTraining.Value then
		AnimationController.AdjustSpeed(localPlayer.Character, TrainingConfig.CURL_ANIMATION, RepsPerSecond())
	end
end

local function OnTrainingChanged(leaveButton: GuiObject)
	leaveButton.Visible = onTraining.Value
	RefreshRack()
	if onTraining.Value then
		StartCurl()
	else
		StopCurl()
	end
end

function TrainingCurlController.Start()
	onTraining = PlayerDataClient.Await(X2Boost.ON_TRAINING_VALUE) :: BoolValue
	x2Active = PlayerDataClient.Await(X2Boost.X2_ACTIVE_VALUE) :: BoolValue
	trainingLevel = PlayerDataClient.Await("TrainingLevel") :: NumberValue
	local leaveButton = UIRef.Await({ "Main", "Frames", "TrainingLeave" }) :: GuiButton
	leaveButton.Activated:Connect(function()
		ThrowSounds.Play(TrainingConfig.LEAVE_SOUND)
		Net:RemoteEvent(RemoteConfig.Training.RequestLeave.Name):FireServer()
	end)

	onTraining.Changed:Connect(function()
		OnTrainingChanged(leaveButton)
	end)
	x2Active.Changed:Connect(RefreshSpeed)
	trainingLevel.Changed:Connect(RefreshSpeed)
	-- An upgrade mid-training swaps the rack for a new one.
	TrainingController.ModelChanged:Connect(RefreshRack)
	OnTrainingChanged(leaveButton)
end

return TrainingCurlController
