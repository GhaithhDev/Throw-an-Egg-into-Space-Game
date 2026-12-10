--[[
	OfflineEarningsConfig

	Offline earnings (OfflineEarningsService, OfflineEarningsController): how
	long and how much pets earn while their owner is away, the popup, its x5
	boosted claim (BOOST) and HUD.OfflineMoney.
]]

local OfflineEarningsConfig = {}

-- Pets earn for at most this long per absence. Unclaimed earnings carry over to
-- the next join but never add up past this much of the player's income.
OfflineEarningsConfig.MAX_OFFLINE_SECONDS = 6 * 60 * 60

-- Shorter absences pay nothing, so a quick rejoin doesn't throw up the popup.
OfflineEarningsConfig.MIN_OFFLINE_SECONDS = 60

-- Fraction of the player's normal income their pets earn while offline.
OfflineEarningsConfig.OFFLINE_RATE = 1

-- How often LastOnlineAt is stamped while the player is in game. Stamped on a
-- timer rather than only on leave, so a server crash or shutdown can cost at
-- most this much of the absence.
OfflineEarningsConfig.HEARTBEAT_SECONDS = 30

-- Seconds between checks, while another panel is open, before the popup opens.
OfflineEarningsConfig.POPUP_RETRY_INTERVAL = 0.5

-- The popup's boosted claim, a developer product
-- (MonetizationConfig.DevProducts.OfflineEarningsBoost): it pays the waiting
-- cash times MULTIPLIER instead. Bought after the cash was already claimed
-- plainly this session, it tops that claim up to MULTIPLIER; bought with
-- nothing to boost (a rejoin in between), it's saved and boosts the next
-- offline claim (OfflineBoostCredits in the profile).
OfflineEarningsConfig.BOOST = {
	MULTIPLIER = 5,
	-- Main.Frames.OfflineEarnings.BoostButton's Main.TextLabel.
	BUTTON_TEXT = "CLAIM CASH",
	-- Its Main.Multiplier badge; {multiplier}.
	MULTIPLIER_TEXT = "{multiplier}×",
	-- Its Main.BoostedCash: the cash the boosted claim pays ({cash}, formatted).
	BOOSTED_CASH_TEXT = "+{cash}",
	-- Its price tag ({price} in Robux), or FREE_TEXT for a free product in Studio.
	PRICE_TEXT = "{price}",
	FREE_TEXT = "FREE",
	-- A failed price lookup is tried this many times, this many seconds apart.
	PRICE_RETRIES = 5,
	PRICE_RETRY_DELAY = 3,
	-- Seconds between two boost requests from one player (each opens a prompt).
	REQUEST_GAP = 1,
	-- Toasts. {cash} is what was paid.
	CLAIMED_TEXT = "Claimed {cash} offline earnings (x{multiplier})!",
	CREDIT_TEXT = "Your next offline earnings will be x{multiplier}!",
}

-- Fade for HUD.OfflineMoney, the per-day figure shown while in your base.
OfflineEarningsConfig.HUD_FADE_TWEEN_INFO = TweenInfo.new(0.4)

return OfflineEarningsConfig
