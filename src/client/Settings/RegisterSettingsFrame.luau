--[[
	RegisterSettingsFrame

	Main.Frames.Settings opens and closes from the HUD's Settings icon
	(HUD.Settings.Button) and its X, through PopupController.
]]

--//Controllers
local UIRef = require(script.Parent.Parent.UI.UIRef)

local RegisterSettingsFrame = {}

function RegisterSettingsFrame.Start(Controllers)
	local settingsFrame = UIRef.Await({ "Main", "Frames", "Settings" })
	-- The raised header keeps X inside its Main; the flat one held it directly.
	local header = settingsFrame:WaitForChild("Header")
	while not (header:FindFirstChild("Main") or header:FindFirstChild("X")) do
		header.ChildAdded:Wait()
	end
	local closeButton = (header:FindFirstChild("Main") or header):WaitForChild("X")
	local icon = UIRef.Await({ "HUD", "Settings", "Button" }) :: GuiButton

	Controllers.PopupController.Register(settingsFrame, closeButton, icon, true)
end

return RegisterSettingsFrame
