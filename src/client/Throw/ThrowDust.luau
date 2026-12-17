--!strict
--[[
	ThrowDust

	A puff of dust kicked up off the ground: Shared.Assets.VFX.<LAND_VFX>, its
	dust tinted to the ground it lands on, lightened a little. The egg's
	landing and its settle both use it.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local ThrowConfig = require(ReplicatedStorage.Shared.Configs.ThrowConfig)

--//Packages
local VFXUtils = require(ReplicatedStorage.Shared.Packages.VFXUtils)

--//Modules
local ThrowProps = require(script.Parent.ThrowProps)
local ThrowWorld = require(script.Parent.ThrowWorld)

local ThrowDust = {}

-- A burst at `position` (on the ground), `scale` times the template's particle
-- count, tinted by what it sits on.
function ThrowDust.Burst(position: Vector3, scale: number)
	local template = ThrowProps.GetVFX(ThrowConfig.LAND_VFX)
	if not (template and template:IsA("Attachment")) then
		return
	end
	local hit = ThrowWorld.GroundHit(position)
	local tint = hit and ThrowWorld.GroundColor(hit):Lerp(Color3.new(1, 1, 1), ThrowConfig.LAND_DUST_LIGHTEN)
	VFXUtils.Burst(template, CFrame.new(position + Vector3.yAxis * ThrowConfig.DUST_LIFT), { Scale = scale, Tint = tint })
end

return ThrowDust
