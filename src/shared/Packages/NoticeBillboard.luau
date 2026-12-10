--!strict
--[[
	NoticeBillboard

	Sizes a clone of Shared/Assets/BillBoards/NoticeGui so its "!" image is
	`side` studs across. The image only fills part of the billboard (its
	Size.X.Scale, set in Studio), so the billboard's canvas is the side divided
	by that fraction. BillboardGui Size.Scale is plain studs whatever it's
	adorned to. Used by AffordNoticeController and GuardAlertController.
]]

local NoticeBillboard = {}

-- Sets the billboard's size so its image spans `side` studs and returns the
-- canvas size in studs. A billboard without a scaled image is sized to `side`.
function NoticeBillboard.FitCanvas(notice: BillboardGui, side: number): number
	local image = notice:FindFirstChildWhichIsA("GuiObject")
	local fraction = if image then image.Size.X.Scale else 0
	local canvas = if fraction > 0 then side / fraction else side
	notice.Size = UDim2.fromScale(canvas, canvas)
	return canvas
end

return NoticeBillboard
