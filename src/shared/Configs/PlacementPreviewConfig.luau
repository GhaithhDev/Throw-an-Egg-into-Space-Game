local PlacementPreviewConfig = {}

-- Floor applied to every part/decal of the ghost copy - parts the template
-- already authored as more transparent (or fully invisible) keep their own.
PlacementPreviewConfig.GHOST_TRANSPARENCY = 0.5

-- Tint: green when a click right now would be accepted by the server, red
-- when it would be refused (edge of the base, too close to another egg, base
-- full). Blended into each part's own Color rather than drawn with a
-- Highlight - a Highlight renders nothing on a part that isn't fully opaque,
-- which the ghost never is. TINT_AMOUNT 0 = template's colors, 1 = flat tint.
PlacementPreviewConfig.VALID_COLOR = Color3.fromRGB(80, 255, 110)
PlacementPreviewConfig.INVALID_COLOR = Color3.fromRGB(255, 70, 70)
PlacementPreviewConfig.TINT_AMOUNT = 0.55

-- How far the egg ghost's footprint disc (Assets.PlacementFootprint) floats
-- above the ground, so it doesn't z-fight with the base floor.
PlacementPreviewConfig.FOOTPRINT_LIFT = 0.05

-- The discs under eggs already growing in the base that aren't in the way of
-- the hovered spot (the ones that are use INVALID_COLOR).
PlacementPreviewConfig.NEIGHBOR_FOOTPRINT_COLOR = Color3.fromRGB(255, 255, 255)

-- Same reach as PlaceEggController/PlaceAnimalController's click raycast, so
-- the preview never shows somewhere a click couldn't reach.
PlacementPreviewConfig.RAYCAST_DISTANCE = 500

return PlacementPreviewConfig
