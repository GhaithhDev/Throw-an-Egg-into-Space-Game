--!strict
--[[
	RewardClaimedOverlay

	A claimed reward card is dimmed with a checkmark and "Claimed" in place of
	its Claim button. Shared by DailyRewardsController and
	PlaytimeRewardsController.

	Reads from Studio: each card's ClaimedOverlay (a dark Frame over the whole
	card, hidden, holding Checkmark and Caption) and its Claim button, in
	Main.Frames.DailyRewards (Days.Day1-6 and Day7) and
	Main.Frames.PlaytimeRewards.Rewards.Reward<n>.
]]

local RewardClaimedOverlay = {}

-- Shows the card as claimed, or puts its Claim button back. A card without
-- an overlay keeps its Claim button either way.
function RewardClaimedOverlay.Set(card: GuiObject, claimed: boolean)
	local overlay = card:FindFirstChild("ClaimedOverlay") :: GuiObject?
	local claim = card:FindFirstChild("Claim") :: GuiObject?
	if not overlay then
		return
	end
	overlay.Visible = claimed
	if claim then
		claim.Visible = not claimed
	end
end

return RewardClaimedOverlay
