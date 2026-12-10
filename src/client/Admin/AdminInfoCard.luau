--[[
	AdminInfoCard

	The read-only card the admin panel shows over its rows for Inspect (a
	player's progress) and Server Info. The server builds the lines
	(AdminInfoCommands); this only fills them in, pops the card in and
	closes it on its X or when the panel closes.

	Reads from StarterGui.Main.Frames.AdminPanel.InfoCard: Title (TextLabel),
	Body (TextLabel) and Close (button).
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AdminConfig = require(ReplicatedStorage.Shared.Configs.AdminConfig)

--//Packages
local GuiScaleUtils = require(ReplicatedStorage.Shared.Packages.GuiScaleUtils)
local TweenUtils = require(ReplicatedStorage.Shared.Packages.TweenUtils)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local AdminInfoCard = {}

local CARD_PATH = { "Main", "Frames", "AdminPanel", "InfoCard" }

local card: Frame? = nil

export type Card = { Title: string, Lines: { string } }

function AdminInfoCard.Show(info: Card)
	if not card then
		return
	end
	(card:FindFirstChild("Title") :: TextLabel).Text = info.Title;
	(card:FindFirstChild("Body") :: TextLabel).Text = table.concat(info.Lines, "\n")
	card.Visible = true

	local scale = GuiScaleUtils.Ensure(card)
	scale.Scale = AdminConfig.INFO_CARD_POP_FROM_SCALE
	TweenUtils.Play(scale, AdminConfig.INFO_CARD_POP_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out, { Scale = 1 })
end

function AdminInfoCard.Hide()
	if card then
		card.Visible = false
	end
end

function AdminInfoCard.Init()
	UIRef.OnReady(CARD_PATH, function(resolved)
		card = resolved :: Frame
		resolved.Visible = false
		local close = resolved:FindFirstChild("Close", true)
		if close and close:IsA("GuiButton") then
			close.Activated:Connect(AdminInfoCard.Hide)
		end
		-- Closing the panel closes the card with it.
		local panel = resolved.Parent :: GuiObject
		panel:GetPropertyChangedSignal("Visible"):Connect(function()
			if not panel.Visible then
				AdminInfoCard.Hide()
			end
		end)
	end)
end

return AdminInfoCard
