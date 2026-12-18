--!strict
--[[
	ThrowRevealSilhouette

	Keeps a revealed animal a mystery: pure black (a copy of
	Shared.Assets.VFX.<ThrowConfig.REVEAL_SILHOUETTE>, a Highlight with a solid
	black fill) through the spin and the name spelling out, and on the payoff
	the black drains off it and its real colours flood in. Ported from Throw
	Food's ThrowAttractSilhouette.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local ThrowConfig = require(ReplicatedStorage.Shared.Configs.ThrowConfig)

--//Packages
local TweenUtils = require(ReplicatedStorage.Shared.Packages.TweenUtils)

--//Modules
local ThrowProps = require(script.Parent.ThrowProps)

local ThrowRevealSilhouette = {}

-- Blacks `model` out. It goes when the model does.
function ThrowRevealSilhouette.Apply(model: Model)
	local template = ThrowProps.GetVFX(ThrowConfig.REVEAL_SILHOUETTE)
	if not (template and template:IsA("Highlight")) then
		warn(`[ThrowRevealSilhouette] no Shared.Assets.VFX.{ThrowConfig.REVEAL_SILHOUETTE} Highlight`)
		return
	end
	local silhouette = template:Clone()
	silhouette.Adornee = model
	silhouette.Parent = model
end

-- Floods `model`'s colours back in and removes its silhouette.
function ThrowRevealSilhouette.Flood(model: Model)
	local silhouette = model:FindFirstChild(ThrowConfig.REVEAL_SILHOUETTE)
	if not (silhouette and silhouette:IsA("Highlight")) then
		return
	end
	local fade = TweenUtils.Play(silhouette, ThrowConfig.REVEAL_SILHOUETTE_FLOOD_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, {
		FillTransparency = 1,
		OutlineTransparency = 1,
	})
	fade.Completed:Once(function()
		silhouette:Destroy()
	end)
end

return ThrowRevealSilhouette
