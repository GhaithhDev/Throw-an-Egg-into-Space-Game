--[[
	WaitForDataController

	The client's boot barrier. init.client.luau requires this on its first line, so
	requiring it blocks the whole bootstrap until the player's profile has synced -
	which is what lets the controllers behind it read PlayerData without each one
	re-deriving whether it has arrived.

	It waits on DataConfig.DATA_LOADED_ATTRIBUTE, set by Manager.SyncAllToClient
	once every template value is parented. It used to wait on the PlayerData folder
	existing, which is the wrong signal and silently broke the promise this module
	makes: SyncToClient parents that folder before adding a single child, and the
	folder replicates independently of the values in it, so the barrier released
	while Power and the rest were still in flight. Controllers then timed out
	on values that arrived seconds later and disabled themselves for the session.

	Bounded, unlike before: a DataStore session-lock retry can take tens of seconds
	and a frozen client is worse than one whose numbers light up late. On expiry it
	warns and lets the bootstrap run - PlayerDataClient resolves every value
	reactively, so nothing downstream depends on this having succeeded.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DataConfig = require(ReplicatedStorage.Shared.Configs.DataConfig)

local LocalPlayer = Players.LocalPlayer

local WaitForDataController = {}

-- Whether the profile has actually synced. Read live rather than latched, so it
-- still turns true for a join where the barrier below gave up first and the
-- profile landed afterwards. Controllers don't need to consult this - they read
-- values through PlayerDataClient, which resolves them whenever they arrive - but
-- it is the honest answer when something wants to know.
function WaitForDataController.IsReady(): boolean
	return LocalPlayer:GetAttribute(DataConfig.DATA_LOADED_ATTRIBUTE) == true
end

local deadline = os.clock() + DataConfig.BOOT_WAIT_TIMEOUT
while LocalPlayer:GetAttribute(DataConfig.DATA_LOADED_ATTRIBUTE) ~= true do
	if os.clock() >= deadline then
		warn(
			`[WaitForData] profile hasn't synced after {DataConfig.BOOT_WAIT_TIMEOUT}s - starting controllers anyway.`
				.. " Values will populate through PlayerDataClient as they replicate."
		)
		break
	end
	task.wait()
end

return WaitForDataController
