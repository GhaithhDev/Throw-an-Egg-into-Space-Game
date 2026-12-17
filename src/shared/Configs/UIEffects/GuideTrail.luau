--!strict
--[[
	GuideTrail

	The line of arrows on the ground leading the player to a spot
	(GuideTrail, used by the tutorial). Each arrow is a clone of
	ReplicatedStorage.Shared.Assets.Tutorial.GuideArrow (a BillboardGui; its
	Size in studs and its image are set in Studio).
]]

return {
	-- Finding the floor under the target: studs above its top the check starts,
	-- and studs below its bottom it gives up.
	GroundProbe = { Above = 0.5, Below = 60 },
	Spacing = 3, -- studs between two arrows along the line
	Speed = 4, -- studs per second the arrows flow toward the target
	Height = 1.4, -- studs above the ground each arrow floats (about half its size, so the floor doesn't cut it)
	StartGap = 2.5, -- studs of clear ground left in front of the player's feet before the first arrow
	EndGap = 1, -- studs short of the target where the line stops
	MaxArrows = 80, -- most arrows ever shown; a line longer than Spacing x this stops short of the target until the player is closer
	FadeLength = 3, -- studs over which arrows fade in at the player's end and out at the target's end
	-- Every this many seconds the ground under the player is re-measured
	-- (one raycast); in between the last height is reused.
	GroundRefresh = 0.2,
	GroundProbeAbove = 3, -- studs above the feet that check starts from (so a step or ramp is still found)
	GroundProbeBelow = 12, -- studs below the feet it looks before falling back to the feet's height
}
