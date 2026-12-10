--[[
	AdminSelfCommands

	Panel commands that run right away on the admin's own server and return
	(ok, message) for the admin's toast. A nil message means no toast, for
	quiet background calls like Spectate's stream focus.

	  Me tab    SetWalkSpeed, SetJump, SetInvisible, TeleportArea
	  Mod tab   GoTo, Bring, SpectateFocus (only for a target in this
	            server), Ban, Unban (universe-wide through Players:BanAsync,
	            so the target can be anywhere or offline)

	Speed and Jump are stored as the Player attributes AdminWalkSpeed and
	AdminJumpHeight, so they survive a respawn: this module re-applies them
	on CharacterAdded, and TreadmillService reads AdminWalkSpeed whenever it
	works out a player's walk speed.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

--//Configs
local AdminConfig = require(ReplicatedStorage.Shared.Configs.AdminConfig)

--//Admin
local AdminInvisibility = require(script.Parent.AdminInvisibility)
local AdminTeleportSpots = require(script.Parent.AdminTeleportSpots)
local AdminText = require(script.Parent.AdminText)

-- Injected in Start() from Services.
local PlayerTeleportService
local TreadmillService

export type Command = (admin: Player, args: { [string]: any }) -> (boolean, string?)

local AdminSelfCommands = {}

local Commands: { [string]: Command } = {}
AdminSelfCommands.Commands = Commands

------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------

local function GetHumanoid(player: Player): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

local function GetRoot(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- The target as a player in this server, or nil plus why not.
local function TargetHere(admin: Player, args): (Player?, string?)
	local userId = AdminConfig.ParseNumber(args.UserId)
	if not userId then
		return nil, "Set a target player first."
	end
	local target = Players:GetPlayerByUserId(userId)
	if not target then
		return nil, "They aren't in this server."
	end
	if target == admin then
		return nil, "That's you!"
	end
	if not target.Character then
		return nil, "They haven't spawned yet."
	end
	return target
end

-- A blank box gives nil (back to normal); otherwise a number clamped to 0..max.
local function ParseOptionalNumber(raw: unknown, max: number, label: string): (boolean, number?, string?)
	if AdminText.Trim(raw) == "" then
		return true, nil
	end
	local value = AdminConfig.ParseNumber(raw)
	if not value then
		return false, nil, `Enter a {label} (or leave it blank to reset).`
	end
	return true, math.clamp(value, 0, max)
end

-- Walk speed goes through TreadmillService, which owns it (Speed stat, carried
-- eggs, a treadmill lock) and reads AdminWalkSpeed first.
local function ApplyMovement(player: Player)
	local humanoid = GetHumanoid(player)
	if not humanoid then
		return
	end
	TreadmillService.ApplySpeed(player)
	humanoid.JumpHeight = player:GetAttribute("AdminJumpHeight") or StarterPlayer.CharacterJumpHeight
end

-- PlayerTeleportService streams the destination in before the move.
local function StreamThenTeleport(player: Player, destination: CFrame): (boolean, string?)
	if not PlayerTeleportService.TeleportToCFrame(player, destination) then
		return false, `{player.Name} hasn't spawned yet.`
	end
	return true
end

------------------------------------------------------------------
-- Me tab
------------------------------------------------------------------

Commands.SetWalkSpeed = function(admin, args)
	local ok, speed, err = ParseOptionalNumber(args.A, AdminConfig.MAX_WALK_SPEED, "speed")
	if not ok then
		return false, err
	end
	admin:SetAttribute("AdminWalkSpeed", speed)
	ApplyMovement(admin)
	return true, if speed then `Speed set to {speed}.` else "Speed back to normal."
end

Commands.SetJump = function(admin, args)
	local ok, height, err = ParseOptionalNumber(args.A, AdminConfig.MAX_JUMP_HEIGHT, "jump height")
	if not ok then
		return false, err
	end
	admin:SetAttribute("AdminJumpHeight", height)
	ApplyMovement(admin)
	return true, if height then `Jump set to {height}.` else "Jump back to normal."
end

-- A is true / false from the client's toggle.
Commands.SetInvisible = function(admin, args)
	if typeof(args.A) ~= "boolean" then
		return false, "Malformed command."
	end
	if not AdminInvisibility.Set(admin, args.A) then
		return false, "You haven't spawned yet."
	end
	return true, if args.A then "You're invisible." else "You're visible again."
end

Commands.TeleportArea = function(admin, args)
	local id = args.A
	if not AdminTeleportSpots.IsValid(id) then
		return false, "Pick a place first."
	end
	if id == AdminTeleportSpots.BASE then
		if not PlayerTeleportService.TeleportToBase(admin) then
			return false, "You haven't spawned yet."
		end
		return true
	end
	local destination = AdminTeleportSpots.Resolve(id)
	if not destination then
		return false, `Couldn't find {id} on the map.`
	end
	return StreamThenTeleport(admin, destination)
end

------------------------------------------------------------------
-- Mod tab
------------------------------------------------------------------

Commands.GoTo = function(admin, args)
	local target, err = TargetHere(admin, args)
	if not target then
		return false, err
	end
	local behind = (target.Character :: Model):GetPivot() * CFrame.new(0, 0, AdminConfig.MEET_DISTANCE)
	return StreamThenTeleport(admin, behind)
end

Commands.Bring = function(admin, args)
	local target, err = TargetHere(admin, args)
	if not target then
		return false, err
	end
	local character = admin.Character
	if not character then
		return false, "You haven't spawned yet."
	end
	local inFront = character:GetPivot() * CFrame.new(0, 0, -AdminConfig.MEET_DISTANCE) * CFrame.Angles(0, math.pi, 0)
	local ok, moveErr = StreamThenTeleport(target, inFront)
	return ok, if ok then `Brought {target.Name}.` else moveErr
end

-- Streams the spectated player's surroundings to the admin (StreamingEnabled
-- only streams around the admin's own character otherwise). A = the target's
-- UserId, or nil to go back to normal.
Commands.SpectateFocus = function(admin, args)
	if args.A == nil then
		admin.ReplicationFocus = nil
		return true, nil
	end
	local target = Players:GetPlayerByUserId(AdminConfig.ParseNumber(args.A) or 0)
	local root = target and GetRoot(target)
	if not root then
		return false, "They aren't in this server."
	end
	admin.ReplicationFocus = root
	return true, nil
end

-- A = days (blank = permanent), B = the reason shown to them.
Commands.Ban = function(admin, args)
	local userId = AdminConfig.ParseNumber(args.UserId)
	if not userId then
		return false, "Set a target player first."
	end
	if userId == admin.UserId then
		return false, "You can't ban yourself."
	end

	local duration = -1
	if AdminText.Trim(args.A) ~= "" then
		local days = AdminConfig.ParseNumber(args.A)
		if not days or days <= 0 then
			return false, "Enter the days (or leave it blank for permanent)."
		end
		duration = math.floor(math.min(days, AdminConfig.MAX_BAN_DAYS) * 86400)
	end

	local reason, err = AdminText.Filter(args.B, admin, AdminConfig.MAX_REASON_LENGTH)
	if not reason then
		return false, err
	end
	reason = if reason == "" then AdminConfig.DEFAULT_BAN_REASON else reason

	local ok, banErr = pcall(Players.BanAsync, Players, {
		UserIds = { userId },
		ApplyToUniverse = true,
		Duration = duration,
		DisplayReason = reason,
		PrivateReason = `Banned from the admin panel by {admin.Name} ({admin.UserId})`,
		ExcludeAltAccounts = false,
	})
	if not ok then
		warn("AdminSelfCommands: BanAsync failed:", banErr)
		return false, "Ban failed - bans only work in a live game."
	end
	return true, if duration < 0 then "Banned permanently." else `Banned for {math.ceil(duration / 86400)} days.`
end

Commands.Unban = function(admin, args)
	local userId = AdminConfig.ParseNumber(args.UserId)
	if not userId then
		return false, "Set a target player first."
	end
	local ok, err = pcall(Players.UnbanAsync, Players, {
		UserIds = { userId },
		ApplyToUniverse = true,
	})
	if not ok then
		warn("AdminSelfCommands: UnbanAsync failed:", err)
		return false, "Unban failed - bans only work in a live game."
	end
	return true, "Unbanned."
end

------------------------------------------------------------------
-- Start
------------------------------------------------------------------

local function WatchCharacter(player: Player)
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("Humanoid", 10)
		if player:GetAttribute("AdminWalkSpeed") or player:GetAttribute("AdminJumpHeight") then
			ApplyMovement(player)
		end
	end)
end

function AdminSelfCommands.Start(Services: { [string]: any })
	PlayerTeleportService = Services.PlayerTeleportService
	TreadmillService = Services.TreadmillService

	Players.PlayerAdded:Connect(WatchCharacter)
	for _, player in Players:GetPlayers() do
		WatchCharacter(player)
	end
end

return AdminSelfCommands
