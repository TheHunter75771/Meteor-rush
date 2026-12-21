--!strict
--[[
	Friends: the Coin bonus for playing with Roblox friends.

	FriendService (server) counts the friends on the same server and puts the
	number on the player. Clients can read it to show the bonus.
]]

local Config = require(script.Parent.Config)

local Friends = {}

Friends.Attribute = "FriendsHere"

-- Extra Coins from refined ore, in percent.
function Friends.percent(player: Player): number
	local count = player:GetAttribute(Friends.Attribute)
	if typeof(count) ~= "number" then
		return 0
	end
	return math.min(count * Config.FriendBoost.PercentPerFriend, Config.FriendBoost.MaxPercent)
end

function Friends.multiplier(player: Player): number
	return 1 + Friends.percent(player) / 100
end

return Friends
