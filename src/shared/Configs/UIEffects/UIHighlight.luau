-- UIHighlightController: dims the screen except one GuiObject and draws a rectangle
-- around it. The dark layer is a huge Border UIStroke on the hole frame, so the dim, the
-- hole and the rectangle are one shape that moves together.
return {
	DisplayOrder = 160, -- above Main/HUD (0), topbar (10), ObjectiveIndicator (140), PowerCollect (150); below confetti (199)
	DarkTransparency = 0.45, -- of the dark layer outside the hole; higher = slighter
	Padding = 8, -- px between the element and the hole's edge (Highlight Options.Padding overrides)
	CornerRadius = 12, -- px, hole and rectangle corners
	StrokeThickness = 3, -- px, the rectangle around the hole
	StrokeColor = Color3.fromRGB(255,255,255), -- rectangle colour (Options.Color overrides)
	MoveTime = 0.35, -- seconds for the rectangle to slide / resize onto a new or moved element
	MoveEasingStyle = Enum.EasingStyle.Quad, -- a visible glide; Quint covered most of the way in the first frames
	MoveEasingDirection = Enum.EasingDirection.Out,
	FadeTime = 0.25, -- seconds to fade the overlay in / out
	AppearExpand = 40, -- px per side the rectangle starts larger when the overlay first appears, shrinking onto the element (0 = none)
}
