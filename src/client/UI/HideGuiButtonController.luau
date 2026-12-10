--!strict
--[[
	HideGuiButtonController

	The Hide Gui icon (top right): a press, or HideGuiConfig.KEY, hides the
	whole HUD (HideHUDController.ToggleHUD). The icon sits in its own
	ScreenGui, not the HUD, so it stays on screen while the HUD is away,
	showing HideGuiConfig.HIDDEN's picture and "Show Gui" so the player can
	bring it back. While a hold has the HUD away (a panel, a cutscene, the
	tutorial) it steps aside too, and grows back in when the hold lifts.

	Reads from StarterGui.HideGui.HideGUI (Studio): Button (an ImageButton
	over the icon), ImageLabel and text.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

--//Configs
local HideGuiConfig = require(ReplicatedStorage.Shared.Configs.HideGuiConfig)

--//Packages
local GuiScaleUtils = require(ReplicatedStorage.Shared.Packages.GuiScaleUtils)

--//Controllers
local HUDGate = require(script.Parent.HUDGate)
local HideHUDController = require(script.Parent.HideHUDController)
local SoundController = require(script.Parent.Parent.Sound.SoundController)
local UIRef = require(script.Parent.UIRef)

local HideGuiButtonController = {}

local root: GuiObject? = nil
local image: ImageLabel? = nil
local label: TextLabel? = nil

local function refresh(playerHidden: boolean, held: boolean)
	local current = root
	if not current then
		return
	end
	local look = if playerHidden then HideGuiConfig.HIDDEN else HideGuiConfig.SHOWN
	if image then
		image.Image = look.Image
	end
	if label then
		label.Text = look.Text
	end
	if not held and not HUDGate.IsVisible(current) then
		HUDGate.SetVisible(current, true)
		GuiScaleUtils.Pop(current, 0, HideGuiConfig.POP_TIME)
	elseif held then
		HUDGate.SetVisible(current, false)
	end
end

local function toggle()
	SoundController.PlayLocalSound(HideGuiConfig.CLICK_SOUND)
	if root then
		GuiScaleUtils.Pop(root, HideGuiConfig.PRESS_POP, HideGuiConfig.POP_TIME)
	end
	HideHUDController.ToggleHUD()
end

local function hook(found: Instance)
	root = found :: GuiObject
	image = found:FindFirstChild("ImageLabel") :: ImageLabel?
	label = found:FindFirstChild("text") :: TextLabel?
	local button = found:WaitForChild("Button") :: GuiButton
	button.Activated:Connect(toggle)
	refresh(HideHUDController.IsHiddenByPlayer(), HideHUDController.IsHeld())
end

function HideGuiButtonController.Start()
	HideHUDController.Changed:Connect(refresh)
	UIRef.OnReady({ "HideGui", "HideGUI" }, hook)
	UserInputService.InputBegan:Connect(function(input)
		-- Not while typing, and not while a hold has the HUD away. The player
		-- list also listens for Tab and marks it processed, so a focused TextBox
		-- is the check rather than gameProcessed.
		local typing = UserInputService:GetFocusedTextBox() ~= nil
		if not typing and input.KeyCode == HideGuiConfig.KEY and not HideHUDController.IsHeld() then
			toggle()
		end
	end)
end

return HideGuiButtonController
