--[[
	TutorialConfig

	The new-player tutorial (TutorialService, TutorialController): throw an
	egg, put the animal it hatched in the pen, curl the barbell, step off it, then
	buy a trail and claim the daily reward.
]]

local TutorialConfig = {}

-- Order the client walks through; TutorialService builds each player's progress table
-- from this list, so adding a section here is all it takes server-side (plus a
-- CompleteSection call wherever it is achieved). The shop steps are UI steps: the
-- server hands the player the cash they need when each becomes active
-- (TutorialService's activation hooks) and the client spotlights the button.
TutorialConfig.Sections = {
	"Throw", -- ThrowService: an egg thrown (and so an animal won)
	"PlacePet", -- AnimalsService: animal placed in the pen
	"Train", -- TrainingService: player locked onto their barbell
	"Leave", -- TrainingService: stepped off the barbell (Leave, a jump, or a respawn)
	"BuyTrail", -- TrailsAndAurasService: a trail granted (cheapest unowned one's cost is given first)
	"DailyReward", -- DailyRewardsService: a reward claimed (skipped when none is claimable)
}

-- Banner title (StarterGui.Tutorial.Banner.Title).
TutorialConfig.Text = {
	Throw = "Throw your first egg!",
	PlacePet = "Place your animal in your pen.",
	Train = "Curl your barbell to throw higher!",
	Leave = "Press Leave!",
	BuyTrail = "Buy a new trail at the Trail Shop!",
	DailyReward = "Claim your daily reward!",
}

-- Image on the banner's StepIcon, by section. Sections not listed show DefaultStepIcon.
TutorialConfig.StepIcons = {
	PlacePet = "rbxassetid://97165827243638",
	Train = "rbxassetid://100974275509385",
	Leave = "rbxassetid://100974275509385",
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
-- during the step named: Throw needs its button, and training keeps Stats so the
-- Power it earns shows. Steps not listed show none of the HUD.
TutorialConfig.KeepHUD = {
	Throw = { "ThrowEgg" },
	Train = { "Stats" },
	Leave = { "Stats" },
}

-- Label under the ObjectiveIndicator arrow. Sections without one get no indicator.
TutorialConfig.IndicatorLabel = {
	PlacePet = "Place your animal here",
	Train = "Train here",
	BuyTrail = "Trail Shop",
}

TutorialConfig.TargetRefreshInterval = 0.25 -- seconds between target re-picks
TutorialConfig.ReopenDelay = 1.5 -- seconds before a frame the tutorial opened itself (DailyRewards) is reopened after being closed early

return TutorialConfig
