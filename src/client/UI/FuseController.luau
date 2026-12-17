--[[
	FuseController

	Drives Main.Frames.Fuse, opened by walking onto the fuse station
	(PopupController pairs it with Workspace.Functional.OpenFrames.Fuse by name).

	The frame shows one of two views at a time: FusePanel (the three slots and
	the Fuse button) and PetPicker, opened from an empty slot's + and left again
	by picking a pet or pressing Back. The picker lists the animal Tools in the
	Backpack and character, the same source SellAnimalsController uses, and
	once a species is picked the others are dimmed until the slots are emptied.
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local FuseConfig = require(ReplicatedStorage.Shared.Configs.FuseConfig)
local MutationsConfig = require(ReplicatedStorage.Shared.Configs.MutationsConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local FuseRevealController = require(script.Parent.Parent.Animals.FuseRevealController)
local PopupController = require(script.Parent.PopupController)
local UIRef = require(script.Parent.UIRef)

local localPlayer = Players.LocalPlayer

type PetEntry = { Id: string, Name: string, WeightKg: number, Mutation: string? }

local FuseController = {}

local fuseFrame: Frame
local fusePanel: Frame
local petPicker: Frame
local petList: ScrollingFrame
local cardTemplate: Frame
local emptyText: TextLabel
local hintLabel: TextLabel
local slots: { Frame } = {}
local averageLabel: TextLabel
local rangeLabel: TextLabel

local pets: { [string]: PetEntry } = {}
local selected: { string } = {}
local isFusing = false
local refreshQueued = false

local function FormatKg(weightKg: number): string
	return `{NumberFormat.Format(weightKg)} Kg`
end

local function SelectedSpecies(): string?
	local first = selected[1] and pets[selected[1]]
	return first and first.Name
end

local function CollectPets()
	table.clear(pets)
	for _, container in { localPlayer:FindFirstChildOfClass("Backpack"), localPlayer.Character } do
		if not container then
			continue
		end
		for _, tool in container:GetChildren() do
			local animalId = tool:IsA("Tool") and tool:GetAttribute("AnimalId")
			local animalName = animalId and tool:GetAttribute("AnimalName")
			if typeof(animalId) == "string" and typeof(animalName) == "string" then
				pets[animalId] = { Id = animalId, Name = animalName, Mutation = tool:GetAttribute("Mutation"), WeightKg = tool:GetAttribute("WeightKg") or 0 }
			end
		end
	end

	for index = #selected, 1, -1 do
		if not pets[selected[index]] then
			table.remove(selected, index)
		end
	end
end

local function RenderSlots()
	local totalWeight = 0
	for index, slot in slots do
		local pet = selected[index] and pets[selected[index]]
		local picture = slot:FindFirstChild("AnimalPicture") :: ImageLabel
		picture.Visible = pet ~= nil
		picture.Image = if pet then AnimalsConfig.GetAnimalImage(pet.Name, pet.Mutation) else ""
		;(slot:FindFirstChild("AddButton") :: TextButton).Visible = pet == nil
		;(slot:FindFirstChild("RemoveButton") :: TextButton).Visible = pet ~= nil
		;(slot:FindFirstChild("Weight") :: TextLabel).Text = if pet then FormatKg(pet.WeightKg) else ""
		if pet then
			totalWeight += pet.WeightKg
		end
	end

	local count = #selected
	if count == 0 then
		hintLabel.Text = `Pick {FuseConfig.PETS_REQUIRED} of the same pet`
		averageLabel.Text = "Average: -"
		rangeLabel.Text = "Result: -"
		return
	end

	local average = totalWeight / count
	local missing = FuseConfig.PETS_REQUIRED - count
	hintLabel.Text = if missing > 0 then `Pick {missing} more {SelectedSpecies()}` else "Ready to fuse!"
	averageLabel.Text = `Average: {FormatKg(average)}`
	rangeLabel.Text = `Result: {FormatKg(average * (1 + FuseConfig.ROLL_MIN))} - {FormatKg(average * (1 + FuseConfig.ROLL_MAX))}`
end

local function ShowPanel()
	petPicker.Visible = false
	fusePanel.Visible = true
end

local function PickPet(animalId: string)
	local species = SelectedSpecies()
	if #selected >= FuseConfig.PETS_REQUIRED or (species and pets[animalId].Name ~= species) then
		return
	end
	table.insert(selected, animalId)
	RenderSlots()
	ShowPanel()
end

-- Pets already in a slot are left out, and other species are dimmed rather than
-- hidden so it's clear why they can't be picked.
local function RenderCards()
	for _, child in petList:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end

	local sorted: { PetEntry } = {}
	for _, pet in pets do
		if not table.find(selected, pet.Id) then
			table.insert(sorted, pet)
		end
	end
	table.sort(sorted, function(a, b)
		if a.Name ~= b.Name then
			return a.Name < b.Name
		end
		return a.WeightKg > b.WeightKg
	end)

	local species = SelectedSpecies()
	for order, pet in sorted do
		local card = cardTemplate:Clone()
		card.Name = pet.Id
		card.LayoutOrder = order
		;(card:FindFirstChild("AnimalName") :: TextLabel).Text = MutationsConfig.DisplayName(pet.Name, pet.Mutation)
		;(card:FindFirstChild("Weight") :: TextLabel).Text = FormatKg(pet.WeightKg)
		;(card:FindFirstChild("AnimalPicture") :: ImageLabel).Image = AnimalsConfig.GetAnimalImage(pet.Name, pet.Mutation)
		;(card:FindFirstChild("Dim") :: Frame).Visible = species ~= nil and pet.Name ~= species
		;(card:FindFirstChild("Select") :: TextButton).Activated:Connect(function()
			PickPet(pet.Id)
		end)
		card.Parent = petList
	end

	emptyText.Visible = #sorted == 0
end

local function ShowPicker()
	if isFusing then
		return
	end
	RenderCards()
	petList.CanvasPosition = Vector2.zero
	fusePanel.Visible = false
	petPicker.Visible = true
end

-- Deferred so a respawn handing back a whole inventory of Tools at once
-- rebuilds once rather than once per Tool.
local function QueueRefresh()
	if refreshQueued or not fuseFrame.Visible then
		return
	end
	refreshQueued = true
	task.defer(function()
		refreshQueued = false
		CollectPets()
		RenderSlots()
		if petPicker.Visible then
			RenderCards()
		end
	end)
end

local function WatchContainer(container: Instance)
	container.ChildAdded:Connect(QueueRefresh)
	container.ChildRemoved:Connect(QueueRefresh)
	QueueRefresh()
end

local function OnFuseActivated()
	if isFusing or #selected < FuseConfig.PETS_REQUIRED then
		return
	end

	-- Read now: the server takes the pets, so they're gone from the Backpack by the time it answers.
	local fusedPets: { PetEntry } = {}
	for _, animalId in selected do
		table.insert(fusedPets, pets[animalId])
	end

	isFusing = true
	local result = Net:Invoke(RemoteConfig.Fuse.FusePets.Name, table.clone(selected))
	if result then
		table.clear(selected)
		RenderSlots()
		PopupController.Close(fuseFrame)
		FuseRevealController.Play(fusedPets, result)
	end
	isFusing = false
end

local function BuildUI(mainFrames: Instance)
	fuseFrame = mainFrames:WaitForChild(FuseConfig.STATION_NAME) :: Frame

	fusePanel = fuseFrame:WaitForChild("FusePanel") :: Frame
	hintLabel = fusePanel:WaitForChild("Hint") :: TextLabel

	local slotsFrame = fusePanel:WaitForChild("Slots")
	for index = 1, FuseConfig.PETS_REQUIRED do
		local slot = slotsFrame:WaitForChild(`Slot{index}`) :: Frame
		slots[index] = slot
		;(slot:WaitForChild("AddButton") :: TextButton).Activated:Connect(ShowPicker)
		;(slot:WaitForChild("RemoveButton") :: TextButton).Activated:Connect(function()
			if selected[index] and not isFusing then
				table.remove(selected, index)
				RenderSlots()
			end
		end)
	end

	local statsFrame = fusePanel:WaitForChild("Stats")
	averageLabel = statsFrame:WaitForChild("AverageWeight") :: TextLabel
	rangeLabel = statsFrame:WaitForChild("ResultRange") :: TextLabel

	;(fusePanel:WaitForChild("FuseButton") :: TextButton).Activated:Connect(OnFuseActivated)

	petPicker = fuseFrame:WaitForChild("PetPicker") :: Frame
	petList = petPicker:WaitForChild("PetList") :: ScrollingFrame
	cardTemplate = petList:WaitForChild("UIGridLayout"):WaitForChild("PetCard") :: Frame
	emptyText = petPicker:WaitForChild("EmptyText") :: TextLabel
	;(petPicker:WaitForChild("BackButton") :: TextButton).Activated:Connect(ShowPanel)
end

function FuseController.Start()
	BuildUI(UIRef.Await({ "Main", "Frames" }))

	fuseFrame:GetPropertyChangedSignal("Visible"):Connect(function()
		if fuseFrame.Visible then
			QueueRefresh()
		else
			ShowPanel()
		end
	end)

	local backpack = localPlayer:FindFirstChildOfClass("Backpack")
	if backpack then
		WatchContainer(backpack)
	end
	localPlayer.ChildAdded:Connect(function(child)
		if child:IsA("Backpack") then
			WatchContainer(child)
		end
	end)

	if localPlayer.Character then
		WatchContainer(localPlayer.Character)
	end
	localPlayer.CharacterAdded:Connect(WatchContainer)
end

return FuseController
