--!strict
--[[
	ThrowPlayer

	The local character during a throw: held where it stands, turned to the stack
	of areas, with its controls off, then let go when the sequence ends. Ported
	from Throw Food, where it's stood on a pad instead.
]]

--//Services
local Players = game:GetService("Players")

--//Modules
local ThrowWorld = require(script.Parent.ThrowWorld)

local localPlayer = Players.LocalPlayer

local ThrowPlayer = {}

-- The local character's parts, or nil while it's missing or dead.
function ThrowPlayer.GetRig(): (Model?, Humanoid?, BasePart?)
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not (character and humanoid and root) or humanoid.Health <= 0 then
		return nil
	end
	return character, humanoid, root
end

local function SetControlsEnabled(enabled: boolean)
	local playerScripts = localPlayer:FindFirstChild("PlayerScripts")
	local playerModule = playerScripts and playerScripts:FindFirstChild("PlayerModule")
	if not playerModule then
		return
	end
	pcall(function()
		local controls = (require :: any)(playerModule):GetControls()
		if enabled then
			controls:Enable()
		else
			controls:Disable()
		end
	end)
end

-- Holds the character on the ground under it, facing the stack, empty-handed,
-- controls off and root anchored - disabled controls alone don't hold it still.
-- Returns where its feet are and the way it faces.
function ThrowPlayer.Lock(character: Model, humanoid: Humanoid, root: BasePart): (Vector3, Vector3)
	SetControlsEnabled(false)
	humanoid:UnequipTools()

	local rootHeight = humanoid.HipHeight + root.Size.Y / 2
	-- Started mid-jump, it comes down first rather than hanging there.
	local hit = ThrowWorld.GroundHit(root.Position)
	local feet = if hit then hit.Position else root.Position - Vector3.yAxis * rootHeight
	local forward = ThrowWorld.TowardColumn(feet, root.CFrame.LookVector)
	local standing = feet + Vector3.yAxis * rootHeight

	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	character:PivotTo(CFrame.lookAt(standing, standing + forward))
	root.Anchored = true
	return feet, forward
end

function ThrowPlayer.Unlock(root: BasePart?)
	if root then
		root.Anchored = false
	end
	SetControlsEnabled(true)
end

return ThrowPlayer
