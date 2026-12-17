--[[
	CameraRecenter

	Swings the camera round behind the local character, keeping its zoom - for
	after something turned the character to face what it should be looking at
	(the new-item popup's teleport to an upgrade sign). The default camera
	keeps its own yaw through a teleport, so without this the player lands
	facing the sign with the camera looking at their face.
]]

--//Services
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local CameraRecenter = {}

-- How high the camera sits, relative to how far back it is (0.7 = looking
-- down ~35 degrees). Steep enough that at the default zoom a waist-high sign a
-- few studs ahead shows over the character's head instead of behind it.
local HEIGHT_PER_DISTANCE = 0.7

local function GetRoot(): BasePart?
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

function CameraRecenter.BehindCharacter()
	local root = GetRoot()
	local camera = Workspace.CurrentCamera
	if not (root and camera) then
		return
	end
	local distance = (camera.CFrame.Position - camera.Focus.Position).Magnitude
	local back = -root.CFrame.LookVector * Vector3.new(1, 0, 1)
	if back.Magnitude < 1e-3 then
		return
	end
	local direction = (back.Unit + Vector3.yAxis * HEIGHT_PER_DISTANCE).Unit
	camera.CFrame = CFrame.lookAt(root.Position + direction * distance, root.Position)
end

return CameraRecenter
