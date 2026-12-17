-- Black circle screen transition (see client UIEffects/CircleTransition). How
-- long each use takes is the caller's (its own system's config); this is only
-- the look.
return {
	-- The circle's full diameter, in screen diagonals - a little over 1 so its
	-- curved edge clears the corners.
	COVER_DIAMETER = 1.05,
	-- Growing: slow off the mark, fast to finish, so the last of the screen
	-- snaps shut.
	GROW_STYLE = Enum.EasingStyle.Quad,
	GROW_DIRECTION = Enum.EasingDirection.In,
	-- Shrinking back to nothing: the mirror of the grow - quick to open up,
	-- easing out as it vanishes into the middle.
	SHRINK_STYLE = Enum.EasingStyle.Quad,
	SHRINK_DIRECTION = Enum.EasingDirection.Out,
}
