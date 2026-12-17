--[[
	SessionTimeController

	Drives HUD.SessionTime (and its Amount text layered on top): counts down
	to whichever comes first of the next playtime reward unlocking or the next
	natural event spawning. The event time is published by the server as an
	attribute (ReplicatedStorage.ActiveEvents.NextNaturalEventAt); the reward
	time comes from PlayerData's PlaytimeSessionStartedAt and
	PlaytimeRewardsConfig.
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

local function GetAttributeTime(instance: Instance?, attribute: string): number?
	local value = instance and instance:GetAttribute(attribute)
	return if typeof(value) == "number" then value else nil
end

function SessionTimeController.Start()
	local label = UIRef.Await({ "HUD", "SessionTime" }) :: TextLabel
	local amount = label:WaitForChild("Amount") :: TextLabel
	local playerData = PlayerDataClient.AwaitFolder()

	task.spawn(function()
		while true do
			local now = Workspace:GetServerTimeNow()
			-- Listed in tie-break order: the first of equal times wins.
			local candidates = {
				{ "Event spawn", GetAttributeTime(ReplicatedStorage:FindFirstChild("ActiveEvents"), "NextNaturalEventAt") },
				{ "Reward", GetNextRewardAt(playerData:FindFirstChild(STARTED_AT_KEY) :: ValueBase?, now) },
			}

			local soonestPrefix, soonestAt = nil, math.huge
			for _, candidate in candidates do
				local at = candidate[2]
				if at and at > now and at < soonestAt then
					soonestPrefix, soonestAt = candidate[1], at
				end
			end

			-- Hidden until the tutorial is done, so it doesn't compete with the
			-- tutorial's own prompts.
			label.Visible = soonestPrefix ~= nil and PlayerDataClient.Get("TutorialCompleted") == true
			if soonestPrefix then
				local text = `{soonestPrefix} in {FormatCountdown(soonestAt - now)}`
				label.Text = text
				amount.Text = text
			end

			task.wait(REFRESH_INTERVAL)
		end
	end)
end

return SessionTimeController
