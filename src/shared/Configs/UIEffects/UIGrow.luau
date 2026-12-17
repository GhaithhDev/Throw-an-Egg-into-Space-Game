-- Tag a GuiObject "UIGrow" to make it keep growing and shrinking back, a
-- "press me" pulse (see client UIEffects/UIGrow). Each field can be overridden
-- per element with an attribute of the same name prefixed "Grow", e.g. GrowBy = 1.5.
return {
    By = 1.2, -- peak UIScale multiplier
    GrowTime = 0.35, -- seconds to grow, and again to shrink back
    Interval = 0.4, -- seconds resting at normal size between pulses
}
