--[[
	AnimationIds

	Turns an AnimationsConfig key into the id to load. A published animation
	is its "rbxassetid://..." value. A value "kfs:<Folder>/<Name>" is an
	animation built in Studio but not published yet: the KeyframeSequence at
	ReplicatedStorage.Shared.Assets.KeyframeSequences.<Folder>.<Name> is
	registered with KeyframeSequenceProvider, which works in Studio playtests
	only, and only on the client that registered it (others don't see it). A
	live game warns once and gets nil: publish it and put its id in
	AnimationsConfig. Used by AnimationController. (From Kill Zombies.)
]]

--//Services
local KeyframeSequenceProvider = game:GetService("KeyframeSequenceProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AnimationsConfig = require(ReplicatedStorage.Shared.Configs.Animations.AnimationsConfig)

local UNPUBLISHED = "^kfs:(.+)/(.+)$"

local AnimationIds = {}

local registered: { [string]: string } = {}
local warned: { [string]: true } = {}

local function unpublishedId(name: string, folderName: string, sequenceName: string): string?
	local cached = registered[name]
	if cached then
		return cached
	end
	local root = ReplicatedStorage.Shared.Assets:FindFirstChild("KeyframeSequences")
	local folder = root and root:FindFirstChild(folderName)
	local sequence = folder and folder:FindFirstChild(sequenceName)
	local ok, id = false, nil
	if sequence and sequence:IsA("KeyframeSequence") then
		ok, id = pcall(KeyframeSequenceProvider.RegisterKeyframeSequence, KeyframeSequenceProvider, sequence)
	end
	if not ok then
		if not warned[name] then
			warned[name] = true
			if not sequence then
				warn(`AnimationIds: {name} names Shared.Assets.KeyframeSequences.{folderName}.{sequenceName}, which doesn't exist`)
			else
				warn(`AnimationIds: {name} isn't published, so it only plays in Studio; publish it and put its id in AnimationsConfig`)
			end
		end
		return nil
	end
	registered[name] = id
	return id
end

-- The id to load for AnimationsConfig key `name`, or nil (not configured, or
-- unpublished in a live game).
function AnimationIds.Resolve(name: string): string?
	local id = AnimationsConfig[name]
	if not id or id == "" then
		return nil
	end
	local folderName, sequenceName = string.match(id, UNPUBLISHED)
	if folderName then
		return unpublishedId(name, folderName, sequenceName)
	end
	return id
end

-- Whether `name` is configured as an unpublished "kfs:" animation.
function AnimationIds.IsUnpublished(name: string): boolean
	local id = AnimationsConfig[name]
	return typeof(id) == "string" and string.match(id, UNPUBLISHED) ~= nil
end

return AnimationIds
