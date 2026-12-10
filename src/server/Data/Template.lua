local BigNumber = require(game.ReplicatedStorage.Shared.Modules.BigNumber)

local Template = {
	Cash = BigNumber.New( 0),

	InventoryEggs = {},
	GrowingEggs = {},
	InventoryAnimals = {},
	BaseAnimals = {},

	TreadmillLevel = 1,
	BaseLevel = 1,

	Speed = 1,
	Rebirths = 0,

	OwnedPasses = {},

	-- "" means nothing equipped - the sentinel TrailsConfig/AurasConfig's
	-- GetMultiplierForEquipped already treats as a 1x multiplier.
	EquippedTrail = "",
	EquippedAura = "",

	-- Same "" sentinel: BatsConfig.Resolve turns it into BatsConfig.DEFAULT_BAT,
	-- so a player with nothing equipped is holding the Normal Bat.
	EquippedBat = "",

	DiscoveredAnimals = {},
	ClaimedIndexRewards = {}, -- keyed by animal name, one Cash/Speed claim each

	TutorialCompleted = false,

	-- Most pipes passed in one Flappy Bird run (MiniGamesService).
	FlappyBest = 0,

	-- The shop gift being bought ({ UserId, GiftId }, ShopGiftService), so its
	-- receipt knows who it's for; {} when none.
	PendingShopGift = {},

	-- The daily deal (DailyDealService): the UTC day number of the last deal
	-- bought, and of the one being bought (its receipt pays that day's deal,
	-- even if it lands after midnight).
	DailyDealBoughtDay = 0,
	DailyDealPendingDay = 0,

	-- Days claimed in the current 7-day cycle (0..7) and os.time() of the last
	-- claim (0 = never). Both scalar so they replicate to Player.PlayerData.
	DailyRewardStreak = 0,
	DailyRewardLastClaimAt = 0,

	-- os.time() last stamped while the player was in game (0 = never), and the
	-- offline earnings waiting to be claimed. See OfflineEarningsService.
	LastOnlineAt = 0,
	PendingOfflineCash = 0,
	PendingOfflineSeconds = 0,
	-- Bought boosts with nothing to boost yet; each makes the next offline
	-- claim pay x OfflineEarningsConfig.BOOST.MULTIPLIER.
	OfflineBoostCredits = 0,

	-- { { Id, Reward } } won but not yet paid - paid as the spin strip lands,
	-- or on the next join if the player left first.
	FreeGiftPending = {},
	-- Banked free uses of the FreezeGuards dev product (FreezeGuardsService).
	FreeFreezeGuards = 0,
}

return Template
