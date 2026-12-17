--!strict
--[[
	CameraShakeController

	Camera shake using Shared.Packages.CameraShaker (Sleitnick's CameraShaker) and the
	presets in Shared.Packages.CameraShakePresets. Port of the mining system's CameraShake.

	The shake is added on top of the camera after Roblox's camera scripts run, and taken
	off again before they run next frame. Roblox's camera reads its own CFrame to work out
	where to look, so leaving the shake in would make the view slowly drift.

	Any controller can call CameraShakeController.Shake("PresetName").
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Packages
local CameraShaker = require(ReplicatedStorage.Shared.Packages.CameraShaker) :: any

local CameraShakeController = {}

--//Cache
local shaker: any = nil
local applied = CFrame.identity
local warned: { [string]: boolean } = {}

function CameraShakeController.Start()
	if shaker then
		return
	end
	shaker = CameraShaker.new(Enum.RenderPriority.Camera.Value + 1, function() end)

	RunService:BindToRenderStep("CameraShakeUndo", Enum.RenderPriority.Camera.Value - 1, function()
		local camera = workspace.CurrentCamera
		if applied ~= CFrame.identity and camera then
			camera.CFrame *= applied:Inverse()
		end
		applied = CFrame.identity
	end)

	RunService:BindToRenderStep("CameraShakeApply", Enum.RenderPriority.Camera.Value + 1, function(dt: number)
		local offset: CFrame = shaker:Update(dt)
		local camera = workspace.CurrentCamera
		if offset ~= CFrame.identity and camera then
			camera.CFrame *= offset
			applied = offset
		end
	end)
end

-- Play a preset by name, e.g. "PickaxeHit", its magnitude times `scale` if given. A name that
-- isn't in CameraShakePresets warns once and does nothing.
function CameraShakeController.Shake(presetName: string, scale: number?)
	if not shaker then
		CameraShakeController.Start()
	end
	local ok, preset = pcall(function()
		return CameraShaker.Presets[presetName]
	end)
	if ok and preset then
		if scale then
			preset.Magnitude *= scale
		end
		shaker:Shake(preset)
	elseif not warned[presetName] then
		warned[presetName] = true
		warn(`[CameraShake] There's no camera shake preset called "{presetName}" in Shared.Packages.CameraShakePresets.`)
	end
end

return CameraShakeController
