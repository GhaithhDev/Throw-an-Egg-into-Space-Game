--!strict
--[[
	GameInvite

	Opens Roblox's invite-friends prompt, so a player can bring friends into
	the game (the friend boost's Invite button, the party bar's empty slots).
	It only invites to the game; it doesn't put anyone in a party.
]]

--//Services
local Players = game:GetService("Players")
local SocialService = game:GetService("SocialService")

local GameInvite = {}

-- Opens the prompt. False when invites can't be sent (a web hiccup, or
-- invites unavailable for this account), so the caller can do something else.
function GameInvite.Prompt(): boolean
	local player = Players.LocalPlayer
	local ok, canInvite = pcall(SocialService.CanSendGameInviteAsync, SocialService, player)
	if not ok or not canInvite then
		return false
	end
	return (pcall(SocialService.PromptGameInvite, SocialService, player))
end

return GameInvite
