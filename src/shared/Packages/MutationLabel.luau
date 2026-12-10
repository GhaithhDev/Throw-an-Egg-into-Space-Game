--!strict
--[[
	MutationLabel

	Writes an egg's or animal's name into a TextLabel with its mutation in
	front ("Rainbow Chicken Egg"), in the mutation's colour so a mutated one
	stands out on its billboard, or under its LabelGradient (Rainbow's, from
	Shared.Assets.Gradients) where it has one. A normal one keeps the label's
	own look.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local MutationsConfig = require(ReplicatedStorage.Shared.Configs.MutationsConfig)

--//Packages
local RarityGradient = require(ReplicatedStorage.Shared.Packages.RarityGradient)

local MutationLabel = {}

function MutationLabel.Apply(label: TextLabel, name: string, mutation: any)
	label.Text = MutationsConfig.DisplayName(name, mutation)
	if not MutationsConfig.IsMutation(mutation) then
		return
	end
	local config = MutationsConfig.Mutations[mutation]
	local gradient = RarityGradient.Get(config.LabelGradient)
	if gradient then
		-- A gradient multiplies the text colour, so the text goes white under it.
		label.TextColor3 = Color3.new(1, 1, 1)
		RarityGradient.Clear(label)
		gradient:Clone().Parent = label
	else
		label.TextColor3 = config.Color
	end
end

return MutationLabel
