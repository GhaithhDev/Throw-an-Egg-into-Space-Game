--[[
	PowerAdjustController

	The power adjuster (ported from Throw Food for Animals): turn a throw down
	to aim at a lower area, and see which area it peaks in while dragging. HUD.Stats.Power.Adjust (the gear) toggles
	HUD.PowerAdjust, authored in Studio:

	  Header.Main.Amount   "<chosen> / <full Power>"
	  Header.Main.X        closes it
	  Slider               the bar (PowerAdjustSlider); left end = Power 0,
	                       right end = all of it, ticks on each area's floor
	  AreaName             the area a x1 throw at the chosen Power peaks
	                       in, in that area's banner gradient
	                       (UI/AreaGradient)
	  MaxButton            back to full Power

	The choice itself lives in Throw/ThrowPowerChoice, which the throw reads.
	The bar runs along the peak height (PowerAdjustConfig), so the
	conversion to Power goes through ThrowConfig.GetPowerForHeight.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local PowerAdjustConfig = require(ReplicatedStorage.Shared.Configs.PowerAdjustConfig)
local ThrowConfig = require(ReplicatedStorage.Shared.Configs.ThrowConfig)

--//Packages
local GuiScaleUtils = require(ReplicatedStorage.Shared.Packages.GuiScaleUtils)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local TweenUtils = require(ReplicatedStorage.Shared.Packages.TweenUtils)

--//Controllers
local ThrowPowerChoice = require(script.Parent.Parent.Parent.Throw.ThrowPowerChoice)
local ThrowSounds = require(script.Parent.Parent.Parent.Throw.ThrowSounds)
local AreaGradient = require(script.Parent.Parent.AreaGradient)
local UIRef = require(script.Parent.Parent.UIRef)
local PowerAdjustGear = require(script.Parent.PowerAdjustGear)
local PowerAdjustSlider = require(script.Parent.PowerAdjustSlider)

local PowerAdjustController = {}

local panel: GuiObject
local amount: TextLabel
local areaName: TextLabel
local isOpen = false
local shownArea: string? = nil
-- The full Power the ticks were laid out for.
local ticksFor: number? = nil

------------------------------------------------------------------------
-- Ratio along the bar <-> Power
------------------------------------------------------------------------

-- Peak heights at the bar's two ends: Power 0 and full Power.
local function Span(): (number, number)
	return ThrowConfig.GetHeight(0), ThrowConfig.GetHeight(ThrowPowerChoice.GetMax())
end

local function RatioOfHeight(height: number): number
	local low, high = Span()
	if high <= low then
		return 1
	end
	return math.clamp((height - low) / (high - low), 0, 1)
end

local function PowerAt(ratio: number): number
	local low, high = Span()
	return ThrowConfig.GetPowerForHeight(low + (high - low) * ratio)
end

------------------------------------------------------------------------
-- Areas
------------------------------------------------------------------------

-- One tick on the floor of every area past the first that full Power reaches.
local function BuildTicks()
	local ticks: { PowerAdjustSlider.Tick } = {}
	for index, area in AreasConfig.AreaOrder do
		local ratio = RatioOfHeight(AreasConfig.GetAreaStart(area))
		if index > 1 and ratio > 0 and ratio < 1 then
			table.insert(ticks, { Ratio = ratio, Gradient = AreaGradient.Get(area) })
		end
	end
	PowerAdjustSlider.SetTicks(ticks)
end

local function PopArea(area: string)
	local index = AreasConfig.GetAreaIndex(area) or 1
	ThrowSounds.Play(PowerAdjustConfig.AREA_SOUND, 1 + (index - 1) * PowerAdjustConfig.AREA_PITCH_STEP)
	local scale = GuiScaleUtils.Ensure(areaName)
	scale.Scale = PowerAdjustConfig.AREA_POP
	TweenUtils.Play(scale, PowerAdjustConfig.AREA_POP_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out, { Scale = 1 })
end

local function ShowArea(area: string)
	if area == shownArea then
		return
	end
	local first = shownArea == nil
	shownArea = area
	areaName.Text = AreasConfig.DisplayName(area)
	AreaGradient.Apply(areaName, area)
	if not first and PowerAdjustSlider.IsDragging() then
		PopArea(area)
	end
end

------------------------------------------------------------------------
-- Panel
------------------------------------------------------------------------

local function ShowAmount(power: number, max: number)
	amount.RichText = true
	amount.Text = `{NumberFormat.Format(power)} <font color="{PowerAdjustConfig.TOTAL_COLOR}">/ {NumberFormat.Format(max)}</font>`
end

local function Refresh()
	local power, max = ThrowPowerChoice.Get(), ThrowPowerChoice.GetMax()
	if ticksFor ~= max then
		ticksFor = max
		BuildTicks()
	end
	local height = ThrowConfig.GetHeight(power)
	PowerAdjustSlider.SetRatio(RatioOfHeight(height))
	ShowAmount(power, max)
	ShowArea(AreasConfig.GetAreaAtHeight(height))
end

local function OnDrag(ratio: number)
	ThrowPowerChoice.Set(if ratio >= 1 - PowerAdjustConfig.SNAP_TO_MAX then nil else PowerAt(ratio))
end

local function OnMax()
	if not ThrowPowerChoice.IsMax() then
		ThrowSounds.Play(PowerAdjustConfig.MAX_SOUND)
	end
	ThrowPowerChoice.Set(nil)
end

local function SetOpen(open: boolean)
	if open == isOpen then
		return
	end
	isOpen = open
	local scale = GuiScaleUtils.Ensure(panel)
	if open then
		-- Redrawn from scratch: ThrowGui's banners (the gradients) may have
		-- arrived after the last draw.
		shownArea, ticksFor = nil, nil
		Refresh()
		panel.Visible = true
		scale.Scale = 0
		ThrowSounds.Play(PowerAdjustConfig.OPEN_SOUND)
		TweenUtils.Play(scale, PowerAdjustConfig.OPEN_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out, { Scale = 1 })
		return
	end
	ThrowSounds.Play(PowerAdjustConfig.CLOSE_SOUND)
	local shrink = TweenUtils.Play(scale, PowerAdjustConfig.CLOSE_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.In, { Scale = 0 })
	shrink.Completed:Once(function(state)
		if state == Enum.PlaybackState.Completed and not isOpen then
			panel.Visible = false
		end
	end)
end

local function BindPanel(resolved: Instance)
	panel = resolved :: GuiObject
	panel.Visible = false
	local headerMain = panel:WaitForChild("Header"):WaitForChild("Main")
	amount = headerMain:WaitForChild("Amount") :: TextLabel
	areaName = panel:WaitForChild("AreaName") :: TextLabel

	PowerAdjustSlider.Bind(panel:WaitForChild("Slider") :: GuiButton, OnDrag)
	;(headerMain:WaitForChild("X") :: GuiButton).Activated:Connect(function()
		SetOpen(false)
	end)
	;(panel:WaitForChild("MaxButton") :: GuiButton).Activated:Connect(OnMax)

	ThrowPowerChoice.Changed:Connect(Refresh)
	Refresh()
end

local function BindGear(stat: Instance)
	local gear = stat:WaitForChild("Adjust") :: GuiButton
	PowerAdjustGear.Bind(stat :: GuiObject, stat:WaitForChild("Amount") :: TextLabel, gear)
	gear.Activated:Connect(function()
		SetOpen(not isOpen)
	end)
end

function PowerAdjustController.Start()
	UIRef.OnReady({ "HUD", "PowerAdjust" }, function(resolved)
		BindPanel(resolved)
		UIRef.OnReady({ "HUD", "Stats", "Power" }, BindGear)
	end)
end

return PowerAdjustController
