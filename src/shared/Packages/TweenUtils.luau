--[[
	TweenUtils

	TweenService:Create(...):Play() in one call, for the many one-shot tweens
	that only need a duration and an easing; and Ease, the same easing curves
	for motion driven by hand every frame.
]]

local TweenService = game:GetService("TweenService")

local TweenUtils = {}

-- Creates and plays the tween, and returns it for Completed or Cancel.
function TweenUtils.Play(
	instance: Instance,
	duration: number,
	style: Enum.EasingStyle,
	direction: Enum.EasingDirection,
	goal: { [string]: any }
): Tween
	local tween = TweenService:Create(instance, TweenInfo.new(duration, style, direction), goal)
	tween:Play()
	return tween
end

-- How far along `style`/`direction` is at `alpha` (0 to 1, clamped).
function TweenUtils.Ease(alpha: number, style: Enum.EasingStyle, direction: Enum.EasingDirection): number
	return TweenService:GetValue(math.clamp(alpha, 0, 1), style, direction)
end

return TweenUtils
