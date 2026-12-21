--!strict
--[[
	Streaks: the rules of the daily streak, from Config.Streak.

	The server uses them to pay and the client to show the same thing. Days change
	at midnight UTC, the same as the daily quests.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local Streaks = {}

local DAY = if RunService:IsStudio() then Config.Streak.StudioDay else 86400

function Streaks.today(): number
	return math.floor(Workspace:GetServerTimeNow() / DAY)
end

-- Seconds until the next day starts.
function Streaks.untilTomorrow(): number
	return DAY - Workspace:GetServerTimeNow() % DAY
end

-- Rewards taken without a break, as it counts today: 0 once the streak is lost.
-- A last day in the future comes from testing in Studio, where days are short.
function Streaks.count(last: number, count: number, today: number): number
	local missed = today - last - 1
	return if last <= 0 or last > today or missed > Config.Streak.MissedDays then 0 else count
end

function Streaks.canClaim(last: number, today: number): boolean
	return last ~= today
end

-- Which day of the week-long card the reward after this many is.
function Streaks.step(count: number): number
	return count % #Config.Streak.Minutes + 1
end

-- Coins for a day of the card, for a refinery that earns this much per second.
function Streaks.coins(step: number, coinsPerSecond: number): number
	return math.floor(coinsPerSecond * Config.Streak.Minutes[step] * 60 / 10 + 0.5) * 10
end

return Streaks
