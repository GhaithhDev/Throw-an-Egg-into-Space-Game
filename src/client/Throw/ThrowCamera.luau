--!strict
--[[
	ThrowCamera

	Every camera move a throw makes (port of Throw Food's ThrowCamera):
	  Drive         any shot that runs every frame
	  ToStance      behind the player's right shoulder while aiming, looking up
	                at the areas, drifting slightly until StopDrive
	  Punch         a quick field-of-view kick (the press, the release, a
	                transform, the reveal's last letter)
	  Chase         with the egg, every frame: under it looking up on the way up,
	                over it looking down on the way down, easing the field of view
	                toward SetFovTarget's (speed feel, slow-mo)
	  FrameOn       eases to a fixed framing of a point and drifts there (the
	                egg's climb and hatch)
	  RevealPull    from close on the egg's spot, pull out to the animal, drift
	  Restore       back to following the player's character

	Shots that run on their own every frame go through Drive: bound at the
	Camera render priority, so CameraShakeController's shake (Camera + 1)
	always lands on top of them.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

--//Configs
local ThrowConfig = require(ReplicatedStorage.Shared.Configs.ThrowConfig)

--//Packages
local TweenUtils = require(ReplicatedStorage.Shared.Packages.TweenUtils)

local ThrowCamera = {}

local DRIVE_STEP = "ThrowCamera"

export type Shot = (elapsed: number, deltaTime: number) -> CFrame

local driving = false
-- What the field of view was before the throw touched it, for Punch to
-- return to and Restore to put back.
local baseFieldOfView: number? = nil
local fovTween: Tween? = nil
-- Degrees off the base field of view Chase eases toward.
local fovTarget = 0
-- The chase's blend in: where the camera was as it began, and for how long.
local chaseFrom: CFrame? = nil
local chaseElapsed = 0

local Ease = TweenUtils.Ease

-- The field of view the throw started from.
function ThrowCamera.BaseFov(): number
	local base = baseFieldOfView or Workspace.CurrentCamera.FieldOfView
	baseFieldOfView = base
	return base
end

-- A slow wander, `elapsed` seconds in: up to `distance` studs and `angle`
-- degrees, about `speed` swings a second. math.noise is 0 at whole numbers,
-- so it starts on the exact framing, and stays within about +-0.5, hence the
-- doubling.
function ThrowCamera.Sway(elapsed: number, speed: number, distance: number, angle: number): CFrame
	local t = elapsed * speed
	local reach = distance * 2
	local turn = math.rad(angle) * 2
	return CFrame.new(math.noise(t, 1) * reach, math.noise(t, 2) * reach, 0)
		* CFrame.Angles(math.noise(t, 3) * turn, math.noise(t, 4) * turn, 0)
end

local function CancelPunch()
	if fovTween then
		fovTween:Cancel()
		fovTween = nil
	end
end

-- Points the camera at `shot` every frame until StopDrive or the next Drive.
function ThrowCamera.Drive(shot: Shot)
	ThrowCamera.StopDrive()
	local camera = Workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	ThrowCamera.BaseFov()
	local startedAt = os.clock()
	driving = true
	RunService:BindToRenderStep(DRIVE_STEP, Enum.RenderPriority.Camera.Value, function(deltaTime)
		camera.CFrame = shot(os.clock() - startedAt, deltaTime)
	end)
end

function ThrowCamera.StopDrive()
	if driving then
		driving = false
		RunService:UnbindFromRenderStep(DRIVE_STEP)
	end
end

-- Over the right shoulder of the player standing at `root`.
function ThrowCamera.ToStance(root: BasePart)
	local rootCFrame = root.CFrame
	local from = Workspace.CurrentCamera.CFrame
	local goal = CFrame.lookAt(
		rootCFrame:PointToWorldSpace(ThrowConfig.STANCE_CAMERA_OFFSET),
		rootCFrame:PointToWorldSpace(ThrowConfig.STANCE_CAMERA_LOOK_OFFSET)
	)
	ThrowCamera.Drive(function(elapsed)
		local alpha = Ease(elapsed / ThrowConfig.STANCE_CAMERA_TWEEN_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		return from:Lerp(goal, alpha)
			* ThrowCamera.Sway(
				elapsed,
				ThrowConfig.STANCE_CAMERA_SWAY_SPEED,
				ThrowConfig.STANCE_CAMERA_SWAY_DISTANCE,
				ThrowConfig.STANCE_CAMERA_SWAY_ANGLE
			)
	end)
end

-- Snaps the field of view in by `amount` degrees and eases it back out.
function ThrowCamera.Punch(amount: number)
	local camera = Workspace.CurrentCamera
	local base = ThrowCamera.BaseFov()
	CancelPunch()

	local kickIn = TweenService:Create(
		camera,
		TweenInfo.new(ThrowConfig.PRESS_FOV_IN_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ FieldOfView = base - amount }
	)
	fovTween = kickIn
	kickIn.Completed:Once(function(state)
		if state ~= Enum.PlaybackState.Completed or fovTween ~= kickIn then
			return
		end
		local easeOut = TweenService:Create(
			camera,
			TweenInfo.new(ThrowConfig.PRESS_FOV_OUT_TIME, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
			{ FieldOfView = base }
		)
		fovTween = easeOut
		easeOut:Play()
	end)
	kickIn:Play()
end

-- What Chase eases the field of view toward: `offset` degrees off the
-- base (wider when positive).
function ThrowCamera.SetFovTarget(offset: number)
	fovTarget = offset
end

-- Takes the camera off the stance and onto the egg: the next Chase calls ease
-- from where it is now over CHASE_IN_TIME.
function ThrowCamera.BeginChase()
	ThrowCamera.StopDrive()
	chaseFrom = Workspace.CurrentCamera.CFrame
	chaseElapsed = 0
end

-- Keeps the egg at `position` in shot. `back` is flat, from the egg toward the
-- camera; `turn` goes from 0 (under it looking up, rising) to 1 (over it looking
-- down, falling); `speed` 0 to 1 pulls the camera further away. Never goes under
-- `floorY`. The place is worked out from the egg every frame rather than eased
-- toward: at thousands of studs a second, easing leaves the egg out of sight.
function ThrowCamera.Chase(position: Vector3, back: Vector3, turn: number, speed: number, floorY: number, deltaTime: number)
	local camera = Workspace.CurrentCamera
	local up = ThrowConfig.CHASE_RISE_UP + (ThrowConfig.CHASE_FALL_UP - ThrowConfig.CHASE_RISE_UP) * turn
	local offset = (back * ThrowConfig.CHASE_BACK + Vector3.yAxis * up) * (1 + ThrowConfig.CHASE_SPEED_PULL * speed)
	local eye = position + offset
	eye = Vector3.new(eye.X, math.max(eye.Y, floorY + ThrowConfig.CHASE_FLOOR_CLEARANCE), eye.Z)
	local ahead = Vector3.yAxis * ThrowConfig.CHASE_LOOK_AHEAD * (1 - 2 * turn)
	local goal = CFrame.lookAt(eye, position + ahead)

	chaseElapsed += deltaTime
	local alpha = Ease(chaseElapsed / ThrowConfig.CHASE_IN_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	camera.CFrame = if chaseFrom and alpha < 1 then chaseFrom:Lerp(goal, alpha) else goal

	-- A punch has the field of view to itself until it's done.
	if fovTween and fovTween.PlaybackState == Enum.PlaybackState.Playing then
		return
	end
	local fovAlpha = 1 - math.exp(-ThrowConfig.FOV_SMOOTHING * deltaTime)
	camera.FieldOfView += (ThrowCamera.BaseFov() + fovTarget - camera.FieldOfView) * fovAlpha
end

-- Puts the field of view straight back on the base, the target with it.
function ThrowCamera.ResetFov()
	fovTarget = 0
	if baseFieldOfView then
		Workspace.CurrentCamera.FieldOfView = baseFieldOfView
	end
end

-- Where to stand to frame something `size` studs across centred on `center`,
-- seen from `facing` (flat, pointing from the subject toward the camera):
-- `distance` sizes away, `height` of that up.
function ThrowCamera.Framing(center: Vector3, size: number, facing: Vector3, distance: number, height: number, minDistance: number?): Vector3
	local away = math.max(size * distance, minDistance or 0)
	return center + facing * away + Vector3.yAxis * away * height
end

-- Eases from wherever the camera is to looking at `getTarget()` from
-- `getEye()` over `time` (both re-read every frame, so a growing egg stays
-- framed), then keeps drifting there until the next Drive.
function ThrowCamera.FrameOn(getEye: () -> Vector3, getTarget: () -> Vector3, time: number)
	local from = Workspace.CurrentCamera.CFrame
	ThrowCamera.Drive(function(elapsed)
		local alpha = Ease(elapsed / time, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local goal = CFrame.lookAt(getEye(), getTarget())
		return from:Lerp(goal, alpha)
			* ThrowCamera.Sway(
				elapsed,
				ThrowConfig.REVEAL_DRIFT_SPEED,
				ThrowConfig.REVEAL_DRIFT_DISTANCE,
				ThrowConfig.REVEAL_DRIFT_ANGLE
			)
	end)
end

-- Cuts to close on `fromCenter` (a spot `fromSize` across) on a narrow field
-- of view, then over `zoomTime` pulls out (slow, faster, slow) and widens back
-- to the base to frame `subject` from `facing` (flat, from the subject toward
-- the camera), swung REVEAL_CAMERA_ANGLE to the side. Keeps drifting there
-- until the next Drive. Doesn't yield; returns what skips straight to the
-- end of the pull.
function ThrowCamera.RevealPull(fromCenter: Vector3, fromSize: number, subject: Model, facing: Vector3, zoomTime: number): () -> ()
	CancelPunch()
	facing = CFrame.Angles(0, math.rad(ThrowConfig.REVEAL_CAMERA_ANGLE), 0):VectorToWorldSpace(facing)
	local camera = Workspace.CurrentCamera
	local base = ThrowCamera.BaseFov()

	local boundingBox, size = subject:GetBoundingBox()
	local toTarget = boundingBox.Position
	local toEye = ThrowCamera.Framing(
		toTarget,
		math.max(size.X, size.Y, size.Z),
		facing,
		ThrowConfig.REVEAL_CAMERA_DISTANCE,
		ThrowConfig.REVEAL_CAMERA_HEIGHT,
		ThrowConfig.REVEAL_CAMERA_MIN_DISTANCE
	)
	local fromEye = ThrowCamera.Framing(fromCenter, fromSize, facing, ThrowConfig.REVEAL_ZOOM_START_DISTANCE, ThrowConfig.REVEAL_CAMERA_HEIGHT)

	local zooming = true
	local now = 0 -- seconds into the pull, skips included
	local skipped = 0
	camera.FieldOfView = ThrowConfig.REVEAL_ZOOM_START_FOV

	ThrowCamera.Drive(function(elapsed)
		now = elapsed + skipped
		local progress = now / zoomTime
		local alpha = Ease(progress, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
		-- Only while zooming, so Punch has the field of view to itself after.
		if zooming then
			zooming = progress < 1
			camera.FieldOfView = ThrowConfig.REVEAL_ZOOM_START_FOV + (base - ThrowConfig.REVEAL_ZOOM_START_FOV) * alpha
		end
		return CFrame.lookAt(fromEye:Lerp(toEye, alpha), fromCenter:Lerp(toTarget, alpha))
			* ThrowCamera.Sway(now, ThrowConfig.REVEAL_DRIFT_SPEED, ThrowConfig.REVEAL_DRIFT_DISTANCE, ThrowConfig.REVEAL_DRIFT_ANGLE)
	end)

	return function()
		skipped += math.max(zoomTime - now, 0)
	end
end

function ThrowCamera.Restore(humanoid: Humanoid?)
	ThrowCamera.StopDrive()
	CancelPunch()
	fovTarget = 0
	local camera = Workspace.CurrentCamera
	if baseFieldOfView then
		camera.FieldOfView = baseFieldOfView
		baseFieldOfView = nil
	end
	camera.CameraType = Enum.CameraType.Custom
	if humanoid then
		camera.CameraSubject = humanoid
	end
end

return ThrowCamera
