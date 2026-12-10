return {
	Notifications = {
		Notify = { Name = "Notify", Type = "Event" },
		Confetti = { Name = "Conffeti", Type = "Event"},
		SecretEggSpawned = { Name = "SecretEggSpawned", Type = "Event" }, -- Server to all clients (eggName, areaName) - Secret or Eternal egg
		ClaimShowcase = { Name = "ClaimShowcase", Type = "Event" }, -- Server to client (kind: ClaimShowcaseConfig.Kinds, value: amount or egg/animal name)
	},

	Monetization = {
		ShowPurchaseLoading = { Name = "ShowPurchaseLoading", Type = "Event" },
		-- Server to one client (packIndex, amount): a guard caught them, so show
		-- the Speed pack offer as HUD.PurchaseSpeedPopup instead of a Robux
		-- dialog mid-chase. Tapping it fires Shop.RequestPackPurchase like any
		-- Shop tile, so nothing here fulfils a purchase.
		ShowSpeedOffer = { Name = "ShowSpeedOffer", Type = "Event" },
	},

	GroupRewards = {
		GetStatus = { Name = "GetStatus", Type = "Function" },
		-- Function (not Event) so the client can await completion before
		-- refreshing status.
		ClaimReward = { Name = "ClaimReward", Type = "Function" },
	},

	Animations = {
		PlayAnimation = { Name = "PlayAnimation", Type = "Event" },
		StopAnimation = { Name = "StopAnimation", Type = "Event" },
		ResumeAnimation = { Name = "ResumeAnimation", Type = "Event" },
		AdjustAnimationSpeed = { Name = "AdjustAnimationSpeed", Type = "Event" }, -- Server to all clients (character, animationName, speed)
	},

	UIEffects = {
		FlashScreen = { Name = "FlashScreen", Type = "Event" }, -- Server to client (mode: "White" | "Green" | "Red", overrideFadeTime: number?)
	},

	Sounds = {
		PlayLocalSound = { Name = "PlayLocalSound", Type = "Event" }, -- Server to client (sfxName: child of SoundService.SFX)
	},

	Inventory = {
		SwitchCategory = { Name = "SwitchCategory", Type = "Event" },
		GetInventoryStatus = { Name = "GetInventoryStatus", Type = "Function" },
		-- BuyWithCash/EquipItem are Functions (not Events) so the client can
		-- await server completion before refreshing status - an Event fired
		-- right before a status refresh isn't guaranteed to have finished
		-- processing yet.
		BuyWithCash = { Name = "BuyWithCash", Type = "Function" },
		RequestRobuxPurchase = { Name = "RequestRobuxPurchase", Type = "Event" },
		EquipItem = { Name = "EquipItem", Type = "Function" },

		-- A Function so the panel only plays the sell sound for a sale that went through.
		SellSelected = { Name = "SellSelected", Type = "Function" }, -- (itemIds: {string}) -> boolean
	},

	Eggs = {
		CarryEgg = { Name = "CarryEgg", Type = "Event" }, -- Client to server
		DropEgg = { Name = "DropEgg", Type = "Event" }, -- Client to server
		PlaceEgg = { Name = "PlaceEgg", Type = "Event" }, -- Client to server
		HatchEgg = { Name = "HatchEgg", Type = "Event" }, -- Client to server (eggId)
		RequestSkipEggGrowth = { Name = "RequestSkipEggGrowth", Type = "Event" }, -- Client to server (eggId) - prompts the GrowOneEgg dev product
		RequestGrowAllEggs = { Name = "RequestGrowAllEggs", Type = "Event" }, -- Client to server - prompts the GrowAllEggs dev product
	},

	Animals = {
		PlaceAnimal = { Name = "PlaceAnimal", Type = "Event" }, -- Client to server
		EquipAnimal = { Name = "EquipAnimal", Type = "Event" }, -- Client to server (animalId)
		UnequipAnimal = { Name = "UnequipAnimal", Type = "Event" }, -- Client to server (animalId)
		EquipBestAnimals = { Name = "EquipBestAnimals", Type = "Event" }, -- Client to server
		UnequipAllAnimals = { Name = "UnequipAllAnimals", Type = "Event" }, -- Client to server
	},

	Fuse = {
		-- Function ({ animalId }) -> { EggName, WeightKg, Roll }?, nil when the
		-- server refused (and toasted why), so the panel can play the reveal.
		FusePets = { Name = "FusePets", Type = "Function" },
	},

	Templates = {
		-- Function (kind: "Animal" | "Egg", name, mutation?) -> boolean. True
		-- once the model is in the player's PlayerGui.TemplateLoans folder
		-- (TemplateLoansConfig), false for an unknown one.
		RequestTemplate = { Name = "RequestTemplate", Type = "Function" },
	},

	Mount = {
		Mount = { Name = "MountAnimal", Type = "Event" }, -- Client to server (animalId)
		Dismount = { Name = "DismountAnimal", Type = "Event" }, -- Client to server
	},

	Treadmill = {
		RequestUpgrade = { Name = "RequestTreadmillUpgrade", Type = "Event" }, -- Client to server
		RequestX2Boost = { Name = "RequestTreadmillX2Boost", Type = "Event" }, -- Client to server; answered via PlayerData.TreadmillX2Active
	},

	Base = {
		RequestUpgrade = { Name = "RequestBaseUpgrade", Type = "Event" }, -- Client to server
	},

	ShopGift = {
		-- Client to server (giftId, targetUserId): buy a shop item for another
		-- player in the server (ShopGiftConfig.Items).
		Send = { Name = "ShopGiftSend", Type = "Event" },
		-- Server to client (giftId, targetUserId): the gift went through, so the
		-- picker closes.
		Sent = { Name = "ShopGiftSent", Type = "Event" },
	},

	Offers = {
		-- Client to server, no args: the daily deal's Buy button. The server
		-- checks the offer and prompts its product.
		BuyDailyDeal = { Name = "OffersBuyDailyDeal", Type = "Event" },
	},

	Affordability = {
		-- Server to client (key, id): a Cash gain made something pricier affordable
		-- (AffordabilityService -> NewItemPopupController).
		NewAffordable = { Name = "NewAffordable", Type = "Event" },
	},

	MiniGames = {
		StartFlappyRun = { Name = "StartFlappyRun", Type = "Event" }, -- Client to server, on a run's first flap
		-- Function (pipes) -> { Reward, Best }?, nil when there was no run to finish.
		FinishFlappyRun = { Name = "FinishFlappyRun", Type = "Function" },
	},

	FreeGifts = {
		GetStatus = { Name = "FreeGiftsGetStatus", Type = "Function" },
		-- Function (tierIndex) -> { Entry, Reward, Label }?, nil when refused, so
		-- the panel can play the spin strip onto the entry the server picked.
		Spin = { Name = "FreeGiftsSpin", Type = "Function" },
	},

	Rebirth = {
		-- Function () -> boolean, so the panel's button can wait out the answer
		-- instead of letting a double-click send two requests.
		RequestRebirth = { Name = "RequestRebirth", Type = "Function" },
	},

	Shop = {
		RequestGamePassPurchase = { Name = "RequestGamePassPurchase", Type = "Event" },
		-- Function (not Event) so the client can await the answer before
		-- marking Treadmill tiles owned - same reasoning as Inventory's
		-- GetInventoryStatus.
		GetShopStatus = { Name = "GetShopStatus", Type = "Function" },
		RequestSpeedBoost = { Name = "RequestSpeedBoost", Type = "Event" },
		RequestServerBoost = { Name = "RequestServerBoost", Type = "Event" },
		-- Client to server (packType "Money"|"Speed", index) - one remote for
		-- both pack sections, the way RequestGamePassPurchase is generic over
		-- GamePasses categories.
		RequestPackPurchase = { Name = "RequestPackPurchase", Type = "Event" },
		-- Client to server (no args) - prompts the FreezeGuards dev product. An
		-- Event, not a Function: the server answers with the purchase prompt or
		-- a Notify toast, and the freeze itself is visible to everyone anyway.
		RequestFreezeGuards = { Name = "RequestFreezeGuards", Type = "Event" },
	},

	Admin = {
		-- Functions (not Events) so the panel can await the outcome and show
		-- it - same reasoning as Inventory.BuyWithCash above. A command may
		-- also be queued for an offline target, so "it worked" is the only
		-- signal the admin gets about where it actually landed.
		RunCommand = { Name = "AdminRunCommand", Type = "Function" }, -- (command, args) -> ok, message
		ResolveTarget = { Name = "AdminResolveTarget", Type = "Function" }, -- (name) -> resolution
		GetStatus = { Name = "AdminGetStatus", Type = "Function" }, -- () -> isAdmin
		-- Inspect / Server Info: (command, args) -> { Title, Lines } or nil, error
		GetInfo = { Name = "AdminGetInfo", Type = "Function" },
		AdminAnnouncement = { Name = "AdminAnnouncement", Type = "Event" },
	},

	Bats = {
		-- Function (not Event) so the index panel can await the outcome before
		-- relabelling its button - same reasoning as Inventory.EquipItem.
		-- (batId, "" for the default bat) -> boolean
		EquipBat = { Name = "EquipBat", Type = "Function" },
	},

	AnimalIndex = {
		-- Function so the client can await the result before building the
		-- panel - same reasoning as GroupRewards.GetStatus (named
		-- GetIndexStatus here since "GetStatus" is already taken there).
		GetStatus = { Name = "GetIndexStatus", Type = "Function" },
		-- Function (animalName) -> boolean success, so the client can
		-- await the claim before refreshing the reward button.
		ClaimAnimalReward = { Name = "ClaimAnimalReward", Type = "Function" },
		-- Function () -> number claimed, so the client can await the payout
		-- before refreshing - same reasoning as ClaimAnimalReward.
		ClaimAllAnimalRewards = { Name = "ClaimAllAnimalRewards", Type = "Function" },
	},

	Tutorial = {
		GetTutorialData = { Name = "GetTutorialData", Type = "Function" },
		TutorialInfoUpdated = { Name = "TutorialInfoUpdated", Type = "Event"}
	},

	Events = {
		AbductionStarted = { Name = "AbductionStarted", Type = "Event" }, -- Server to client (suckedWorldPosition)
	},

	DailyRewards = {
		-- Function so the client can await the state before rendering the cards.
		GetStatus = { Name = "GetDailyRewardsStatus", Type = "Function" },
		-- Function (day) -> boolean success, so the client can await the claim
		-- before refreshing - same reasoning as AnimalIndex.ClaimAnimalReward.
		Claim = { Name = "ClaimDailyReward", Type = "Function" },
	},

	PlaytimeRewards = {
		GetStatus = { Name = "GetPlaytimeRewardsStatus", Type = "Function" },
		-- Function (tierIndex) -> boolean success
		Claim = { Name = "ClaimPlaytimeReward", Type = "Function" },
	},

	LeaveReward = {
		-- Client to server (no args): "the player just came back from the Roblox
		-- menu". Function, because the reply is the offer itself - nil when the
		-- server refuses (tutorial unfinished, session too short, already offered)
		-- and the client then shows nothing. Eligibility is never the client's to
		-- decide; it only reports the menu event.
		Request = { Name = "RequestLeaveReward", Type = "Function" },
		-- Function (no args) -> boolean success, so the popup can wait for the
		-- grant before closing itself.
		Claim = { Name = "ClaimLeaveReward", Type = "Function" },
	},

	OfflineEarnings = {
		-- Function () -> { Cash, Seconds, Boosted }?, nil when there's nothing to
		-- claim. Boosted: a saved credit makes this claim pay x BOOST.MULTIPLIER.
		GetStatus = { Name = "GetOfflineEarningsStatus", Type = "Function" },
		-- Function () -> boolean success, so the popup can wait for the payout
		-- before closing.
		Claim = { Name = "ClaimOfflineEarnings", Type = "Function" },
		-- Client to server: buy the boosted claim (opens the dev product prompt).
		Boost = { Name = "BoostOfflineEarnings", Type = "Event" },
		-- Server to client: the boosted claim was paid, so the popup closes.
		Boosted = { Name = "OfflineEarningsBoosted", Type = "Event" },
	},

	Gifting = {
		SendGiftRequest = { Name = "SendGiftRequest", Type = "Event" }, -- Client to server ({ TargetPlayer })
		AcceptGiftRequest = { Name = "AcceptGiftRequest", Type = "Event" }, -- Client to server
		DeclineGiftRequest = { Name = "DeclineGiftRequest", Type = "Event" }, -- Client to server
		OnGiftReceived = { Name = "OnGiftReceived", Type = "Event" }, -- Server to client (senderPlayer, itemName)
		-- Server to client - the pending offer is gone (timed out, sender left,
		-- sender no longer holds it), so close the accept prompt.
		OnGiftCancelled = { Name = "OnGiftCancelled", Type = "Event" },
	},
}
