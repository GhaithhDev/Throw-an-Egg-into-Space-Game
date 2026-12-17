--!strict
--[[
	ThrowHeightCounter

	The height counter at the top of the screen while the egg rises: "1,234 m",
	counting up with it. Its text and background colours climb through
	HEIGHT_COLORS, and at every new area it pops and bursts sparks. At the peak it
	settles on the throw's own height and, if that beat the saved best, shows
	"NEW RECORD!"; it shrinks away once the egg has landed. Ported from Throw
	Food's luck counter.

	Reads from StarterGui.ThrowGui:
	  HeightCounter   Frame (background); Value (TextLabel), Record (TextLabel,
	                  hidden), Spark (hidden GuiBurst template)
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local ThrowConfig = require(ReplicatedStorage.Shared.Configs.ThrowConfig)

--//Packages
local GuiBurst = require(ReplicatedStorage.Shared.Packages.GuiBurst)
local GuiScaleUtils = require(ReplicatedStorage.Shared.Packages.GuiScaleUtils)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)
local TweenUtils = require(ReplicatedStorage.Shared.Packages.TweenUtils)

--//Modules
local ThrowSounds = require(script.Parent.ThrowSounds)

local ThrowHeightCounter = {}

local counter: GuiObject
local valueLabel: TextLabel
local recordLabel: GuiObject
local spark: GuiObject
local counterScale: UIScale
local recordScale: UIScale

local shownHeight = 0
local popTween: Tween? = nil

-- HEIGHT_COLORS' text and background colours at `height`, blended between the two
-- tiers it sits between.
local function ColorsAt(height: number): (Color3, Color3)
	local tiers = ThrowConfig.HEIGHT_COLORS
	local area = 1 + height / AreasConfig.AREA_HEIGHT
	for index = #tiers, 1, -1 do
		local lower = tiers[index]
		if area >= lower.Area then
			local upper = tiers[index + 1]
			if not upper then
				return lower.Text, lower.Background
			end
			local alpha = (area - lower.Area) / (upper.Area - lower.Area)
			return lower.Text:Lerp(upper.Text, alpha), lower.Background:Lerp(upper.Background, alpha)
		end
	end
	return tiers[1].Text, tiers[1].Background
end

local function CancelPop()
	if popTween then
		popTween:Cancel()
		popTween = nil
	end
end

-- Pops `scale` up to `peak` and springs it back.
local function Pop(scale: UIScale, peak: number, duration: number): Tween
	scale.Scale = peak
	return TweenUtils.Play(scale, duration, Enum.EasingStyle.Back, Enum.EasingDirection.Out, { Scale = 1 })
end

local function Display(height: number)
	shownHeight = height
	valueLabel.Text = TextTemplate.Fill(ThrowConfig.HEIGHT_TEXT, { height = NumberFormat.WithCommas(math.floor(height)) })
	local text, background = ColorsAt(height)
	valueLabel.TextColor3 = text
	counter.BackgroundColor3 = background
end

function ThrowHeightCounter.Bind(gui: ScreenGui)
	counter = gui:WaitForChild("HeightCounter") :: GuiObject
	valueLabel = counter:WaitForChild("Value") :: TextLabel
	recordLabel = counter:WaitForChild("Record") :: GuiObject
	spark = counter:WaitForChild("Spark") :: GuiObject
	counterScale = GuiScaleUtils.Ensure(counter)
	recordScale = GuiScaleUtils.Ensure(recordLabel)
	spark.Visible = false
	counter.Visible = false
	recordLabel.Visible = false
end

-- Grows in at 0.
function ThrowHeightCounter.Show()
	CancelPop()
	recordLabel.Visible = false
	Display(0)
	counter.Visible = true
	counterScale.Scale = 0
	popTween = TweenUtils.Play(counterScale, ThrowConfig.HEIGHT_SHOW_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out, { Scale = 1 })
end

-- Call every frame of the rise. It only climbs, never back down.
function ThrowHeightCounter.Update(height: number)
	if height > shownHeight then
		Display(height)
	end
end

-- A pop and sparks: the egg crossed into another area, or peaked.
function ThrowHeightCounter.Celebrate()
	CancelPop()
	popTween = Pop(counterScale, ThrowConfig.HEIGHT_POP_SCALE, ThrowConfig.HEIGHT_POP_TIME)
	GuiBurst.Play(spark, counter, UDim2.fromScale(0.5, 0.5), { Count = ThrowConfig.HEIGHT_BURST_SPARKS, Distance = 0.6 })
end

-- Settles on the throw's own height, cheering a new best.
function ThrowHeightCounter.Peak(height: number, newRecord: boolean)
	Display(height)
	ThrowHeightCounter.Celebrate()
	if not newRecord then
		return
	end
	recordLabel.Visible = true
	Pop(recordScale, ThrowConfig.RECORD_POP_SCALE, ThrowConfig.RECORD_POP_TIME)
	GuiBurst.Play(spark, counter, UDim2.fromScale(0.5, 1.4), { Count = ThrowConfig.HEIGHT_BURST_SPARKS * 2, Distance = 0.9 })
	ThrowSounds.Play(ThrowConfig.RECORD_SOUND)
end

-- Shrinks away (the reverse of Show).
function ThrowHeightCounter.Dismiss()
	CancelPop()
	local shrink = TweenUtils.Play(counterScale, ThrowConfig.HEIGHT_SHOW_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.In, { Scale = 0 })
	popTween = shrink
	shrink.Completed:Once(function(state)
		if state == Enum.PlaybackState.Completed then
			ThrowHeightCounter.Hide()
		end
	end)
end

function ThrowHeightCounter.Hide()
	CancelPop()
	if counter then
		counter.Visible = false
		recordLabel.Visible = false
	end
end

return ThrowHeightCounter
