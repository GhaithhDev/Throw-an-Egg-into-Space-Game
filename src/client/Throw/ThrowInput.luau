--!strict
--[[
	ThrowInput

	The press that stops the timing bar and moves the reveal along - a click, tap,
	Space or gamepad A - sunk so it doesn't also click through to anything
	else.
]]

--//Services
local ContextActionService = game:GetService("ContextActionService")

local ACTION_NAME = "ThrowContinue"

local ThrowInput = {}

local waiting: thread? = nil

local function Resume(pressed: boolean)
	local thread = waiting
	waiting = nil
	ContextActionService:UnbindAction(ACTION_NAME)
	if thread then
		task.spawn(thread, pressed)
	end
end

local function OnAction(_, inputState: Enum.UserInputState)
	if inputState ~= Enum.UserInputState.Begin or not waiting then
		return Enum.ContextActionResult.Pass
	end
	Resume(true)
	return Enum.ContextActionResult.Sink
end

-- Yields until the next press: true, or false if Stop ended the wait first.
function ThrowInput.WaitForPress(): boolean
	Resume(false)
	waiting = coroutine.running()
	ContextActionService:BindActionAtPriority(
		ACTION_NAME,
		OnAction,
		false,
		Enum.ContextActionPriority.High.Value,
		Enum.UserInputType.MouseButton1,
		Enum.UserInputType.Touch,
		Enum.KeyCode.Space,
		Enum.KeyCode.ButtonA
	)
	local pressed = coroutine.yield()
	return pressed == true
end

-- Stops listening, ending any wait with false.
function ThrowInput.Stop()
	Resume(false)
end

return ThrowInput
