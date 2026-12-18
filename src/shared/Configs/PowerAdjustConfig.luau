--[[
	PowerAdjustConfig

	The power adjuster (client UI/PowerAdjust, ported from Throw Food for
	Animals): HUD.PowerAdjust, opened from the gear next to the Power stat,
	lets a player throw with less than all of their Power to aim at a lower
	area. The slider runs along the peak height, not the Power number - each
	area gets the width on the bar that it has in the sky, however steep its
	Power cost (ThrowConfig.GetPowerForHeight).
]]

local PowerAdjustConfig = {}

-- The panel pops in (Back out) and shrinks away (Back in), from its UIScale.
PowerAdjustConfig.OPEN_TIME = 0.25 -- seconds
PowerAdjustConfig.CLOSE_TIME = 0.15 -- seconds
PowerAdjustConfig.OPEN_SOUND = "PopupOpen" -- SoundService.SFX name
PowerAdjustConfig.CLOSE_SOUND = "PopupClose" -- SoundService.SFX name

-- Dragged within this much of the right end (bar widths, 0..1), it snaps to
-- max - which then follows the player's Power as it grows.
PowerAdjustConfig.SNAP_TO_MAX = 0.015

-- While held, the knob grows to KNOB_GRAB_SCALE (times its size) over
-- KNOB_GRAB_TIME seconds.
PowerAdjustConfig.KNOB_GRAB_SCALE = 1.2
PowerAdjustConfig.KNOB_GRAB_TIME = 0.1

-- Dragging into another area ticks (SFX name), the pitch rising by
-- AREA_PITCH_STEP per area higher up, and the area name pops to AREA_POP
-- (times its size) and settles over AREA_POP_TIME seconds.
PowerAdjustConfig.AREA_SOUND = "UI_Tick"
PowerAdjustConfig.AREA_PITCH_STEP = 0.06
PowerAdjustConfig.AREA_POP = 1.15
PowerAdjustConfig.AREA_POP_TIME = 0.2
-- Played when Max puts a turned-down throw back to full Power (SFX name).
PowerAdjustConfig.MAX_SOUND = "Pop_Up_Sound"

-- Amount reads "<chosen> / <full Power>", the second part in this colour
-- (a RichText hex colour).
PowerAdjustConfig.TOTAL_COLOR = "#C8D2E6"

-- The gear sits this far right of the Power stat's text, in widths of the
-- Power stat.
PowerAdjustConfig.GEAR_GAP = 0.08

return PowerAdjustConfig
