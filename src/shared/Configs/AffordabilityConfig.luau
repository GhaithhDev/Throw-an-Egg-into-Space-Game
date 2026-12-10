--[[
	AffordabilityConfig

	The "you can now afford X" cue: an info toast when a player's Cash first
	reaches the cost of the next thing a feature can sell them, plus the
	Shared/Assets/BillBoards/NoticeGui "!" over that feature's sign while it's
	affordable. Server half is AffordabilityService (edge-triggering + the
	toast), client half is AffordNoticeController (the "!").

	The two halves meet on one Player attribute per feature key,
	AttributeName(key): its value is the id of the affordable target (a trail/aura
	id, a level number as a string) or nil when nothing is affordable. An id
	rather than a boolean so the client can re-pop the mark when the target
	moves on after a purchase without the attribute ever going nil in between.

	Keys in use: "TreadmillUpgrade", "BaseUpgrade" (TreadmillService /
	PlotUpgradeService), "Trail", "Aura" (TrailsAndAurasService).
]]

local AffordabilityConfig = {}

AffordabilityConfig.ATTRIBUTE_PREFIX = "Affordable"

function AffordabilityConfig.AttributeName(key: string): string
	return AffordabilityConfig.ATTRIBUTE_PREFIX .. key
end

-- "!" billboard (AffordNoticeController). Side length of the "!" image in
-- studs (NoticeBillboard sizes the billboard around it), so each anchor
-- family gets its own size: the Hub shop signs' Anchor is ~18x8 studs, the
-- plot upgrade signs' ~5x3.
AffordabilityConfig.NOTICE_SIZE_SHOP = 5.4
AffordabilityConfig.NOTICE_SIZE_PLOT_SIGN = 3.15

-- Clearance in studs between the top of the anchor and the mark's bottom edge.
AffordabilityConfig.NOTICE_GAP = 0.5

-- Seconds the "!" takes to pop in (0 -> full size, Back easing) whenever a
-- new target becomes affordable - same feel as EggGuardsConfig.ALERT_NOTICE_POP_TIME.
AffordabilityConfig.NOTICE_POP_TIME = 0.25

return AffordabilityConfig
