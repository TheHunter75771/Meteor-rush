--!strict
--[[
	Overdrive: the refinery line's two temporary buffs, from Config.Overdrive.

	- Special meteors charge a player's backpack. When the ore is dropped off,
	  the charge turns into Overdrive time: the line runs faster and its ore
	  pays more Coins.
	- A line that keeps running warms up and gets a little faster.

	Both only change what the line does right now. Coin packs, drones and other
	income use the normal speed (Passes.refinerySpeed), so nobody can save up a
	boost to make those pay more.
]]

local Config = require(script.Parent.Config)
local Upgrades = require(script.Parent.Upgrades)

local Overdrive = {}

local rules = Config.Overdrive

-- Seconds a meteor is worth to someone who did `share` (0 to 1) of the mining.
function Overdrive.charge(kind: string, isObsidian: boolean, share: number): number
	local seconds = rules.Seconds[kind] or 0
	if isObsidian then
		seconds = math.max(seconds, rules.Seconds.Obsidian or 0)
	end
	return seconds * math.clamp(share, 0, 1)
end

-- Adds seconds to what is stored, up to the most a player can hold.
function Overdrive.add(stored: number, seconds: number): number
	return math.clamp(stored + seconds, 0, rules.MaxSeconds)
end

-- The line runs this many times faster during Overdrive.
function Overdrive.speed(levels: Upgrades.Levels): number
	return 1 + Upgrades.value(levels, "OverdriveEngine") / 100
end

-- Ore refined during Overdrive pays this many times more.
function Overdrive.coins(levels: Upgrades.Levels): number
	return 1 + Upgrades.value(levels, "OverdriveEngine") * rules.CoinShare / 100
end

-- How much faster a line is after running without a break for this many seconds.
function Overdrive.warmth(runningFor: number): number
	return 1 + rules.WarmBonus / 100 * math.clamp(runningFor / rules.WarmTime, 0, 1)
end

-- How many times faster the belt itself moves. It doesn't follow the engine's
-- level, so players can always walk on it.
function Overdrive.belt(isOn: boolean): number
	return if isOn then rules.BeltSpeed else 1
end

-- Seconds as a clock, such as "1:05".
function Overdrive.clock(seconds: number): string
	local whole = math.ceil(seconds)
	return string.format("%d:%02d", whole // 60, whole % 60)
end

return Overdrive
