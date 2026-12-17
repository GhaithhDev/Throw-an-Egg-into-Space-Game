-- GamePasses: permanent one-time unlocks (ownership-tracked, idempotent).
-- Names must be globally unique across all GamePasses categories - they all
-- write into the same flat DataManager "OwnedPasses" store.

-- DevProducts: repeatable/consumable purchases, fulfilled dynamically via
-- MonetizationService.RegisterConsumable by whichever feature owns them.

-- PLACEHOLDER ProductIds (0) - replace with real Developer Product IDs from
-- the Creator Dashboard. MonetizationService.Start() warns loudly for any
-- entry still at 0.
return {
	GamePasses = {
		-- Was the Speed pass tiers - rename them "Power" on the Creator Dashboard.
		PowerPass = {
			Tier2 = 3712827501,
			Tier4 = 3712827520,
			Tier8 = 3712827542,
			Tier16 = 3712827577,
		},

		-- Permanent multiplier unlocks sold in the Shop's Gamepasses section.
		-- Keys must stay in sync with BoostPassesConfig.
		Boosts = {
			Money2x = 3711171394,
			-- Was the 2x Hatch Speed pass - rename it "2x Power" on the Creator Dashboard.
			Power2x = 3711171430,
		},
		
		Trails = {
			Green = 3712827136,
			Blue = 3712827158,
			Purple = 3712827176,
			Red = 3712827202,
			Yellow = 3712827234,
		},
		Auras = {
			Purple = 3712827272,
			Red = 3712827290,
			Yellow = 3712827336,
			Green = 3712827395,
			Blue = 3712827428,
		},
	},

	DevProducts = {
		-- The offline earnings popup's x5 claim (OfflineEarningsConfig.BOOST).
		OfflineEarningsBoost = 3740805149,

		ServerBoost = {
			3712826906, --2x
			3712826931, --4x
			3712826948, -- 6x
			3712826967, --8x
			3712826998, --10x
		},

		-- Were the Speed boosts - rename them "Power Boost" on the Creator Dashboard.
		PowerBoost = {
			3712826652, -- 10 minutes
			3712826674, -- 30 minutes
			3712826690, -- 60 minutes
		},
		
		MoneyPack = {
			3712826366,
			3712826385,
			3712826405,
			3712826422,
			3712826445,
		},

		-- Were the Speed packs - rename them "Power Pack" on the Creator Dashboard.
		PowerPack = { 3711171220, 3711171252, 3711171274, 3711171298, 3711171324 },

		-- The Robux daily deal (OffersConfig, DailyDealService). Created through
		-- Open Cloud on 2026-11-27, thumbnails from tools/product_thumbnails.py.
		DailyDeal = 3736968630,

		-- Gifting a shop item to another player (ShopGiftService), one product
		-- per ShopGiftConfig.Items gift id. Created through Open Cloud on
		-- 2026-11-27. A gift id left at 0 is free in Studio and hides its Gift
		-- button live. The Power ones were the Speed gifts - rename them too.
		Gifts = {
			Money2x = 3736968878,
			Power2x = 3736968900,
			MoneyPack1 = 3736968922,
			MoneyPack2 = 3736968944,
			MoneyPack3 = 3736968968,
			MoneyPack4 = 3736968989,
			MoneyPack5 = 3736969013,
			PowerPack1 = 3736969031,
			PowerPack2 = 3736969046,
			PowerPack3 = 3736969065,
			PowerPack4 = 3736969092,
			PowerPack5 = 3736969114,
		},
	},

	-- A one-off offer (the daily deal, the starter pack) refuses a second
	-- prompt while one is still on its way (MonetizationService.
	-- IsPurchasePending): while Roblox's prompt is open, at most PROMPT_TIMEOUT
	-- seconds, and after a purchase until its receipt is paid, at most
	-- RECEIPT_WAIT seconds. Without it a quick second press could charge twice.
	PendingPurchase = {
		PROMPT_TIMEOUT = 120,
		RECEIPT_WAIT = 20,
	},
}
