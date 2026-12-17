--[[
	ThrowSpeedLines

	Speed lines along the edges of the screen while the egg flies fast:
	ThrowGui.SpeedLines' lines flicker - each a fresh random strength every
	1/SPEED_LINES_FLICKER seconds - up to SPEED_LINES_OPACITY at full
	intensity.

	Each line points out from the centre at its Angle attribute and runs from
	just off the screen's edge inward by its Reach attribute (a fraction of
	the centre-to-edge distance that way, times SPEED_LINES_REACH_SCALE). How
	far the edge is depends on the screen's shape, so the lines are placed in
	pixels here, again whenever the screen resizes; their look (colour,
	thickness, gradient) is the template's.

	Reads from StarterGui.ThrowGui:
	  SpeedLines   Frame; Lines (full-screen Frame) of thin Frames, each with
	               Angle (degrees) and Reach (0-1) attributes
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local ThrowConfig = require(ReplicatedStorage.Shared.Configs.ThrowConfig)


local ThrowSpeedLines = {}

type Line = { Frame: GuiObject, Angle: number, Reach: number, Thickness: number }

local root: GuiObject? = nil
local lines: { Line } = {}
local nextFlickerAt = 0
local rng = Random.new()

local function NumberAttribute(instance: Instance, name: string, default: number): number
	local value = instance:GetAttribute(name)
	return if typeof(value) == "number" then value else default
end

-- Pixels from the centre of a `size` screen to its edge, heading along `direction`.
local function DistanceToEdge(size: Vector2, direction: Vector2): number
	local toSide = if math.abs(direction.X) > 1e-3 then size.X / 2 / math.abs(direction.X) else math.huge
	local toTopOrBottom = if math.abs(direction.Y) > 1e-3 then size.Y / 2 / math.abs(direction.Y) else math.huge
	return math.min(toSide, toTopOrBottom)
end

-- Puts every line on the edge of a `size` screen.
local function Layout(size: Vector2)
	local centre = size / 2
	for _, line in lines do
		local angle = math.rad(line.Angle)
		local direction = Vector2.new(math.cos(angle), math.sin(angle))
		local edge = DistanceToEdge(size, direction)
		local outer = edge + ThrowConfig.SPEED_LINE_OVERSHOOT
		local inner = edge * (1 - math.clamp(line.Reach * ThrowConfig.SPEED_LINES_REACH_SCALE, 0, 1))
		local middle = centre + direction * (inner + outer) / 2
		line.Frame.Position = UDim2.fromOffset(middle.X, middle.Y)
		line.Frame.Size = UDim2.fromOffset(outer - inner, line.Thickness)
		line.Frame.Rotation = line.Angle
	end
end

function ThrowSpeedLines.Bind(gui: ScreenGui)
	local speedLines = gui:WaitForChild("SpeedLines") :: GuiObject
	local container = speedLines:WaitForChild("Lines") :: GuiObject
	for _, frame in container:GetChildren() do
		if frame:IsA("GuiObject") then
			table.insert(lines, {
				Frame = frame,
				Angle = NumberAttribute(frame, "Angle", frame.Rotation),
				Reach = NumberAttribute(frame, "Reach", 0.2),
				Thickness = frame.Size.Y.Offset,
			})
		end
	end
	Layout(container.AbsoluteSize)
	container:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		Layout(container.AbsoluteSize)
	end)
	speedLines.Visible = false
	root = speedLines
end

local function Flicker(intensity: number)
	local strongest = intensity * ThrowConfig.SPEED_LINES_OPACITY
	for _, line in lines do
		line.Frame.BackgroundTransparency = 1 - strongest * rng:NextNumber(0, 1) ^ 2
	end
end

-- `intensity` 0 (no lines) to 1; call every frame of the flight.
function ThrowSpeedLines.Update(intensity: number)
	if not root then
		return
	end
	root.Visible = intensity > 0.01
	if root.Visible and os.clock() >= nextFlickerAt then
		nextFlickerAt = os.clock() + 1 / ThrowConfig.SPEED_LINES_FLICKER
		Flicker(intensity)
	end
end

function ThrowSpeedLines.Hide()
	if root then
		root.Visible = false
	end
end

return ThrowSpeedLines
