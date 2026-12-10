--[[
	HapticUtils

	One-shot vibrations on phones and gamepads; devices without haptics just
	ignore them.
]]

local Workspace = game:GetService("Workspace")

local HapticUtils = {}

local effects: { [Enum.HapticEffectType]: HapticEffect } = {}

-- One non-positional HapticEffect per type, kept under the camera, made on
-- first use (and again if the camera it sat under was replaced).
function HapticUtils.Play(effectType: Enum.HapticEffectType)
	local effect = effects[effectType]
	if not (effect and effect.Parent) then
		effect = Instance.new("HapticEffect")
		effect.Type = effectType
		effect.Parent = Workspace.CurrentCamera
		effects[effectType] = effect
	end
	effect:Play()
end

return HapticUtils
