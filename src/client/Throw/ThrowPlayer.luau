--!strict
--[[
	ThrowPlayer

	The local character during a throw: held where it stands, facing the way it
	already was (the areas are straight overhead), with its controls off, then
	let go when the sequence ends. The egg comes back down on the spot it was
	thrown from, right by the player, so from the peak of the flight until the
	end the character is hidden on the thrower's own screen (Hide/Show), out of
	the way of the egg, its size climb and the animal. Ported from Throw Food,
	where it's stood on a pad instead.
]]

--//Services
local Players = game:GetService("Players")

--//Modules
local ThrowWorld = require(script.Parent.ThrowWorld)

local localPlayer = Players.LocalPlayer

local ThrowPlayer = {}

-- What Hide changed, and each one's own transparency to put back.
local hidden: { [Instance]: number } = {}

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

-- Holds the character on the ground under it, upright, empty-handed,
-- controls off and root anchored - disabled controls alone don't hold it still.
-- Returns where its feet are and the way it faces.
function ThrowPlayer.Lock(character: Model, humanoid: Humanoid, root: BasePart): (Vector3, Vector3)
	SetControlsEnabled(false)
	humanoid:UnequipTools()

	local rootHeight = humanoid.HipHeight + root.Size.Y / 2
	-- Started mid-jump, it comes down first rather than hanging there.
	local hit = ThrowWorld.GroundHit(root.Position)
	local feet = if hit then hit.Position else root.Position - Vector3.yAxis * rootHeight
	local forward = ThrowWorld.Facing(root.CFrame.LookVector)
	local standing = feet + Vector3.yAxis * rootHeight

	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	character:PivotTo(CFrame.lookAt(standing, standing + forward))
	root.Anchored = true
	return feet, forward
end

-- Hides the local character on this screen only: a client's change to its own
-- character's transparency doesn't replicate, so others still see it.
function ThrowPlayer.Hide()
	local character = localPlayer.Character
	if not character then
		return
	end
	for _, descendant in character:GetDescendants() do
		if (descendant:IsA("BasePart") or descendant:IsA("Decal")) and hidden[descendant] == nil then
			hidden[descendant] = descendant.Transparency
			descendant.Transparency = 1
		end
	end
end

-- Undoes Hide on whatever of it is still there.
function ThrowPlayer.Show()
	for instance, transparency in hidden do
		if instance.Parent then
			(instance :: any).Transparency = transparency
		end
	end
	table.clear(hidden)
end

function ThrowPlayer.Unlock(root: BasePart?)
	if root then
		root.Anchored = false
	end
	SetControlsEnabled(true)
end

return ThrowPlayer
