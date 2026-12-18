--!strict
--[[
	TemplateLoansService

	Hands a client a copy of one animal or egg template when it asks
	(TemplateLoans on the client). The copy goes into a Folder in that player's
	PlayerGui, which replicates to that player only, and stays there. A repeat request for the same model is a no-op, so
	a player can never hold more than one copy of each template. The request
	rate is capped, and past MAX_LOANS_PER_PLAYER the oldest animal copy makes
	room for the new one (TemplateLoansConfig).

	Writes to PlayerGui.<TemplateLoansConfig.FOLDER_NAME>.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

--//Configs
local MutationsConfig = require(ReplicatedStorage.Shared.Configs.MutationsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local TemplateLoansConfig = require(ReplicatedStorage.Shared.Configs.TemplateLoansConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

--//Modules
local MutationModels = require(ServerScriptService.Server.Templates.MutationModels)

local TemplateLoansService = {}

-- Per player: the os.clock() second their current request window started,
-- and how many requests they've made in it.
local requestWindows: { [Player]: { start: number, count: number } } = {}

local function IsWithinRate(player: Player): boolean
	local now = os.clock()
	local window = requestWindows[player]
	if not window or now - window.start >= 1 then
		requestWindows[player] = { start = now, count = 1 }
		return true
	end
	window.count += 1
	return window.count <= TemplateLoansConfig.MAX_REQUESTS_PER_SECOND
end

local function GetLoanFolder(player: Player): Folder?
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return nil
	end
	local folder = playerGui:FindFirstChild(TemplateLoansConfig.FOLDER_NAME)
	if folder and folder:IsA("Folder") then
		return folder
	end
	local newFolder = Instance.new("Folder")
	newFolder.Name = TemplateLoansConfig.FOLDER_NAME
	newFolder.Parent = playerGui
	return newFolder
end

local function IsValidRequest(kind: any, name: any): boolean
	return typeof(kind) == "string"
		and TemplateLoansConfig.Kinds[kind] ~= nil
		and typeof(name) == "string"
		and #name > 0
		and #name <= TemplateLoansConfig.MAX_NAME_LENGTH
end

-- The player's animal copies, oldest first. Eggs aren't in it: every throw needs
-- them, so they are never dropped.
local animalLoans: { [Player]: { Instance } } = {}

-- Drops the oldest animal copies until there's room for one more. Safe while one
-- is on screen: the client only ever shows clones of its copies.
local function MakeRoom(player: Player, folder: Folder)
	local loans = animalLoans[player]
	while loans and #loans > 0 and #folder:GetChildren() >= TemplateLoansConfig.MAX_LOANS_PER_PLAYER do
		table.remove(loans, 1):Destroy()
	end
end

local function OnRequestTemplate(player: Player, kind: any, name: any, mutation: any): boolean
	if not IsWithinRate(player) or not IsValidRequest(kind, name) then
		return false
	end
	local cleanMutation = MutationsConfig.Clean(mutation)
	local key = TemplateLoansConfig.Key(kind, name, cleanMutation)

	local folder = GetLoanFolder(player)
	if not folder then
		return false
	end
	local existing = folder:FindFirstChild(key)
	if existing then
		-- Asked for again, so it's about to be shown: move it to the back of the
		-- line, or a burst of other requests (the hatch spin's decoys) could
		-- drop it just before it's needed.
		local loans = animalLoans[player]
		local index = loans and table.find(loans, existing)
		if loans and index then
			table.insert(loans, table.remove(loans, index))
		end
		return true
	end

	local template = MutationModels.Get(kind, name, cleanMutation)
	if not template then
		return false
	end
	MakeRoom(player, folder)
	local copy = template:Clone()
	copy.Name = key
	copy.Parent = folder
	if kind == "Animal" then
		local loans = animalLoans[player] or {}
		table.insert(loans, copy)
		animalLoans[player] = loans
	end
	return true
end

function TemplateLoansService.Start()
	Net:Handle(RemoteConfig.Templates.RequestTemplate.Name, OnRequestTemplate)
	Players.PlayerRemoving:Connect(function(player: Player)
		requestWindows[player] = nil
		animalLoans[player] = nil
	end)
end

return TemplateLoansService
