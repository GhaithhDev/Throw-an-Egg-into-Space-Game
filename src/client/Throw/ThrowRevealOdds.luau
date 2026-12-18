--!strict
--[[
	ThrowRevealOdds

	The "1 in X" odds of the reveal, as the player sees them
	(AreasConfig.GetShownOdds: the real hatch chance times the area's
	ODDS_SHOWN_MULTIPLIER, so later areas read rarer).

	During the spin (ThrowRevealSpin) a label over the silhouettes shows each
	decoy's odds in its rarity gradient. Each one punches in big and tilted to
	the side its silhouette swings from, so the numbers flick past with the
	animals. The animal won slams in as "1 in ???", uncoloured, and trembles
	until the camera pulls out, when it fades.

	On the card (ThrowRevealDetails) CountUp runs the real odds up from
	"1 in 1" with rising ticks, then pops, with sparks for long odds.

	Reads from StarterGui.ThrowGui:
	  SpinOdds   TextLabel over the spin (hidden when idle)
	  Reveal     Spark (hidden GuiBurst template), shared with the card
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local ThrowConfig = require(ReplicatedStorage.Shared.Configs.ThrowConfig)

--//Packages
local GuiBurst = require(ReplicatedStorage.Shared.Packages.GuiBurst)
local GuiFadeUtils = require(ReplicatedStorage.Shared.Packages.GuiFadeUtils)
local GuiScaleUtils = require(ReplicatedStorage.Shared.Packages.GuiScaleUtils)
local NumberFormat = require(ReplicatedStorage.Shared.Packages.NumberFormat)
local RarityGradient = require(ReplicatedStorage.Shared.Packages.RarityGradient)
local TweenUtils = require(ReplicatedStorage.Shared.Packages.TweenUtils)

--//Modules
local ThrowSounds = require(script.Parent.ThrowSounds)
local ThrowState = require(script.Parent.ThrowState)

local ThrowRevealOdds = {}

local spinLabel: TextLabel
local spinScale: UIScale
local spinFade: { GuiFadeUtils.FadableProperty }
local spinRotation: number -- as authored
local revealFrame: GuiObject
local spark: GuiObject

-- Bumped by every spin change, so a tremble or fade from an earlier one stops.
local generation = 0

-- "1 in 2,500" / "1 in 4.9M".
function ThrowRevealOdds.Text(odds: number): string
	local number = if odds < ThrowConfig.ODDS_COMMAS_BELOW then NumberFormat.WithCommas(odds) else NumberFormat.Format(odds)
	return (ThrowConfig.ODDS_TEXT:gsub("{odds}", number))
end

------------------------------------------------------------------------
-- The spin's label
------------------------------------------------------------------------

-- Back to its authored look, shown, with `text` in `rarity`'s gradient.
local function ResetSpin(text: string, rarity: string?)
	generation += 1
	for _, entry in spinFade do
		(entry.instance :: any)[entry.property] = entry.original
	end
	spinLabel.Text = text
	RarityGradient.Apply(spinLabel, rarity)
	spinLabel.Visible = true
end

-- Punches in from `pop` times its size and `tilt` degrees off, settling over
-- `duration` (Back Out).
local function Punch(pop: number, tilt: number, duration: number)
	spinScale.Scale = pop
	spinLabel.Rotation = spinRotation + tilt
	TweenUtils.Play(spinScale, duration, Enum.EasingStyle.Back, Enum.EasingDirection.Out, { Scale = 1 })
	TweenUtils.Play(spinLabel, duration, Enum.EasingStyle.Back, Enum.EasingDirection.Out, { Rotation = spinRotation })
end

-- A decoy flicking in: its odds, in its rarity, punched in from `side` (1 or
-- -1, the side its silhouette swings in from).
function ThrowRevealOdds.ShowDecoy(area: string, animalName: string, side: number)
	local odds = AreasConfig.GetShownOdds(area, animalName)
	if not odds then
		return
	end
	ResetSpin(ThrowRevealOdds.Text(odds), AnimalsConfig.GetRarity(animalName))
	Punch(ThrowConfig.REVEAL_ODDS_FLICK_POP, ThrowConfig.REVEAL_ODDS_FLICK_TILT * side, ThrowConfig.REVEAL_SPIN_POP_TIME)
end

-- Trembles the label in place until the spin moves on.
local function Tremble(mine: number)
	task.spawn(function()
		local started = os.clock()
		while generation == mine and ThrowState.Is("Reveal") do
			local shake = math.sin((os.clock() - started) * ThrowConfig.REVEAL_ODDS_TREMBLE_SPEED * math.pi * 2)
			-- Only once the slam has settled, so the two don't fight.
			if os.clock() - started >= ThrowConfig.REVEAL_ODDS_LAND_POP_TIME then
				spinLabel.Rotation = spinRotation + shake * ThrowConfig.REVEAL_ODDS_TREMBLE
			end
			RunService.RenderStepped:Wait()
		end
	end)
end

-- The animal won landing, still a silhouette: "1 in ???" slams in and
-- trembles.
function ThrowRevealOdds.ShowHidden()
	ResetSpin(ThrowConfig.ODDS_HIDDEN_TEXT, nil)
	Punch(ThrowConfig.REVEAL_ODDS_LAND_POP, 0, ThrowConfig.REVEAL_ODDS_LAND_POP_TIME)
	Tremble(generation)
end

-- Fades the spin's label out (the pull-out starting).
function ThrowRevealOdds.FadeSpin()
	if not spinLabel.Visible then
		return
	end
	generation += 1
	local mine = generation
	spinLabel.Rotation = spinRotation
	local fades = GuiFadeUtils.TweenFadableProperties(spinFade, function()
		return 1
	end, ThrowConfig.REVEAL_ODDS_FADE_TIME)
	if fades[1] then
		fades[1].Completed:Once(function(state)
			if state == Enum.PlaybackState.Completed and generation == mine then
				spinLabel.Visible = false
			end
		end)
	end
end

------------------------------------------------------------------------
-- The card's count-up
------------------------------------------------------------------------

local function Sparks(label: GuiObject, color: Color3)
	spark.BackgroundColor3 = color
	if spark:IsA("ImageLabel") then
		spark.ImageColor3 = color
	end
	GuiBurst.Play(spark, revealFrame, label.Position, { Count = ThrowConfig.REVEAL_ODDS_SPARKS, Distance = ThrowConfig.REVEAL_ODDS_SPARK_DISTANCE })
end

-- Counts `label` up from "1 in 1" to `odds` (quick, then settling), ticking
-- higher as it goes, then pops it - with `color` sparks for long odds. Yields
-- until it lands; stops early once the reveal ends.
function ThrowRevealOdds.CountUp(label: TextLabel, odds: number, color: Color3)
	local duration = ThrowConfig.REVEAL_ODDS_COUNT_TIME
	local started = os.clock()
	local nextTick = 0
	while ThrowState.Is("Reveal") do
		local elapsed = os.clock() - started
		local progress = math.min(elapsed / duration, 1)
		local eased = TweenUtils.Ease(progress, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		label.Text = ThrowRevealOdds.Text(if progress < 1 then math.max(1, math.floor(odds * eased)) else odds)
		if progress >= 1 then
			break
		end
		if elapsed >= nextTick then
			nextTick = elapsed + ThrowConfig.REVEAL_ODDS_TICK_INTERVAL
			ThrowSounds.Play(ThrowConfig.REVEAL_ODDS_COUNT_SOUND, ThrowSounds.PitchAt(ThrowConfig.REVEAL_ODDS_TICK_PITCH, progress))
		end
		RunService.RenderStepped:Wait()
	end
	if not ThrowState.Is("Reveal") then
		return
	end

	local scale = GuiScaleUtils.Ensure(label)
	scale.Scale = ThrowConfig.REVEAL_ODDS_DONE_POP
	TweenUtils.Play(scale, ThrowConfig.REVEAL_ODDS_DONE_POP_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out, { Scale = 1 })
	ThrowSounds.Play(ThrowConfig.REVEAL_ODDS_DONE_SOUND)
	if odds >= ThrowConfig.REVEAL_ODDS_SPARKS_FROM then
		Sparks(label, color)
	end
end

------------------------------------------------------------------------

function ThrowRevealOdds.Bind(gui: ScreenGui, frame: GuiObject)
	spinLabel = gui:WaitForChild("SpinOdds") :: TextLabel
	spinScale = GuiScaleUtils.Ensure(spinLabel)
	spinFade = GuiFadeUtils.CollectFadableProperties(spinLabel)
	spinRotation = spinLabel.Rotation
	revealFrame = frame
	spark = frame:WaitForChild("Spark") :: GuiObject
	ThrowRevealOdds.Hide()
end

-- Hides the spin's label at once (the sequence ending).
function ThrowRevealOdds.Hide()
	generation += 1
	if spinLabel then
		spinLabel.Visible = false
		spinLabel.Rotation = spinRotation
		spinScale.Scale = 1
	end
end

return ThrowRevealOdds
