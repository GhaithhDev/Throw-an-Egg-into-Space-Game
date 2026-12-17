--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

--//Configs
local UIGrowConfig = require(ReplicatedStorage.Shared.Configs.UIEffects.UIGrow)
local Tags = require(ReplicatedStorage.Shared.Configs.Tags)

--//Packages
local GuiScaleUtils = require(ReplicatedStorage.Shared.Packages.GuiScaleUtils)
local TagBinder = require(script.Parent.TagBinder)

-- Grows tagged elements to GrowBy times their size and tweens them back, over
-- and over, resting Interval seconds between pulses. Goes through the
-- element's UIScale, so a Size or Position tween on it still composes.
local UIGrow = {}

type State = {
	scale: UIScale,
	baseScale: number,
	tween: Tween,
}

local active: { [GuiObject]: State } = {}

local function setup(ui: GuiObject)
	local function setting(key: string)
		return TagBinder.Setting(ui, "Grow", UIGrowConfig, key)
	end

	local scale = GuiScaleUtils.Ensure(ui)
	-- reverses = the shrink back; the delay is the rest before each pulse
	local tween = TweenService:Create(
		scale,
		TweenInfo.new(setting("GrowTime"), Enum.EasingStyle.Sine, Enum.EasingDirection.Out, -1, true, setting("Interval")),
		{ Scale = scale.Scale * setting("By") }
	)
	active[ui] = { scale = scale, baseScale = scale.Scale, tween = tween }
	tween:Play()
end

local function cleanup(ui: GuiObject)
	local state = active[ui]
	active[ui] = nil
	if not state then
		return
	end
	state.tween:Cancel()
	if ui.Parent then
		state.scale.Scale = state.baseScale
	end
end

function UIGrow.Start()
	TagBinder.Bind(Tags.UIGrow, setup, cleanup)
end

return UIGrow
