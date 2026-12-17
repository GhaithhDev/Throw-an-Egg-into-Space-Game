--[[
	ThrowRevealName

	The animal's name on the reveal card, spelled out while the camera pulls
	out: it starts as one "_" per letter in plain white ("Chicken" ->
	"_______"), and fills in a letter at a time, each one ticking a little
	higher and popping the name. On the last letter it takes its rarity
	gradient and pops big, bursting sparks in the rarity's colour.

	Reads from StarterGui.ThrowGui:
	  Reveal   AnimalName (TextLabel), Spark (hidden GuiBurst template)
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Configs
local ThrowConfig = require(ReplicatedStorage.Shared.Configs.ThrowConfig)

--//Packages
local GuiBurst = require(ReplicatedStorage.Shared.Packages.GuiBurst)
local GuiScaleUtils = require(ReplicatedStorage.Shared.Packages.GuiScaleUtils)
local RarityGradient = require(ReplicatedStorage.Shared.Packages.RarityGradient)
local TweenUtils = require(ReplicatedStorage.Shared.Packages.TweenUtils)

--//Modules
local ThrowSounds = require(script.Parent.ThrowSounds)
local ThrowState = require(script.Parent.ThrowState)

local HIDDEN_LETTER = "_"

local ThrowRevealName = {}

local revealFrame: GuiObject
local nameLabel: TextLabel
local nameScale: UIScale
local spark: GuiObject
local popTween: Tween? = nil

local function Letters(name: string): { string }
	local letters = {}
	for _, code in utf8.codes(name) do
		table.insert(letters, utf8.char(code))
	end
	return letters
end

-- `letters` with all but the first `shown` (spaces aside) as HIDDEN_LETTER.
local function Masked(letters: { string }, shown: number): string
	local out, count = {}, 0
	for _, letter in letters do
		if letter == " " then
			table.insert(out, letter)
		else
			count += 1
			table.insert(out, if count <= shown then letter else HIDDEN_LETTER)
		end
	end
	return table.concat(out)
end

local function CountLetters(letters: { string }): number
	local count = 0
	for _, letter in letters do
		if letter ~= " " then
			count += 1
		end
	end
	return count
end

-- Pops the name to `peak` and springs it back.
local function Pop(peak: number, duration: number)
	if popTween then
		popTween:Cancel()
	end
	nameScale.Scale = peak
	popTween = TweenUtils.Play(nameScale, duration, Enum.EasingStyle.Back, Enum.EasingDirection.Out, { Scale = 1 })
end

-- Letter `index` of `count` going up: the next one shown, a tick pitched
-- along REVEAL_LETTER_PITCH, a small pop.
local function ShowLetter(letters: { string }, index: number, count: number)
	nameLabel.Text = Masked(letters, index)
	local pitch = ThrowConfig.REVEAL_LETTER_PITCH
	local alpha = if count > 1 then (index - 1) / (count - 1) else 1
	ThrowSounds.Play(ThrowConfig.REVEAL_LETTER_SOUND, pitch.Min + (pitch.Max - pitch.Min) * alpha)
	Pop(ThrowConfig.REVEAL_LETTER_POP, ThrowConfig.REVEAL_LETTER_POP_TIME)
end

-- Sparks out of the name in `color`. GuiBurst clones the template as styled,
-- so it's tinted first.
local function BurstSparks(color: Color3)
	spark.BackgroundColor3 = color
	if spark:IsA("ImageLabel") then
		spark.ImageColor3 = color
	end
	GuiBurst.Play(spark, revealFrame, nameLabel.Position, { Count = ThrowConfig.REVEAL_NAME_SPARKS, Distance = 0.7 })
end

function ThrowRevealName.Bind(frame: GuiObject)
	revealFrame = frame
	nameLabel = frame:WaitForChild("AnimalName") :: TextLabel
	spark = frame:WaitForChild("Spark") :: GuiObject
	nameScale = GuiScaleUtils.Ensure(nameLabel)
	spark.Visible = false
end

-- All dashes, white.
function ThrowRevealName.Reset(name: string)
	if popTween then
		popTween:Cancel()
		popTween = nil
	end
	RarityGradient.Clear(nameLabel)
	nameScale.Scale = 1
	nameLabel.Text = Masked(Letters(name), 0)
end

-- Holds until `at` (os.clock) or a skip. Returns whether it was skipped.
local function WaitUntil(at: number, skipped: () -> boolean): boolean
	while os.clock() < at do
		if skipped() then
			return true
		end
		RunService.Heartbeat:Wait()
	end
	return skipped()
end

-- Spells `name` out evenly over `duration`, the last letter landing at the
-- end - or all of it at once as soon as `skipped` says so. Yields; returns
-- false if the reveal ended first.
function ThrowRevealName.Spell(name: string, duration: number, skipped: () -> boolean): boolean
	local letters = Letters(name)
	local count = CountLetters(letters)
	local startedAt = os.clock()
	for index = 1, count do
		local skip = WaitUntil(startedAt + duration * index / count, skipped)
		if not ThrowState.Is("Reveal") then
			return false
		end
		ShowLetter(letters, if skip then count else index, count)
		if skip then
			break
		end
	end
	return true
end

-- The full name lands: its rarity gradient, a big pop, sparks.
function ThrowRevealName.Complete(rarity: string?)
	RarityGradient.Apply(nameLabel, rarity)
	Pop(ThrowConfig.REVEAL_NAME_POP, ThrowConfig.REVEAL_NAME_POP_TIME)
	BurstSparks(RarityGradient.Color(rarity))
end

return ThrowRevealName
