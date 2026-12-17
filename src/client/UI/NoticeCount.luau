--[[
	NoticeCount

	Turns a HUD icon's "!" Notice into a count, for the badges that stand for
	things that stack - "4" while four index rewards, or four playtime
	rewards, are waiting. The digits are a Shared/Assets/NoticeCount clone
	parented inside the Notice itself, so they keep its position, size, tilt
	and Wiggle; the "!" image underneath is just made transparent. Notices
	that mean a single yes/no (Rebirth, X2Power, ...) keep setting Visible
	themselves.
]]

--//Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Packages
local InstanceUtils = require(ReplicatedStorage.Shared.Packages.InstanceUtils)

-- Anything past this reads "99+" - the badge is sized for two digits.
local MAX_SHOWN = 99

--//Cache
-- Resolved on first use, not at module scope: init.client.luau requires every
-- controller synchronously, so a wait out here stalls every controller queued
-- behind this one until the asset replicates.
local countTemplate: Instance? = nil
local function CountTemplate(): Instance
	if not countTemplate then
		countTemplate = InstanceUtils.AwaitPath(ReplicatedStorage, { "Shared", "Assets", "NoticeCount" }, "NoticeCount")
	end
	return countTemplate :: Instance
end

local NoticeCount = {}

-- Shows `notice` with `count` in it, or hides it at 0.
function NoticeCount.Set(notice: ImageLabel, count: number)
	if count <= 0 then
		notice.Visible = false
		return
	end

	local label = notice:FindFirstChild("NoticeCount") :: TextLabel?
	if not label then
		label = CountTemplate():Clone() :: TextLabel
		label.Parent = notice
		notice.ImageTransparency = 1
	end
	label.Text = if count > MAX_SHOWN then `{MAX_SHOWN}+` else tostring(count)
	notice.Visible = true
end

return NoticeCount
