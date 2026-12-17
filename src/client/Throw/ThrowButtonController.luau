--!strict
--[[
	ThrowButtonController

	The Throw Egg button: up whenever the player could throw (anywhere in the hub,
	on foot, not training: ThrowController.CanThrow), and gone otherwise. A press
	starts the throw; the next press stops the timing bar (ThrowInput). BUTTON_KEY
	and BUTTON_GAMEPAD press it too.

	Reads from StarterGui.HUD:
	  ThrowEgg   GuiObject holding Button (GuiButton)
]]

--//Services
local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local ThrowConfig = require(ReplicatedStorage.Shared.Configs.ThrowConfig)

--//Controllers
local UIRef = require(script.Parent.Parent.UI.UIRef)
local ThrowController = require(script.Parent.ThrowController)

--//Modules
local ThrowSounds = require(script.Parent.ThrowSounds)

local ACTION_NAME = "ThrowEgg"

local ThrowButtonController = {}

local holder: GuiObject? = nil
local button: GuiButton? = nil

local function Press()
	if ThrowController.CanThrow() then
		ThrowSounds.Play(ThrowConfig.BUTTON_SOUND)
		ThrowController.Begin()
	end
end

local function OnKey(_, inputState: Enum.UserInputState)
	if inputState ~= Enum.UserInputState.Begin or not ThrowController.CanThrow() then
		return Enum.ContextActionResult.Pass
	end
	Press()
	return Enum.ContextActionResult.Sink
end

-- Left up during a throw: the whole HUD slides away then, the button with it.
local function Refresh()
	if holder then
		holder.Visible = ThrowController.IsThrowing() or ThrowController.CanThrow()
	end
end

-- The button to press, for the tutorial's spotlight; nil while it's away.
function ThrowButtonController.GetButton(): GuiObject?
	return if holder and holder.Visible then button else nil
end

function ThrowButtonController.Start()
	holder = UIRef.Await({ "HUD", "ThrowEgg" }) :: GuiObject
	local pressed = UIRef.Await({ "HUD", "ThrowEgg", "Button" }) :: GuiButton
	button = pressed
	pressed.Activated:Connect(Press)
	ContextActionService:BindAction(ACTION_NAME, OnKey, false, ThrowConfig.BUTTON_KEY, ThrowConfig.BUTTON_GAMEPAD)

	ThrowController.Changed:Connect(Refresh)
	-- Spawned: the loading screen waits for every Start to return.
	task.spawn(function()
		while true do
			Refresh()
			task.wait(ThrowConfig.BUTTON_REFRESH_INTERVAL)
		end
	end)
end

return ThrowButtonController
