--!strict
--[[
	ThrowEgg

	The flying egg. It leaves the hand as the first area's egg and, each time it's
	told it has reached a new area (Enter), turns into that area's: the old model
	goes and the new one takes its place on the same frame, popping bigger and
	springing back, with a burst in the area's colour, a flash, a camera kick and
	shake, a vibration and a sound a little higher each time. It only ever turns
	forward, so falling back down through lower areas never changes it.

	Reads from StarterGui.ThrowGui:
	  TransformFlash   Frame (full screen, hidden)
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local ThrowConfig = require(ReplicatedStorage.Shared.Configs.ThrowConfig)

--//Packages
local HapticUtils = require(ReplicatedStorage.Shared.Packages.HapticUtils)
local TweenUtils = require(ReplicatedStorage.Shared.Packages.TweenUtils)
local VFXUtils = require(ReplicatedStorage.Shared.Packages.VFXUtils)

--//Controllers
local CameraShakeController = require(script.Parent.Parent.Camera.CameraShakeController)

--//Modules
local ThrowCamera = require(script.Parent.ThrowCamera)
local ThrowProps = require(script.Parent.ThrowProps)
local ThrowSounds = require(script.Parent.ThrowSounds)
local ThrowState = require(script.Parent.ThrowState)

local ThrowEgg = {}

export type Egg = {
	Model: Model,
	Trail: BasePart?,
	AreaIndex: number,
	RestScale: number, -- the model's scale at FLYING_EGG_SIZE
	PopAt: number?, -- os.clock() it last transformed, while still springing back
}

local flash: GuiObject
local flashTween: Tween? = nil

local function Build(area: string): Model?
	local model = ThrowProps.BuildEgg(area, ThrowConfig.FLYING_EGG_SIZE)
	if model then
		model.Parent = Workspace
		ThrowState.Track(model)
	end
	return model
end

-- Gold after a press on the last (PERFECT!) section.
local function BuildTrail(start: Vector3, section: number): BasePart?
	local perfect = section == #ThrowConfig.TIMING_SECTIONS
	local trail = ThrowProps.BuildTrail(if perfect then ThrowConfig.PERFECT_TRAIL else ThrowConfig.TRAIL)
	if trail then
		trail.CFrame = CFrame.new(start)
		trail.Parent = Workspace
		ThrowState.Track(trail)
	end
	return trail
end

local function Flash(color: Color3)
	if flashTween then
		flashTween:Cancel()
	end
	flash.BackgroundColor3 = color
	flash.BackgroundTransparency = ThrowConfig.TRANSFORM_FLASH
	flash.Visible = true
	local tween = TweenUtils.Play(flash, ThrowConfig.TRANSFORM_FLASH_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, {
		BackgroundTransparency = 1,
	})
	flashTween = tween
	tween.Completed:Once(function(state)
		if state == Enum.PlaybackState.Completed then
			flash.Visible = false
		end
	end)
end

local function Celebrate(position: Vector3, areaIndex: number, color: Color3)
	local template = ThrowProps.GetVFX(ThrowConfig.TRANSFORM_VFX)
	if template and template:IsA("Attachment") then
		VFXUtils.Burst(template, CFrame.new(position), { Tint = color, Size = ThrowConfig.TRANSFORM_VFX_SCALE })
	end
	Flash(color)
	ThrowCamera.Punch(ThrowConfig.TRANSFORM_FOV_PUNCH)
	CameraShakeController.Shake(ThrowConfig.TRANSFORM_SHAKE)
	HapticUtils.Play(ThrowConfig.TRANSFORM_HAPTIC)
	ThrowSounds.Play(ThrowConfig.TRANSFORM_SOUND, 1 + (areaIndex - 1) * ThrowConfig.TRANSFORM_PITCH_STEP)
end

function ThrowEgg.Bind(gui: ScreenGui)
	flash = gui:WaitForChild("TransformFlash") :: GuiObject
	flash.Visible = false
end

-- The first area's egg at `start`. Nil if its model is missing.
function ThrowEgg.Launch(start: Vector3, section: number): Egg?
	local model = Build(AreasConfig.AreaOrder[1])
	if not model then
		return nil
	end
	model:PivotTo(CFrame.new(start))
	return { Model = model, Trail = BuildTrail(start, section), AreaIndex = 1, RestScale = model:GetScale() }
end

-- The egg is in area number `areaIndex`: turns it into that area's if it's a
-- higher one than it has reached yet. Returns whether it did.
function ThrowEgg.Enter(egg: Egg, areaIndex: number): boolean
	if areaIndex <= egg.AreaIndex then
		return false
	end
	egg.AreaIndex = areaIndex
	local area = AreasConfig.AreaOrder[areaIndex]
	local model = Build(area)
	-- A missing model keeps the egg it was rather than leaving nothing flying.
	if model then
		model:PivotTo(egg.Model:GetPivot())
		egg.Model:Destroy()
		egg.Model = model
		egg.RestScale = model:GetScale()
		egg.PopAt = os.clock()
	end
	Celebrate(egg.Model:GetPivot().Position, areaIndex, AreasConfig.Eggs[area].Color)
	return true
end

-- Places the egg for this frame, springing back from its last transform.
function ThrowEgg.Move(egg: Egg, position: Vector3, rotation: CFrame)
	if egg.PopAt then
		local alpha = math.min((os.clock() - egg.PopAt) / ThrowConfig.TRANSFORM_POP_TIME, 1)
		local settled = TweenUtils.Ease(alpha, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		egg.Model:ScaleTo(egg.RestScale * (ThrowConfig.TRANSFORM_POP + (1 - ThrowConfig.TRANSFORM_POP) * settled))
		if alpha >= 1 then
			egg.PopAt = nil
		end
	end
	egg.Model:PivotTo(CFrame.new(position) * rotation)
	if egg.Trail then
		egg.Trail.CFrame = CFrame.new(position)
	end
end

-- Straight to its own size, whatever it was springing back from.
function ThrowEgg.Settle(egg: Egg)
	egg.PopAt = nil
	egg.Model:ScaleTo(egg.RestScale)
end

-- Lets the ribbon fade out behind the impact rather than follow the bounce.
function ThrowEgg.ReleaseTrail(egg: Egg)
	local ribbon = egg.Trail and egg.Trail:FindFirstChildOfClass("Trail")
	if ribbon then
		ribbon.Enabled = false
	end
end

function ThrowEgg.Hide()
	if flashTween then
		flashTween:Cancel()
		flashTween = nil
	end
	if flash then
		flash.Visible = false
	end
end

return ThrowEgg
