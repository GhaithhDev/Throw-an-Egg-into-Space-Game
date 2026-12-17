--[[
	GuiScrollUtils

	Scrolling a ScrollingFrame to one of its children: the Food Shop's strip
	(sideways) and the Aura & Trail panel's lists (up and down). Also keeps a
	sideways card strip sized to its cards (the Food Shop's), a grid of cards
	filling its frame, and a list of pages each one window tall (the event
	shop's sections).
]]

local GuiScrollUtils = {}

-- Scrolls `list` so `child` sits at the start of its window - left edge for a
-- sideways list, top for an up-and-down one - as far as the canvas allows.
function GuiScrollUtils.ScrollTo(list: ScrollingFrame, child: GuiObject)
	local offset = child.AbsolutePosition - list.AbsolutePosition + list.CanvasPosition
	local furthest = (list.AbsoluteCanvasSize - list.AbsoluteWindowSize):Max(Vector2.zero)
	list.CanvasPosition = Vector2.new(math.clamp(offset.X, 0, furthest.X), math.clamp(offset.Y, 0, furthest.Y))
end

-- Keeps sideways strip `list` (with its UIListLayout and UIPadding) sized to
-- its cards, now and whenever its window or contents change. Scale gaps would
-- be measured against the canvas they widen, and AutomaticCanvasSize ignores
-- the cards' aspect-ratio width, so the gaps are pixels worked out from the
-- visible width (`gap` between cards and `edge` at both ends, as fractions of
-- it) and the canvas is set to what the layout actually takes.
function GuiScrollUtils.FitSidewaysStrip(list: ScrollingFrame, layout: UIListLayout, padding: UIPadding, gap: number, edge: number)
	local function fit()
		local window = list.AbsoluteWindowSize.X
		local edgePixels = math.floor(window * edge)
		layout.Padding = UDim.new(0, math.floor(window * gap))
		padding.PaddingLeft = UDim.new(0, edgePixels)
		padding.PaddingRight = UDim.new(0, edgePixels)
		list.CanvasSize = UDim2.fromOffset(layout.AbsoluteContentSize.X + edgePixels * 2, 0)
	end
	list:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(fit)
	layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fit)
	fit()
end

-- Keeps the cells of `layout` (a UIGridLayout in `grid`) sized so `columns`
-- by `rows` of them fill the grid exactly, `gap` apart (a fraction of its
-- width), so nothing in it can spill past its edges. Pixels, refitted
-- whenever the grid changes size: scale padding would be measured against
-- the cell, not the grid.
function GuiScrollUtils.FillGrid(grid: GuiObject, layout: UIGridLayout, columns: number, rows: number, gap: number)
	local function fit()
		local size = grid.AbsoluteSize
		local gapPixels = math.floor(size.X * gap)
		layout.CellPadding = UDim2.fromOffset(gapPixels, gapPixels)
		layout.CellSize = UDim2.fromOffset(
			math.max(math.floor((size.X - gapPixels * (columns - 1)) / columns), 0),
			math.max(math.floor((size.Y - gapPixels * (rows - 1)) / rows), 0)
		)
	end
	grid:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
end

-- Keeps `page`, a child of up-and-down `list`, exactly as tall as the list's
-- window less its UIPadding, so it fills the view and the next page is a
-- scroll away. Pixels: a scale height would be measured against the canvas
-- the pages themselves stretch.
function GuiScrollUtils.FitToWindowHeight(list: ScrollingFrame, page: GuiObject)
	local padding = list:FindFirstChildOfClass("UIPadding")
	local function fit()
		local inset = if padding then padding.PaddingTop.Offset + padding.PaddingBottom.Offset else 0
		page.Size = UDim2.new(page.Size.X.Scale, page.Size.X.Offset, 0, math.max(list.AbsoluteWindowSize.Y - inset, 0))
	end
	list:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(fit)
	fit()
end

return GuiScrollUtils
