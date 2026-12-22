--!strict
--[[
	PlanetShape: the plan of the first planet: how high the ground is at every
	spot, what it is made of, and where the river, the trails and the craters are.
	PlanetTerrain turns it into ground and PlanetBuilder puts things on it.
	Everything here is measured from the middle of the planet. The places
	themselves are in Config.Planet.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Planet = require(ReplicatedStorage.Shared.Planet)

local PlanetShape = {}

local settings = Config.Planet
local places = settings.Places

export type Crater = { X: number, Z: number, Radius: number, Depth: number }

local EDGE = 132 -- studs of mountains outside the playing field
PlanetShape.REACH = settings.Radius + EDGE
PlanetShape.RIVER_LEVEL = -7 -- height of the river's surface
local RIVER_BED = -18 -- deep enough to swim
local STEP = 11 -- height of one step of a mesa, low enough to jump up in low gravity

PlanetShape.flatDistance = Planet.flatDistance

local function smooth(t: number): number
	local s = math.clamp(t, 0, 1)
	return s * s * (3 - 2 * s)
end

-- Straight pieces: from A to B, and half the width at both ends.
export type Piece = { AX: number, AZ: number, BX: number, BZ: number, From: number, To: number }

-- Studs from a spot to the edge of a piece. Negative = inside.
local function pieceDistance(piece: Piece, x: number, z: number): number
	local dx, dz = piece.BX - piece.AX, piece.BZ - piece.AZ
	local t = math.clamp(((x - piece.AX) * dx + (z - piece.AZ) * dz) / (dx * dx + dz * dz), 0, 1)
	return math.sqrt((x - piece.AX - dx * t) ^ 2 + (z - piece.AZ - dz * t) ^ 2)
		- piece.From
		- (piece.To - piece.From) * t
end

-- The river: a smooth curve through the points in Config, cut into short pieces.
local river: { Piece } = {}
do
	local points = settings.River
	local half = settings.RiverWidth / 2
	local curve: { Vector3 } = {}
	for i = 1, #points - 1 do
		local a, b, c, d = points[math.max(1, i - 1)], points[i], points[i + 1], points[math.min(#points, i + 2)]
		for k = 0, 6 do
			local t = k / 7
			table.insert(
				curve,
				(b * 2 + (c - a) * t + (a * 2 - b * 5 + c * 4 - d) * (t * t) + (b * 3 - a - c * 3 + d) * (t * t * t))
					/ 2
			)
		end
	end
	table.insert(curve, points[#points])
	for i = 1, #curve - 1 do
		-- It widens into the lake at the very end.
		local lake = math.clamp((i - #curve + 6) / 5, 0, 1)
		local before = math.clamp((i - #curve + 5) / 5, 0, 1)
		local wide = settings.LakeRadius - half
		table.insert(river, {
			AX = curve[i].X,
			AZ = curve[i].Z,
			BX = curve[i + 1].X,
			BZ = curve[i + 1].Z,
			From = half + wide * before ^ 2,
			To = half + wide * lake ^ 2,
		})
	end
end
PlanetShape.River = river

-- Where the river begins, water falls out of a ravine in the mountains. Edge is how
-- far behind the start of the river the rock wall stands, Height how high the water
-- comes out above the river, Wide half the width of the ravine. (DX, DZ) points
-- uphill.
local start = river[1]
local runs = math.sqrt((start.AX - start.BX) ^ 2 + (start.AZ - start.BZ) ^ 2)
PlanetShape.Fall = {
	X = start.AX,
	Z = start.AZ,
	DX = (start.AX - start.BX) / runs,
	DZ = (start.AZ - start.BZ) / runs,
	Edge = 13,
	Height = 38,
	Wide = 9,
}

local RIVER_CARE = 60 -- studs: farther from the river it changes nothing

-- Studs to the river's edge, or math.huge when it is far away.
function PlanetShape.riverDistance(x: number, z: number): number
	local best = math.huge
	local care = RIVER_CARE + settings.LakeRadius
	for _, piece in river do
		if
			x > math.min(piece.AX, piece.BX) - care
			and x < math.max(piece.AX, piece.BX) + care
			and z > math.min(piece.AZ, piece.BZ) - care
			and z < math.max(piece.AZ, piece.BZ) + care
		then
			best = math.min(best, pieceDistance(piece, x, z))
		end
	end
	return best
end

local trails: { Piece } = {}
for _, trail in settings.Trails do
	for i = 1, #trail - 1 do
		local a, b = trail[i], trail[i + 1]
		table.insert(trails, { AX = a.X, AZ = a.Z, BX = b.X, BZ = b.Z, From = 3.4, To = 3.4 })
	end
end

-- Studs to the edge of the nearest trail.
function PlanetShape.trailDistance(x: number, z: number): number
	local best = math.huge
	for _, piece in trails do
		best = math.min(best, pieceDistance(piece, x, z))
	end
	return best
end

-- Studs to the edge of the nearest special place or mesa.
function PlanetShape.placeDistance(x: number, z: number): number
	local best = math.huge
	for _, place in places do
		best = math.min(best, math.sqrt((x - place.X) ^ 2 + (z - place.Z) ^ 2) - place.Radius)
	end
	for _, mesa in settings.Mesas do
		best = math.min(best, math.sqrt((x - mesa.X) ^ 2 + (z - mesa.Z) ^ 2) - mesa.Radius)
	end
	return best
end

-- Old craters, big ones first so the small ones find room between them. The first
-- is where the Heart came down.
local craters: { Crater } = { { X = places.Heart.X, Z = places.Heart.Z, Radius = places.Heart.Radius, Depth = 9 } }
do
	local random = Random.new(settings.Seed)
	for i = 1, settings.Craters do
		local share = (i - 1) / math.max(1, settings.Craters - 1)
		local radius = 54 - 36 * share ^ 0.6
		for _ = 1, 60 do
			local angle = random:NextNumber(0, math.pi * 2)
			local away = math.sqrt(random:NextNumber()) * (settings.Radius - radius * 0.8)
			local x, z = math.cos(angle) * away, math.sin(angle) * away
			local free = PlanetShape.flatDistance(x, z) > radius * 1.35
				and PlanetShape.placeDistance(x, z) > radius * 1.2
				and PlanetShape.riverDistance(x, z) > radius * 1.2 + 14
				and PlanetShape.trailDistance(x, z) > radius * 1.1
			if free then
				for _, other in craters do
					if (other.X - x) ^ 2 + (other.Z - z) ^ 2 < ((other.Radius + radius) * 1.12) ^ 2 then
						free = false
						break
					end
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

export type Ground = "Dust" | "Dark" | "Pale" | "Ice" | "Moss" | "Coral" | "Paving"

-- Layers of different rock, as you see them in a cliff.
local function layer(x: number, z: number, height: number): Ground
	local band = (height + math.noise(x / 34, z / 34, settings.Seed + 13) * 9) / 8.5 % 3
	return if band < 0.8 then "Dark" else "Dust"
end

-- Steps up to a flat top, each one `ledge` studs farther in. Returns the height, and how much of a cliff this is (0 to 1).
local function steps(inside: number, ledge: number, count: number, rise: number): (number, number)
	local height, cliff = 0, 0
	for k = 0, count - 1 do
		local t = (inside - k * ledge) / 4
		if t > 0 then
			height += rise * smooth(t)
			if t < 1 then
				cliff = 1
			end
		end
	end
	return height, cliff
end

-- Pulls a slope into ledges with short cliffs between them, as if softer rock wore
-- away faster. `worn` is how strongly (0 to 1).
local LEDGE = 15 -- studs from one ledge to the next
local function ledges(x: number, z: number, height: number, worn: number): number
	local shift = math.noise(x / 90, z / 90, settings.Seed + 41) * 12 -- they rise and dip along the way
	local at = (height + shift) / LEDGE
	local whole = math.floor(at)
	local stepped = (whole + smooth((at - whole - 0.42) / 0.5)) * LEDGE - shift
	return height + (stepped - height) * worn
end

-- Carves the wall and the ravine of the waterfall out of the land.
local function ravine(x: number, z: number, land: number): number
	local fall = PlanetShape.Fall
	local back = (x - fall.X) * fall.DX + (z - fall.Z) * fall.DZ
	if back < 0 or back > 64 then
		return land
	end
	local side = math.abs((x - fall.X) * -fall.DZ + (z - fall.Z) * fall.DX)
	local cut = 1 - smooth((side - fall.Wide - math.noise(x / 9, z / 9, settings.Seed + 41) * 3) / 7)
	cut *= smooth(back / 5) * smooth((64 - back) / 22)
	local bed = PlanetShape.RIVER_LEVEL + fall.Height + (back - fall.Edge) * 0.3 + (side / fall.Wide) ^ 2 * 2
	local floor = if back < fall.Edge - 1 then RIVER_BED + 6 else bed
	return land + (floor - land) * cut
end

-- The height of the ground above Config.Planet.Ground, and what it is made of.
function PlanetShape.at(x: number, z: number): (number, Ground)
	local away = math.sqrt(x * x + z * z)
	local seed = settings.Seed
	-- Long dunes with finer ripples on them.
	local dunes = math.noise(x / 120, z / 120, seed) * 13 + math.noise(x / 46, z / 46, seed + 5) * 5
	local height = dunes
	local fine = math.noise(x / 13, z / 13, seed + 2) -- frays the borders between colors
	local patch = math.noise(x / 70, z / 70, seed + 9) + fine * 0.14
	local ground: Ground = if patch > 0.24 then "Pale" else "Dust"
	-- Moss and coral sand also turn up in the open.
	local life = math.noise(x / 88, z / 88, seed + 31) + fine * 0.16
	if life > 0.34 then
		ground = "Moss"
	elseif life < -0.4 then
		ground = "Coral"
	end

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
				ground = "Dust"
			elseif d < 1.16 then
				ground = "Pale"
			end
			break -- craters never overlap
		end
	end

	for _, mesa in settings.Mesas do
		local d = math.sqrt((x - mesa.X) ^ 2 + (z - mesa.Z) ^ 2)
		local inside = mesa.Radius * (1 + math.noise(x / 19, z / 19, seed + 7) * 0.28) - d
		if inside > -20 then
			local count = math.round(mesa.Height / STEP)
			local up, cliff = steps(inside, mesa.Radius * 0.75 / count, count, STEP)
			height = height * (1 - 0.8 * smooth((inside + 20) / 24)) + up
			if cliff > 0 then
				ground = layer(x, z, height)
			elseif inside > 0 then
				ground = if fine > 0.1 then "Moss" else "Dust"
			end
			break
		end
	end

	-- The special places.
	local wobble = fine * 9
	for name, place in places do
		local inside = place.Radius - math.sqrt((x - place.X) ^ 2 + (z - place.Z) ^ 2)
		if inside < -30 then
			continue
		end
		local calm = smooth((inside + 30) / 40)
		if name == "Forest" then
			height *= 1 - 0.45 * calm
			if inside + wobble > 0 then
				ground = if fine > 0.24 then "Dust" else "Moss"
			end
		elseif name == "Pools" then
			height *= 1 - 0.75 * calm
			if inside + wobble > 0 then
				ground = if fine > 0.3 then "Pale" else "Coral"
			end
		elseif name == "Bones" then
			height = height * (1 - 0.7 * calm) - 5 * calm
			if inside + wobble > 0 then
				ground = if fine < -0.24 then "Dust" else "Pale"
			end
		elseif name == "Ruins" then
			height *= 1 - calm
			if inside > 0 then
				local up, cliff = steps(inside, 11, 2, settings.PlateauHeight / 2)
				height += up
				ground = if cliff > 0
					then layer(x, z, height * 2)
					elseif inside > 20 and fine < 0.26 then "Paving"
					else "Dust"
			end
		end
	end

	-- Flat places blend into the land around them.
	local flat = PlanetShape.flatDistance(x, z)
	if flat < 26 then
		height *= smooth(flat / 26)
		if flat < 2 + fine * 5 then -- trodden bare, with sand blown over it
			ground = if patch > 0.1 then "Pale" else "Dust"
		end
	end

	-- Trails: level enough to walk, and pale from all the feet.
	local trail = PlanetShape.trailDistance(x, z) + fine * 2.4
	if trail < 0 and ground ~= "Paving" and flat > 0 then
		ground = "Pale"
	end

	-- Worn mountains all around: long ridges with smaller ones on their backs, ledges
	-- of rock, and loose stones that slid down to the foot.
	local out = (away - settings.Radius) / EDGE
	if out > -0.12 then
		local bent = math.noise(x / 75, z / 75, seed + 23) * 26
		local long = 1 - math.abs(math.noise((x + bent) / 118, (z - bent) / 118, seed + 21)) * 2
		local short = 1 - math.abs(math.noise((x - bent) / 47, (z + bent) / 47, seed + 27)) * 2
		local peaks = 24 + long * long * 74 + long * short * short * 30
		local up = smooth((out + 0.12) / 0.62)
		local rise = peaks * up
		height += ledges(x, z, rise, 0.75 * smooth((rise - 10) / 14))
		if rise > 12 then
			ground = layer(x, z, height)
		elseif rise > 3 then
			ground = "Dust"
		end
	end

	-- The river cuts through all of it.
	local bank = PlanetShape.riverDistance(x, z)
	if bank < 48 then
		-- Level ground where the bridge stands.
		if math.abs(x) < 30 then
			height *= 1 - smooth((30 - math.abs(x)) / 16) * smooth((40 - bank) / 20)
		end
		local lowest = PlanetShape.RIVER_LEVEL + 2 - 20 * smooth((bank - 24) / 24)
		local land = math.max(height, lowest)
		if away > settings.Radius then
			land += 34 * smooth((bank - 8) / 8) * smooth((40 - bank) / 20) -- the cliff of the fall
		end
		height = RIVER_BED + (land - RIVER_BED) * smooth((bank + 7) / (if away > settings.Radius - 16 then 15 else 20))
		if bank < 9 then
			ground = "Dust"
		elseif bank < 19 + fine * 16 and trail > 0 and away < settings.Radius - 12 and ground ~= "Paving" then
			ground = "Moss"
		end
		height = ravine(x, z, height)
	end
	return height, ground
end

-- Whether there is water over the ground at a spot. A little past the edge too, so
-- the water reaches into the bank instead of ending in front of it.
function PlanetShape.isWet(x: number, z: number, height: number): boolean
	return height < PlanetShape.RIVER_LEVEL + 3 and PlanetShape.riverDistance(x, z) < 12
end

return PlanetShape
