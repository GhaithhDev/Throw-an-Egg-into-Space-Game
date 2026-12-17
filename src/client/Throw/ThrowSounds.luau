--!strict
--[[
	ThrowSounds

	Plays a throw's sounds - SoundService.SFX entries named in ThrowConfig -
	through SoundController, so the Settings SFX volume applies.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

--//Packages
local TweenUtils = require(ReplicatedStorage.Shared.Packages.TweenUtils)

--//Controllers
local SoundController = require(script.Parent.Parent.Sound.SoundController)

local ThrowSounds = {}

-- `pitch` multiplies the sound's own PlaybackSpeed and `volume` its Volume.
-- Returns the playing copy, or nil if SFX has no such sound.
function ThrowSounds.Play(name: string, pitch: number?, volume: number?): Sound?
	local sfx = SoundService:FindFirstChild("SFX")
	local sound = SoundController.PlayLocalSound(sfx and sfx:FindFirstChild(name) :: Sound?)
	if sound then
		sound.PlaybackSpeed *= pitch or 1
		sound.Volume *= volume or 1
	end
	return sound
end

-- `range`'s value `alpha` (0 to 1) of the way from Min to Max - a pitch that
-- climbs through a sequence.
function ThrowSounds.PitchAt(range: NumberRange, alpha: number): number
	return range.Min + (range.Max - range.Min) * math.clamp(alpha, 0, 1)
end

-- A looping copy. A loop never ends by itself, so the caller stops it
-- (FadeOut).
function ThrowSounds.PlayLoop(name: string): Sound?
	local sound = ThrowSounds.Play(name)
	if sound then
		sound.Looped = true
	end
	return sound
end

-- Fades `sound` out over `duration`, then destroys it.
function ThrowSounds.FadeOut(sound: Sound, duration: number)
	local fade = TweenUtils.Play(sound, duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, { Volume = 0 })
	fade.Completed:Once(function()
		sound:Destroy()
	end)
end

return ThrowSounds
