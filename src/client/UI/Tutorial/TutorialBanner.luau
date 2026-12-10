--!strict
--[[
	TutorialBanner

	The tutorial's card at the top of the screen: a step badge ("STEP 2/9"),
	an icon for the step and its instruction. Each new step pops it in. Whether
	it shows (not under a popup) is TutorialController's call.

	Reads from StarterGui.Tutorial: Banner (a CanvasGroup), Banner.Title,
	Banner.StepBadge.Counter, Banner.StepIcon.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local TutorialConfig = require(ReplicatedStorage.Shared.Configs.TutorialConfig)

--//Packages
local GuiScaleUtils = require(ReplicatedStorage.Shared.Packages.GuiScaleUtils)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Controllers
local UIRef = require(script.Parent.Parent.UIRef)

local TutorialBanner = {}

--//UI
local banner: GuiObject? = nil
local title: TextLabel? = nil
local counter: TextLabel? = nil
local icon: ImageLabel? = nil

-- Yields until the banner has replicated. Call from Start, not Init.
function TutorialBanner.Await()
	local found = UIRef.Await({ "Tutorial", "Banner" }) :: GuiObject
	title = found:WaitForChild("Title") :: TextLabel
	counter = found:WaitForChild("StepBadge"):WaitForChild("Counter") :: TextLabel
	icon = found:WaitForChild("StepIcon") :: ImageLabel
	found.Visible = false
	banner = found
end

-- Fills the banner in for step `index` of `total` and pops it in.
function TutorialBanner.ShowStep(sectionName: string, index: number, total: number)
	if not banner or not title or not counter or not icon then
		return
	end
	counter.Text = TextTemplate.Fill(TutorialConfig.StepCounterText, { index = index, total = total })
	icon.Image = TutorialConfig.StepIcons[sectionName] or TutorialConfig.DefaultStepIcon
	title.Text = TutorialConfig.Text[sectionName] or sectionName
	banner.Visible = true
	GuiScaleUtils.Pop(banner, TutorialConfig.BannerPopFrom, TutorialConfig.BannerPopTime)
end

-- Replaces the instruction without re-popping the banner (the WaitEgg
-- countdown, the "close the shop" line).
function TutorialBanner.SetTitle(text: string)
	if title then
		title.Text = text
	end
end

function TutorialBanner.SetVisible(visible: boolean)
	if banner then
		banner.Visible = visible
	end
end

-- Takes the whole banner gui off screen without touching the step, for a
-- full-screen panel (the Flappy Bird mini game): the banner sits in its own
-- ScreenGui above Main, so it would otherwise cover it.
function TutorialBanner.SetHidden(hidden: boolean)
	UIRef.OnReady({ "Tutorial" }, function(gui)
		(gui :: ScreenGui).Enabled = not hidden
	end)
end

return TutorialBanner
