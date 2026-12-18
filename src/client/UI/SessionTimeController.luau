--[[
	SessionTimeController

	Drives HUD.SessionTime (and its Amount text layered on top): counts down
	to the next playtime reward unlocking, from PlayerData's
	PlaytimeSessionStartedAt and PlaytimeRewardsConfig. Event spawns are not
	counted down on the HUD on purpose; they just arrive.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local PlaytimeRewardsConfig = require(ReplicatedStorage.Shared.Configs.PlaytimeRewardsConfig)

--//Controllers
local UIRef = require(script.Parent.UIRef)
local PlayerDataClient = require(script.Parent.Parent.Data.PlayerDataClient)

local REFRESH_INTERVAL = 1
local STARTED_AT_KEY = "PlaytimeSessionStartedAt"

local SessionTimeController = {}

local function FormatCountdown(totalSeconds: number): string
	local remaining = math.max(0, math.ceil(totalSeconds))
	local hours = remaining // 3600
	local minutes = (remaining % 3600) // 60
	local seconds = remaining % 60
	if hours > 0 then
		return string.format("%d:%02d:%02d", hours, minutes, seconds)
	end
	return string.format("%d:%02d", minutes, seconds)
end

local function GetNextRewardAt(startedAtValue: ValueBase?, now: number): number?
	local startedAt = startedAtValue and (startedAtValue :: any).Value
	if typeof(startedAt) ~= "number" or startedAt <= 0 then
		return nil
	end
	for _, tier in PlaytimeRewardsConfig.Tiers do
		local unlocksAt = startedAt + tier.Minutes * 60
		if unlocksAt > now then
			return unlocksAt
		end
	end
	return nil
end

function SessionTimeController.Start()
	local label = UIRef.Await({ "HUD", "SessionTime" }) :: TextLabel
	local amount = label:WaitForChild("Amount") :: TextLabel
	local playerData = PlayerDataClient.AwaitFolder()

	task.spawn(function()
		while true do
			local now = Workspace:GetServerTimeNow()
			local rewardAt = GetNextRewardAt(playerData:FindFirstChild(STARTED_AT_KEY) :: ValueBase?, now)

			-- Hidden until the tutorial is done, so it doesn't compete with the
			-- tutorial's own prompts.
			label.Visible = rewardAt ~= nil and PlayerDataClient.Get("TutorialCompleted") == true
			if rewardAt then
				local text = `Reward in {FormatCountdown(rewardAt - now)}`
				label.Text = text
				amount.Text = text
			end

			task.wait(REFRESH_INTERVAL)
		end
	end)
end

return SessionTimeController
