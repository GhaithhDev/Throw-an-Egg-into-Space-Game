--[[
	Answers "what is this player holding?" for gameplay validation.

	Equipping a Tool parents it to the character, so the held Tool is simply the
	Tool under the rig. This exists so the call sites (place animal, gift)
	don't each repeat the Player-vs-rig argument handling.
]]

--//Services
local Players = game:GetService("Players")

local EquipService = {}

-- Accepts either the Player or their character rig, since callers on the
-- gameplay side (place-animal validation) only ever hold the rig.
local function ResolvePlayer(from: Player | Model): Player?
	if typeof(from) == "Instance" then
		if from:IsA("Player") then
			return from
		end
		if from:IsA("Model") then
			return Players:GetPlayerFromCharacter(from)
		end
	end
	return nil
end

-- The Tool parented to the rig is the one being held; Humanoid:EquipTool keeps
-- it to one at a time.
function EquipService.GetEquippedTool(from: Player | Model): Tool?
	local player = ResolvePlayer(from)
	local character = player and player.Character
	if not character then
		return nil
	end

	return character:FindFirstChildWhichIsA("Tool")
end

return EquipService
