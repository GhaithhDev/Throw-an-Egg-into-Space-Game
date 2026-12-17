--[[
	ThrowFlightWind

	The wind loop while the egg flies: faded in at launch and out at
	touchdown, its volume and pitch following how fast the egg is going.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local ThrowConfig = require(ReplicatedStorage.Shared.Configs.ThrowConfig)

--//Modules
local ThrowSounds = require(script.Parent.ThrowSounds)
local ThrowState = require(script.Parent.ThrowState)

local ThrowFlightWind = {}

local wind: Sound? = nil
local baseVolume = 0
local basePitch = 1
local startedAt = 0

function ThrowFlightWind.Begin()
	wind = ThrowSounds.PlayLoop(ThrowConfig.FLIGHT_WIND_SOUND)
	if not wind then
		return
	end
	ThrowState.Track(wind)
	baseVolume = wind.Volume * ThrowConfig.FLIGHT_WIND_VOLUME
	basePitch = wind.PlaybackSpeed
	wind.Volume = 0
	startedAt = os.clock()
end

-- `speed` is the egg's speed as a fraction of its fastest, 0 to 1.
function ThrowFlightWind.Update(speed: number)
	if not wind then
		return
	end
	local fadeIn = math.min((os.clock() - startedAt) / ThrowConfig.FLIGHT_WIND_FADE, 1)
	local quiet = ThrowConfig.FLIGHT_WIND_QUIET
	local pitch = ThrowConfig.FLIGHT_WIND_PITCH
	wind.Volume = baseVolume * fadeIn * (quiet + (1 - quiet) * speed)
	wind.PlaybackSpeed = basePitch * (pitch.Min + (pitch.Max - pitch.Min) * speed)
end

function ThrowFlightWind.Stop()
	if wind then
		ThrowSounds.FadeOut(wind, ThrowConfig.FLIGHT_WIND_FADE)
		wind = nil
	end
end

return ThrowFlightWind
