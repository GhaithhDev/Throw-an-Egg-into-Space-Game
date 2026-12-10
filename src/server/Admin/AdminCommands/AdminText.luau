--[[
	AdminText

	Turns text an admin typed into the panel into text other players can be
	shown: trimmed, length-capped and run through Roblox's text filter.
	Announcements, kick and ban reasons and the shutdown message all go
	through here. The filter needs the author in this server, so it runs on
	the admin's own server before anything is broadcast.
]]

--//Services
local TextService = game:GetService("TextService")

local AdminText = {}

function AdminText.Trim(raw: unknown): string
	return if typeof(raw) == "string" then (raw:match("^%s*(.-)%s*$") or "") else ""
end

-- The filtered text, "" for a blank box, or nil plus a reason to show the admin.
function AdminText.Filter(raw: unknown, author: Player, maxLength: number): (string?, string?)
	local text = AdminText.Trim(raw)
	if text == "" then
		return ""
	end
	local length = utf8.len(text)
	if length == nil or length > maxLength then
		return nil, `Keep it under {maxLength} characters.`
	end

	local ok, filtered = pcall(function()
		local result = TextService:FilterStringAsync(text, author.UserId, Enum.TextFilterContext.PublicChat)
		return result:GetNonChatStringForBroadcastAsync()
	end)
	if not ok then
		warn("AdminText: couldn't filter text:", filtered)
		return nil, "Couldn't check the message - try again."
	end
	return filtered
end

return AdminText
