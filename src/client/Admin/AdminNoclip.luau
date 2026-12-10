--[[
	AdminNoclip

	The Me tab's Noclip toggle: the admin's character walks (or flies)
	through walls. Every physics step, before the simulation runs, each part
	of the character is set not to collide. The Humanoid keeps switching
	some back on, which is why it's every step and not once. Turning it off
	puts each part's own setting back.

	Client-only: the client simulates its own character (AuthorityMode
	Automatic), so nobody else needs to know.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Packages
local Trove = require(ReplicatedStorage.Shared.Packages.Trove)

local AdminNoclip = {}

local localPlayer = Players.LocalPlayer

local trove: any = nil

function AdminNoclip.IsOn(): boolean
	return trove ~= nil
end

function AdminNoclip.Enable(): boolean
	if trove then
		return true
	end
	local character = localPlayer.Character
	if not character then
		return false
	end

	-- Every part's own setting, which is also the list walked each step; parts
	-- added later (an equipped Tool) join it.
	local original: { [BasePart]: boolean } = {}
	local function track(descendant: Instance)
		if descendant:IsA("BasePart") and original[descendant] == nil then
			original[descendant] = descendant.CanCollide
		end
	end
	for _, descendant in character:GetDescendants() do
		track(descendant)
	end

	trove = Trove.new()
	trove:Connect(character.DescendantAdded, track)
	trove:Connect(RunService.Stepped, function()
		for part in original do
			part.CanCollide = false
		end
	end)
	trove:Add(function()
		for part, canCollide in original do
			if part.Parent then
				part.CanCollide = canCollide
			end
		end
	end)
	return true
end

function AdminNoclip.Disable()
	local current = trove
	trove = nil
	if current then
		current:Destroy()
	end
end

return AdminNoclip
