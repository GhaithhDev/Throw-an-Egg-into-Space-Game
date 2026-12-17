--!strict
--[[
	ThrowProps

	The models a throw puts in the world - the eggs, their trail, the won
	animal - as inert local copies. The effects are templates in
	Shared.Assets.VFX; the eggs (AreasConfig.Eggs) and animals live on the server
	and are borrowed through TemplateLoans. LoadEggs fetches every area's egg
	before the first throw, so a flight never has to wait for one.
]]

--//Services
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)

--//Modules
local TemplateLoans = require(script.Parent.Parent.Templates.TemplateLoans)

local Assets = ReplicatedStorage.Shared.Assets

local ThrowProps = {}

-- An inert copy of `template` scaled so its longest side is `size` (or to
-- `scale`): nothing on it collides, gets raycast or runs.
function ThrowProps.BuildProp(template: Instance, size: number?, scale: number?): Model?
	if not template:IsA("Model") then
		return nil
	end
	local model = template:Clone()
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
		elseif descendant:IsA("BaseScript") or descendant:IsA("ProximityPrompt") or descendant:IsA("BillboardGui") then
			descendant:Destroy()
		end
	end
	-- No floating name over a rig's Humanoid.
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end

	if scale then
		model:ScaleTo(scale)
	elseif size then
		ThrowProps.SetLength(model, size)
	end
	return model
end

-- Scales `model` so its longest side is `size` studs.
function ThrowProps.SetLength(model: Model, size: number)
	local _, extents = model:GetBoundingBox()
	local longest = math.max(extents.X, extents.Y, extents.Z)
	if longest > 0 then
		model:ScaleTo(model:GetScale() * size / longest)
	end
end

-- The template Shared.Assets.VFX.<name>, nil if it's missing.
function ThrowProps.GetVFX(name: string): Instance?
	local folder = Assets:FindFirstChild("VFX")
	return folder and folder:FindFirstChild(name)
end

-- The egg's trail, Shared.Assets.VFX.<name>: a prebuilt invisible part carrying
-- the Trail, moved along with the egg but not spun, so the ribbon doesn't twist.
function ThrowProps.BuildTrail(name: string): BasePart?
	local template = ThrowProps.GetVFX(name)
	return if template and template:IsA("BasePart") then template:Clone() else nil
end

local function EggTemplate(area: string): Instance?
	local egg = AreasConfig.Eggs[area]
	local template = egg and TemplateLoans.Peek("Egg", egg.Model)
	if not template then
		warn(`[ThrowProps] the egg of area "{area}" isn't loaded (ServerStorage.ServerAssets.Eggs)`)
	end
	return template
end

-- `area`'s egg, `size` studs long. Nil without a model.
function ThrowProps.BuildEgg(area: string, size: number): Model?
	local template = EggTemplate(area)
	return template and ThrowProps.BuildProp(template, size)
end

-- The first area's egg, `size` studs long, welded into the character's right
-- hand and parented to it; nil without a hand or a model. The caller tracks it.
function ThrowProps.HoldEgg(character: Model, size: number): Model?
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	local egg = ThrowProps.BuildEgg(AreasConfig.AreaOrder[1], size)
	if not (egg and hand and hand:IsA("BasePart")) then
		return nil
	end
	egg:PivotTo(hand.CFrame * CFrame.new(0, -(hand.Size.Y + size) / 2, 0))
	for _, part in egg:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = false
			part.Massless = true
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = hand
			weld.Part1 = part
			weld.Parent = part
		end
	end
	egg.Parent = character
	return egg
end

-- Borrows every area's egg, yielding until they're all here, then downloads
-- their meshes and textures in the background so none pops in blank.
function ThrowProps.LoadEggs()
	local names = {}
	for _, area in AreasConfig.AreaOrder do
		table.insert(names, AreasConfig.Eggs[area].Model)
	end
	local templates = TemplateLoans.GetAll("Egg", names)
	task.spawn(function()
		ContentProvider:PreloadAsync(templates)
	end)
end

-- Starts fetching the animal a throw won, so it's here by the time it hatches.
function ThrowProps.PrefetchAnimal(animalName: string, mutation: string?)
	TemplateLoans.Prefetch("Animal", animalName, mutation)
end

-- `animalName` at its rolled `scale` (its Model:ScaleTo factor). Yields if it
-- hasn't been fetched yet.
function ThrowProps.BuildAnimal(animalName: string, scale: number, mutation: string?): Model?
	local template = TemplateLoans.Get("Animal", animalName, mutation)
	return template and ThrowProps.BuildProp(template, nil, scale)
end

return ThrowProps
