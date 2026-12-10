-- Friend Boost: every friend of yours in the same server adds PercentPerFriend% to
-- the Cash/s your placed animals pay (FriendBoostService, applied through
-- IncomeBoosts). Shown on HUD.FriendBoost.
local FriendBoostConfig = {}

FriendBoostConfig.PercentPerFriend = 10
FriendBoostConfig.MaxFriends = math.huge -- friends that count toward the boost; lower it to cap the bonus

-- Session-only PlayerData value the client reads the current percentage from.
FriendBoostConfig.PercentValueName = "FriendBoostPercent"

-- HUD.FriendBoost.Boost text, given the current percentage.
function FriendBoostConfig.FormatText(percent: number): string
	return `+{percent}%`
end

return FriendBoostConfig
