--!strict
--[[
	MutationModels

	The one place server code finds an egg's or animal's model template. A
	normal one is ServerStorage.ServerAssets.Eggs.<Name> (or Animals.<Name>); a
	mutated one is the recoloured copy in ServerAssets.Eggs.<Mutation>.<Name>.
	If a mutated copy is missing (an egg or animal added without one), the
	normal model is used so it still shows up, with a warning.

	The templates sit in ServerStorage so joining clients don't download all of
	them. A client that needs one asks TemplateLoansService for a copy.

	Mutated copies share the normal model's shape, so anything measured off a
	template (weight, footprint) can use the normal one.

	Callers clone the result; never parent the template itself.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

--//Configs
local MutationsConfig = require(ReplicatedStorage.Shared.Configs.MutationsConfig)
local TemplateLoansConfig = require(ReplicatedStorage.Shared.Configs.TemplateLoansConfig)

local assets = ServerStorage:WaitForChild("ServerAssets")

local MutationModels = {}

-- "Folder|Name|Mutation" keys already warned about, so a missing copy warns once.
local warnedMissing: { [string]: boolean } = {}

local function FindModel(parent: Instance, name: string): Model?
	local model = parent:FindFirstChild(name)
	return if model and model:IsA("Model") then model else nil
end

-- `mutation` may be nil or anything read off an attribute or saved data; only
-- a known mutation name picks a mutated copy.
local function GetTemplate(folder: Instance, name: string, mutation: any?): Model?
	if MutationsConfig.IsMutation(mutation) then
		local mutationFolder = folder:FindFirstChild(mutation :: string)
		local mutated = mutationFolder and FindModel(mutationFolder, name)
		if mutated then
			return mutated
		end
		local key = `{folder.Name}|{name}|{mutation}`
		if not warnedMissing[key] then
			warnedMissing[key] = true
			warn(`MutationModels: no {mutation} copy of {name} in {folder:GetFullName()}; using the normal model.`)
		end
	end
	return FindModel(folder, name)
end

function MutationModels.GetEgg(eggName: string, mutation: any?): Model?
	return GetTemplate(assets:WaitForChild(TemplateLoansConfig.Kinds.Egg), eggName, mutation)
end

function MutationModels.GetAnimal(animalName: string, mutation: any?): Model?
	return GetTemplate(assets:WaitForChild(TemplateLoansConfig.Kinds.Animal), animalName, mutation)
end

-- Either kind, for callers that get the kind as data (TemplateLoansService).
function MutationModels.Get(kind: TemplateLoansConfig.Kind, name: string, mutation: any?): Model?
	return if kind == "Animal" then MutationModels.GetAnimal(name, mutation) else MutationModels.GetEgg(name, mutation)
end

return MutationModels
