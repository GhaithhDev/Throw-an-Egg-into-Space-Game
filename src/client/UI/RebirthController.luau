--[[
	RebirthController

	Drives Main.Frames.Rebirth (opened from the HUD's Rebirth icon through
	PopupController's ToggleButton): a bar filling toward the next rebirth's
	Power requirement, the barbell multiplier it grants, and a REBIRTH button
	that turns green once the requirement is met. The HUD icon's "!" shows
	whenever a rebirth is ready, and HUD.Stats.Rebirth shows the rebirth count.
	RebirthService does the validating and resetting.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

--//Configs
local RebirthConfig = require(ReplicatedStorage.Shared.Configs.RebirthConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Modules
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local UIRef = require(script.Parent.UIRef)

local FILL_TWEEN_INFO = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local RebirthController = {}

local barFill: GuiObject
local barCounter: TextLabel
local beforeLabel: TextLabel
local afterLabel: TextLabel
local button: GuiButton
local buttonText: TextLabel
local greenStyles: { Instance }
local redStyles: { Instance }
local notice: GuiObject
local statLabel: TextLabel

local power = 0
local rebirths = 0
local requesting = false

-- The button carries both looks - gradients/strokes toggled by Enabled, and on
-- the raised button a shade frame toggled by Visible - and exactly one of each
-- pair is on.
local function setStyleOn(style: Instance, on: boolean)
	if style:IsA("GuiObject") then
		style.Visible = on
	else
		(style :: any).Enabled = on
	end
end

-- Whichever of `names` turns up first under `parent`, yielding until one does.
local function awaitFirstChild(parent: Instance, names: { string }): Instance
	while true do
		for _, name in names do
			local child = parent:FindFirstChild(name)
			if child then
				return child
			end
		end
		parent.ChildAdded:Wait()
	end
end

local function setButtonReady(ready: boolean)
	for _, style in greenStyles do
		setStyleOn(style, ready)
	end
	for _, style in redStyles do
		setStyleOn(style, not ready)
	end
end

local function setProgress(fraction: number, counterText: string)
	TweenService:Create(barFill, FILL_TWEEN_INFO, { Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1) }):Play()
	barCounter.Text = counterText
end

local function refresh()
	local current = RebirthConfig.GetMultiplier(rebirths)
	local nextTier = RebirthConfig.GetNext(rebirths)

	if not nextTier then
		setProgress(1, "MAX")
		beforeLabel.Text = ` x{current} Power`
		afterLabel.Text = " MAX"
		buttonText.Text = "MAXED"
		setButtonReady(false)
		notice.Visible = false
		return
	end

	local required = nextTier.PowerRequired
	local ready = power >= required
	setProgress(power / required, `{NumberFormat.Format(math.min(power, required))} / {NumberFormat.Format(required)}`)
	beforeLabel.Text = ` x{current} Power`
	afterLabel.Text = ` x{nextTier.Multiplier} Power`
	buttonText.Text = "REBIRTH"
	setButtonReady(ready)
	notice.Visible = ready
end

-- Not gated on the requirement here: a refused request is answered with a
-- toast from the server saying what's missing.
local function requestRebirth()
	if requesting then
		return
	end
	requesting = true
	local ok, result = pcall(Net.Invoke, Net, RemoteConfig.Rebirth.RequestRebirth.Name)
	requesting = false
	if not ok then
		warn(`RebirthController: requesting a rebirth failed: {result}`)
	end
end

function RebirthController.Start()
	local frame = UIRef.Await({ "Main", "Frames", "Rebirth" })
	local progressBar = frame:WaitForChild("ProgressBar")
	barFill = progressBar:WaitForChild("Clip"):WaitForChild("Fill") :: GuiObject
	barCounter = progressBar:WaitForChild("Counter") :: TextLabel
	local multiplierRow = frame:WaitForChild("Rewards"):WaitForChild("Multiplier")
	beforeLabel = multiplierRow:WaitForChild("Before"):WaitForChild("Label") :: TextLabel
	afterLabel = multiplierRow:WaitForChild("After"):WaitForChild("Label") :: TextLabel
	button = frame:WaitForChild("RebirthButton") :: GuiButton
	local marker = awaitFirstChild(button, { "Main", "text" })
	if marker.Name == "Main" then
		local main = marker
		-- raised button: label in Main, ReadyColor/NotReadyColor + matching shades
		buttonText = main:WaitForChild("TextLabel") :: TextLabel
		greenStyles = { main:WaitForChild("ReadyColor"), button:WaitForChild("ReadyShade") }
		redStyles = { main:WaitForChild("NotReadyColor"), button:WaitForChild("NotReadyShade") }
	else
		buttonText = button:WaitForChild("text") :: TextLabel
		greenStyles = { button:WaitForChild("GreenBackground"), button:WaitForChild("GreenInner") }
		redStyles = { button:WaitForChild("RedBackground"), button:WaitForChild("RedInner") }
	end

	notice = UIRef.Await({ "HUD", "LeftIcons", "Rebirth", "Main", "Notice" }) :: GuiObject
	statLabel = UIRef.Await({ "HUD", "Stats", "Rebirth", "Amount" }) :: TextLabel

	button.Activated:Connect(requestRebirth)

	PlayerDataClient.Observe("Power", function(value)
		power = value or 0
		refresh()
	end)
	PlayerDataClient.Observe("Rebirths", function(value)
		rebirths = value or 0
		statLabel.Text = NumberFormat.Format(rebirths)
		refresh()
	end)
end

return RebirthController
