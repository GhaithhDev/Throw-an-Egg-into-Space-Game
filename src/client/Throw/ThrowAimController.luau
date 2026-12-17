--!strict
--[[
	ThrowAimController

	Aim: the player, already held still (ThrowPlayer), has the first area's egg
	in hand with the camera drifting behind their right shoulder, looking up at
	the areas, while the timing bar's marker (ThrowTimingBar) sweeps red -> green
	-> red. A press stops it, shows how good it was and plays the press feedback
	(ThrowPressFeedback). Ported from Throw Food.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Configs
local ThrowConfig = require(ReplicatedStorage.Shared.Configs.ThrowConfig)

--//Modules
local ThrowCamera = require(script.Parent.ThrowCamera)
local ThrowInput = require(script.Parent.ThrowInput)
local ThrowPressFeedback = require(script.Parent.ThrowPressFeedback)
local ThrowProps = require(script.Parent.ThrowProps)
local ThrowState = require(script.Parent.ThrowState)
local ThrowTimingBar = require(script.Parent.ThrowTimingBar)

local ThrowAimController = {}

local sweepConnection: RBXScriptConnection? = nil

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

-- Ends the aim: the marker stops, the camera stops drifting and the bar eases
-- away (after the result has had its moment).
function ThrowAimController.Stop()
	StopSweep()
	ThrowCamera.StopDrive()
	ThrowTimingBar.Hide()
end

return ThrowAimController
