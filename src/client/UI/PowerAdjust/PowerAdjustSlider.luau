--[[
	PowerAdjustSlider

	HUD.PowerAdjust.Slider, the bar itself, as authored in Studio:

	  Slider      TextButton, the hit area - taller than the track so the
	              knob is easy to grab, and a button so a drag on it never
	              turns the camera
	    Track     the bar
	      Fill    0..ratio of it
	      Tick    hidden template, one clone per area edge ("AreaTick")
	      Knob    rides on the fill's end

	It deals only in a 0..1 ratio along the bar; PowerAdjustController turns
	that into Power.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

--//Configs
local PowerAdjustConfig = require(ReplicatedStorage.Shared.Configs.PowerAdjustConfig)

--//Packages
local GuiScaleUtils = require(ReplicatedStorage.Shared.Packages.GuiScaleUtils)
local TweenUtils = require(ReplicatedStorage.Shared.Packages.TweenUtils)

local PowerAdjustSlider = {}

export type Tick = { Ratio: number, Gradient: UIGradient? }

local TICK_NAME = "AreaTick"

local track: GuiObject
local fill: GuiObject
local knob: GuiObject
local tickTemplate: GuiObject
local onDrag: (ratio: number) -> ()
local dragging = false

local function IsPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

local function IsMove(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch
end

local function RatioAt(x: number): number
	local width = track.AbsoluteSize.X
	if width <= 0 then
		return 1
	end
	return math.clamp((x - track.AbsolutePosition.X) / width, 0, 1)
end

local function SetGrabbed(grabbed: boolean)
	local scale = if grabbed then PowerAdjustConfig.KNOB_GRAB_SCALE else 1
	TweenUtils.Play(GuiScaleUtils.Ensure(knob), PowerAdjustConfig.KNOB_GRAB_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, { Scale = scale })
end

local function BeginDrag(input: InputObject)
	if not IsPress(input) then
		return
	end
	dragging = true
	SetGrabbed(true)
	onDrag(RatioAt(input.Position.X))
end

local function Drag(input: InputObject)
	if dragging and IsMove(input) then
		onDrag(RatioAt(input.Position.X))
	end
end

local function EndDrag(input: InputObject)
	if dragging and IsPress(input) then
		dragging = false
		SetGrabbed(false)
	end
end

function PowerAdjustSlider.IsDragging(): boolean
	return dragging
end

-- Puts the fill and knob at `ratio` along the bar.
function PowerAdjustSlider.SetRatio(ratio: number)
	fill.Size = UDim2.new(ratio, 0, fill.Size.Y.Scale, fill.Size.Y.Offset)
	knob.Position = UDim2.new(ratio, 0, knob.Position.Y.Scale, knob.Position.Y.Offset)
end

-- Replaces the area-edge ticks, each tinted with its area's gradient.
function PowerAdjustSlider.SetTicks(ticks: { Tick })
	for _, child in track:GetChildren() do
		if child.Name == TICK_NAME then
			child:Destroy()
		end
	end
	for _, tick in ticks do
		local clone = tickTemplate:Clone()
		clone.Name = TICK_NAME
		clone.Position = UDim2.new(tick.Ratio, 0, tickTemplate.Position.Y.Scale, tickTemplate.Position.Y.Offset)
		clone.Visible = true
		if tick.Gradient then
			local gradient = tick.Gradient:Clone()
			gradient.Rotation = 90
			gradient.Parent = clone
		end
		clone.Parent = track
	end
end

-- `drag(ratio)` runs on the press and on every move while held.
function PowerAdjustSlider.Bind(slider: GuiButton, drag: (ratio: number) -> ())
	track = slider:WaitForChild("Track") :: GuiObject
	fill = track:WaitForChild("Fill") :: GuiObject
	knob = track:WaitForChild("Knob") :: GuiObject
	tickTemplate = track:WaitForChild("Tick") :: GuiObject
	tickTemplate.Visible = false
	onDrag = drag

	slider.InputBegan:Connect(BeginDrag)
	UserInputService.InputChanged:Connect(Drag)
	UserInputService.InputEnded:Connect(EndDrag)
end

return PowerAdjustSlider
