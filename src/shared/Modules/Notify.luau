--[[
	Notify

	Single server-side entry point for the toast system - every service that
	wants to tell a player something fires through here instead of reaching
	for RemoteConfig.Notifications.Notify itself. The client half lives in
	NotificationController.luau, which stacks one independent toast per fire.

	`kind` is "error" | "success" | "info" | "count" - it picks both the
	gradient and the SoundService.SFX sound on the client, so anything else
	falls back to "info" there. "count" is Info-colored but plays
	CountdownBeep.

	Lives in src/shared/Modules (not the server tree) only because that's the
	folder both bootstraps auto-require - the whole API is server-only and
	asserts as much, exactly like ReplicatedTween. That also means this file
	gets required on the client, so the RemoteEvent is resolved inside each
	call rather than at module load, where Net has nothing to hand back yet.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

local Notify = {}

-- Long enough to cover a toast's whole life on screen (0.5s enter + 3s hold
-- + 0.3s exit), so a throttled message never queues up behind itself.
local DEFAULT_THROTTLE = 3

-- [player] = { [message] = os.clock() of the last time it was sent }. Only
-- Throttled writes here, so an unthrottled Send never grows it.
local lastSentAt: { [Player]: { [string]: number } } = {}

Players.PlayerRemoving:Connect(function(player)
	lastSentAt[player] = nil
end)

function Notify.Send(player: Player, kind: string, message: string)
	assert(RunService:IsServer(), "Notify.Send can only be called from the server")

	Net:RemoteEvent(RemoteConfig.Notifications.Notify.Name):FireClient(player, kind, message)
end

function Notify.All(kind: string, message: string)
	assert(RunService:IsServer(), "Notify.All can only be called from the server")

	Net:RemoteEvent(RemoteConfig.Notifications.Notify.Name):FireAllClients(kind, message)
end

-- Same as Send, but drops a repeat of the same message to the same player
-- inside `cooldown` seconds. For anything driven by a raw input rather than a
-- deliberate action: PlaceEgg/PlaceAnimal fire on every single left-click
-- while their Tool is equipped, so a player panning the camera over open
-- ground would otherwise stack a toast per click. Keyed on the message text,
-- not the call site, so two different rejection reasons still both come
-- through.
function Notify.Throttled(player: Player, kind: string, message: string, cooldown: number?)
	assert(RunService:IsServer(), "Notify.Throttled can only be called from the server")

	local now = os.clock()
	local playerMessages = lastSentAt[player]
	if not playerMessages then
		playerMessages = {}
		lastSentAt[player] = playerMessages
	end

	if now - (playerMessages[message] or -math.huge) < (cooldown or DEFAULT_THROTTLE) then
		return
	end
	playerMessages[message] = now

	Notify.Send(player, kind, message)
end

return Notify
