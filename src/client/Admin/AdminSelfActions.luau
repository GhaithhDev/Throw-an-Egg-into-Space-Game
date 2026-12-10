--[[
	AdminSelfActions

	Runs the admin panel rows marked Kind = "Local": the toggles that change
	the admin's own view or character (Fly, Noclip, Freecam, Invisible) and
	Spectate. AdminController calls Run when such a row is pressed and
	listens to OnChanged to show ON / OFF on the row's button.

	Freecam and Spectate both drive the camera, so starting one stops the
	other. A respawn switches everything off: the new character has no
	flight rig, no noclip and is visible again.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Admin
local AdminFly = require(script.Parent.AdminFly)
local AdminFreecam = require(script.Parent.AdminFreecam)
local AdminNoclip = require(script.Parent.AdminNoclip)
local AdminSpectate = require(script.Parent.AdminSpectate)

local AdminSelfActions = {}

export type Target = { UserId: number, Name: string }

local localPlayer = Players.LocalPlayer

local invisible = false
local listeners: { (name: string, on: boolean) -> () } = {}

local function Changed(name: string, on: boolean)
	for _, listener in listeners do
		task.spawn(listener, name, on)
	end
end

local function SetInvisible(on: boolean): (boolean, string?)
	local ok, message = Net:Invoke(RemoteConfig.Admin.RunCommand.Name, "SetInvisible", { A = on })
	if ok then
		invisible = on
	end
	return ok == true, message
end

local NOT_ALIVE = "You need to be alive for that."

-- A client toggle's Enable, with the reason it can fail.
local function NeedsCharacter(enable: () -> boolean): () -> (boolean, string?)
	return function()
		if enable() then
			return true
		end
		return false, NOT_ALIVE
	end
end

-- name -> { IsOn, Enable, Disable } for each plain toggle. Enable returns
-- false plus a reason to show, or no reason when the server already toasted it.
local TOGGLES = {
	Fly = { IsOn = AdminFly.IsOn, Enable = NeedsCharacter(AdminFly.Enable), Disable = AdminFly.Disable },
	Noclip = { IsOn = AdminNoclip.IsOn, Enable = NeedsCharacter(AdminNoclip.Enable), Disable = AdminNoclip.Disable },
	Freecam = {
		IsOn = AdminFreecam.IsOn,
		Enable = NeedsCharacter(function()
			AdminSpectate.Stop()
			return AdminFreecam.Enable()
		end),
		Disable = AdminFreecam.Disable,
	},
	Invisible = {
		IsOn = function()
			return invisible
		end,
		Enable = function(): (boolean, string?)
			return (SetInvisible(true)), nil
		end,
		Disable = function()
			SetInvisible(false)
		end,
	},
}

function AdminSelfActions.IsOn(name: string): boolean
	local toggle = TOGGLES[name]
	return toggle ~= nil and toggle.IsOn()
end

function AdminSelfActions.OnChanged(listener: (name: string, on: boolean) -> ())
	table.insert(listeners, listener)
end

-- Flips a toggle, or starts spectating `target`. Returns false plus a reason
-- for the admin when it couldn't.
function AdminSelfActions.Run(name: string, target: Target?): (boolean, string?)
	if name == "Spectate" then
		local player = target and Players:GetPlayerByUserId(target.UserId)
		if not player or player == localPlayer then
			return false, "Pick someone else in this server to spectate."
		end
		AdminFreecam.Disable()
		Changed("Freecam", false)
		return AdminSpectate.Begin(player), nil
	end

	local toggle = TOGGLES[name]
	if not toggle then
		return false, "Unknown action."
	end
	if toggle.IsOn() then
		toggle.Disable()
	else
		local ok, reason = toggle.Enable()
		if not ok then
			return false, reason
		end
	end
	Changed(name, toggle.IsOn())
	return true
end

local function TurnEverythingOff()
	AdminSpectate.Stop()
	for name, toggle in TOGGLES do
		if name == "Invisible" then
			invisible = false -- the server's hidden state belonged to the old character
		elseif toggle.IsOn() then
			toggle.Disable()
		end
		Changed(name, false)
	end
end

function AdminSelfActions.Init()
	localPlayer.CharacterAdded:Connect(TurnEverythingOff)
end

return AdminSelfActions
