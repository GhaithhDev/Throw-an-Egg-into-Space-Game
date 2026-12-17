local PlotConfig = {}

PlotConfig.OWNER_ATTRIBUTE = "Owner"
-- Client-only attribute HidePetsController puts on each part it hides, holding
-- the part's own Transparency so showing the pet again restores it exactly.
PlotConfig.HIDDEN_PET_TRANSPARENCY_ATTRIBUTE = "HidePetsOriginalTransparency"
PlotConfig.UNOWNED_OWNER_ID = 0
PlotConfig.DEFAULT_UPGRADE_LEVEL = "1"

PlotConfig.ICON_EDGE_PADDING = 15
PlotConfig.ICON_ACTION_DEBOUNCE = 0.5
PlotConfig.ICON_TWEEN_INFO = TweenInfo.new(0.4)
PlotConfig.ICON_SIZE = UDim2.fromScale(20, 20)
PlotConfig.ICON_HIDDEN_SIZE = UDim2.fromOffset(0, 0)
PlotConfig.ICON_WORLD_OFFSET = Vector3.new(0, -5, 0)

-- How far above the base's bounding box the player still counts as in it
-- (PlotController.InBaseChanged).
PlotConfig.IN_BASE_HEIGHT_PADDING = 10

-- Studs kept clear from the base's bounding-box edge - a placement click that
-- lands inside the raw bounding box but within this distance of its edge is
-- still rejected (AnimalsService.IsWithinBase, PlacementPreviewController).
PlotConfig.BASE_EDGE_PADDING = 3

return PlotConfig
