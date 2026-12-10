--[[
	HideHUDController

	Tab or the Hide Gui icon (HideGuiButtonController) takes the whole HUD away -
	icons, stats, boosts, events. The icon follows Changed, so it shows "Show
	Gui" while hidden whichever side started the toggle.

	What that looks like is HUDSlideController's: each group slides off its
	nearest screen edge and back. This decides *whether* the HUD is up; it owns
	none of the animation, and every reason to hide goes through the same call,
	so there is no second way for the HUD to leave.

	On top of the player's own toggle sit named *holds*, for things that need the
	HUD out of the way whatever the player wants: PopupController takes one while
	a panel is open, the tutorial takes one while a step is active, and
	SetForcedHidden(true) is for a hold the player can't lift at all. While any
	hold is up the Hide Gui icon steps aside and Tab is ignored
	(HideGuiButtonController).

	A hold can name HUD groups it leaves up (SetHold's `keep`, top-level HUD
	child names): the tutorial's Treadmill step keeps Stats. A group stays up
	only while every hold keeps it, and never
	while the player has the HUD hidden.

	The HUD is hidden while the player asked for it OR any hold is up, so the two
	sides can't undo each other: releasing a hold restores whatever the player had
	chosen rather than forcing the HUD back on.

	Changed fires (playerHidden, held) whenever either side moves, for anything
	drawn outside the HUD that follows it (HideGuiButtonController).
]]

--//Services
local ReplicatedStorage = game.ReplicatedStorage

-- SetForcedHidden is this hold, plus refusing the player's own show.
local FORCED_HOLD = "Forced"

--//Pacakges
local Signal = require(ReplicatedStorage.Shared.Packages.Signal)
local HUDSlideController = require(script.Parent.HUDSlideController)
local UIRef = require(script.Parent.UIRef)
local isHidden = false -- the player's own toggle, not what's on screen (see IsHidden)
-- Each hold's kept groups (an empty set keeps nothing).
local holds: { [string]: { [string]: true } } = {}
local holdCount = 0
local isForced = false
local hud: ScreenGui? = nil
local HideHUDController = {}

-- (playerHidden: boolean, held: boolean): the player's own toggle, and whether
-- a hold (a panel, a cutscene, the tutorial) has the HUD away regardless.
HideHUDController.Changed = Signal.new()

-- Only Start needs this now, to read what the HUD was authored as - hiding it is
-- HUDSlideController's, and that resolves the HUD on its own. Kept lazy anyway:
-- Start is the one place here that may yield, so nothing else has to wait on it.
local function GetHud(): ScreenGui
	if not hud then
		hud = UIRef.HUD()
	end
	return hud :: ScreenGui
end

-- The groups every hold keeps; nil-free so an empty set means "hide them all".
local function KeptByAllHolds(): { [string]: true }
	local kept: { [string]: true }? = nil
	for _, keep in holds do
		if not kept then
			kept = table.clone(keep)
		else
			for name in kept do
				if not keep[name] then
					kept[name] = nil
				end
			end
		end
	end
	return kept or {}
end

local function applyVisibility()
	if isHidden or holdCount == 0 then
		HUDSlideController.SetShown(not isHidden)
	else
		HUDSlideController.SetShown(false, KeptByAllHolds())
	end
	HideHUDController.Changed:Fire(isHidden, holdCount > 0)
end

-- Pass nothing to flip, or true/false to set it outright.
function HideHUDController.ToggleHUD(hide: boolean?)
	local shouldHide = if hide == nil then not isHidden else hide
	if isForced and not shouldHide then
		return -- held hidden; only SetForcedHidden(false) lets it back
	end
	if shouldHide == isHidden then
		return
	end

	isHidden = shouldHide
	applyVisibility()
end

-- Holds the HUD hidden for as long as `key` is up, without touching the player's
-- own toggle. Keyed rather than counted so re-asserting the same hold (Open
-- called twice for one panel) doesn't need a matching number of releases.
-- `keep` names top-level HUD groups this hold leaves on screen. It is read only
-- when the hold is taken: to change it, release the hold and take it again.
function HideHUDController.SetHold(key: string, held: boolean, keep: { string }?)
	if (holds[key] ~= nil) == held then
		return
	end

	if held then
		local kept: { [string]: true } = {}
		for _, name in keep or {} do
			kept[name] = true
		end
		holds[key] = kept
		holdCount += 1
	else
		holds[key] = nil
		holdCount -= 1
	end

	applyVisibility()
end

function HideHUDController.SetForcedHidden(forced: boolean)
	if forced == isForced then
		return
	end
	isForced = forced
	HideHUDController.SetHold(FORCED_HOLD, forced)
end

-- The player's own toggle, without the holds.
function HideHUDController.IsHiddenByPlayer(): boolean
	return isHidden
end

-- Whether a hold has the HUD away, whatever the player chose.
function HideHUDController.IsHeld(): boolean
	return holdCount > 0
end

-- What's on screen, player toggle and holds together - not just the toggle.
function HideHUDController.IsHidden(): boolean
	return isHidden or holdCount > 0
end

function HideHUDController.Start(Controllers)
	-- Whatever the HUD was authored as, unless a hold already took it away before
	-- we got here - reading Enabled then would mistake someone else's hold for
	-- the player having pressed Tab, and make it stick. With no hold up, nothing
	-- has asked for a slide yet, so Enabled is still what Studio set.
	if holdCount == 0 then
		isHidden = not GetHud().Enabled
	end
	applyVisibility()

	-- The Hide Gui icon and its key live in HideGuiButtonController.
end

return HideHUDController
