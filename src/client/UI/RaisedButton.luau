--[[
	RaisedButton

	Helpers for the hand-authored raised two-look button: the new-item popup's
	button and the offers' Buy buttons. The button carries both looks - a ReadyColor /
	NotReadyColor gradient on Main and a matching shade under it - and exactly
	one of each is on. Green (can afford) is its Ready look, red its NotReady
	one. Its price lives in Main as "TextLabel".
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BigNumber = require(ReplicatedStorage.Shared.Modules.BigNumber)

local LocalPlayer = Players.LocalPlayer

local RaisedButton = {}

function RaisedButton.SetReady(button: GuiButton, ready: boolean)
	local main = button:FindFirstChild("Main")
	local readyColor = main and main:FindFirstChild("ReadyColor")
	local notReadyColor = main and main:FindFirstChild("NotReadyColor")
	local readyShade = button:FindFirstChild("ReadyShade")
	local notReadyShade = button:FindFirstChild("NotReadyShade")
	if readyColor and readyColor:IsA("UIGradient") and notReadyColor and notReadyColor:IsA("UIGradient") then
		readyColor.Enabled = ready
		notReadyColor.Enabled = not ready
	end
	if readyShade and readyShade:IsA("GuiObject") and notReadyShade and notReadyShade:IsA("GuiObject") then
		readyShade.Visible = ready
		notReadyShade.Visible = not ready
	end
end

function RaisedButton.Label(button: GuiButton): TextLabel?
	local main = button:FindFirstChild("Main")
	local label = main and main:FindFirstChild("TextLabel")
	return if label and label:IsA("TextLabel") then label else nil
end

function RaisedButton.SetText(button: GuiButton, text: string)
	local label = RaisedButton.Label(button)
	if label then
		label.Text = text
	end
end

-- Cash reaches the client as the CashMantissa/CashExponent attributes
-- CashDisplayController reads; compared as a BigNumber the way the server's
-- CurrencyService.TrySpend does.
function RaisedButton.CanAfford(cashCost: number): boolean
	local cash = {
		mantissa = LocalPlayer:GetAttribute("CashMantissa") or 0,
		exponent = LocalPlayer:GetAttribute("CashExponent") or 0,
	}
	return BigNumber.IsGreaterOrEqual(cash, BigNumber.New(cashCost))
end

return RaisedButton
