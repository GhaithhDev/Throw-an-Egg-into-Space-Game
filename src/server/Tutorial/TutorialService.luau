--[[
	TutorialService

	Owns each player's tutorial progress: one flag per TutorialConfig.Sections entry,
	held in memory for the session (only the final TutorialCompleted is saved). Gameplay
	services call CompleteSection when a step is achieved; the client is told the whole
	table over TutorialInfoUpdated and shows the first section that isn't done.

	The "active" section is that first unfinished one. Whenever it changes, the
	section's activation hook runs once: the shop steps hand the player exactly the cash
	their next purchase costs (once per player ever, saved in TutorialCashGiven; a step
	already paid in an earlier session completes itself), and a step with nothing left to do (every trail
	owned, reward on cooldown) completes itself so the tutorial can't stall.
	Hooks that need other services take them from the Services table in Start rather
	than require()ing them - most of those services require this one for CompleteSection.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Manager = require(ServerScriptService.Server.Data.Manager)
local FunnelAnalytics = require(ServerScriptService.Server.Analytics.FunnelAnalytics)

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local TutorialConfig = require(ReplicatedStorage.Shared.Configs.TutorialConfig)
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

-- Injected in Start() from the Services table (see header).
local CurrencyService
local DailyRewardsService
local TrailsAndAurasService

-- One false per section in TutorialConfig.Sections, so the server and the client's
-- order can't drift apart.
local tutorialSectionsTemplate = {}
for _, sectionName in TutorialConfig.Sections do
	tutorialSectionsTemplate[sectionName] = false
end

-- Onboarding funnel (Creator Hub > Analytics > Funnels): step 1 is reaching the
-- tutorial, then each section is its index + 1. Roblox counts a step once per
-- user, so re-logging after a rejoin (progress lives in memory) is harmless.
local FUNNEL_START_STEP = "TutorialStarted"
local funnelStepBySection = {}
for index, sectionName in TutorialConfig.Sections do
	funnelStepBySection[sectionName] = index + 1
end

local PlayersTutorialProgress = {}
local PlayersActiveSection = {} -- userId -> the section whose activation hook last ran
local TutorialService = {}

local function GetPlayerTutorialProgress(player: Player)
	local playerProgress = PlayersTutorialProgress[player.UserId]
	if playerProgress then
		return playerProgress
	end
    playerProgress = table.clone(tutorialSectionsTemplate)
    PlayersTutorialProgress[player.UserId] = playerProgress

    return playerProgress
end

local function ClearPlayerTutorialProgress(player: Player)
    PlayersTutorialProgress[player.UserId] = nil
    PlayersActiveSection[player.UserId] = nil
end

local function IsAllCompleted(tutorialProgress)
    for key , value in pairs(tutorialProgress) do
        if not value then
            return false
        end
    end
    return true
end

local function FirstIncomplete(tutorialProgress): string?
	for _, sectionName in TutorialConfig.Sections do
		if not tutorialProgress[sectionName] then
			return sectionName
		end
	end
	return nil
end

------------------------------------------------------------------------
-- Activation hooks
------------------------------------------------------------------------

-- Pays a shop step's cost once per player ever: progress is in memory, so
-- rejoining restarts the steps, and the saved CASH_GIVEN_KEY set stops each
-- rejoin paying for the next, pricier item.
local CASH_GIVEN_KEY = "TutorialCashGiven"
local function AlreadyPaid(player: Player, section: string): boolean
	return Manager.Owns(player, CASH_GIVEN_KEY, section) == true
end

local function GrantCash(player: Player, section: string, cost: number?, purpose: string)
	if not cost or cost <= 0 or AlreadyPaid(player, section) then
		return
	end
	if not Manager.SetOwned(player, CASH_GIVEN_KEY, section, true) then
		return
	end
	CurrencyService.Add(player, cost)
	Notify.Send(player, "success", `Here's ${NumberFormat.Format(cost)} for {purpose}!`)
end

-- Runs once when the section becomes the player's active one. A hook may complete
-- its own section when there is nothing to do, which moves activation on again.
local sectionActivated: { [string]: (Player) -> () } = {
	BuyTrail = function(player)
		local trailId, cost = TrailsAndAurasService.GetCheapestUnowned(player, "Trail")
		if not trailId or AlreadyPaid(player, "BuyTrail") then
			TutorialService.CompleteSection(player, "BuyTrail")
			return
		end
		GrantCash(player, "BuyTrail", cost, "a new trail")
	end,
	DailyReward = function(player)
		if not DailyRewardsService.CanClaim(player) then
			TutorialService.CompleteSection(player, "DailyReward")
		end
	end,
}

local function RefreshActiveSection(player: Player)
	local tutorialProgress = PlayersTutorialProgress[player.UserId]
	if not tutorialProgress then
		return
	end
	local active = FirstIncomplete(tutorialProgress)
	if active == PlayersActiveSection[player.UserId] then
		return
	end
	PlayersActiveSection[player.UserId] = active
	local hook = active and sectionActivated[active]
	if hook then
		hook(player)
	end
end

------------------------------------------------------------------------

function GiveTutorialData(player: Player)
	Manager.YieldUntilLoadedOrReleased(player)
	if not player or player.Parent ~= Players then
		return
	end
	local didCompleteTutorial = Manager.Get(player, "TutorialCompleted")
	if didCompleteTutorial then
		return "Completed"
	else
		FunnelAnalytics.LogOnboardingStep(player, 1, FUNNEL_START_STEP)
		local tutorialProgress = GetPlayerTutorialProgress(player)
		RefreshActiveSection(player)
		return tutorialProgress
	end
end

function TutorialService.CompleteSection(player, sectionName)
	if not Manager.GetData(player) or Manager.Get(player, "TutorialCompleted") then
		return
	end

    local tutorialProgress = GetPlayerTutorialProgress(player)
    if tutorialProgress[sectionName] == nil then
        warn(`TutorialService: "{tostring(sectionName)}" is not in TutorialConfig.Sections - ignored`)
        return
    end
    if tutorialProgress[sectionName] == true then
        return
    end
    tutorialProgress[sectionName] = true
    FunnelAnalytics.LogOnboardingStep(player, funnelStepBySection[sectionName], sectionName)
    if IsAllCompleted(tutorialProgress) then
        Manager.Set(player, "TutorialCompleted", true)
        ClearPlayerTutorialProgress(player)
        Net:RemoteEvent(RemoteConfig.Notifications.Confetti.Name):FireClient(player)
        Notify.Send(player, "success", "Tutorial is complete!")
    else
        RefreshActiveSection(player)
    end

	Net:RemoteEvent(RemoteConfig.Tutorial.TutorialInfoUpdated.Name):FireClient(player, tutorialProgress)
end

function TutorialService.Start(Services)
	CurrencyService = Services.CurrencyService
	DailyRewardsService = Services.DailyRewardsService
	TrailsAndAurasService = Services.TrailsAndAurasService

	Net:Handle(RemoteConfig.Tutorial.GetTutorialData.Name, GiveTutorialData)
    Players.PlayerRemoving:Connect(function(player: Player)
        ClearPlayerTutorialProgress(player)
    end)
end

return TutorialService
