--!strict
--[[
	TemplateLoans

	How client code gets an animal or egg template now that the templates live
	in ServerStorage. Get asks TemplateLoansService for a copy and yields until
	it shows up in PlayerGui.TemplateLoans (TemplateLoansConfig), usually one
	round trip. A copy that's already there comes back at once. Callers clone
	what they get back and never parent the copy itself, same as before.

	Get can return nil (an unknown model, a timeout), and it yields, so callers
	recheck their own state afterwards.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local MutationsConfig = require(ReplicatedStorage.Shared.Configs.MutationsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)
local TemplateLoansConfig = require(ReplicatedStorage.Shared.Configs.TemplateLoansConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)

local localPlayer = Players.LocalPlayer

local TemplateLoans = {}

-- PlayerGui is read directly rather than through UIRef: the loan folder isn't
-- UI, and nothing asks for a template until long after PlayerGui exists.
local function FindLoaned(key: string): Model?
	local playerGui = localPlayer:FindFirstChildOfClass("PlayerGui")
	local folder = playerGui and playerGui:FindFirstChild(TemplateLoansConfig.FOLDER_NAME)
	local model = folder and folder:FindFirstChild(key)
	return if model and model:IsA("Model") then model else nil
end

-- The copy usually replicates before the invoke returns, but nothing promises
-- that, so the folder and the copy are both waited for.
local function AwaitLoaned(key: string, deadline: number): Model?
	local playerGui = localPlayer:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return nil
	end
	local folder = playerGui:WaitForChild(TemplateLoansConfig.FOLDER_NAME, math.max(deadline - os.clock(), 0))
	local model = folder and folder:WaitForChild(key, math.max(deadline - os.clock(), 0))
	return if model and model:IsA("Model") then model else nil
end

function TemplateLoans.Get(kind: TemplateLoansConfig.Kind, name: string, mutation: any?): Model?
	local cleanMutation = MutationsConfig.Clean(mutation)
	local key = TemplateLoansConfig.Key(kind, name, cleanMutation)
	local existing = FindLoaned(key)
	if existing then
		return existing
	end

	local deadline = os.clock() + TemplateLoansConfig.AWAIT_TIMEOUT
	local ok, granted = pcall(Net.Invoke, Net, RemoteConfig.Templates.RequestTemplate.Name, kind, name, cleanMutation)
	if not (ok and granted) then
		return nil
	end
	return AwaitLoaned(key, deadline)
end

-- Several normal models of one kind, fetched at once so the wait is one round
-- trip rather than one per model. Ones that can't be fetched are left out.
function TemplateLoans.GetAll(kind: TemplateLoansConfig.Kind, names: { string }): { Model }
	local results: { Model? } = table.create(#names)
	local remaining = #names
	local thread = coroutine.running()
	for index, name in names do
		task.spawn(function()
			-- pcall'd so one failure still counts down; otherwise the caller
			-- would never resume.
			local ok, model = pcall(TemplateLoans.Get, kind, name)
			results[index] = if ok then model else nil
			remaining -= 1
			if remaining == 0 and coroutine.status(thread) == "suspended" then
				task.spawn(thread)
			end
		end)
	end
	if remaining > 0 then
		coroutine.yield()
	end

	local found: { Model } = {}
	for index = 1, #names do
		local model = results[index]
		if model then
			table.insert(found, model)
		end
	end
	return found
end

-- The copy if it's already here, nil without asking for it: for code that can't
-- yield (a frame of the egg's flight).
function TemplateLoans.Peek(kind: TemplateLoansConfig.Kind, name: string, mutation: any?): Model?
	return FindLoaned(TemplateLoansConfig.Key(kind, name, MutationsConfig.Clean(mutation)))
end

-- Starts fetching without waiting, so a later Get finds the copy already here.
function TemplateLoans.Prefetch(kind: TemplateLoansConfig.Kind, name: string, mutation: any?): ()
	task.spawn(TemplateLoans.Get, kind, name, mutation)
end

-- True for the copies kept in the loan folder, which are never shown.
function TemplateLoans.IsLoanedCopy(instance: Instance): boolean
	return instance:FindFirstAncestor(TemplateLoansConfig.FOLDER_NAME) ~= nil
end

return TemplateLoans
