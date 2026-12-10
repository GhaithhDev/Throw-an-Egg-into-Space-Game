-- Icons falling through 3D space in front of the camera (client
-- Camera/CameraIconRain). Each icon is a clone of TEMPLATE_PATH: a thin
-- invisible part with an unlit image on both faces, which tumbles as it falls
-- at its own depth, so near icons are big and fast and far ones small and
-- slow. The rain moves with the camera, so it always covers the view.
--
-- A preset is started with CameraIconRain.Play(name) and stopped with
-- CameraIconRain.Stop(name). Any field a preset leaves out falls back to
-- Defaults.
local IconRainConfig = require(script.Parent.UIEffects.IconRain)

local CameraIconRainConfig = {}

-- Under ReplicatedStorage.Shared.Assets: a Part (Transparency 1, no
-- collisions) with SurfaceGuis "Front" and "Back", each holding an
-- ImageLabel "Image". Built in Studio.
CameraIconRainConfig.TEMPLATE_PATH = { "VFX", "CameraIconRainIcon" }

CameraIconRainConfig.Defaults = {
	Images = IconRainConfig.Presets.Money, -- each icon picks one at random
	Interval = 0.03, -- seconds between new icons
	FallTimeMin = 2.4, -- seconds for an icon to fall from above the view to below it, fastest
	FallTimeMax = 3.6, -- ... and slowest
	DepthMin = 15, -- studs in front of the camera, nearest an icon can fall
	DepthMax = 200, -- ... and furthest
	Size = 1.3, -- studs across an icon
	SizeJitter = 0.3, -- each icon is scaled by 1 +/- up to this much
	SpinMin = 90, -- degrees per second an icon tumbles, slowest
	SpinMax = 320, -- ... and fastest
	Sway = 0.06, -- how far an icon drifts sideways over its fall, as a fraction of the view's width
	Transparency = 0, -- image transparency (0 = solid)
	Brightness = 1.2, -- image brightness; above 1 glows a little in a dark sky
	Prewarm = 18, -- icons already mid-fall when it starts for a player joining mid-event
}

CameraIconRainConfig.Presets = {
	-- Golden Hour (client Events/GoldenHourEventController): coins for the
	-- whole event.
	GoldenHour = {},
}

return CameraIconRainConfig
