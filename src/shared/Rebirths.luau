--!strict
--[[
	Rebirths: what each rebirth costs and gives, from Config.Rebirth.

	A rebirth trades a player's Coins, gear, machines and warehouse for buffs
	that stay for good. RebirthService does the trade. The server uses these
	helpers to charge and pay, and the client uses them to show the same numbers.
	`count` is how many times the player has been reborn.
]]

local Config = require(script.Parent.Config)
local Upgrades = require(script.Parent.Upgrades)

local Rebirths = {}

-- Past the last rebirth for sale nothing grows, even if Max is lowered later.
local function counted(count: number): number
	return math.clamp(count, 0, Config.Rebirth.Max)
end

-- What the next rebirth costs, or nil after the last one.
function Rebirths.cost(count: number): number?
	if count >= Config.Rebirth.Max then
		return nil
	end
	return Config.Rebirth.FirstCost * Config.Rebirth.CostGrowth ^ count
end

-- Refined ore is worth this many times more.
function Rebirths.coins(count: number): number
	return 1 + counted(count) * Config.Rebirth.CoinBonus / 100
end

-- Mining and the refinery run this many times faster.
function Rebirths.speed(count: number): number
	return 1 + counted(count) * Config.Rebirth.SpeedBonus / 100
end

-- How much cheaper things are, in percent.
function Rebirths.discount(count: number): number
	return math.min(counted(count) * Config.Rebirth.Discount, 90)
end

-- A price after the discount, to the nearest 5 Coins. For everything sold for
-- Coins except the rocket.
function Rebirths.price(price: number, count: number): number
	if counted(count) == 0 or price <= 0 then
		return price
	end
	return math.max(5, math.floor(price * (1 - Rebirths.discount(count) / 100) / 5 + 0.5) * 5)
end

-- Seconds between swings with a pickaxe that has this cooldown.
function Rebirths.cooldown(cooldown: number, count: number): number
	return cooldown / Rebirths.speed(count)
end

-- Ore per second with the Belt Motor counted in, rounded so signs don't show 6.6000000000000005.
function Rebirths.refineryRate(levels: Upgrades.Levels, count: number): number
	local speed = Upgrades.value(levels, "RefinerySpeed") * (1 + Upgrades.value(levels, "BeltMotor") / 100)
	return math.round(speed * Rebirths.speed(count) * 100) / 100
end

-- How many times a player has been reborn. The server shares it with every client.
function Rebirths.of(player: Player?): number
	local count = player and player:GetAttribute("Rebirths")
	return if typeof(count) == "number" then count else 0
end

return Rebirths
