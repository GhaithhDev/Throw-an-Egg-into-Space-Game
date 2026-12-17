--[[
	GiftPromptController

	Puts a Gift ProximityPrompt on every other player while the local player is
	holding something giftable, and takes them all away again the moment they
	aren't. Triggering one hands off to GiftController, which raises the confirm
	modal; the server is the one that decides whether the gift is allowed
	(GiftingService).

	Prompts are tracked per player rather than rebuilt blindly, because with
	workspace.StreamingEnabled a character rig comes and goes as the local
	player moves around and an untracked rebuild would stack duplicates on the
	same root part.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local GiftConfig = require(ReplicatedStorage.Shared.Configs.GiftConfig)

--//Packages
local ProximityPromptsUtils = require(ReplicatedStorage.Shared.Packages.ProximityPromptsUtils)

--//Controllers
local GiftController = require(script.Parent.GiftController)

local localPlayer = nil

local trackedPrompts: { [Player]: ProximityPrompt } = {}
local trackedPlayers: { [Player]: boolean } = {}
local localCharacterConnections: { RBXScriptConnection } = {}

local GiftPromptController = {}

-- The pet Tool builder stamps an AnimalId; any other Tool isn't inventory
-- stock, so it isn't giftable.
local function GetGiftableTool(): Tool?
	local character = localPlayer and localPlayer.Character
	local tool = character and character:FindFirstChildWhichIsA("Tool")
	if not tool then
		return nil
	end

	if tool:GetAttribute("AnimalId") then
		return tool
	end

	return nil
end

local function DestroyPrompt(player: Player)
	local prompt = trackedPrompts[player]
	if prompt then
		prompt:Destroy()
		trackedPrompts[player] = nil
	end
end

local function CreatePrompt(player: Player, rootPart: BasePart): ProximityPrompt
	local prompt = ProximityPromptsUtils.Create()
	prompt.Name = "GiftPrompt"
	prompt.ActionText = GiftConfig.PROMPT_ACTION_TEXT
	prompt.HoldDuration = GiftConfig.PROMPT_HOLD_DURATION
	prompt.MaxActivationDistance = GiftConfig.PROMPT_MAX_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.Parent = rootPart

	-- TriggerEnded rather than Triggered, so it only fires on a completed hold.
	-- The Tool is re-read here instead of captured when the prompt went up: a
	-- full second of holding is long enough to have swapped to another one.
	prompt.TriggerEnded:Connect(function()
		local tool = GetGiftableTool()
		if tool then
			GiftController.OnGiftPrompted(tool, player)
		end
	end)

	trackedPrompts[player] = prompt

	return prompt
end

local function Refresh()
	local tool = GetGiftableTool()

	for _, player in Players:GetPlayers() do
		if player == localPlayer then
			continue
		end

		if not tool then
			DestroyPrompt(player)
			continue
		end

		local character = player.Character
		local rootPart = character and character:FindFirstChild("HumanoidRootPart")
		if not rootPart or not rootPart:IsA("BasePart") then
			DestroyPrompt(player)
			continue
		end

		local prompt = trackedPrompts[player]
		if prompt and prompt.Parent ~= rootPart then
			-- Respawned, or streamed back in on a fresh rig - whatever the old
			-- prompt was hanging off is gone.
			DestroyPrompt(player)
			prompt = nil
		end

		if not prompt then
			prompt = CreatePrompt(player, rootPart)
		end

		prompt.ObjectText = tool.Name
	end
end

local function TrackPlayer(player: Player)
	if player == localPlayer or trackedPlayers[player] then
		return
	end
	trackedPlayers[player] = true

	player.CharacterAdded:Connect(function(character)
		-- The rig replicates before its parts necessarily have, so the root
		-- part Refresh needs to parent the prompt to may not be there yet.
		task.spawn(function()
			if character:WaitForChild("HumanoidRootPart", 10) then
				Refresh()
			end
		end)
	end)

	player.CharacterRemoving:Connect(function()
		DestroyPrompt(player)
	end)

	Refresh()
end

local function WatchLocalCharacter(character: Model)
	for _, connection in localCharacterConnections do
		connection:Disconnect()
	end
	table.clear(localCharacterConnections)

	-- Equipping and unequipping both move the Tool between the Backpack and the
	-- character, so these two cover every change to what's being held.
	table.insert(
		localCharacterConnections,
		character.ChildAdded:Connect(function(child)
			if child:IsA("Tool") then
				Refresh()
			end
		end)
	)
	table.insert(
		localCharacterConnections,
		character.ChildRemoved:Connect(function(child)
			if child:IsA("Tool") then
				Refresh()
			end
		end)
	)

	Refresh()
end

function GiftPromptController.Start()
	localPlayer = Players.LocalPlayer

	for _, player in Players:GetPlayers() do
		TrackPlayer(player)
	end
	Players.PlayerAdded:Connect(TrackPlayer)
	Players.PlayerRemoving:Connect(function(player)
		DestroyPrompt(player)
		trackedPlayers[player] = nil
	end)

	localPlayer.CharacterAdded:Connect(WatchLocalCharacter)
	if localPlayer.Character then
		WatchLocalCharacter(localPlayer.Character)
	end
end

return GiftPromptController
