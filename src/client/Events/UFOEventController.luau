local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Net = require(ReplicatedStorage.Shared.Packages.Net)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local UFOEventConfig = require(ReplicatedStorage.Shared.Configs.Events.UFOEventConfig)
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local PopupController = require(script.Parent.Parent.UI.PopupController)

local LocalPlayer = Players.LocalPlayer

local UFOEventController = {}

-- The key panels and throws are blocked under while a ship holds the player.
local BLOCK_HOLD = "UFO"

type Session = { cancelled: boolean, rootPart: BasePart?, wasAnchored: boolean? }

-- The one in-flight abduction sequence for this client, if any.
local currentSession: Session? = nil

-- The character's own movement/physics is client-owned, so the whole
-- lift/hold/lower sequence is driven locally here rather than by the server.
-- Anchoring the root part is what keeps player input from fighting it.
local function endSession(session: Session)
	if session.cancelled then return end
	session.cancelled = true

	if session.rootPart then
		session.rootPart.Anchored = session.wasAnchored or false
	end
	if currentSession == session then
		currentSession = nil
		PopupController.SetBlocked(BLOCK_HOLD, false)
	end
end

local function tweenPivot(character: Model, session: Session, rotation: CFrame, fromPos: Vector3, toPos: Vector3, duration: number, onDone: () -> ())
	if session.cancelled then return end

	if duration <= 0 then
		character:PivotTo(CFrame.new(toPos) * rotation)
		onDone()
		return
	end

	local startTime = os.clock()
	local connection
	connection = RunService.Heartbeat:Connect(function()
		if session.cancelled or not character.Parent then
			connection:Disconnect()
			return
		end

		local alpha = math.clamp((os.clock() - startTime) / duration, 0, 1)
		character:PivotTo(CFrame.new(fromPos:Lerp(toPos, alpha)) * rotation)
		if alpha >= 1 then
			connection:Disconnect()
			onDone()
		end
	end)
end

local function liftCharacter(character: Model, targetPosition: Vector3)
	local rootPart = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local session: Session = {
		cancelled = false,
		rootPart = rootPart,
		wasAnchored = rootPart and rootPart.Anchored,
	}
	currentSession = session
	PopupController.CloseCurrent()
	PopupController.SetBlocked(BLOCK_HOLD, true)

	-- Anchored for the whole sequence, not just while a tween is actively
	-- driving it - otherwise gravity takes over during the gap between the
	-- up-tween finishing and the down-tween starting (the "hold" while the
	-- reward VFX plays) and the character free-falls away before either the
	-- hold or the down-tween's start position mean anything.
	if rootPart then rootPart.Anchored = true end

	-- Safety net independent of the tween chain below, in case the character
	-- gets removed (death/respawn) mid-sequence - endSession is a no-op if
	-- already ended.
	task.delay(UFOEventConfig.TotalSequenceDuration + 0.5, function()
		endSession(session)
	end)

	local rotation = character:GetPivot().Rotation
	local startPosition = character:GetPivot().Position
	local topPosition = targetPosition

	tweenPivot(character, session, rotation, startPosition, topPosition, UFOEventConfig.CharacterMovingUpDuration, function()
		if session.cancelled then return end

		local rewardSound = SoundService:FindFirstChild("SFX") and SoundService.SFX:FindFirstChild("Win")
		if rewardSound then
			SoundController.PlayLocalSound(rewardSound)
		end

		task.delay(UFOEventConfig.ApplyingRewardDuration, function()
			if session.cancelled or not character.Parent then return end

			tweenPivot(character, session, rotation, topPosition, startPosition, UFOEventConfig.CharacterMovingDownDuration, function()
				endSession(session)
			end)
		end)
	end)
end

------------------------------------------------------------------------
-- EventsController lifecycle
------------------------------------------------------------------------

function UFOEventController.StartEvent(_eventData) end

function UFOEventController.UpdateEvent(_secondsLeft: number) end

-- An in-flight abduction is left to finish on its own - the lift already
-- has its target and the server's reward doesn't depend on the event.
function UFOEventController.StopEvent() end

-- Whether this client is mid-abduction (lifted, held or being lowered). The Power
-- reward lands while this is true, which is how PowerCollect tells it apart from
-- other Power gains.
function UFOEventController.IsAbducting(): boolean
	return currentSession ~= nil
end

function UFOEventController.Start()
	Net:Connect(RemoteConfig.Events.AbductionStarted.Name, function(targetPosition: Vector3)
		local character = LocalPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not character or not humanoid then return end
		-- Something else is holding the player still (aiming a throw, which the
		-- server can't see): the reward still lands, without the lift.
		local rootPart = character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if rootPart and rootPart.Anchored then return end

		liftCharacter(character, targetPosition)
	end)
end

return UFOEventController
