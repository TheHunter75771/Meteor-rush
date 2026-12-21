--!strict
--[[
	Upgrades: helpers for reading upgrade levels from Config.Upgrades.

	Used by the server (to apply upgrades) and the client (to show them), so
	both always agree on what a level gives.
]]

local Config = require(script.Parent.Config)

local Upgrades = {}

export type Levels = { [string]: number }

function Upgrades.get(id: string): Config.UpgradeConfig?
	return Config.Upgrades[id]
end

function Upgrades.maxLevel(id: string): number
	local upgrade = Config.Upgrades[id]
	return if upgrade then #upgrade.Levels else 1
end

-- The level a player has, clamped to a valid range (1 if missing).
function Upgrades.levelOf(levels: Levels, id: string): number
	local level = levels[id]
	if typeof(level) ~= "number" then
		return 1
	end
	return math.clamp(math.floor(level), 1, Upgrades.maxLevel(id))
end

-- What the player's current level gives (backpack size, ore/s, storage).
function Upgrades.value(levels: Levels, id: string): number
	local upgrade = Config.Upgrades[id]
	assert(upgrade, `Unknown upgrade {id}`)
	return upgrade.Levels[Upgrades.levelOf(levels, id)].Value
end

-- Coins paid for one refined ore, with every machine and the building counted in.
-- `buildingBonus` is a percentage (see Shared.Building).
-- This can be a fraction; RefineryService carries the leftovers over.
function Upgrades.coinsPerOre(levels: Levels, buildingBonus: number): number
	local bonus = 0
	for _, id in { "Washer", "Sorter", "Polisher", "Press" } do
		bonus += Upgrades.value(levels, id)
	end
	return Config.Refinery.CoinsPerOre
		* Upgrades.value(levels, "Smelter")
		* (1 + bonus / 100)
		* (1 + buildingBonus / 100)
end

-- Machines are built in belt order. One that already has levels stays usable.
function Upgrades.isUnlocked(levels: Levels, id: string): boolean
	local upgrade = Config.Upgrades[id]
	if upgrade == nil then
		return false
	end
	return upgrade.After == nil or Upgrades.levelOf(levels, id) > 1 or Upgrades.levelOf(levels, upgrade.After) > 1
end

-- What a level gives, in words, such as "x1.3 value". `times` is for buffs that
-- raise it.
function Upgrades.describe(id: string, level: number, times: number?): string
	local upgrade = Config.Upgrades[id]
	assert(upgrade, `Unknown upgrade {id}`)
	local value = math.round(upgrade.Levels[level].Value * (times or 1) * 100) / 100
	return if upgrade.Format then string.format(upgrade.Format, value) else `{value} {upgrade.Unit}`
end

-- Beacons unlock nearest-first from the player's own plot. Returns true if
-- the beacon at `beaconPosition` is one of the `unlocked` closest to `plotPosition`.
function Upgrades.isBeaconUnlocked(
	levels: Levels,
	plotPosition: Vector3,
	beaconPosition: Vector3,
	allBeacons: { Vector3 }
): boolean
	local unlocked = Upgrades.value(levels, "Beacons")
	if unlocked <= 0 then
		return false
	end
	local mine = (beaconPosition - plotPosition).Magnitude
	local closer = 0
	for _, other in allBeacons do
		local distance = (other - plotPosition).Magnitude
		-- Ties broken by X so every beacon gets a distinct rank.
		if distance < mine - 0.01 or (math.abs(distance - mine) <= 0.01 and other.X < beaconPosition.X) then
			closer += 1
		end
	end
	return closer < unlocked
end

-- Upgrades sorted for display.
function Upgrades.sorted(): { Config.UpgradeConfig }
	local list: { Config.UpgradeConfig } = {}
	for _, upgrade in Config.Upgrades do
		table.insert(list, upgrade)
	end
	table.sort(list, function(a: Config.UpgradeConfig, b: Config.UpgradeConfig)
		return a.Order < b.Order
	end)
	return list
end

return Upgrades
