--[[
	ThrowAreaBanner

	Names the area the flying egg is in. As it crosses into one, that
	area's banner slides down into place and fades in, holds, then slides on
	down and fades out, with AREA_SOUND pitched up the further out the area
	is. A new crossing cuts the showing banner short, so a high throw flicks
	through every area it passes and the last one - where it hits - stays.

	The banners are the ones the old WalkInAreaController showed when the
	player walked into an area; here the player never does, the egg does.

	Reads from StarterGui.ThrowGui:
	  AreaBanners   Folder of Frames, one per AreasConfig.AreaOrder key
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)
local ThrowConfig = require(ReplicatedStorage.Shared.Configs.ThrowConfig)

--//Packages
local GuiFadeUtils = require(ReplicatedStorage.Shared.Packages.GuiFadeUtils)
local TweenUtils = require(ReplicatedStorage.Shared.Packages.TweenUtils)

--//Modules
local ThrowSounds = require(script.Parent.ThrowSounds)

local ThrowAreaBanner = {}

type Banner = {
	Frame: GuiObject,
	RestPosition: UDim2,
	Fadable: { GuiFadeUtils.FadableProperty },
}

local banners: { [string]: Banner } = {}
local currentArea: string? = nil
local showing: Banner? = nil
local tweens: { Tween } = {}
-- Bumped by every new banner and by Hide, so a banner's own thread can tell
-- it's been cut short after each wait.
local generation = 0

local function CancelTweens()
	for _, tween in tweens do
		tween:Cancel()
	end
	table.clear(tweens)
end

local function Reset(banner: Banner)
	banner.Frame.Visible = false
	banner.Frame.Position = banner.RestPosition
	GuiFadeUtils.SnapFadableProperties(banner.Fadable, 1)
end

-- Slides `banner` to `position` and fades it to its own look (`fadeIn`) or
-- away, over `duration`.
local function Animate(banner: Banner, position: UDim2, fadeIn: boolean, duration: number)
	table.insert(tweens, TweenUtils.Play(banner.Frame, duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, { Position = position }))
	local fades = GuiFadeUtils.TweenFadableProperties(banner.Fadable, function(entry)
		return if fadeIn then entry.original else 1
	end, duration)
	table.move(fades, 1, #fades, #tweens + 1, tweens)
end

-- Waits `seconds`; false if another banner (or Hide) took over meanwhile.
local function WaitStill(seconds: number, myGeneration: number): boolean
	task.wait(seconds)
	return generation == myGeneration
end

local function Play(banner: Banner)
	generation += 1
	local myGeneration = generation
	CancelTweens()
	if showing then
		Reset(showing)
	end
	showing = banner

	local slide = UDim2.fromScale(0, ThrowConfig.BANNER_SLIDE)
	banner.Frame.Position = banner.RestPosition - slide
	GuiFadeUtils.SnapFadableProperties(banner.Fadable, 1)
	banner.Frame.Visible = true
	Animate(banner, banner.RestPosition, true, ThrowConfig.BANNER_IN_TIME)
	if not WaitStill(ThrowConfig.BANNER_IN_TIME + ThrowConfig.BANNER_HOLD_TIME, myGeneration) then
		return
	end

	Animate(banner, banner.RestPosition + slide, false, ThrowConfig.BANNER_OUT_TIME)
	if not WaitStill(ThrowConfig.BANNER_OUT_TIME, myGeneration) then
		return
	end
	Reset(banner)
	showing = nil
end

local function PlaySound(area: string)
	local index = AreasConfig.GetAreaIndex(area) or 1
	ThrowSounds.Play(ThrowConfig.AREA_SOUND, 1 + (index - 1) * ThrowConfig.AREA_PITCH_STEP)
end

function ThrowAreaBanner.Bind(gui: ScreenGui)
	local folder = gui:WaitForChild("AreaBanners")
	for _, area in AreasConfig.AreaOrder do
		local frame = folder:FindFirstChild(area)
		if not (frame and frame:IsA("GuiObject")) then
			warn(`[ThrowAreaBanner] ThrowGui.AreaBanners has no frame for "{area}"`)
			continue
		end
		local banner = { Frame = frame, RestPosition = frame.Position, Fadable = GuiFadeUtils.CollectFadableProperties(frame) }
		banners[area] = banner
		Reset(banner)
	end
end

-- Call every frame with the area the egg is in; shows a
-- banner each time that changes.
function ThrowAreaBanner.Enter(area: string?)
	if area == currentArea then
		return
	end
	currentArea = area
	local banner = area and banners[area]
	if banner then
		PlaySound(area :: string)
		task.spawn(Play, banner)
	end
end

function ThrowAreaBanner.Hide()
	generation += 1
	CancelTweens()
	if showing then
		Reset(showing)
		showing = nil
	end
	currentArea = nil
end

return ThrowAreaBanner
