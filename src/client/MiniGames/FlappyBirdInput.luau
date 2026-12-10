--[[
	FlappyBirdInput

	The flap controls while Main.Frames.FlappyBird is open: Space / gamepad A
	through ContextActionService, and a click or tap anywhere on the Playfield.

	Space is also the jump key, and a jump releases the treadmill lock
	(TreadmillService's Jumping hook) - which would end the run the player is
	being paid for. So the action sinks Space at a high priority, and the
	Humanoid's Jumping state is switched off as well, which is what stops the
	mobile jump button. Both come back on Disable.
]]

--//Services
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")

local ACTION_NAME = "FlappyBirdFlap"
local ACTION_PRIORITY = Enum.ContextActionPriority.High.Value + 10

local localPlayer = Players.LocalPlayer

local FlappyBirdInput = {}

local enabled = false
local playfieldConnection: RBXScriptConnection? = nil
local characterConnection: RBXScriptConnection? = nil

local function setJumpEnabled(character: Model?, canJump: boolean)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, canJump)
	end
end

-- Starts routing flaps to onFlap and blocks jumping. Safe to call twice.
function FlappyBirdInput.Enable(playfield: GuiObject, onFlap: () -> ())
	if enabled then
		return
	end
	enabled = true

	ContextActionService:BindActionAtPriority(ACTION_NAME, function(_, state)
		if state == Enum.UserInputState.Begin then
			onFlap()
		end
		return Enum.ContextActionResult.Sink
	end, false, ACTION_PRIORITY, Enum.KeyCode.Space, Enum.KeyCode.ButtonA)

	playfieldConnection = playfield.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			onFlap()
		end
	end)

	setJumpEnabled(localPlayer.Character, false)
	characterConnection = localPlayer.CharacterAdded:Connect(function(character)
		setJumpEnabled(character, false)
	end)
end

function FlappyBirdInput.Disable()
	if not enabled then
		return
	end
	enabled = false

	ContextActionService:UnbindAction(ACTION_NAME)
	if playfieldConnection then
		playfieldConnection:Disconnect()
		playfieldConnection = nil
	end
	if characterConnection then
		characterConnection:Disconnect()
		characterConnection = nil
	end
	setJumpEnabled(localPlayer.Character, true)
end

return FlappyBirdInput
