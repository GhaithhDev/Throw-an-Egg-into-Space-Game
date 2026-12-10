--[[
	InputUtils

	Small keyboard helpers for code that reads held keys every frame instead
	of reacting to presses (admin Fly and Freecam).
]]

--//Services
local UserInputService = game:GetService("UserInputService")

local InputUtils = {}

-- 1 while `positive` is held, -1 while `negative` is, 0 for neither or both.
function InputUtils.KeyAxis(positive: Enum.KeyCode, negative: Enum.KeyCode): number
	return (if UserInputService:IsKeyDown(positive) then 1 else 0) - (if UserInputService:IsKeyDown(negative) then 1 else 0)
end

return InputUtils
