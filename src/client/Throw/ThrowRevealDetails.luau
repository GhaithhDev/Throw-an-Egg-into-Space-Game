--!strict
--[[
	ThrowRevealDetails

	The rest of the reveal card (port of Throw Food's ThrowRevealDetails).
	While the zoom plays only Skip ("Tap to skip") shows under the name; once
	the name is spelled out it goes and the rest comes in one after another
	(REVEAL_DETAIL_STAGGER apart):
	  Rarity    fades in under the name in its rarity gradient
	  Odds      beside it, at the same time: "1 in X", counting up from
	            "1 in 1" in the rarity gradient (ThrowRevealOdds.CountUp)
	  Income    pops in and counts up from $0 to the animal's $/s
	  Size      pops in: the size tier and roll ("LARGE x3.4") in the tier's
	            colour
	  New       badge, only the first time this animal's been had: bursts in
	            from nothing, spinning into its designed tilt, with sparks
	  Continue  fades in, then keeps breathing until the card goes

	Reads from StarterGui.ThrowGui:
	  Reveal   Rarity, Odds, Income, Size, Continue, Skip (TextLabels); New (badge
	           Frame, centre-anchored); Spark (hidden GuiBurst template)
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local ThrowConfig = require(ReplicatedStorage.Shared.Configs.ThrowConfig)

--//Packages
local GuiBurst = require(ReplicatedStorage.Shared.Packages.GuiBurst)
local GuiCountUp = require(ReplicatedStorage.Shared.Packages.GuiCountUp)
local GuiFadeUtils = require(ReplicatedStorage.Shared.Packages.GuiFadeUtils)
local GuiScaleUtils = require(ReplicatedStorage.Shared.Packages.GuiScaleUtils)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local RarityGradient = require(ReplicatedStorage.Shared.Packages.RarityGradient)
local TweenUtils = require(ReplicatedStorage.Shared.Packages.TweenUtils)

--//Modules
local ThrowRevealOdds = require(script.Parent.ThrowRevealOdds)
local ThrowSounds = require(script.Parent.ThrowSounds)
local ThrowState = require(script.Parent.ThrowState)

local ThrowRevealDetails = {}

type Element = {
	Gui: GuiObject,
	Scale: UIScale,
	Fade: { GuiFadeUtils.FadableProperty },
	Rotation: number, -- as designed
}

local revealFrame: GuiObject
local spark: GuiObject
local rarityElement: Element
local odds: Element
local income: Element
local size: Element
local new: Element
local continue: Element
local skip: Element

local tweens: { Tween } = {}

local function Track(tween: Tween): Tween
	table.insert(tweens, tween)
	return tween
end

local function CancelTweens()
	for _, tween in tweens do
		tween:Cancel()
	end
	table.clear(tweens)
end

local function Element(name: string): Element
	local gui = revealFrame:WaitForChild(name) :: GuiObject
	return {
		Gui = gui,
		Scale = GuiScaleUtils.Ensure(gui),
		Fade = GuiFadeUtils.CollectFadableProperties(gui),
		Rotation = gui.Rotation,
	}
end

-- Back to its designed look, hidden.
local function Reset(element: Element)
	element.Gui.Visible = false
	element.Gui.Rotation = element.Rotation
	element.Scale.Scale = 1
	for _, entry in element.Fade do
		(entry.instance :: any)[entry.property] = entry.original
	end
end

-- Grows in from nothing, overshooting a little.
local function PopIn(element: Element, duration: number): Tween
	element.Gui.Visible = true
	element.Scale.Scale = 0
	return Track(TweenUtils.Play(element.Scale, duration, Enum.EasingStyle.Back, Enum.EasingDirection.Out, { Scale = 1 }))
end

-- Fades from clear to its designed look (or back out, hiding it after).
local function Fade(element: Element, visible: boolean, duration: number)
	if visible then
		GuiFadeUtils.SnapFadableProperties(element.Fade, 1)
		element.Gui.Visible = true
	end
	local fades = GuiFadeUtils.TweenFadableProperties(element.Fade, function(entry)
		return if visible then entry.original else 1
	end, duration)
	for _, fade in fades do
		Track(fade)
	end
	if not visible and fades[1] then
		fades[1].Completed:Once(function(state)
			if state == Enum.PlaybackState.Completed then
				Reset(element)
			end
		end)
	end
end

local function Sparks(origin: UDim2, color: Color3, count: number, distance: number)
	spark.BackgroundColor3 = color
	if spark:IsA("ImageLabel") then
		spark.ImageColor3 = color
	end
	GuiBurst.Play(spark, revealFrame, origin, { Count = count, Distance = distance })
end

local function ShowRarity(rarity: string?)
	local label = rarityElement.Gui :: TextLabel
	label.Text = rarity or ""
	RarityGradient.Apply(label, rarity)
	Fade(rarityElement, true, ThrowConfig.REVEAL_RARITY_FADE_TIME)
end

-- The real odds, counting up (no line for an animal its area doesn't list).
local function ShowOdds(result: ThrowConfig.Result, rarity: string?)
	local shown = AreasConfig.GetShownOdds(result.Area, result.AnimalName)
	if not shown then
		return
	end
	local label = odds.Gui :: TextLabel
	label.Text = ThrowRevealOdds.Text(1)
	RarityGradient.Apply(label, rarity)
	Fade(odds, true, ThrowConfig.REVEAL_RARITY_FADE_TIME)
	task.spawn(ThrowRevealOdds.CountUp, label, shown, RarityGradient.Color(rarity))
end

local function FormatIncome(moneyPerSecond: number): string
	return (ThrowConfig.REVEAL_INCOME_TEXT:gsub("{money}", NumberFormat.Format(moneyPerSecond)))
end

-- Counts the income label up from 0 to `target`, quick then settling.
local function CountUp(target: number)
	GuiCountUp.Run(income.Gui :: TextLabel, target, ThrowConfig.REVEAL_INCOME_COUNT_TIME, FormatIncome, function()
		return ThrowState.Is("Reveal")
	end)
end

local function ShowIncome(moneyPerSecond: number)
	(income.Gui :: TextLabel).Text = FormatIncome(0)
	PopIn(income, ThrowConfig.REVEAL_INCOME_POP_TIME)
	ThrowSounds.Play(ThrowConfig.REVEAL_INCOME_SOUND)
	task.spawn(CountUp, moneyPerSecond)
end

local function ShowSize(roll: number)
	local tier = AnimalsConfig.GetSizeTier(roll)
	local label = size.Gui :: TextLabel
	label.Text = ThrowConfig.REVEAL_SIZE_TEXT
		:gsub("{tier}", string.upper(tier.Name))
		:gsub("{roll}", string.format("%.1f", roll))
	label.TextColor3 = tier.Color
	PopIn(size, ThrowConfig.REVEAL_SIZE_POP_TIME)
	ThrowSounds.Play(ThrowConfig.REVEAL_SIZE_SOUND)
end

-- Bursts the badge in from nothing, overshooting, spinning REVEAL_BADGE_SPIN
-- degrees into its designed tilt, with sparks.
local function BurstBadge(element: Element, color: Color3, sound: string)
	local gui = element.Gui
	gui.Rotation = element.Rotation - ThrowConfig.REVEAL_BADGE_SPIN
	PopIn(element, ThrowConfig.REVEAL_BADGE_TIME)
	local info = TweenInfo.new(ThrowConfig.REVEAL_BADGE_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	Track(TweenService:Create(gui, info, { Rotation = element.Rotation })):Play()
	Sparks(gui.Position, color, ThrowConfig.REVEAL_BADGE_SPARKS, 0.25)
	ThrowSounds.Play(sound)
end

-- Fades in, then breathes.
local function ShowContinue()
	Fade(continue, true, ThrowConfig.REVEAL_CONTINUE_FADE_TIME)
	ThrowSounds.Play(ThrowConfig.REVEAL_CONTINUE_SOUND)
	local pulse = TweenInfo.new(ThrowConfig.REVEAL_CONTINUE_PULSE_TIME / 2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
	Track(TweenService:Create(continue.Scale, pulse, { Scale = ThrowConfig.REVEAL_CONTINUE_PULSE })):Play()
end

local function Stagger(): boolean
	task.wait(ThrowConfig.REVEAL_DETAIL_STAGGER)
	return ThrowState.Is("Reveal")
end

function ThrowRevealDetails.Bind(frame: GuiObject)
	revealFrame = frame
	spark = frame:WaitForChild("Spark") :: GuiObject
	rarityElement = Element("Rarity")
	odds = Element("Odds")
	income = Element("Income")
	size = Element("Size")
	new = Element("New")
	continue = Element("Continue")
	skip = Element("Skip")
	spark.Visible = false
	ThrowRevealDetails.Hide()
end

function ThrowRevealDetails.Hide()
	CancelTweens()
	for _, element in { rarityElement, odds, income, size, new, continue, skip } do
		Reset(element)
	end
end

-- "Tap to skip", while the zoom plays.
function ThrowRevealDetails.ShowSkip()
	Fade(skip, true, ThrowConfig.REVEAL_SKIP_FADE_TIME)
end

function ThrowRevealDetails.HideSkip()
	if skip.Gui.Visible then
		Fade(skip, false, ThrowConfig.REVEAL_SKIP_FADE_TIME)
	end
end

-- Brings the details in one after another. Yields until Continue is up;
-- returns false if the reveal ended first.
function ThrowRevealDetails.Show(result: ThrowConfig.Result): boolean
	local rarity = AnimalsConfig.GetRarity(result.AnimalName)
	ShowRarity(rarity)
	ShowOdds(result, rarity)
	if not Stagger() then
		return false
	end
	ShowIncome(result.MoneyPerSecond)
	if not Stagger() then
		return false
	end
	ShowSize(result.Roll)
	if not Stagger() then
		return false
	end
	if result.IsNew then
		BurstBadge(new, RarityGradient.Color(rarity), ThrowConfig.REVEAL_NEW_SOUND)
		if not Stagger() then
			return false
		end
	end
	ShowContinue()
	return true
end

return ThrowRevealDetails
