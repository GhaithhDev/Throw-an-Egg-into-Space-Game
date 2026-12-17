--!strict
--[[
	ThrowSky

	The sky darkening into space as the egg climbs: Lighting.ClockTime slides from
	the hub's own time toward SKY_CLOCK_TIME between SKY_FROM and SKY_FULL studs
	up, and back on the way down. Only on the thrower's screen.
]]

--//Services
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local ThrowConfig = require(ReplicatedStorage.Shared.Configs.ThrowConfig)

local ThrowSky = {}

-- The hub's own time, while a throw has changed it.
local hubClockTime: number? = nil

-- Call every frame with the egg's height above the hub.
function ThrowSky.Update(height: number)
	local alpha = math.clamp((height - ThrowConfig.SKY_FROM) / (ThrowConfig.SKY_FULL - ThrowConfig.SKY_FROM), 0, 1)
	if alpha <= 0 then
		ThrowSky.Restore()
		return
	end
	local base = hubClockTime or Lighting.ClockTime
	hubClockTime = base
	Lighting.ClockTime = base + (ThrowConfig.SKY_CLOCK_TIME - base) * alpha
end

function ThrowSky.Restore()
	if hubClockTime then
		Lighting.ClockTime = hubClockTime
		hubClockTime = nil
	end
end

return ThrowSky
