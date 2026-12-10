--[[
	AdminSpeedBoost

	The Server tab's Speed Boost: a server-wide multiplier on the Speed the
	treadmill gives (TreadmillService), for a set time.
	Each server keeps its own copy (the command reaches every server through
	AdminService's broadcast), as plain module state the same way
	ServerBoostService does it. Mirrored once a second onto the Workspace
	attributes AdminXpMultiplier and AdminXpRemainingSeconds, which
	ActiveBoostsConfig's "AdminXpBoost" entry renders on the HUD.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local AdminConfig = require(ReplicatedStorage.Shared.Configs.AdminConfig)

local AdminSpeedBoost = {}

local multiplier = 1
local expiresAt = 0
local lastSyncedMultiplier: number? = nil
local lastSyncedRemaining: number? = nil

function AdminSpeedBoost.GetXpMultiplier(): number
	return if os.time() < expiresAt then multiplier else 1
end

function AdminSpeedBoost.Activate(newMultiplier: number, durationSeconds: number)
	multiplier = newMultiplier
	expiresAt = os.time() + durationSeconds
end

local function Sync()
	local current = AdminSpeedBoost.GetXpMultiplier()
	if lastSyncedMultiplier ~= current then
		lastSyncedMultiplier = current
		Workspace:SetAttribute("AdminXpMultiplier", current)
	end

	local remaining = math.max(0, expiresAt - os.time())
	if lastSyncedRemaining ~= remaining then
		lastSyncedRemaining = remaining
		Workspace:SetAttribute("AdminXpRemainingSeconds", remaining)
	end
end

function AdminSpeedBoost.Start()
	task.spawn(function()
		while true do
			task.wait(AdminConfig.SPEED_BOOST_SYNC_INTERVAL)
			Sync()
		end
	end)
end

return AdminSpeedBoost
