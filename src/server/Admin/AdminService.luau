--[[
	AdminService

	Backs the AdminPanel GUI. Every command is validated here, on the server,
	regardless of what the client sent - the panel is in every player's
	StarterGui, so hiding it client-side is cosmetic and the whitelist check
	below is the only real gate.

	This file is the router: the commands themselves live in AdminCommands/,
	one module per way a command is delivered.

	  AdminBroadcastCommands  run on every live server: here immediately and
	                          everywhere else via MessagingService, JobId-guarded
	                          so a server never re-processes its own broadcast.
	  AdminPlayerCommands     target one player who may be in another server or
	                          offline. Appended to a DataStore queue keyed by
	                          UserId and a broadcast nudge is published; whichever
	                          server holds that player drains the queue with
	                          UpdateAsync, which hands back the entries and clears
	                          them in one atomic operation. That atomicity - not
	                          the broadcast - makes delivery exactly-once. Offline
	                          targets drain the same queue on their next join.
	  AdminSelfCommands       run right here, on the admin's own server.
	  AdminInfoCommands       read-only cards, over the separate GetInfo remote.
]]

--//Services
local DataStoreService = game:GetService("DataStoreService")
local MessagingService = game:GetService("MessagingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AdminConfig = require(ReplicatedStorage.Shared.Configs.AdminConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Admin
local AdminBroadcastCommands = require(script.Parent.AdminCommands.AdminBroadcastCommands)
local AdminInfoCommands = require(script.Parent.AdminCommands.AdminInfoCommands)
local AdminPlayerCommands = require(script.Parent.AdminCommands.AdminPlayerCommands)
local AdminSpeedBoost = require(script.Parent.AdminCommands.AdminSpeedBoost)
local AdminSelfCommands = require(script.Parent.AdminCommands.AdminSelfCommands)

local TOPIC = "AdminAction"
local PENDING_PREFIX = "Pending_"
-- The broadcast action that tells every server to drain one player's queue.
local DRAIN_QUEUE = "DrainQueue"

local AdminService = {}

local pendingStore = DataStoreService:GetDataStore("AdminPendingCommands")

-- Injected in Start() from the Services table.
local DataManager

-- Kept here so TreadmillService's existing call site doesn't change.
AdminService.GetXpMultiplier = AdminSpeedBoost.GetXpMultiplier

local function isAdmin(player: Player): boolean
	if not AdminConfig.WHITELIST_ACTIVE then
		return true
	end
	return AdminConfig.IsWhitelisted(player)
end

------------------------------------------------------------------
-- Pending queue
------------------------------------------------------------------

local function applyPlayerCommand(player: Player, commandName: string, data: any)
	local command = AdminPlayerCommands.Commands[commandName]
	if not command then
		warn(`AdminService: queued unknown command "{tostring(commandName)}"`)
		return
	end

	local ok, result = pcall(command.Apply, player, data)
	if ok then
		Notify.Send(player, "success", `[Admin] {result}`)
	else
		warn(`AdminService: {commandName} failed for {player.Name}:`, result)
	end
end

local function enqueue(userId: number, commandName: string, data: any): (boolean, string?)
	local ok, err = pcall(function()
		pendingStore:UpdateAsync(PENDING_PREFIX .. userId, function(current)
			local list = current or {}
			table.insert(list, { Command = commandName, Data = data })
			return list
		end)
	end)
	if not ok then
		warn("AdminService: failed to queue command:", err)
		return false, "Couldn't reach the datastore - command not queued."
	end
	return true
end

-- UpdateAsync hands back the entries and clears them in one atomic write, so
-- if this runs concurrently anywhere else only one caller ever sees a given
-- entry. Returning {} rather than nil because a nil return aborts the update
-- instead of deleting the key. The profile is waited for first: taking the
-- entries and then losing the player before their data loaded would drop
-- them for good.
local function drainQueue(player: Player)
	DataManager.YieldUntilLoadedOrReleased(player)
	if not player:IsDescendantOf(Players) then
		return
	end

	local pending
	local ok, err = pcall(function()
		pendingStore:UpdateAsync(PENDING_PREFIX .. player.UserId, function(current)
			pending = current
			return {}
		end)
	end)
	if not ok then
		warn(`AdminService: failed to drain queue for {player.Name}:`, err)
		return
	end
	if not pending or #pending == 0 then
		return
	end

	for _, entry in pending do
		applyPlayerCommand(player, entry.Command, entry.Data)
	end
end

------------------------------------------------------------------
-- Broadcast
------------------------------------------------------------------

-- Runs identically on every server that processes this action: the
-- originating one immediately, and every other live server through the
-- MessagingService subscription in Start.
local function handleAction(action: string, data: { [string]: any })
	if action == DRAIN_QUEUE then
		local player = Players:GetPlayerByUserId(data.UserId)
		if player then
			task.spawn(drainQueue, player)
		end
		return
	end

	local command = AdminBroadcastCommands.Commands[action]
	if not command then
		warn(`AdminService: unknown broadcast action "{tostring(action)}"`)
		return
	end
	local ok, err = pcall(command.Apply, data)
	if not ok then
		warn(`AdminService: {action} failed:`, err)
	end
end

local function broadcast(action: string, data: { [string]: any })
	local ok, err = pcall(function()
		MessagingService:PublishAsync(TOPIC, {
			Action = action,
			Data = data,
			JobId = game.JobId,
		})
	end)
	if not ok then
		warn("AdminService: failed to publish to MessagingService:", err)
	end
end

------------------------------------------------------------------
-- Routing
------------------------------------------------------------------

local function runBroadcastCommand(player: Player, commandName: string, args): (boolean, string?)
	local command = AdminBroadcastCommands.Commands[commandName]
	local data, err = command.Parse(args, player)
	if not data then
		return false, err
	end
	-- Reply is read before applying: Kick or Shutdown may remove the target.
	local reply = if command.Reply then command.Reply(data) else "Done - applied on every server."
	handleAction(commandName, data)
	broadcast(commandName, data)
	return true, reply
end

local function runQueuedCommand(commandName: string, args): (boolean, string?)
	local userId = tonumber(args.UserId)
	if not userId then
		return false, "Set a target player first."
	end

	local data, err = AdminPlayerCommands.Commands[commandName].Parse(args)
	if not data then
		return false, err
	end

	-- Queue first, then nudge: the datastore is the source of truth, so the
	-- target being in this very server still goes through the queue rather
	-- than taking a shortcut that could double-apply alongside a drain.
	local queued, queueErr = enqueue(userId, commandName, data)
	if not queued then
		return false, queueErr
	end

	handleAction(DRAIN_QUEUE, { UserId = userId })
	broadcast(DRAIN_QUEUE, { UserId = userId })

	local target = Players:GetPlayerByUserId(userId)
	return true, if target then "Done." else "Queued - applies when they're online."
end

-- The panel sends a row's Name as the command, and onRunCommand picks the
-- first table holding it, so a name in two tables would silently run the
-- wrong one (a Player-tab row hitting a Me-tab command).
local function assertUniqueCommandNames()
	local owners: { [string]: string } = {}
	for tableName, commands in {
		AdminBroadcastCommands = AdminBroadcastCommands.Commands,
		AdminSelfCommands = AdminSelfCommands.Commands,
		AdminPlayerCommands = AdminPlayerCommands.Commands,
	} do
		for commandName in commands do
			assert(not owners[commandName], `Admin command "{commandName}" is in both {owners[commandName]} and {tableName}`)
			owners[commandName] = tableName
		end
	end
end

local function onRunCommand(player: Player, commandName: any, args: any): (boolean, string?)
	if not isAdmin(player) then
		warn(`AdminService: {player.Name} ({player.UserId}) tried to run "{tostring(commandName)}" but isn't whitelisted`)
		return false, "You aren't an admin."
	end
	if typeof(commandName) ~= "string" or typeof(args) ~= "table" then
		return false, "Malformed command."
	end

	if AdminBroadcastCommands.Commands[commandName] then
		return runBroadcastCommand(player, commandName, args)
	end
	local selfCommand = AdminSelfCommands.Commands[commandName]
	if selfCommand then
		return selfCommand(player, args)
	end
	if AdminPlayerCommands.Commands[commandName] then
		return runQueuedCommand(commandName, args)
	end
	return false, "Unknown command."
end

local function onGetInfo(player: Player, commandName: any, args: any)
	if not isAdmin(player) then
		return nil, "You aren't an admin."
	end
	local command = typeof(commandName) == "string" and AdminInfoCommands.Commands[commandName]
	if not command or typeof(args) ~= "table" then
		return nil, "Unknown command."
	end
	return command(player, args)
end

------------------------------------------------------------------
-- Remotes
------------------------------------------------------------------

local function onResolveTarget(player: Player, name: any)
	if not isAdmin(player) or typeof(name) ~= "string" or name == "" then
		return { State = "NotFound" }
	end

	local ok, userId = pcall(Players.GetUserIdFromNameAsync, Players, name)
	if not ok or not userId then
		return { State = "NotFound" }
	end

	-- Roblox exposes no cross-server presence lookup, and the queue makes
	-- "in another server" and "offline" behave identically anyway (queue,
	-- nudge, delivered by whoever holds them) - so they're reported as one
	-- honest state rather than a guess.
	local target = Players:GetPlayerByUserId(userId)
	return {
		UserId = userId,
		Name = target and target.Name or name,
		State = target and "ThisServer" or "Queued",
	}
end

function AdminService.Start(Services)
	DataManager = Services.Manager
	assertUniqueCommandNames()

	Net:Handle(RemoteConfig.Admin.GetStatus.Name, isAdmin)
	Net:Handle(RemoteConfig.Admin.ResolveTarget.Name, onResolveTarget)
	Net:Handle(RemoteConfig.Admin.GetInfo.Name, onGetInfo)

	-- Toast every outcome to the admin from here, so the panel itself needs no
	-- notification code. A nil message (a quiet background call) shows nothing.
	-- The target separately gets their own "[Admin] ..." toast from
	-- applyPlayerCommand.
	Net:Handle(RemoteConfig.Admin.RunCommand.Name, function(player: Player, commandName: any, args: any)
		local ok, message = onRunCommand(player, commandName, args)
		if message then
			Notify.Send(player, ok and "success" or "error", message)
		end
		return ok, message
	end)

	local ok, err = pcall(function()
		MessagingService:SubscribeAsync(TOPIC, function(message)
			local data = message.Data
			if data and data.Action and data.JobId ~= game.JobId then
				handleAction(data.Action, data.Data)
			end
		end)
	end)
	if not ok then
		warn("AdminService: failed to subscribe to MessagingService:", err)
	end

	-- Anything queued while they were offline lands on join.
	Players.PlayerAdded:Connect(function(player)
		task.spawn(drainQueue, player)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(drainQueue, player)
	end
end

return AdminService
