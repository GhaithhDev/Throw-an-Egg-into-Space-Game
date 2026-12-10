--[[
	AdminFreecam

	The Me tab's Freecam toggle: the camera leaves the character and flies
	on its own, for looking around or filming. WASD moves, E / Q go up and
	down, FREECAM_FAST_KEY speeds it up, and holding right mouse turns it.
	The character stands still meanwhile: the movement keys are sunk above
	the default controls, so they only move the camera.

	StreamingEnabled only streams around the character, so every
	FREECAM_STREAM_INTERVAL seconds it asks for the area around the camera
	(RequestStreamAroundAsync). Numbers are in AdminConfig.
]]

--//Services
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

--//Configs
local AdminConfig = require(ReplicatedStorage.Shared.Configs.AdminConfig)

--//Packages
local InputUtils = require(ReplicatedStorage.Shared.Packages.InputUtils)
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

local AdminFreecam = {}

local SINK_ACTION = "AdminFreecamSink"
local SUNK_KEYS = { Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D, Enum.KeyCode.Q, Enum.KeyCode.E, Enum.KeyCode.Space }
-- Pitch stops just short of straight up or down, where yaw would flip.
local MAX_PITCH = math.rad(89)

local localPlayer = Players.LocalPlayer

local trove: any = nil

local function SinkMovement(cleanup: any)
	ContextActionService:BindActionAtPriority(SINK_ACTION, function()
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, table.unpack(SUNK_KEYS))
	cleanup:Add(function()
		ContextActionService:UnbindAction(SINK_ACTION)
	end)
end

-- Keeps what the camera looks at streamed in, one request at a time.
local function KeepStreaming(cleanup: any, camera: Camera)
	local streaming = false
	local lastAt = 0
	cleanup:Connect(RunService.Heartbeat, function()
		local now = os.clock()
		if streaming or now - lastAt < AdminConfig.FREECAM_STREAM_INTERVAL then
			return
		end
		lastAt = now
		streaming = true
		task.spawn(function()
			pcall(localPlayer.RequestStreamAroundAsync, localPlayer, camera.CFrame.Position)
			streaming = false
		end)
	end)
end

function AdminFreecam.IsOn(): boolean
	return trove ~= nil
end

function AdminFreecam.Enable(): boolean
	if trove then
		return true
	end
	local camera = Workspace.CurrentCamera
	local position = camera.CFrame.Position
	local pitch, yaw = camera.CFrame:ToOrientation()

	trove = Trove.new()
	camera.CameraType = Enum.CameraType.Scriptable
	trove:Add(function()
		camera.CameraType = Enum.CameraType.Custom
		local character = localPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			camera.CameraSubject = humanoid
		end
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end)
	SinkMovement(trove)
	KeepStreaming(trove, camera)

	trove:BindToRenderStep("AdminFreecam", Enum.RenderPriority.Camera.Value + 1, function(dt: number)
		local looking = UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
		UserInputService.MouseBehavior = if looking then Enum.MouseBehavior.LockCurrentPosition else Enum.MouseBehavior.Default
		if looking then
			local delta = UserInputService:GetMouseDelta()
			local sensitivity = math.rad(AdminConfig.FREECAM_LOOK_SENSITIVITY)
			yaw -= delta.X * sensitivity
			pitch = math.clamp(pitch - delta.Y * sensitivity, -MAX_PITCH, MAX_PITCH)
		end

		local rotation = CFrame.fromOrientation(pitch, yaw, 0)
		local move = rotation.LookVector * InputUtils.KeyAxis(Enum.KeyCode.W, Enum.KeyCode.S)
			+ rotation.RightVector * InputUtils.KeyAxis(Enum.KeyCode.D, Enum.KeyCode.A)
			+ Vector3.yAxis * InputUtils.KeyAxis(Enum.KeyCode.E, Enum.KeyCode.Q)
		local speed = if UserInputService:IsKeyDown(AdminConfig.FREECAM_FAST_KEY) then AdminConfig.FREECAM_FAST_SPEED else AdminConfig.FREECAM_SPEED
		if move.Magnitude > 0 then
			position += move.Unit * speed * dt
		end
		camera.CFrame = CFrame.new(position) * rotation
	end)
	return true
end

function AdminFreecam.Disable()
	local current = trove
	trove = nil
	if current then
		current:Destroy()
	end
end

return AdminFreecam
