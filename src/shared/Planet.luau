--!strict
--[[
	Planet: facts about the first planet that the server and every device need.
	All numbers are in Config.Planet.

	There is one map: Earth in the middle and the planet far to the side. So which
	world something is on follows from where it stands.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local Planet = {}

local settings = Config.Planet
local FLAT = Vector3.new(1, 0, 1)

-- Is this place on the planet, or in the sky right above it?
function Planet.isAt(position: Vector3): boolean
	return ((position - settings.Center) * FLAT).Magnitude < settings.Radius * 3
end

-- Are both places in the same world?
function Planet.sameWorld(a: Vector3, b: Vector3): boolean
	return Planet.isAt(a) == Planet.isAt(b)
end

-- Flat round places, where nothing grows.
local flats: { Config.PlanetPlace } = {
	{ X = settings.LandingSite.X, Z = settings.LandingSite.Z, Radius = 34 },
	settings.Places.Outpost,
}
for _, pad in settings.CargoPads do
	table.insert(flats, { X = pad.X, Z = pad.Z, Radius = 15 })
end
for _, spot in Config.Temple.Spots do
	table.insert(flats, { X = spot.X, Z = spot.Z, Radius = Config.Temple.FlatRadius })
end

-- Studs to the edge of the nearest flat place, for a spot measured from the middle
-- of the planet. Negative = on one.
function Planet.flatDistance(x: number, z: number): number
	local best = math.huge
	for _, flat in flats do
		best = math.min(best, math.sqrt((x - flat.X) ^ 2 + (z - flat.Z) ^ 2) - flat.Radius)
	end
	return best
end

-- The planet ore with this id, or nil for anything found on Earth.
function Planet.ore(id: unknown): Config.PlanetOre?
	for _, ore in settings.Ores do
		if ore.Id == id then
			return ore
		end
	end
	return nil
end

-- Can this pickaxe break this ore?
function Planet.canBreak(ore: Config.PlanetOre, pickaxeId: string): boolean
	local pickaxe = Config.Pickaxes[pickaxeId]
	return pickaxe ~= nil and pickaxe.Order >= Config.Pickaxes[ore.Pickaxe].Order
end

-- A random ore, by how common each one is. `roll` is 0 to 1.
function Planet.pick(roll: number): Config.PlanetOre
	local total = 0
	for _, ore in settings.Ores do
		total += ore.Chance
	end
	local left = roll * total
	for _, ore in settings.Ores do
		left -= ore.Chance
		if left < 0 then
			return ore
		end
	end
	return settings.Ores[1]
end

return Planet
