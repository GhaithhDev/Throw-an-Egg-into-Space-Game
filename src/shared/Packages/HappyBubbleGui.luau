--[[
	HappyBubbleGui

	The "Mama! ❤️" speech bubble a base animal wears during its happy state
	(AnimalsService.StartHappy). The look lives in the
	Assets.BillBoards.HappyBubbleGui template - restyle it there in Studio.
	This only clones it, fills in the text, and sizes/places it off the
	animal's own StatsGui so it sits right on top of that label at every
	animal scale.

	A BillboardGui under the animal model, so HidePetsController's "hide pets"
	settings disable it along with the StatsGui without knowing it exists.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)

--//Packages
local AnimalStatsGui = require(script.Parent.AnimalStatsGui)

local HappyBubbleGui = {}

-- Swapped for the picked AnimalsConfig.HAPPY_TEXTS entry in the template's
-- Body.Text label, so whatever surrounds it there (the heart) is the
-- template's to decide.
local TEXT_PLACEHOLDER = "{Text}"

-- Studs from the StatsGui's adornee up to the top of its text. Not just half
-- the billboard's height: the template's Frame hangs up from the billboard's
-- centre (AnchorPoint Y 1 at Position Y 0.5) and its UIListLayout stacks the
-- rows from that bottom edge, so the text ends wherever the rows run out.
-- Read off the template's own layout rather than hardcoded, so restyling the
-- StatsGui moves the bubble with it.
local function GetStatsTextTop(statsGui: BillboardGui): number
	local height = statsGui.Size.Y.Scale
	local frame = statsGui:FindFirstChildWhichIsA("Frame")
	if not frame then
		return height / 2
	end

	-- Billboard-relative, y-down, in fractions of the billboard's height.
	local frameTop = frame.Position.Y.Scale - frame.AnchorPoint.Y * frame.Size.Y.Scale
	local frameBottom = frameTop + frame.Size.Y.Scale
	local textTop = frameTop
	local layout = frame:FindFirstChildWhichIsA("UIListLayout")
	if layout and layout.VerticalAlignment == Enum.VerticalAlignment.Bottom then
		local rowsHeight = 0
		local rowCount = 0
		for _, child in frame:GetChildren() do
			if child:IsA("GuiObject") and child.Visible then
				rowsHeight += child.Size.Y.Scale
				rowCount += 1
			end
		end
		rowsHeight += layout.Padding.Scale * math.max(rowCount - 1, 0)
		textTop = frameBottom - rowsHeight * frame.Size.Y.Scale
	end

	return (0.5 - textTop) * height
end

-- Measured off the StatsGui as it is after Model:ScaleTo, so this has to run
-- after the animal is scaled (SpawnBaseAnimal's ScaleTo comes first anyway).
-- `fallbackAnchor` is only used for a model somehow missing its StatsGui:
-- the bubble then sits on top of the model's bounding box instead.
--
-- Returns nil (with a warning) if the template is missing, rather than
-- erroring: this runs inside AnimalsService.SpawnBaseAnimal, and an error
-- there would leave the just-placed animal frozen without its wander loop.
function HappyBubbleGui.Attach(model: Model, text: string, fallbackAnchor: BasePart): BillboardGui?
	local template = ReplicatedStorage.Shared.Assets.BillBoards:FindFirstChild("HappyBubbleGui")
	if not template then
		warn("HappyBubbleGui: no Assets.BillBoards.HappyBubbleGui template - skipping the bubble")
		return nil
	end

	local statsRoot = model:FindFirstChild(AnimalStatsGui.ROOT_NAME) :: BasePart?
	local statsGui = statsRoot and statsRoot:FindFirstChildWhichIsA("BillboardGui")

	local statsSize = if statsGui
		then Vector2.new(statsGui.Size.X.Scale, statsGui.Size.Y.Scale)
		else Vector2.new(10, 5) -- the StatsGui template's unscaled size
	local width = statsSize.X * AnimalsConfig.HAPPY_BUBBLE_WIDTH_RATIO
	local height = statsSize.Y * AnimalsConfig.HAPPY_BUBBLE_HEIGHT_RATIO

	local anchor: BasePart = statsRoot or fallbackAnchor
	local baseOffset = if statsGui then GetStatsTextTop(statsGui) else 0
	if not statsRoot then
		local boundingCFrame, boundingSize = model:GetBoundingBox()
		baseOffset = boundingCFrame.Position.Y + boundingSize.Y / 2 - anchor.Position.Y
	end

	local billboard = template:Clone() :: BillboardGui
	billboard.Size = UDim2.fromScale(width, height)
	-- A small gap so the tail's point doesn't touch the name.
	billboard.StudsOffsetWorldSpace = Vector3.new(0, baseOffset + height / 2 + height * 0.1, 0)
	if statsGui then
		billboard.MaxDistance = statsGui.MaxDistance
	end
	billboard.Adornee = anchor

	local label = billboard.Body.Text
	label.Text = string.gsub(label.Text, TEXT_PLACEHOLDER, function()
		return text
	end)

	billboard.Parent = anchor
	return billboard
end

return HappyBubbleGui
