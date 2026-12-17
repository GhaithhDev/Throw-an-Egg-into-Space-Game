--[[
	ThrowPressFeedback

	What a timing bar press feels like beyond the bar itself (ThrowTimingBar):
	a field-of-view kick and a light camera shake, a vibration on phones and
	gamepads, a thunk, and a sting pitched by the section it landed on.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local ThrowConfig = require(ReplicatedStorage.Shared.Configs.ThrowConfig)

--//Packages
local HapticUtils = require(ReplicatedStorage.Shared.Packages.HapticUtils)

--//Controllers
local CameraShakeController = require(script.Parent.Parent.Camera.CameraShakeController)

--//Modules
local ThrowCamera = require(script.Parent.ThrowCamera)
local ThrowSounds = require(script.Parent.ThrowSounds)

local ThrowPressFeedback = {}

function ThrowPressFeedback.Play(section: number)
	ThrowCamera.Punch(ThrowConfig.PRESS_FOV_PUNCH)
	CameraShakeController.Shake(ThrowConfig.PRESS_SHAKE)
	HapticUtils.Play(ThrowConfig.PRESS_HAPTIC)
	ThrowSounds.Play(ThrowConfig.PRESS_SOUND)
	ThrowSounds.Play(ThrowConfig.STING_SOUND, ThrowConfig.STING_PITCH[section])
end

return ThrowPressFeedback
