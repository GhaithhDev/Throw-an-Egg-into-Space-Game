--[[
	ThrowPlusShowcase

	TimingBar.PlusShowcase on a press: the Power the section's multiplier adds
	- "+5 power" for 100 Power at x1.05, "-20 power" at x0.8 - in the
	section's colour. It fades and grows in level with the marker, then floats
	up and fades away (PLUS_* in ThrowConfig).
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local ThrowConfig = require(ReplicatedStorage.Shared.Configs.ThrowConfig)

--//Packages
local GuiScaleUtils = require(ReplicatedStorage.Shared.Packages.GuiScaleUtils)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local TweenUtils = require(ReplicatedStorage.Shared.Packages.TweenUtils)

--//Controllers
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)

local ThrowPlusShowcase = {}

local label: TextLabel
local stroke: UIStroke?
-- As authored: Y comes from the marker, everything else is put back.
local labelX: UDim
local labelSize: UDim2
local textTransparency: number
local strokeTransparency: number

-- Bumped by every Play and Hide, so a fade-out from an earlier press never
-- hides a later one.
local generation = 0

-- "+5 power" / "-10 power": the Power thrown with x (the section's
-- multiplier - 1).
local function BonusText(section: number): string
	local power = PlayerDataClient.Get("Power") or 0
	local bonus = power * ((ThrowConfig.TIMING_SECTIONS[section] or 1) - 1)
	local amount = math.abs(bonus)
	-- Rounded before Format, which floors: 0.9 - 1 isn't exactly -0.1, and
	-- 1M x it would show as "99K".
	local number = if amount < 1000 then NumberFormat.FormatDecimal(amount) else NumberFormat.Format(math.round(amount))
	return `{if bonus < 0 then "-" else "+"}{number} power`
end

-- Tweens the text and its stroke to `alpha` (0 = as authored, 1 = gone).
-- Returns the text's tween.
local function FadeTo(alpha: number, duration: number, direction: Enum.EasingDirection): Tween
	if stroke then
		TweenUtils.Play(stroke, duration, Enum.EasingStyle.Quad, direction, {
			Transparency = strokeTransparency + (1 - strokeTransparency) * alpha,
		})
	end
	return TweenUtils.Play(label, duration, Enum.EasingStyle.Quad, direction, {
		TextTransparency = textTransparency + (1 - textTransparency) * alpha,
	})
end

local function SetFade(alpha: number)
	label.TextTransparency = textTransparency + (1 - textTransparency) * alpha
	if stroke then
		stroke.Transparency = strokeTransparency + (1 - strokeTransparency) * alpha
	end
end

-- Once it has popped in, fades it out over the rest of the float.
local function FadeOutAfterPop(playing: number)
	task.delay(ThrowConfig.PLUS_POP_TIME, function()
		if playing ~= generation then
			return
		end
		local fadeTime = math.max(ThrowConfig.PLUS_FLOAT_TIME - ThrowConfig.PLUS_POP_TIME, 0)
		FadeTo(1, fadeTime, Enum.EasingDirection.In).Completed:Once(function(state)
			if state == Enum.PlaybackState.Completed and playing == generation then
				label.Visible = false
			end
		end)
	end)
end

function ThrowPlusShowcase.Bind(timingBar: GuiObject)
	label = timingBar:WaitForChild("PlusShowcase") :: TextLabel
	stroke = label:FindFirstChildOfClass("UIStroke")
	labelX = label.Position.X
	labelSize = label.Size
	textTransparency = label.TextTransparency
	strokeTransparency = if stroke then stroke.Transparency else 0
	label.Visible = false
end

-- Shows the bonus for `section` at the marker's height (`markerY`, in the
-- bar's space) and floats it away.
function ThrowPlusShowcase.Play(section: number, color: Color3?, markerY: UDim)
	generation += 1
	local playing = generation
	local from = ThrowConfig.PLUS_POP_FROM

	label.Text = BonusText(section)
	if color then
		label.TextColor3 = color
	end
	label.Position = UDim2.new(labelX, markerY)
	label.Size = GuiScaleUtils.Multiply(labelSize, from, from)
	SetFade(1)
	label.Visible = true

	TweenUtils.Play(label, ThrowConfig.PLUS_POP_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out, { Size = labelSize })
	FadeTo(0, ThrowConfig.PLUS_POP_TIME, Enum.EasingDirection.Out)
	TweenUtils.Play(label, ThrowConfig.PLUS_FLOAT_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, {
		Position = UDim2.new(labelX, markerY - UDim.new(ThrowConfig.PLUS_FLOAT_DISTANCE, 0)),
	})
	FadeOutAfterPop(playing)
end

function ThrowPlusShowcase.Hide()
	generation += 1
	label.Visible = false
end

return ThrowPlusShowcase
