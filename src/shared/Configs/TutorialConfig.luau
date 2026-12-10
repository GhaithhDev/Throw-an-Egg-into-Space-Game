local TutorialConfig = {}

-- Order the client walks through; TutorialService builds each player's progress table
-- from this list, so adding a section here is all it takes server-side (plus a
-- CompleteSection call wherever it is achieved). The last two are UI steps: the
-- server hands the player the cash they need when each becomes active
-- (TutorialService's activation hooks) and the client spotlights the button.
TutorialConfig.Sections = {
	"Steal", -- CarryEggsService: an egg picked up
	"Escape", -- ZoneTrackerService: made it back to the bases with an egg
	"PlaceEgg", -- GrowingEggsService: egg placed in the base
	"WaitEgg", -- GrowingEggsService: that egg is ready to hatch
	"HatchEgg", -- InventoryService: hatched animal granted
	"PlacePet", -- AnimalsService: animal placed in the pen
	"Treadmill", -- TreadmillService: player locked onto their treadmill
	"BuyTrail", -- TrailsAndAurasService: a trail granted (cheapest unowned one's cost is given first)
	"DailyReward", -- DailyRewardsService: a reward claimed (skipped when none is claimable)
}

-- Banner text (PlayerGui.Tutorial.Banner.Title). WaitEgg gets the live countdown appended.
TutorialConfig.Text = {
	Steal = "Steal an egg!",
	Escape = "Escape back to your base with the egg!",
	PlaceEgg = "Bring the egg home and place it in your base.",
	WaitEgg = "Wait for the egg to hatch",
	HatchEgg = "Hatch the egg!",
	PlacePet = "Place your pet in your pen.",
	Treadmill = "Run on the treadmill to get faster!",
	BuyTrail = "Buy a new trail at the Trail Shop!",
	DailyReward = "Claim your daily reward!",
}

-- Banner text once the WaitEgg countdown reaches zero.
TutorialConfig.EggReadyText = "Egg is ready!"

-- Label under the ObjectiveIndicator arrow. Sections without one get no indicator.
TutorialConfig.IndicatorLabel = {
	Steal = "Steal this egg",
	Escape = "Escape here",
	PlaceEgg = "Place the egg here",
	HatchEgg = "Hatch this egg",
	PlacePet = "Place your pet here",
	Treadmill = "Run here",
	BuyTrail = "Trail Shop",
}

TutorialConfig.TargetRefreshInterval = 0.25 -- seconds between nearest-egg re-picks
TutorialConfig.ReopenDelay = 1.5 -- seconds before a frame the tutorial opened itself (DailyRewards) is reopened after being closed early

-- Image on the banner's StepIcon, by section. Sections not listed show DefaultStepIcon.
TutorialConfig.StepIcons = {
	PlacePet = "rbxassetid://97165827243638",
	Treadmill = "rbxassetid://118423533388439",
	BuyTrail = "rbxassetid://86396782164344",
	DailyReward = "rbxassetid://108470961834199",
}
TutorialConfig.DefaultStepIcon = "rbxassetid://132833675372268"

-- The banner's StepBadge.Counter: {index} is the active section's place in
-- Sections, {total} how many there are.
TutorialConfig.StepCounterText = "STEP {index}/{total}"

-- Each new step pops the banner in from this fraction of its size, over
-- BannerPopTime seconds.
TutorialConfig.BannerPopFrom = 0.6
TutorialConfig.BannerPopTime = 0.35

-- The HUD is hidden while a step is active. These top-level HUD groups stay up
-- during the step named: Treadmill keeps Stats so the speed it earns shows.
-- Steps not listed show none of the HUD.
TutorialConfig.KeepHUD = {
	Treadmill = { "Stats" },
}

-- The guide line ends on the floor under each target: found by a raycast from
-- Above studs over the target's top down through it and Below studs further.
TutorialConfig.GroundProbe = {
	Above = 0.5,
	Below = 60,
}

return TutorialConfig
