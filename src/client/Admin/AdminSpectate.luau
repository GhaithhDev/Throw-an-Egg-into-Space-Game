--[[
	AdminSpectate

	The Mod tab's Spectate: the admin's camera follows another player in
	this server, with a bar at the bottom to step to the previous or next
	player or exit. While watching, the server streams the watched player's
	surroundings to the admin (SpectateFocus sets ReplicationFocus), since
	StreamingEnabled otherwise only streams around the admin. It follows the
	watched player through a respawn. If they leave it moves on to the next
	player, or exits when nobody is left.

	Reads from StarterGui.AdminSpectateGui: Bar.Prev, Bar.Next, Bar.Exit
	(buttons) and Bar.PlayerName (TextLabel).
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

--//Configs
local AdminConfig = require(ReplicatedStorage.Shared.Configs.AdminConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)
local UIRef = require(script.Parent.Parent.UI.UIRef)

local AdminSpectate = {}

local localPlayer = Players.LocalPlayer

local gui: ScreenGui? = nil
-- respawned: follows the watched player's next character (their old one,
-- and with it the camera subject and stream focus, is gone on a respawn).
local session: { trove: any, target: Player, respawned: RBXScriptConnection? }? = nil
-- Bumped on every switch, so a slow character wait from an older switch
-- doesn't take the camera back.
local switchId = 0

local function SetFocus(target: Player?)
	task.spawn(function()
		Net:Invoke(RemoteConfig.Admin.RunCommand.Name, "SpectateFocus", { A = target and target.UserId })
	end)
end

local function OtherPlayers(): { Player }
	local list = {}
	for _, player in Players:GetPlayers() do
		if player ~= localPlayer then
			table.insert(list, player)
		end
	end
	return list
end

local function AwaitHumanoid(player: Player): Humanoid?
	local deadline = os.clock() + AdminConfig.SPECTATE_CHARACTER_WAIT
	repeat
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			return humanoid
		end
		task.wait(AdminConfig.SPECTATE_POLL_INTERVAL)
	until os.clock() > deadline
	return nil
end

local function SetBarName(text: string)
	local bar = gui and gui:FindFirstChild("Bar")
	local label = bar and bar:FindFirstChild("PlayerName")
	if label and label:IsA("TextLabel") then
		label.Text = text
	end
end

-- Points the camera at `target` once their character has streamed in.
local function Watch(target: Player)
	local current = session
	if not current then
		return
	end
	current.target = target
	if current.respawned then
		current.respawned:Disconnect()
	end
	current.respawned = target.CharacterAdded:Connect(function()
		if session == current and current.target == target then
			Watch(target)
		end
	end)
	switchId += 1
	local id = switchId
	SetBarName(target.DisplayName)
	SetFocus(target)

	task.spawn(function()
		local humanoid = AwaitHumanoid(target)
		if session ~= current or switchId ~= id then
			return -- stopped or switched while it streamed in
		end
		if humanoid then
			Workspace.CurrentCamera.CameraSubject = humanoid
		else
			SetBarName(`{target.DisplayName} (not loaded)`)
		end
	end)
end

local function Step(direction: number)
	local current = session
	if not current then
		return
	end
	local list = OtherPlayers()
	if #list == 0 then
		AdminSpectate.Stop()
		return
	end
	local index = table.find(list, current.target) or 0
	Watch(list[(index - 1 + direction) % #list + 1])
end

function AdminSpectate.IsOn(): boolean
	return session ~= nil
end

-- Starts watching `target`, or switches to them if already watching. (Not
-- named Start: the client loader calls every module's Start at boot.)
function AdminSpectate.Begin(target: Player): boolean
	if target == localPlayer or target.Parent ~= Players then
		return false
	end
	if session then
		Watch(target)
		return true
	end

	local trove = Trove.new()
	session = { trove = trove, target = target }
	if gui then
		gui.Enabled = true
	end
	trove:Connect(Players.PlayerRemoving, function(player)
		if session and player == session.target then
			Step(1)
		end
	end)
	Watch(target)
	return true
end

function AdminSpectate.Stop()
	local current = session
	session = nil
	if not current then
		return
	end
	current.trove:Destroy()
	if current.respawned then
		current.respawned:Disconnect()
	end
	if gui then
		gui.Enabled = false
	end
	SetFocus(nil)

	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		Workspace.CurrentCamera.CameraSubject = humanoid
	end
end

local function BindButton(name: string, onPress: () -> ())
	UIRef.OnReady({ "AdminSpectateGui", "Bar", name }, function(button)
		(button :: GuiButton).Activated:Connect(onPress)
	end)
end

function AdminSpectate.Init()
	UIRef.OnReady({ "AdminSpectateGui" }, function(resolved)
		gui = resolved :: ScreenGui
		gui.Enabled = session ~= nil
	end)
	BindButton("Prev", function()
		Step(-1)
	end)
	BindButton("Next", function()
		Step(1)
	end)
	BindButton("Exit", AdminSpectate.Stop)
end

return AdminSpectate
