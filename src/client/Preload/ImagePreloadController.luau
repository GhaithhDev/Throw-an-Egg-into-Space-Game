--[[
	ImagePreloadController

	Keeps the animal card images loaded for the whole session, so a
	card shown for the first time doesn't sit blank while its image loads.

	PreloadAsync on its own isn't enough: the engine drops any texture that
	nothing is drawing, and a hidden or fully transparent ImageLabel doesn't
	count as drawing it. So every image gets a 1x1 label at 0.99 transparency
	(drawn, but invisible) that stays for the session.
]]

--//Services
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)

local ImagePreloadController = {}

local function PreloadImages()
	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = "ImagePreload"
	screenGui.ResetOnSpawn = false

	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromOffset(1, 1)
	holder.Parent = screenGui

	local seen = {}
	for _, animal in AnimalsConfig.Pets do
		local image = animal.Image
		if image and image ~= "" and not seen[image] then
			seen[image] = true
			local imageLabel = Instance.new("ImageLabel")
			imageLabel.BackgroundTransparency = 1
			imageLabel.Size = UDim2.fromOffset(1, 1)
			imageLabel.ImageTransparency = 0.99
			imageLabel.Image = image
			imageLabel.Parent = holder
		end
	end

	screenGui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	ContentProvider:PreloadAsync(holder:GetChildren())
end

function ImagePreloadController.Start()
	task.spawn(PreloadImages)
end

return ImagePreloadController
