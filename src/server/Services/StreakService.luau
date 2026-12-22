--!strict
--[[
	StreakService: pays the daily reward (see Shared/Streaks for the rules).

	The client asks with the Claim remote. The server decides which day it is and
	what the reward is worth.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Streaks = require(ReplicatedStorage.Shared.Streaks)
local Claims = require(script.Parent.Claims)
local DataService = require(script.Parent.DataService)
local RefineryService = require(script.Parent.RefineryService)

local StreakService = {}

-- Never waits, so it can't be paid twice.
local function claim(player: Player, data: DataService.PlayerData): (boolean, string)
	local today = Streaks.today()
	if not Streaks.canClaim(data.Streak.Last, today) then
		return false, "You already have today's reward. Come back tomorrow!"
	end
	local count = Streaks.count(data.Streak.Last, data.Streak.Count, today)
	local step = Streaks.step(count)
	local coins = Streaks.coins(step, RefineryService.freeCoinsPerSecond(player, data))
	data.Streak.Last = today
	data.Streak.Count = count + 1
	data.Coins += coins -- not in Stats.CoinsEarned: see RefineryService.freeCoinsPerSecond
	DataService.sync(player)
	return true, `Day {step} reward collected!`
end

function StreakService.init()
	Claims.add("Streak", claim)
	DataService.onSync(function(player, data)
		player:SetAttribute("FreeIncome", RefineryService.freeCoinsPerSecond(player, data))
		player:SetAttribute("StreakCount", data.Streak.Count)
		player:SetAttribute("StreakLast", data.Streak.Last) -- last: the client redraws on this one
	end)
	DataService.onLoaded(DataService.sync) -- in case they loaded before this service started
end

return StreakService
