-- Tag a GuiObject "IconRain" and set an IconRainPreset attribute naming one of
-- the Presets below to have its icons drift down behind the element's contents
-- (see client UIEffects/IconRain). Each icon picks a random image from its
-- preset. The other fields can be overridden per element with an attribute of
-- the same name prefixed "IconRain", e.g. IconRainInterval = 0.2.
return {
	Presets = {
		Boost = { "rbxassetid://100974275509385" },
		Power = { "rbxassetid://100974275509385" },
		Money = { "rbxassetid://108701568917800", "rbxassetid://79110240248425", "rbxassetid://81206330782536" },
		Gamepasses = { "rbxassetid://105812458314052", "rbxassetid://134920387119752" },
		Rebirth = { "rbxassetid://133695472218490" },
		Playtime = { "rbxassetid://106702715360422" },
		Daily = { "rbxassetid://108470961834199" },	},

	Interval = 0.45, -- seconds between new icons
	FallTimeMin = 3.5, -- seconds for an icon to cross the element, fastest
	FallTimeMax = 5.5, -- ... and slowest
	Size = 0.16, -- icon size as a fraction of the element's height
	SizeJitter = 0.35, -- each icon is scaled by 1 +/- up to this much
	Spin = 90, -- degrees an icon turns over its fall, either direction
	Transparency = 0.55, -- icon image transparency
	Prewarm = 6, -- icons already mid-fall each time the element is shown
}
