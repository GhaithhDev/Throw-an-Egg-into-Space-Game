--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

--//Configs
local BlackBarsConfig = require(ReplicatedStorage.Shared.Configs.UIEffects.BlackBars)

--//Packages
local UIRef = require(script.Parent.Parent.UI.UIRef)

-- Cinematic letterbox: Show slides a bar down onto the top of the screen and
-- one up onto the bottom, Hide slides them back off. The bars are prebuilt in
-- StarterGui.BlackBars (Top, Bottom) at their on-screen positions; off screen
-- is that position moved by the bar's own height, so restyling them in Studio
-- needs no script change. Visible is set here too, whatever the template
-- has: on from a Show until the next Hide's slide out finishes, off otherwise.
local BlackBars = {}

type Bar = {
	frame: GuiObject,
	shown: UDim2,
	hidden: UDim2,
}

local bars: { Bar } = {}
local isShown = false

local function MakeBar(frame: GuiObject, direction: number): Bar
	local shown = frame.Position
	local hidden = shown + UDim2.new(0, 0, frame.Size.Y.Scale * direction, frame.Size.Y.Offset * direction)
	frame.Position = hidden
	frame.Visible = false
	return { frame = frame, shown = shown, hidden = hidden }
end

-- Sliding in makes the bars visible first; sliding out hides them once
-- they're off screen, unless a Show has come in since.
local function Slide(toShown: boolean)
	local duration = if toShown then BlackBarsConfig.SlideInTime else BlackBarsConfig.SlideOutTime
	local direction = if toShown then Enum.EasingDirection.Out else Enum.EasingDirection.In
	for _, bar in bars do
		if toShown then
			bar.frame.Visible = true
		end
		local tween = TweenService:Create(
			bar.frame,
			TweenInfo.new(duration, Enum.EasingStyle.Quad, direction),
			{ Position = if toShown then bar.shown else bar.hidden }
		)
		if not toShown then
			tween.Completed:Once(function(state)
				if state == Enum.PlaybackState.Completed and not isShown then
					bar.frame.Visible = false
				end
			end)
		end
		tween:Play()
	end
end

function BlackBars.Show()
	if not isShown then
		isShown = true
		Slide(true)
	end
end

function BlackBars.Hide()
	if isShown then
		isShown = false
		Slide(false)
	end
end

function BlackBars.Start()
	local gui = UIRef.Await({ "BlackBars" })
	bars = {
		MakeBar(gui:WaitForChild("Top") :: GuiObject, -1),
		MakeBar(gui:WaitForChild("Bottom") :: GuiObject, 1),
	}
	-- a Show that came in while the bars were still loading
	if isShown then
		Slide(true)
	end
end

return BlackBars
