--[[
	GuiScaleUtils

	Pop, pulse and grow effects drive a UIScale rather than Size, so they work
	on UIListLayout children and compose with each other. Every one of them
	shares the element's single UIScale - two would multiply and fight.
]]

local TweenService = game:GetService("TweenService")

local GuiScaleUtils = {}

-- The element's UIScale, created at 1 if it has none.
function GuiScaleUtils.Ensure(gui: GuiObject): UIScale
	local uiScale = gui:FindFirstChildOfClass("UIScale")
	if not uiScale then
		uiScale = Instance.new("UIScale")
		uiScale.Scale = 1
		uiScale.Parent = gui
	end
	return uiScale :: UIScale
end

-- `size` with its X (scale and offset) times `x` and its Y times `y`, for
-- squashing or popping an element by Size when its UIScale is taken.
function GuiScaleUtils.Multiply(size: UDim2, x: number, y: number): UDim2
	return UDim2.new(size.X.Scale * x, size.X.Offset * x, size.Y.Scale * y, size.Y.Offset * y)
end

-- Snaps `gui` to `from` x its size and springs it back to 1 over `duration`
-- (Back Out): a pop from a little bigger, or in from nothing with `from` 0.
function GuiScaleUtils.Pop(gui: GuiObject, from: number, duration: number): Tween
	local scale = GuiScaleUtils.Ensure(gui)
	scale.Scale = from
	local tween = TweenService:Create(scale, TweenInfo.new(duration, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
	tween:Play()
	return tween
end

return GuiScaleUtils
