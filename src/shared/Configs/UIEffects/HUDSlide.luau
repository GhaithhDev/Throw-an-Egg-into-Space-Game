-- HUDSlideController: slides the HUD's elements off their nearest screen edge
-- instead of flipping HUD.Enabled, so a panel opening reads as the HUD stepping
-- aside. The ScreenGui is still disabled once the slide lands - that just happens
-- at the end of the animation rather than instead of one.
--
-- Directions pin the groups the way they were designed; anything not listed here
-- (and anything added in Studio later) has its direction derived from where it
-- sits on screen, and a "HideDirection" attribute on the element overrides both.
return {
	OutTime = 0.25, -- seconds to leave
	OutEasingStyle = Enum.EasingStyle.Quad, -- straight out, no overshoot to read past the edge
	OutEasingDirection = Enum.EasingDirection.In,

	InTime = 0.35, -- seconds to come back
	InEasingStyle = Enum.EasingStyle.Back, -- overshoots inwards and settles, same as the pain-point popup
	InEasingDirection = Enum.EasingDirection.Out,

	-- How far past the edge to park it, in scale. Covers effects that draw outside
	-- their host's bounds - RayBackground's container is a good deal larger than
	-- the button it follows.
	MarginScale = 0.05,

	-- Keyed by the top-level HUD child's name. Children of a Folder (which has no
	-- Position of its own) inherit its entry.
	-- One of Left/Right/Up/Down, or a corner: UpLeft/UpRight/DownLeft/DownRight.
	Directions = {
		LeftIcons = "Left",
		Monetization = "UpRight",
	},

	-- Outside [Low, High] on an axis counts as "near that edge" for a derived
	-- direction. An element near neither edge leaves by whichever is closest.
	DeriveEdgeLow = 0.35,
	DeriveEdgeHigh = 0.65,

	-- Left where they are.
	Skip = {
		-- RayBackground's CanvasGroup, parented beside its host rather than inside
		-- it. It already follows the host's Position, so moving it too would double
		-- every offset.
		RayContainer = true,
	},
}
