--[[
	RarityGradient

	A rarity's tint: the UIGradient Shared.Assets.Gradients.<Rarity> that a
	name gets everywhere it's shown (claim cards, area egg labels, the daily
	deal), and the one colour that stands for it where a gradient
	can't go (particles, sparks).

	Get also reads other per-rarity sets kept beside it in Shared.Assets, by
	folder name.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RarityGradient = {}

-- `set` names the Shared.Assets folder to read; the name tints by default.
function RarityGradient.Get(rarity: string?, set: string?): UIGradient?
	local gradients = ReplicatedStorage.Shared.Assets:FindFirstChild(set or "Gradients")
	local gradient = rarity and gradients and gradients:FindFirstChild(rarity)
	return if gradient and gradient:IsA("UIGradient") then gradient else nil
end

-- Takes every UIGradient off `gui`.
function RarityGradient.Clear(gui: GuiObject)
	for _, child in gui:GetChildren() do
		if child:IsA("UIGradient") then
			child:Destroy()
		end
	end
end

-- Swaps `gui`'s gradient for `rarity`'s (just clears it for an unknown one).
function RarityGradient.Apply(gui: GuiObject, rarity: string?)
	RarityGradient.Clear(gui)
	local gradient = RarityGradient.Get(rarity)
	if gradient then
		gradient:Clone().Parent = gui
	end
end

-- The gradient's brightest stop - its headline colour - or white.
function RarityGradient.Color(rarity: string?): Color3
	local gradient = RarityGradient.Get(rarity)
	local best, bestValue = Color3.new(1, 1, 1), -1
	for _, keypoint in gradient and gradient.Color.Keypoints or {} do
		local color = keypoint.Value
		local value = color.R + color.G + color.B
		if value > bestValue then
			best, bestValue = color, value
		end
	end
	return best
end

return RarityGradient
