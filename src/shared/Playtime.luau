--!strict
--[[
	Playtime: the rules of the playtime prizes, from Config.Playtime.

	The server uses them to pay and the client to show the same thing. Prizes are
	numbered from 1, and are collected in order. Days change at midnight UTC.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local Playtime = {}

local STUDIO = RunService:IsStudio()
local DAY = if STUDIO then Config.Playtime.StudioDay else 86400
local EVERY = Config.Playtime.Every * 60

Playtime.Count = #Config.Playtime.Prizes
Playtime.Speed = if STUDIO then Config.Playtime.StudioSpeed else 1 -- how fast the clock runs
Playtime.Longest = Playtime.Count * EVERY -- seconds until the last prize

function Playtime.today(): number
	return math.floor(Workspace:GetServerTimeNow() / DAY)
end

-- Seconds until the prizes start over.
function Playtime.untilTomorrow(): number
	return DAY - Workspace:GetServerTimeNow() % DAY
end

-- How many prizes someone has reached after playing this many seconds today.
function Playtime.reached(seconds: number): number
	return math.clamp(math.floor(seconds / EVERY), 0, Playtime.Count)
end

-- Seconds of playing a prize takes.
function Playtime.needed(prize: number): number
	return prize * EVERY
end

-- Coins in a prize, for a refinery that earns this much per second. 0 if it has none.
function Playtime.coins(prize: number, coinsPerSecond: number): number
	local numbers = Config.Playtime.Prizes[prize]
	local coins = math.floor(coinsPerSecond * (numbers.Coins or 0) * 60 / 10 + 0.5) * 10
	return math.max(coins, numbers.AtLeast or 0)
end

return Playtime
