--[[
	OfflineMoneyHUDController

	Fades HUD.OfflineMoney in while the player stands in their own base
	(PlotController.InBaseChanged) and out again once they leave. It shows what
	a day offline would pay them: their base income at OFFLINE_RATE, for at most
	MAX_OFFLINE_SECONDS, since that's all OfflineEarningsService pays per
	absence. Stays hidden while that's 0.

	The label's Studio text is the template: only what's inside its <font> tag
	is replaced with the amount, so the wording and colour are restyled there.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

--//Configs
local OfflineEarningsConfig = require(ReplicatedStorage.Shared.Configs.OfflineEarningsConfig)

--//Packages
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Modules
local PlayerProgress = require(ReplicatedStorage.Shared.Modules.PlayerProgress)
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)
local UIRef = require(script.Parent.UIRef)

local SECONDS_PER_DAY = 24 * 60 * 60

local OfflineMoneyHUDController = {}

local label: TextLabel
local labelStroke: UIStroke?
local textBefore: string?
local textAfter: string?

local isInBase = false
local perDay = 0
local shown = false

local function SetShown(show: boolean)
	if show == shown then
		return
	end
	shown = show

	local transparency = if show then 0 else 1
	local tweenInfo = OfflineEarningsConfig.HUD_FADE_TWEEN_INFO
	TweenService:Create(label, tweenInfo, { TextTransparency = transparency }):Play()
	if labelStroke then
		TweenService:Create(labelStroke, tweenInfo, { Transparency = transparency }):Play()
	end
end

local function Refresh()
	SetShown(isInBase and perDay > 0)
end

local function UpdateAmount(incomePerSecond: number)
	local offlineSeconds = math.min(SECONDS_PER_DAY, OfflineEarningsConfig.MAX_OFFLINE_SECONDS)
	perDay = incomePerSecond * OfflineEarningsConfig.OFFLINE_RATE * offlineSeconds
	if textBefore and textAfter then
		label.Text = `{textBefore}${NumberFormat.Format(perDay)}{textAfter}`
	end
	Refresh()
end

function OfflineMoneyHUDController.Start(Controllers)
	label = UIRef.Await({ "HUD", "OfflineMoney" }) :: TextLabel
	labelStroke = label:FindFirstChildWhichIsA("UIStroke")

	textBefore, textAfter = string.match(label.Text, "^(.-<font[^>]*>).-(</font>.*)$")
	if not textBefore then
		warn(`OfflineMoneyHUDController: {label:GetFullName()} has no <font> tag to put the amount in`)
	end

	local plotController = Controllers.PlotController
	isInBase = plotController.IsInBase()
	plotController.InBaseChanged:Connect(function(inBase: boolean)
		isInBase = inBase
		Refresh()
	end)

	local playerData = PlayerDataClient.AwaitFolder()
	PlayerProgress.OnChanged(playerData, function()
		UpdateAmount(PlayerProgress.Read(playerData).IncomePerSecond)
	end)
end

return OfflineMoneyHUDController
