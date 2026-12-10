--[[
	FlappyBirdPipes

	The pipe pairs scrolling across Main.Frames.FlappyBird's Playfield, cloned
	from its authored PipeTemplate. Positions are kept in playfield heights (see
	MiniGamesConfig) and turned into pixels by Render each frame, so a resized
	window just redraws.

	A pair is one full-height column: Top hangs from the ceiling down to the
	gap, Bottom stands from the gap down to (and under) the ground.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local MiniGamesConfig = require(ReplicatedStorage.Shared.Configs.MiniGamesConfig)

local Flappy = MiniGamesConfig.FlappyBird

export type Box = { Left: number, Right: number, Top: number, Bottom: number }

type Pipe = {
	Frame: Frame,
	X: number, -- left edge, in heights from the playfield's left
	GapY: number, -- gap centre, in heights from the top
	Passed: boolean,
}

local random = Random.new()

local FlappyBirdPipes = {}

local playfield: Frame
local template: Frame
local pipes: { Pipe } = {}

function FlappyBirdPipes.Setup(field: Frame)
	playfield = field
	template = field:WaitForChild("PipeTemplate") :: Frame
	template.Visible = false
end

function FlappyBirdPipes.Clear()
	for _, pipe in pipes do
		pipe.Frame:Destroy()
	end
	table.clear(pipes)
end

-- A new pair just off the right edge; `width` is the playfield's width in heights.
-- It stays hidden (and parked past the right edge) until Render has placed it,
-- so the template's own authored position never shows for a frame.
function FlappyBirdPipes.Spawn(width: number)
	local frame = template:Clone()
	frame.Name = "Pipe"
	frame.AnchorPoint = Vector2.zero
	frame.Position = UDim2.fromScale(1, 0)
	frame.Visible = false

	local gapY = random:NextNumber(Flappy.GapMinY, Flappy.GapMaxY)
	local halfGap = Flappy.GapSize / 2
	local top = frame:FindFirstChild("Top") :: Frame
	local bottom = frame:FindFirstChild("Bottom") :: Frame
	top.Size = UDim2.fromScale(top.Size.X.Scale, gapY - halfGap)
	bottom.Size = UDim2.fromScale(bottom.Size.X.Scale, 1 - (gapY + halfGap))

	frame.Parent = playfield
	table.insert(pipes, { Frame = frame, X = width, GapY = gapY, Passed = false })
end

-- Scrolls every pair left and drops the ones that are fully off screen.
function FlappyBirdPipes.Step(deltaTime: number)
	for i = #pipes, 1, -1 do
		local pipe = pipes[i]
		pipe.X -= Flappy.PipeSpeed * deltaTime
		if pipe.X + Flappy.PipeWidth < 0 then
			pipe.Frame:Destroy()
			table.remove(pipes, i)
		end
	end
end

function FlappyBirdPipes.Render(heightPixels: number)
	for _, pipe in pipes do
		pipe.Frame.Position = UDim2.fromOffset(pipe.X * heightPixels, 0)
		pipe.Frame.Size = UDim2.new(0, Flappy.PipeWidth * heightPixels, 1, 0)
		pipe.Frame.Visible = true
	end
end

-- How many pairs have just gone fully past `x` (the bird's left edge).
function FlappyBirdPipes.CountPassed(x: number): number
	local count = 0
	for _, pipe in pipes do
		if not pipe.Passed and pipe.X + Flappy.PipeWidth < x then
			pipe.Passed = true
			count += 1
		end
	end
	return count
end

-- Whether `box` overlaps any pipe outside its gap.
function FlappyBirdPipes.Collides(box: Box): boolean
	local halfGap = Flappy.GapSize / 2
	for _, pipe in pipes do
		local overlapsColumn = box.Right > pipe.X and box.Left < pipe.X + Flappy.PipeWidth
		if overlapsColumn and (box.Top < pipe.GapY - halfGap or box.Bottom > pipe.GapY + halfGap) then
			return true
		end
	end
	return false
end

return FlappyBirdPipes
