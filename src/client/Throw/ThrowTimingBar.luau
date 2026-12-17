--[[
	ThrowTimingBar

	The timing bar on screen: pops in and out, moves the marker (ticking as
	it crosses into another section) and, once pressed, shows the result -
	the marker squashes and takes its section's colour, Result replaces Hint
	in that colour, the Power it's worth floats up beside the marker
	(ThrowPlusShowcase), and a press on the last section bursts sparks.

	Reads from StarterGui.ThrowGui:
	  TimingBar   Frame; popped in and out through its UIScale
	    Marker    Position.Y.Scale driven here, 1 = bottom/red, 0 = top/green
	    Sections  one Frame per TIMING_SECTIONS entry, named "1" (red) up; its
	              BackgroundColor3 is that section's colour
	    Hint      TextLabel shown while the marker sweeps
	    Result    TextLabel shown after the press, text from TIMING_RATINGS
	    Spark     hidden template the PERFECT! burst (GuiBurst) clones
	    PlusShowcase  TextLabel, see ThrowPlusShowcase
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local ThrowConfig = require(ReplicatedStorage.Shared.Configs.ThrowConfig)

--//Packages
local GuiBurst = require(ReplicatedStorage.Shared.Packages.GuiBurst)
local GuiScaleUtils = require(ReplicatedStorage.Shared.Packages.GuiScaleUtils)
local TweenUtils = require(ReplicatedStorage.Shared.Packages.TweenUtils)

--//Modules
local ThrowPlusShowcase = require(script.Parent.ThrowPlusShowcase)
local ThrowSounds = require(script.Parent.ThrowSounds)

local ThrowTimingBar = {}

local timingBar: GuiObject
local barScale: UIScale
local marker: GuiObject
local sections: Instance
local hint: GuiObject
local resultLabel: TextLabel
local spark: GuiObject
-- As authored, so each throw starts from them again.
local markerColor: Color3
local markerSize: UDim2
local resultSize: UDim2

local shown = false
-- Bumped by every Show, so a hide still waiting out RESULT_HOLD_TIME from the
-- last throw never closes the next one's bar.
local generation = 0
local resultShownAt: number? = nil
local markerSection: number? = nil

local function SectionColor(section: number): Color3?
	local sectionFrame = sections:FindFirstChild(tostring(section))
	return if sectionFrame and sectionFrame:IsA("GuiObject") then sectionFrame.BackgroundColor3 else nil
end

-- Back to how the template has it: white marker, hint up, no result.
local function Reset()
	marker.BackgroundColor3 = markerColor
	marker.Size = markerSize
	hint.Visible = true
	resultLabel.Visible = false
	ThrowPlusShowcase.Hide()
	resultShownAt = nil
	markerSection = nil
end

local function TintMarker(color: Color3)
	TweenUtils.Play(marker, ThrowConfig.MARKER_TINT_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, { BackgroundColor3 = color })
end

-- Flattens the marker for a frame and springs it back.
local function SquashMarker()
	local squash = ThrowConfig.MARKER_SQUASH
	marker.Size = GuiScaleUtils.Multiply(markerSize, squash.X, squash.Y)
	TweenUtils.Play(marker, ThrowConfig.MARKER_SQUASH_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out, { Size = markerSize })
end

-- Hint out, Result in, in the section's colour, growing from RESULT_POP_FROM
-- of its size.
local function PopResult(section: number, color: Color3?)
	local from = ThrowConfig.RESULT_POP_FROM
	hint.Visible = false
	resultLabel.Text = ThrowConfig.TIMING_RATINGS[section] or ""
	if color then
		resultLabel.TextColor3 = color
	end
	resultLabel.Size = GuiScaleUtils.Multiply(resultSize, from, from)
	resultLabel.Visible = true
	resultShownAt = os.clock()
	TweenUtils.Play(resultLabel, ThrowConfig.RESULT_POP_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out, { Size = resultSize })
end

-- Sparks out of the marker, BURST_DISTANCE bar widths at most.
local function Burst()
	GuiBurst.Play(spark, timingBar, marker.Position, {
		Count = ThrowConfig.BURST_SPARKS,
		Distance = ThrowConfig.BURST_DISTANCE,
		Time = ThrowConfig.BURST_TIME,
	})
end

function ThrowTimingBar.Bind(gui: ScreenGui)
	timingBar = gui:WaitForChild("TimingBar") :: GuiObject
	marker = timingBar:WaitForChild("Marker") :: GuiObject
	sections = timingBar:WaitForChild("Sections")
	hint = timingBar:WaitForChild("Hint") :: GuiObject
	resultLabel = timingBar:WaitForChild("Result") :: TextLabel
	spark = timingBar:WaitForChild("Spark") :: GuiObject
	ThrowPlusShowcase.Bind(timingBar)
	markerColor = marker.BackgroundColor3
	markerSize = marker.Size
	resultSize = resultLabel.Size
	barScale = GuiScaleUtils.Ensure(timingBar)
	spark.Visible = false
	timingBar.Visible = false
end

-- The section a marker at `progress` (0 = bottom, 1 = top) is over.
function ThrowTimingBar.SectionAt(progress: number): number
	local sectionCount = #ThrowConfig.TIMING_SECTIONS
	return math.clamp(math.floor(progress * sectionCount) + 1, 1, sectionCount)
end

function ThrowTimingBar.Show()
	generation += 1
	shown = true
	Reset()
	barScale.Scale = 0
	timingBar.Visible = true
	TweenUtils.Play(barScale, ThrowConfig.BAR_SHOW_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out, { Scale = 1 })
end

-- Shrinks the bar away, once the result (if any) has been up RESULT_HOLD_TIME.
function ThrowTimingBar.Hide()
	if not shown then
		return
	end
	shown = false
	local hiding = generation
	local holdLeft = if resultShownAt then resultShownAt + ThrowConfig.RESULT_HOLD_TIME - os.clock() else 0
	task.delay(math.max(holdLeft, 0), function()
		if hiding ~= generation then
			return
		end
		local tween = TweenUtils.Play(barScale, ThrowConfig.BAR_HIDE_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.In, { Scale = 0 })
		tween.Completed:Once(function()
			if hiding == generation then
				timingBar.Visible = false
			end
		end)
	end)
end

-- Moves the marker, ticking whenever it crosses into another section.
function ThrowTimingBar.SetProgress(progress: number)
	marker.Position = UDim2.new(marker.Position.X.Scale, marker.Position.X.Offset, 1 - progress, 0)
	local section = ThrowTimingBar.SectionAt(progress)
	if markerSection and section ~= markerSection then
		ThrowSounds.Play(ThrowConfig.TICK_SOUND)
	end
	markerSection = section
end

-- The press landed on `section`.
function ThrowTimingBar.ShowResult(section: number)
	local color = SectionColor(section)
	if color then
		TintMarker(color)
	end
	SquashMarker()
	PopResult(section, color)
	ThrowPlusShowcase.Play(section, color, marker.Position.Y)
	if section == #ThrowConfig.TIMING_SECTIONS then
		Burst()
	end
end

return ThrowTimingBar
