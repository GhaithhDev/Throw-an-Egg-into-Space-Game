--[[
	StampRainbowEggs (Edit-mode tool, run through the Studio MCP or the command
	bar; not synced by Rojo)

	Marks every model in ServerStorage.ServerAssets.Eggs.Rainbow so
	RainbowController cycles its colours in game: tags the model
	Tags.RainbowEgg, and gives each coloured part its current brightness
	(MutationsConfig.RAINBOW_VALUE_ATTRIBUTE), hue (RAINBOW_HUE_ATTRIBUTE) and
	saturation (RAINBOW_SATURATION_ATTRIBUTE), so the painted pattern keeps
	its look and turns round the colour wheel. Near-grey and invisible parts
	are left alone, like an animal's eyes. Rerun after repainting or adding a
	Rainbow egg; it overwrites its own stamps. Undoable through
	ChangeHistoryService.
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local VALUE_ATTRIBUTE = "RainbowValue" -- MutationsConfig.RAINBOW_VALUE_ATTRIBUTE
local HUE_ATTRIBUTE = "RainbowHue" -- MutationsConfig.RAINBOW_HUE_ATTRIBUTE
local SATURATION_ATTRIBUTE = "RainbowSaturation" -- MutationsConfig.RAINBOW_SATURATION_ATTRIBUTE
local TAG = "RainbowEgg" -- Tags.RainbowEgg
-- Parts less colourful than this (HSV saturation, 0-1) are grey or white
-- details and keep their colour.
local MIN_SATURATION = 0.2

local recording = ChangeHistoryService:TryBeginRecording("StampRainbowEggs")
local models, parts = 0, 0
for _, egg in game:GetService("ServerStorage").ServerAssets.Eggs.Rainbow:GetChildren() do
	if not egg:IsA("Model") then
		continue
	end
	models += 1
	CollectionService:AddTag(egg, TAG)
	for _, part in egg:GetDescendants() do
		if not part:IsA("BasePart") then
			continue
		end
		local hue, saturation, value = part.Color:ToHSV()
		local stamp = saturation >= MIN_SATURATION and part.Transparency < 1
		part:SetAttribute(VALUE_ATTRIBUTE, if stamp then value else nil)
		part:SetAttribute(HUE_ATTRIBUTE, if stamp then hue else nil)
		part:SetAttribute(SATURATION_ATTRIBUTE, if stamp then saturation else nil)
		if stamp then
			parts += 1
		end
	end
end
if recording then
	ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
end
return `Stamped {parts} parts on {models} Rainbow eggs`
