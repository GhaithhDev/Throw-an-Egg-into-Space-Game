--[[
	NewItemPopupConfig

	The "Treadmill Upgrade! / Base Upgrade! / ..." popup (NewItemPopupController)
	that slides down from the top of the screen when a Cash gain makes the next
	thing a feature sells affordable. The frame is Main.Frames.NewItemPopup.
]]

local NewItemPopupConfig = {}

-- Seconds a popup stays up before its timer bar runs out and it leaves.
NewItemPopupConfig.SHOW_TIME = 6

NewItemPopupConfig.SLIDE_IN = TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
-- How far above its resting place a popup starts and ends, in its own heights
-- (the header pokes out over the top edge, so a bit more than one).
NewItemPopupConfig.OFFSCREEN_HEIGHTS = 1.4

NewItemPopupConfig.SLIDE_OUT = TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.In)

-- SoundService.SFX child played as a popup comes in.
NewItemPopupConfig.SOUND = "PopupOpen"

-- Seconds between checks while waiting for the HUD to come back (a panel,
-- or the tutorial holding it hidden) before showing the next popup.
NewItemPopupConfig.WAIT_FOR_HUD_INTERVAL = 0.25

-- Seconds the HUD has to stay up before a popup shows. Panels often open one
-- after another (Offline Earnings, then Daily Rewards), and the HUD is up for
-- an instant in between - without this a popup flashed in and was cut short.
NewItemPopupConfig.HUD_SETTLE_TIME = 1

export type Kind = {
	Header: string,
	Subtitle: string,
	Button: string,
}

-- The order popups waiting together show in, whatever order they arrived in:
-- one Cash jump (a 1M reward from nothing) can unlock all four at once.
NewItemPopupConfig.ORDER = { "TreadmillUpgrade", "BaseUpgrade", "Trail", "Aura" }

-- One per AffordabilityService key.
NewItemPopupConfig.Kinds = {
	TreadmillUpgrade = { Header = "Treadmill Upgrade!", Subtitle = "You can now upgrade to", Button = "UPGRADE" },
	BaseUpgrade = { Header = "Base Upgrade!", Subtitle = "You can now upgrade to", Button = "UPGRADE" },
	Trail = { Header = "New Trail!", Subtitle = "You can now buy", Button = "BUY" },
	Aura = { Header = "New Aura!", Subtitle = "You can now buy", Button = "BUY" },
} :: { [string]: Kind }

return NewItemPopupConfig
