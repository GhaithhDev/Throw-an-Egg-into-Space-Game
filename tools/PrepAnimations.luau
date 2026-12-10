--[[
	PrepAnimations: fills ServerStorage.ServerAssets.AnimationsToReupload
	with an editable KeyframeSequence of every AnimationsConfig entry that
	doesn't have one yet, so template buyers can republish the animations
	under their own group (see docs/StealAnEggSetupGuide.html).

	Pet and guard clips (<Animal>Walk/Run/Sleep/Wakeup, where <Animal> is in
	AnimalsConfig.Pets) go to AnimationsToReupload.Animations, player clips to
	AnimationsToReupload.Others. Roblox-owned ids play in any game, so they're
	skipped. Entries already in either folder are left alone, so re-running
	only adds what's missing.

	HOW TO USE
	1. In Studio, in Edit mode, open the Command Bar (View > Command Bar).
	2. Paste this whole script and press Enter. It prints what it added,
	   skipped and failed to load.
	3. Save the place.

	Reads AnimationsConfig and AnimalsConfig from ReplicatedStorage.Shared.Configs.
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local KeyframeSequenceProvider = game:GetService("KeyframeSequenceProvider")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local AnimationsConfig = require(ReplicatedStorage.Shared.Configs.Animations.AnimationsConfig)

local ANIMAL_CLIP_SUFFIXES = { "Walk", "Run", "Sleep", "Wakeup" }
-- Roblox's own account: its animations play in every game.
local ROBLOX_USER_ID = 1

local reuploadFolder = game:GetService("ServerStorage").ServerAssets.AnimationsToReupload
local animationsFolder = reuploadFolder.Animations
local othersFolder = reuploadFolder.Others

local function isAnimalClip(animationName: string): boolean
	for _, suffix in ANIMAL_CLIP_SUFFIXES do
		local animal = string.match(animationName, "^(.+)" .. suffix .. "$")
		if animal and AnimalsConfig.Pets[animal] then
			return true
		end
	end
	return false
end

local function isRobloxOwned(animationId: string): boolean
	local assetId = tonumber(string.match(animationId, "%d+$"))
	if not assetId then
		return false
	end
	local ok, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, assetId, Enum.InfoType.Asset)
	return ok and info.Creator.CreatorType == "User" and info.Creator.CreatorTargetId == ROBLOX_USER_ID
end

local recording = ChangeHistoryService:TryBeginRecording("PrepAnimations")
local added, skipped, failed = {}, {}, {}

for animationName, animationId in AnimationsConfig do
	if animationsFolder:FindFirstChild(animationName) or othersFolder:FindFirstChild(animationName) then
		continue
	end
	if isRobloxOwned(animationId) then
		table.insert(skipped, animationName)
		continue
	end

	local ok, result = pcall(KeyframeSequenceProvider.GetKeyframeSequenceAsync, KeyframeSequenceProvider, animationId)
	if not ok then
		table.insert(failed, `{animationName} ({result})`)
		continue
	end
	local sequence = result :: KeyframeSequence
	sequence.Name = animationName
	sequence.Parent = if isAnimalClip(animationName) then animationsFolder else othersFolder
	table.insert(added, `{sequence.Parent.Name}/{animationName}`)
end

if recording then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end

print(`[PrepAnimations] added {#added}: {table.concat(added, ", ")}`)
print(`[PrepAnimations] skipped Roblox-owned: {table.concat(skipped, ", ")}`)
if #failed > 0 then
	warn(`[PrepAnimations] failed: {table.concat(failed, ", ")}`)
end
