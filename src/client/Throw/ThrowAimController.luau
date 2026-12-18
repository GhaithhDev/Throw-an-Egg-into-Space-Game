--!strict
--[[
	ThrowAimController

	Aim: the player, already held still (ThrowPlayer), holds the first area's
	egg low in both hands, knees bent, pumping it up and down (HOLD_ANIMATION,
	looped), with the camera drifting behind their right shoulder, looking up at
	the areas, while the timing bar's marker (ThrowTimingBar) sweeps red -> green
	-> red. A press stops it, shows how good it was and plays the press feedback
	(ThrowPressFeedback); the throw animation takes over from the hold
	(ThrowReleaseController). Ported from Throw Food.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Configs
local ThrowConfig = require(ReplicatedStorage.Shared.Configs.ThrowConfig)

--//Controllers
local AnimationController = require(script.Parent.Parent.Animation.AnimationController)

--//Modules
local ThrowCamera = require(script.Parent.ThrowCamera)
local ThrowInput = require(script.Parent.ThrowInput)
local ThrowPressFeedback = require(script.Parent.ThrowPressFeedback)
local ThrowProps = require(script.Parent.ThrowProps)
local ThrowState = require(script.Parent.ThrowState)
local ThrowTimingBar = require(script.Parent.ThrowTimingBar)

local ThrowAimController = {}

local sweepConnection: RBXScriptConnection? = nil
-- Whose hold animation is playing, so Stop can end it.
local holdingCharacter: Model? = nil

local function StopSweep()
	if sweepConnection then
		sweepConnection:Disconnect()
		sweepConnection = nil
	end
end

-- Bounces the marker between 0 = bottom (first section, red) and 1 = top (last,
-- green) until a press stops it. Returns the section it stopped on, or nil if the
-- sequence ended first. The bar stays up, frozen there, until Stop.
local function WaitForSection(): number?
	local startedAt = os.clock()
	local progress = 0
	ThrowTimingBar.Show()
	sweepConnection = RunService.RenderStepped:Connect(function()
		local cycle = ((os.clock() - startedAt) / ThrowConfig.BAR_CYCLE_TIME) % 1
		progress = 1 - math.abs(cycle * 2 - 1)
		ThrowTimingBar.SetProgress(progress)
	end)

	local pressed = ThrowInput.WaitForPress()
	StopSweep()
	return if pressed then ThrowTimingBar.SectionAt(progress) else nil
end

function ThrowAimController.Bind(gui: ScreenGui)
	ThrowTimingBar.Bind(gui)
end

-- Puts the egg in hand and the camera in place, then waits for the press.
-- Returns the section it stopped on (nil if the sequence ended while aiming) and
-- the held egg.
function ThrowAimController.Play(character: Model, root: BasePart): (number?, Model?)
	holdingCharacter = character
	AnimationController.Play(character, ThrowConfig.HOLD_ANIMATION, true, Enum.AnimationPriority.Action3, ThrowConfig.HOLD_FADE_TIME)
	local heldEgg = ThrowProps.HoldEgg(character, ThrowConfig.HELD_EGG_SIZE)
	if heldEgg then
		ThrowState.Track(heldEgg)
	end
	ThrowCamera.ToStance(root)
	local section = WaitForSection()
	if section then
		ThrowTimingBar.ShowResult(section)
		ThrowPressFeedback.Play(section)
	end
	return section, heldEgg
end

-- Lets go of the hold pose, blending out over `fadeTime` seconds (into the
-- throw animation once that's playing).
function ThrowAimController.StopHold(fadeTime: number?)
	if holdingCharacter then
		AnimationController.Stop(holdingCharacter, ThrowConfig.HOLD_ANIMATION, fadeTime)
		holdingCharacter = nil
	end
end

-- Ends the aim: the hold pose lets go, the marker stops, the camera stops
-- drifting and the bar eases away (after the result has had its moment).
function ThrowAimController.Stop()
	ThrowAimController.StopHold()
	StopSweep()
	ThrowCamera.StopDrive()
	ThrowTimingBar.Hide()
end

return ThrowAimController
