--!strict
--[[
	HideGuiConfig

	The Hide Gui icon (HideGuiButtonController, StarterGui.HideGui.HideGUI,
	Studio): its picture and words in each state, its press pop and sound.
]]

local HideGuiConfig = {}

-- The icon's picture and label while the HUD is shown, and while the player
-- has it hidden.
HideGuiConfig.SHOWN = { Image = "rbxassetid://84624037493123", Text = "Hide Gui" }
HideGuiConfig.HIDDEN = { Image = "rbxassetid://82631261498087", Text = "Show Gui" }

-- On a press it pops from PRESS_POP times its size back to normal over
-- POP_TIME seconds; coming back after a panel or cutscene it grows in from
-- nothing over the same time.
HideGuiConfig.PRESS_POP = 1.15
HideGuiConfig.POP_TIME = 0.25

-- A sound under SoundService.SFX on each press.
HideGuiConfig.CLICK_SOUND = "Click"

-- The key that toggles the HUD too.
HideGuiConfig.KEY = Enum.KeyCode.Tab

return HideGuiConfig
