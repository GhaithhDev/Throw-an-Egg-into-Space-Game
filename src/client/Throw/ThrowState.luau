--!strict
--[[
	ThrowState

	What every phase of a throw shares: which phase the sequence is in, the
	instances it created (destroyed together when it ends), and Animate, the
	per-frame loop every phase's motion runs on.

	  Idle      not throwing
	  Aiming    the egg in hand, the timing bar sweeping
	  Throwing  the bar stopped: the throw animation plays while the server
	            rolls the result
	  Playing   the flight, the landing, the size climb and the hatch
	  Reveal    the animal's card, until it's dismissed
]]

--//Services
local RunService = game:GetService("RunService")

export type Phase = "Idle" | "Aiming" | "Throwing" | "Playing" | "Reveal"

local ThrowState = {}

ThrowState.Phase = "Idle" :: Phase

local tracked: { Instance } = {}

-- For checks after a yield: the phase may have moved on meanwhile (a death
-- cleans up), which comparing the field straight after setting it hides from
-- the type checker.
function ThrowState.Is(phase: Phase): boolean
	return ThrowState.Phase == phase
end

-- Keeps `instance` until the sequence ends.
function ThrowState.Track<T>(instance: T): T
	table.insert(tracked, instance :: any)
	return instance
end

-- Calls `step` every frame for `duration` seconds with how far through it is
-- (0 to 1) and the seconds elapsed, ending on exactly 1. Stops early, returning
-- false, as soon as the sequence leaves `phase` (a death cleaned up).
function ThrowState.Animate(phase: Phase, duration: number, step: (alpha: number, elapsed: number) -> ()): boolean
	local elapsed = 0
	while elapsed < duration do
		elapsed = math.min(elapsed + RunService.RenderStepped:Wait(), duration)
		if ThrowState.Phase ~= phase then
			return false
		end
		step(elapsed / duration, elapsed)
	end
	return true
end

function ThrowState.DestroyTracked()
	for _, instance in tracked do
		instance:Destroy()
	end
	table.clear(tracked)
end

return ThrowState
