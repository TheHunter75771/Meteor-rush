--!strict
--[[
	PlanetShape: the plan of the first planet: how high the ground is at every
	spot, what it is made of, and where the landing site and cargo pads are.
	PlanetTerrain turns it into ground and PlanetBuilder puts things on it.
	Everything here is measured from the middle of the planet.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local PlanetShape = {}

local settings = Config.Planet

export type Crater = { X: number, Z: number, Radius: number, Depth: number }

local EDGE = 132 -- studs of mountains outside the playing field
PlanetShape.REACH = settings.Radius + EDGE

-- Flat round places.
type Flat = { X: number, Z: number, Radius: number }
local flats: { Flat } = { { X = settings.LandingSite.X, Z = settings.LandingSite.Z, Radius = 34 } }
for _, pad in settings.CargoPads do
	table.insert(flats, { X = pad.X, Z = pad.Z, Radius = 15 })
end

-- Studs to the edge of the nearest flat place. Negative = on one.
function PlanetShape.flatDistance(x: number, z: number): number
	local best = math.huge
	for _, flat in flats do
		best = math.min(best, math.sqrt((x - flat.X) ^ 2 + (z - flat.Z) ^ 2) - flat.Radius)
	end
	return best
end

local function smooth(t: number): number
	local s = math.clamp(t, 0, 1)
	return s * s * (3 - 2 * s)
end

-- Old craters, big ones first so the small ones find room between them.
local craters: { Crater } = {}
do
	local random = Random.new(settings.Seed)
	for i = 1, settings.Craters do
		local share = (i - 1) / math.max(1, settings.Craters - 1)
		local radius = 62 - 44 * share ^ 0.6
		for _ = 1, 40 do
			local angle = random:NextNumber(0, math.pi * 2)
			local away = math.sqrt(random:NextNumber()) * (settings.Radius - radius * 0.8)
			local x, z = math.cos(angle) * away, math.sin(angle) * away
			local free = PlanetShape.flatDistance(x, z) > radius * 1.35
			for _, other in craters do
				if (other.X - x) ^ 2 + (other.Z - z) ^ 2 < ((other.Radius + radius) * 1.12) ^ 2 then
					free = false
					break
				end
			end
			if free then
				table.insert(craters, { X = x, Z = z, Radius = radius, Depth = radius * random:NextNumber(0.16, 0.24) })
				break
			end
		end
	end
end
PlanetShape.Craters = craters

export type Ground = "Dust" | "Dark" | "Pale" | "Ice"

-- The height of the ground above Config.Planet.Ground, and what it is made of.
function PlanetShape.at(x: number, z: number): (number, Ground)
	local away = math.sqrt(x * x + z * z)
	local seed = settings.Seed
	-- Long dunes with finer ripples on them.
	local dunes = math.noise(x / 120, z / 120, seed) * 13 + math.noise(x / 46, z / 46, seed + 5) * 5
	local height = dunes
	local patch = math.noise(x / 70, z / 70, seed + 9)
	local ground: Ground = if patch > 0.24 then "Pale" elseif patch < -0.26 then "Dark" else "Dust"

	for _, crater in craters do
		local d = math.sqrt((x - crater.X) ^ 2 + (z - crater.Z) ^ 2) / crater.Radius
		d += math.noise(x / 17, z / 17, seed + 3) * 0.12 -- a worn, uneven edge
		if d < 1.6 then
			local rim = crater.Depth * 0.5 * math.exp(-((d - 1) / 0.2) ^ 2)
			local bowl = if d < 1 then -crater.Depth * (1 - smooth((d - 0.35) / 0.65)) else 0
			height = height * (0.25 + 0.75 * smooth((d - 0.6) / 0.9)) + rim + bowl
			if d < 0.36 and crater.Radius > 30 then
				ground = "Ice"
			elseif d < 0.86 then
				ground = "Dark"
			elseif d < 1.16 then
				ground = "Pale"
			end
			break -- craters never overlap
		end
	end

	-- Flat places blend into the land around them.
	local flat = PlanetShape.flatDistance(x, z)
	if flat < 26 then
		height *= smooth(flat / 26)
		if flat < 2 then
			ground = "Dark"
		end
	end

	-- Jagged mountains all around.
	local out = (away - settings.Radius) / EDGE
	if out > -0.12 then
		local ridge = 1 - math.abs(math.noise(x / 62, z / 62, seed + 21)) * 2
		local peaks = 26 + ridge * ridge * 82 + math.noise(x / 21, z / 21, seed + 4) * 16
		local up = smooth((out + 0.12) / 0.5)
		height += peaks * up
		if up > 0.1 then
			ground = if math.noise(x / 26, z / 26, height / 24) > 0.18 then "Pale" else "Dark"
		end
	end
	return height, ground
end

return PlanetShape
