--[[
	AdminInvisibility

	The Me tab's Invisible toggle. Done on the server so every other player
	sees it: every part and decal of the admin's character goes fully
	transparent, its BillboardGuis (overhead name, stats), trails, beams and
	particles switch off, and the Humanoid's name tag is hidden. Anything
	added while it's on (an equipped pet, a new accessory) is hidden as it
	arrives. What each thing was before is remembered and put back when it's
	switched off.

	A respawn brings a visible character (the client turns the toggle off on
	respawn too), so the saved state just belongs to the old character.
]]

--//Services
local Players = game:GetService("Players")

local AdminInvisibility = {}

type Saved = {
	Character: Model,
	Transparency: { [Instance]: number },
	Enabled: { [Instance]: boolean },
	NameDisplay: Enum.HumanoidDisplayDistanceType?,
	Added: RBXScriptConnection,
}

local saved: { [Player]: Saved } = {}

local function HideOne(state: Saved, descendant: Instance)
	if descendant:IsA("BasePart") or descendant:IsA("Decal") then
		if state.Transparency[descendant] == nil then
			state.Transparency[descendant] = descendant.Transparency
		end
		descendant.Transparency = 1
	elseif descendant:IsA("BillboardGui") or descendant:IsA("Trail") or descendant:IsA("ParticleEmitter") or descendant:IsA("Beam") then
		if state.Enabled[descendant] == nil then
			state.Enabled[descendant] = descendant.Enabled
		end
		descendant.Enabled = false
	end
end

local function Hide(character: Model): Saved
	local state: Saved = {
		Character = character,
		Transparency = {},
		Enabled = {},
		Added = nil :: any,
	}
	for _, descendant in character:GetDescendants() do
		HideOne(state, descendant)
	end
	state.Added = character.DescendantAdded:Connect(function(descendant)
		HideOne(state, descendant)
	end)

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		state.NameDisplay = humanoid.DisplayDistanceType
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	return state
end

-- Puts back what's still on the character. Things that left it meanwhile (a
-- pet put away) get their own values back too, so they aren't stuck hidden.
local function Restore(state: Saved)
	state.Added:Disconnect()
	for instance, transparency in state.Transparency do
		(instance :: any).Transparency = transparency
	end
	for instance, enabled in state.Enabled do
		(instance :: any).Enabled = enabled
	end
	local humanoid = state.Character:FindFirstChildOfClass("Humanoid")
	if humanoid and state.NameDisplay then
		humanoid.DisplayDistanceType = state.NameDisplay
	end
end

function AdminInvisibility.Set(player: Player, invisible: boolean): boolean
	local character = player.Character
	if not character then
		return false
	end

	local current = saved[player]
	if current and current.Character ~= character then
		current.Added:Disconnect() -- belonged to a character that's gone
		saved[player] = nil
		current = nil
	end

	if invisible and not current then
		saved[player] = Hide(character)
	elseif not invisible and current then
		saved[player] = nil
		Restore(current)
	end
	return true
end

function AdminInvisibility.Start()
	Players.PlayerRemoving:Connect(function(player)
		local current = saved[player]
		saved[player] = nil
		if current then
			current.Added:Disconnect()
		end
	end)
end

return AdminInvisibility
