--[[
	ClaimShowcaseController

	The client half of ClaimShowcase: a card pops up in ClaimShowcase.Row for
	every bit of cash, speed, egg or animal the server says the player just
	got. The row is its own ScreenGui rather than part of HUD, so it still shows
	while a popup has the HUD hidden - which is exactly when daily, playtime and
	index rewards are claimed.

	Each card is a clone of its kind's template under Assets.ClaimShowcase,
	grows in from nothing to the template's size, stays DISPLAY_TIME and shrinks
	back out. Cards line up in arrival order; past MAX_VISIBLE the oldest leaves
	early to make room.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local ClaimShowcaseConfig = require(ReplicatedStorage.Shared.Configs.ClaimShowcaseConfig)
local EggsConfig = require(ReplicatedStorage.Shared.Configs.EggsConfig)
local MutationsConfig = require(ReplicatedStorage.Shared.Configs.MutationsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local InstanceUtils = require(ReplicatedStorage.Shared.Packages.InstanceUtils)
local RarityGradient = require(ReplicatedStorage.Shared.Packages.RarityGradient)
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)

--//Modules
local UIRef = require(script.Parent.UIRef)

local Kinds = ClaimShowcaseConfig.Kinds

local ClaimShowcaseController = {}

local row: Frame
local templates: Instance

-- Cards on screen and not yet leaving, oldest first.
local shown: { GuiObject } = {}
local nextLayoutOrder = 0

-- Fills in the card's label and icon. False for a value the card can't show
-- (an unknown egg / animal name), so nothing half-filled goes up.
local function Fill(card: GuiObject, kind: string, value: any, mutation: string?): boolean
	local label = card:FindFirstChild("Label")
	local icon = card:FindFirstChild("Icon")
	if not (label and label:IsA("TextLabel")) then
		return false
	end

	local rarity: string?
	if kind == Kinds.Cash and typeof(value) == "number" then
		label.Text = `+${NumberFormat.Format(value)}`
	elseif kind == Kinds.Speed and typeof(value) == "number" then
		label.Text = `+{NumberFormat.Format(value)}`
	elseif kind == Kinds.Egg and typeof(value) == "string" and EggsConfig.Eggs[value] then
		label.Text = MutationsConfig.DisplayName(value, mutation)
		rarity = EggsConfig.Eggs[value].Rarity
		if icon and icon:IsA("ImageLabel") then
			icon.Image = EggsConfig.GetEggImage(value, mutation)
		end
	elseif kind == Kinds.Animal and typeof(value) == "string" and AnimalsConfig.Pets[value] then
		label.Text = MutationsConfig.DisplayName(value, mutation)
		rarity = AnimalsConfig.GetRarity(value)
		if icon and icon:IsA("ImageLabel") then
			icon.Image = AnimalsConfig.GetAnimalImage(value, mutation)
		end
	else
		return false
	end

	-- Same rarity tint the Index and the backpack give a name.
	RarityGradient.Apply(label, rarity)
	return true
end

local function PopOut(card: GuiObject)
	local index = table.find(shown, card)
	if not index then
		return -- already leaving
	end
	table.remove(shown, index)

	local tween = TweenService:Create(card, ClaimShowcaseConfig.POP_OUT_TWEEN, { Size = UDim2.new() })
	tween.Completed:Once(function()
		card:Destroy()
	end)
	tween:Play()
end

local function Show(kind: string, value: any, mutation: string?)
	local template = templates:FindFirstChild(kind)
	if not (template and template:IsA("GuiObject")) then
		return
	end

	local card = template:Clone()
	if not Fill(card, kind, value, mutation) then
		card:Destroy()
		return
	end

	local fullSize = card.Size
	card.Size = UDim2.new()
	nextLayoutOrder += 1
	card.LayoutOrder = nextLayoutOrder
	card.Parent = row
	TweenService:Create(card, ClaimShowcaseConfig.POP_IN_TWEEN, { Size = fullSize }):Play()

	table.insert(shown, card)
	while #shown > ClaimShowcaseConfig.MAX_VISIBLE do
		PopOut(shown[1])
	end
	task.delay(ClaimShowcaseConfig.DISPLAY_TIME, PopOut, card)
end

function ClaimShowcaseController.Start()
	row = UIRef.Await({ "ClaimShowcase", "Row" }) :: Frame
	templates = InstanceUtils.AwaitPath(ReplicatedStorage, { "Shared", "Assets", "ClaimShowcase" }, "ClaimShowcase")
	-- RarityGradient reads Assets.Gradients without waiting, so let it arrive first.
	InstanceUtils.AwaitPath(ReplicatedStorage, { "Shared", "Assets", "Gradients" }, "ClaimShowcase")

	Net:Connect(RemoteConfig.Notifications.ClaimShowcase.Name, Show)
end

return ClaimShowcaseController
