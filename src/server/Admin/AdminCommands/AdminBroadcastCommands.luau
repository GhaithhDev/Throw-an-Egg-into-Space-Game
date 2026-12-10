--[[
	AdminBroadcastCommands

	Panel commands that run on every live server at once: AdminService runs
	Apply here immediately and publishes the same payload over
	MessagingService for every other server to Apply too.

	  Server tab   Announce, Speed Boost, Instant Night, Grow All Eggs,
	               Freeze Guards, Shutdown
	  Events tab   Spawn Event, End Event
	  Mod tab      Kick, Freeze, Unfreeze, Respawn, Kill - aimed at one player,
	               applied by whichever server holds them. Unlike the queued
	               Player-tab commands these are never saved for later: an
	               offline target just isn't affected.

	Parse runs once, on the admin's server: it validates the raw panel strings
	and filters any text (the filter needs the author present), so every
	other server just applies the result. Reply is the admin's toast.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AdminConfig = require(ReplicatedStorage.Shared.Configs.AdminConfig)
local EggGuardsConfig = require(ReplicatedStorage.Shared.Configs.EggGuardsConfig)
local EventsConfig = require(ReplicatedStorage.Shared.Configs.Events.EventsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Modules
local Notify = require(ReplicatedStorage.Shared.Modules.Notify)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Admin
local AdminSpeedBoost = require(script.Parent.AdminSpeedBoost)
local AdminText = require(script.Parent.AdminText)

-- Injected in Start() from Services.
local EggGuardsService
local EventsService
local GrowingEggsService
local NestResetService

export type Command = {
	Parse: (args: { [string]: any }, admin: Player) -> (any?, string?),
	Apply: (data: any) -> (),
	Reply: ((data: any) -> string)?,
}

local AdminBroadcastCommands = {}

local Commands: { [string]: Command } = {}
AdminBroadcastCommands.Commands = Commands

-- Set by Shutdown: anyone matchmaking into this server afterwards is turned
-- away with the same message instead of joining a server that's closing.
local shutdownMessage: string? = nil

------------------------------------------------------------------
-- Server tab
------------------------------------------------------------------

Commands.Announce = {
	Parse = function(args, admin)
		local text, err = AdminText.Filter(args.A, admin, AdminConfig.MAX_ANNOUNCEMENT_LENGTH)
		if not text then
			return nil, err
		end
		if text == "" then
			return nil, "Type a message first."
		end
		return { Name = admin.Name, UserId = admin.UserId, Text = text }
	end,
	Apply = function(data)
		Net:RemoteEvent(RemoteConfig.Admin.AdminAnnouncement.Name):FireAllClients(data.Name, data.UserId, data.Text)
	end,
}

Commands.SpeedBoost = {
	Parse = function(args)
		local multiplier = AdminConfig.ParseNumber(args.A)
		local minutes = AdminConfig.ParseNumber(args.B)
		if not multiplier or multiplier < 1 then
			return nil, "Enter a valid multiplier (1 or higher)."
		end
		if not minutes or minutes <= 0 then
			return nil, "Enter a valid duration in minutes."
		end
		return { Multiplier = multiplier, Duration = minutes * 60 }
	end,
	Apply = function(data)
		AdminSpeedBoost.Activate(data.Multiplier, data.Duration)
		Notify.All("success", `An admin activated a {data.Multiplier}x Speed boost!`)
	end,
}

local function noArgs(): (any?, string?)
	return {}
end

Commands.InstantNight = {
	Parse = noArgs,
	Apply = function()
		task.spawn(NestResetService.RunNightEvent)
	end,
}

Commands.GrowAllEggs = {
	Parse = noArgs,
	Apply = function()
		for _, player in Players:GetPlayers() do
			task.spawn(GrowingEggsService.GrowAllEggsNow, player)
		end
		Notify.All("info", "An admin grew everyone's eggs!")
	end,
}

-- Same effect as buying the FreezeGuards dev product, minus the Robux.
-- FreezeGuardsService's sync loop picks up the countdown.
Commands.FreezeGuards = {
	Parse = function()
		return { Duration = EggGuardsConfig.FREEZE_DURATION }
	end,
	Apply = function(data)
		EggGuardsService.FreezeAll(data.Duration)
		Notify.All("info", `An admin froze every guard for {data.Duration}s!`)
	end,
}

-- Kicks everyone on every server. For a real update, the Creator Dashboard's
-- "Restart servers" also moves players onto the new version.
Commands.Shutdown = {
	Parse = function(args, admin)
		local text, err = AdminText.Filter(args.A, admin, AdminConfig.MAX_REASON_LENGTH)
		if not text then
			return nil, err
		end
		return { Message = if text == "" then AdminConfig.DEFAULT_SHUTDOWN_MESSAGE else text }
	end,
	Apply = function(data)
		shutdownMessage = data.Message
		for _, player in Players:GetPlayers() do
			player:Kick(data.Message)
		end
	end,
	Reply = function()
		return "Shutting down every server."
	end,
}

------------------------------------------------------------------
-- Events tab
------------------------------------------------------------------

-- A is the event id from the Events picker; B is an optional duration in
-- minutes, falling back to the event's DefaultDuration when left blank.
Commands.SpawnEvent = {
	Parse = function(args)
		local eventConfig = typeof(args.A) == "string" and EventsConfig.Events[args.A]
		if not eventConfig then
			return nil, "Pick an event first."
		end

		local duration = eventConfig.DefaultDuration
		if args.B and args.B ~= "" then
			local minutes = AdminConfig.ParseNumber(args.B)
			if not minutes or minutes <= 0 then
				return nil, "Enter a valid duration in minutes (or leave it blank)."
			end
			duration = minutes * 60
		end
		return { Id = args.A, Duration = duration }
	end,
	Apply = function(data)
		task.spawn(EventsService.StartEvent, data.Id, data.Duration)
	end,
}

Commands.EndEvent = {
	Parse = function(args)
		if typeof(args.A) ~= "string" or not EventsConfig.Events[args.A] then
			return nil, "Pick an event first."
		end
		return { Id = args.A }
	end,
	Apply = function(data)
		EventsService.StopEvent(data.Id)
	end,
	Reply = function(data)
		return `Ended {EventsConfig.Events[data.Id].Name} on every server.`
	end,
}

------------------------------------------------------------------
-- Mod tab
------------------------------------------------------------------

local function targetReply(data): string
	return if Players:GetPlayerByUserId(data.UserId)
		then "Done."
		else "Sent to every server - applies if they're online."
end

local function parseTarget(args): (any?, string?)
	local userId = AdminConfig.ParseNumber(args.UserId)
	if not userId then
		return nil, "Set a target player first."
	end
	return { UserId = userId }
end

-- A Mod-tab command that does `action` to the target's live character, on
-- whichever server holds them.
local function characterCommand(action: (player: Player, humanoid: Humanoid, root: BasePart) -> ()): Command
	return {
		Parse = parseTarget,
		Apply = function(data)
			local player = Players:GetPlayerByUserId(data.UserId)
			local character = player and player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if player and humanoid and root and root:IsA("BasePart") then
				action(player, humanoid, root)
			end
		end,
		Reply = targetReply,
	}
end

Commands.Kick = {
	Parse = function(args, admin)
		local target, err = parseTarget(args)
		if not target then
			return nil, err
		end
		local reason, reasonErr = AdminText.Filter(args.A, admin, AdminConfig.MAX_REASON_LENGTH)
		if not reason then
			return nil, reasonErr
		end
		target.Reason = if reason == "" then AdminConfig.DEFAULT_KICK_REASON else reason
		return target
	end,
	Apply = function(data)
		local player = Players:GetPlayerByUserId(data.UserId)
		if player then
			player:Kick(data.Reason)
		end
	end,
	Reply = targetReply,
}

-- Anchoring the root on the server pins the character in place whoever
-- simulates it. A respawn brings a fresh, unanchored character.
Commands.Freeze = characterCommand(function(player, _humanoid, root)
	root.Anchored = true
	Notify.Send(player, "warn", "[Admin] You've been frozen.")
end)

Commands.Unfreeze = characterCommand(function(player, _humanoid, root)
	root.Anchored = false
	Notify.Send(player, "success", "[Admin] You can move again.")
end)

Commands.Respawn = characterCommand(function(player)
	player:LoadCharacter()
end)

Commands.Kill = characterCommand(function(_player, humanoid)
	humanoid.Health = 0
end)

function AdminBroadcastCommands.Start(Services: { [string]: any })
	EggGuardsService = Services.EggGuardsService
	EventsService = Services.EventsService
	GrowingEggsService = Services.GrowingEggsService
	NestResetService = Services.NestResetService

	Players.PlayerAdded:Connect(function(player)
		if shutdownMessage then
			player:Kick(shutdownMessage)
		end
	end)
end

return AdminBroadcastCommands
