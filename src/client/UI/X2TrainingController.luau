--[[
	X2TrainingController

	The tap-to-boost button (Main.Frames.X2Training, hand-built in Studio)
	that gives the player something to do while locked on their barbell.
	While PlayerData.OnTraining is true it pops in (UIScale 0 -> 1) at a
	random spot near the centre of the screen and swings left/right until
	pressed; a press fires RequestX2Boost, pops it back out and - once the
	server flips PlayerData.TrainingX2Active on - puts a blue Highlight on the
	local character. When the boost ends the highlight goes and the button
	returns a couple of seconds later somewhere else. Both flags come from
	TrainingService; nothing here decides whether a boost is real.

	The highlight is client-local (only the boosted player sees their own
	glow): everyone else already sees the sped-up curl, and staying
	off the 31-Highlight-per-client cap matters more than a bystander cue.

	Pop in/out drives a UIScale (created here if missing) rather than Size so
	the authored Size + UIAspectRatioConstraint stay untouched. AnchorPoint is
	forced to centre at runtime so scale and rotation pivot on the middle of
	the button instead of its top-left corner.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local TrainingConfig = require(ReplicatedStorage.Shared.Configs.TrainingConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Controllers
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local UIRef = require(script.Parent.UIRef)
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)

local X2Boost = TrainingConfig.X2Boost
local HIGHLIGHT_NAME = "X2TrainingHighlight"

local localPlayer = Players.LocalPlayer
local random = Random.new()

local X2TrainingController = {}

local button: ImageButton
local uiScale: UIScale
local onTraining: BoolValue
local x2Active: BoolValue

local scaleTween: Tween? = nil
local rotationTween: Tween? = nil
local highlight: Highlight? = nil
-- Bumped by every Hide/ScheduleShow so a pending show from an earlier state
-- (e.g. queued before the player jumped off) never fires late.
local showToken = 0

local function ensureUIScale(gui: GuiObject): UIScale
	local scale = gui:FindFirstChildOfClass("UIScale")
	if not scale then
		scale = Instance.new("UIScale")
		scale.Scale = 1
		scale.Parent = gui
	end
	return scale :: UIScale
end

local function cancelTweens()
	if scaleTween then
		scaleTween:Cancel()
		scaleTween = nil
	end
	if rotationTween then
		rotationTween:Cancel()
		rotationTween = nil
	end
end

------------------------------------------------------------------------
-- Button
------------------------------------------------------------------------

local function Show()
	cancelTweens()

	local offset = X2Boost.SPAWN_OFFSET
	button.Position =
		UDim2.fromScale(0.5 + random:NextNumber(-offset.X, offset.X), 0.5 + random:NextNumber(-offset.Y, offset.Y))
	button.Rotation = -X2Boost.ROTATION_ANGLE
	uiScale.Scale = 0
	button.Visible = true

	scaleTween = TweenService:Create(
		uiScale,
		TweenInfo.new(X2Boost.POP_IN_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = 1 }
	)
	scaleTween:Play()

	-- -angle -> +angle, reversing forever: the "pick me" wobble until pressed.
	rotationTween = TweenService:Create(
		button,
		TweenInfo.new(X2Boost.ROTATION_TIME, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Rotation = X2Boost.ROTATION_ANGLE }
	)
	rotationTween:Play()
end

local function Hide()
	showToken += 1
	if not button.Visible then
		return
	end
	cancelTweens()

	local tween = TweenService:Create(
		uiScale,
		TweenInfo.new(X2Boost.POP_OUT_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.In),
		{ Scale = 0 }
	)
	scaleTween = tween
	tween.Completed:Once(function()
		-- A Show() that started meanwhile owns the button now; leave it alone.
		if scaleTween ~= tween then
			return
		end
		scaleTween = nil
		button.Visible = false
		button.Rotation = 0
	end)
	tween:Play()
end

-- Shows the button after `delay` unless something changed in between: the
-- player stepped off, a boost started, or a newer Hide/ScheduleShow superseded
-- this one.
local function ScheduleShow(delay: number)
	showToken += 1
	local token = showToken
	task.delay(delay, function()
		if token ~= showToken then
			return
		end
		if not onTraining.Value or x2Active.Value then
			return
		end
		Show()
	end)
end

local function OnPressed()
	if not button.Visible or x2Active.Value then
		return
	end
	SoundController.PlayLocalSound(SoundService.SFX.Click)
	task.delay(0.1, function()
		SoundController.PlayLocalSound(SoundService.SFX.PowerBoost)
	end)

	Net:RemoteEvent(RemoteConfig.Training.RequestX2Boost.Name):FireServer()
	Hide()
	-- If the server accepts, TrainingX2Active flips on and this is a no-op;
	-- if it rejected (rare race with a release), the button comes back.
	ScheduleShow(X2Boost.RETRY_DELAY)
end

------------------------------------------------------------------------
-- Highlight
------------------------------------------------------------------------

local function RemoveHighlight()
	if highlight then
		highlight:Destroy()
		highlight = nil
	end
end

local function AddHighlight()
	RemoveHighlight()
	local character = localPlayer.Character
	if not character then
		return
	end
	local instance = Instance.new("Highlight")
	instance.Name = HIGHLIGHT_NAME
	instance.FillColor = X2Boost.HIGHLIGHT_COLOR
	instance.OutlineColor = X2Boost.HIGHLIGHT_COLOR
	instance.FillTransparency = X2Boost.HIGHLIGHT_FILL_TRANSPARENCY
	instance.OutlineTransparency = X2Boost.HIGHLIGHT_OUTLINE_TRANSPARENCY
	instance.DepthMode = Enum.HighlightDepthMode.Occluded
	instance.Adornee = character
	instance.Parent = character
	highlight = instance
end

------------------------------------------------------------------------
-- State
------------------------------------------------------------------------

local function OnTrainingChanged()
	if onTraining.Value then
		ScheduleShow(X2Boost.FIRST_APPEAR_DELAY)
	else
		Hide()
		RemoveHighlight()
	end
end

local function OnX2ActiveChanged()
	if x2Active.Value then
		Hide()
		AddHighlight()
	else
		RemoveHighlight()
		if onTraining.Value then
			ScheduleShow(X2Boost.REAPPEAR_DELAY)
		end
	end
end

function X2TrainingController.Start()
	button = UIRef.Await({ "Main", "Frames", "X2Training" }) :: ImageButton
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.Visible = false
	uiScale = ensureUIScale(button)
	uiScale.Scale = 0

	onTraining = PlayerDataClient.Await(X2Boost.ON_TRAINING_VALUE) :: BoolValue
	x2Active = PlayerDataClient.Await(X2Boost.X2_ACTIVE_VALUE) :: BoolValue

	button.Activated:Connect(OnPressed)
	onTraining.Changed:Connect(OnTrainingChanged)
	x2Active.Changed:Connect(OnX2ActiveChanged)

	-- The old character took the Highlight instance with it; the server resets
	-- both flags on respawn, which hides the button through the handlers above.
	localPlayer.CharacterAdded:Connect(function()
		highlight = nil
	end)

	-- Catch up with whatever state was already true before Start ran.
	if x2Active.Value then
		OnX2ActiveChanged()
	elseif onTraining.Value then
		OnTrainingChanged()
	end
end

return X2TrainingController
