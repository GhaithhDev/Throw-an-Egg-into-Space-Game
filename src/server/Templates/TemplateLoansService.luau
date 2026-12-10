--!strict
--[[
	TemplateLoansService

	Hands a client a copy of one animal or egg template when it asks
	(TemplateLoans on the client). The copy goes into a Folder in that player's
	PlayerGui, which replicates to that player only, and stays there for the
	rest of their session. A repeat request for the same model is a no-op, so
	a player can never hold more than one copy of each template, and the
	number of copies and the request rate are capped (TemplateLoansConfig).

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
	if folder:FindFirstChild(key) then
		return true
	end
	if #folder:GetChildren() >= TemplateLoansConfig.MAX_LOANS_PER_PLAYER then
		return false
	end

	local template = MutationModels.Get(kind, name, cleanMutation)
	if not template then
		return false
	end
	local copy = template:Clone()
	copy.Name = key
	copy.Parent = folder
	return true
end

function TemplateLoansService.Start()
	Net:Handle(RemoteConfig.Templates.RequestTemplate.Name, OnRequestTemplate)
	Players.PlayerRemoving:Connect(function(player: Player)
		requestWindows[player] = nil
	end)
end

return TemplateLoansService
