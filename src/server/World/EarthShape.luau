--!strict
--[[
	EarthShape: the plan of the Earth map as pure numbers (no Roblox parts).

	It decides, for every 4-stud square of the world: how high the ground is,
	what it is made of, whether it is under water, how far the nearest trail is
	and which region it belongs to. EarthTerrain turns that into Terrain and
	EarthDecor uses it to place trees, landmarks and signs.

	The world is a circle. Four regions sit around the hub, one per ore beacon:
	  Forest (45 degrees), Lake (135), Canyon (225) and Meadow (315).
	Positions below are written as { degrees, studs from the center }.
	Trails start at the edge of the village. Six lead into the wilds and six to
	the front of each plot, then on from its back gate to the ring trail, which
	joins the four beacons.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local MeshUploads = require(ReplicatedStorage.Shared.MeshUploads)
local PlotSpots = require(ReplicatedStorage.Shared.PlotSpots)
local RangePieces = require(ReplicatedStorage.Shared.RangePieces)
local VillageLayout = require(ReplicatedStorage.Shared.VillageLayout)

export type Region = "Forest" | "Lake" | "Canyon" | "Meadow"
export type Spot = { x: number, z: number }
type Polyline = { Spot }

local EarthShape = {}

local CELL = 4 -- Roblox terrain voxels are 4 studs
local SCALE = Config.Map.ArenaRadius / 800 -- the plan below is drawn for an 800-stud world
local HUB = Config.Map.HubRadius
local ARENA = Config.Map.ArenaRadius
local EDGE = ARENA + 112 -- the ground (mountains) reaches this far
local N = math.ceil(EDGE * 2 / CELL / 2) * 2 -- cells per side, always even
local ORIGIN = -N * CELL / 2
local BEACON_RING = Config.Map.BeaconRingRadius
-- The village lanes end here; trails start there.
local LANE_END = Config.Map.VillageRadius

EarthShape.CELL = CELL
EarthShape.CELLS = N
EarthShape.ORIGIN = ORIGIN
EarthShape.WATER_LEVEL = -2

local REGIONS: { Region } = { "Forest", "Lake", "Canyon", "Meadow" }

-- Material codes stored per cell (see EarthTerrain for what they turn into).
EarthShape.Ground = {
	Grass = 0,
	LeafyGrass = 1,
	Dirt = 2,
	Sand = 3,
	Sandstone = 4,
	Rock = 5,
	Snow = 6,
	Mud = 7,
	Scorched = 8,
	Trail = 9,
	Limestone = 10,
	Cobble = 11,
}
local G = EarthShape.Ground

-- Small math helpers ----------------------------------------------------------

local function smooth(from: number, to: number, value: number): number
	local t = math.clamp((value - from) / (to - from), 0, 1)
	return t * t * (3 - 2 * t)
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- A spot from an angle (degrees) and a distance on the 800-stud plan. The hub
-- edge stays at the hub edge and the world edge at the world edge.
local function at(degrees: number, distance: number): Spot
	local a = math.rad(degrees)
	local d = distance * SCALE
	return { x = math.cos(a) * d, z = math.sin(a) * d }
end

-- Same, but the distance is in real studs.
local function atStuds(degrees: number, distance: number): Spot
	local a = math.rad(degrees)
	return { x = math.cos(a) * distance, z = math.sin(a) * distance }
end

local seedX = (Config.Decor.Seed * 13.37) % 512
local seedZ = (Config.Decor.Seed * 71.93) % 512

-- Smooth random value, about -1 to 1. `size` is how wide the bumps are.
local function noise(x: number, z: number, size: number, layer: number): number
	return math.clamp(math.noise(x / size + seedX, z / size + seedZ, layer * 7.31) * 1.8, -1, 1)
end

-- Places --------------------------------------------------------------------------

export type Site = {
	Name: string,
	Spot: Spot,
	Radius: number, -- flat ground this far from the middle
	Fade: number, -- then this many studs back to the normal ground
	Height: number?, -- ground height (nil = whatever the hills are there)
}

-- True once every piece of the mountain range is uploaded (see EarthMountains). The
-- ground then only makes the foothills in front of it. Until then it makes mountains.
local function rangeReady(): boolean
	local uploads: { [string]: string } = (MeshUploads :: any).Nature or {}
	for name in RangePieces.Pieces do
		if uploads[name] == nil then
			return false
		end
	end
	return true
end
EarthShape.HasRange = rangeReady()

EarthShape.Sites = {
	Tower = { Name = "Tower", Spot = at(48, 650), Radius = 16, Fade = 24 },
	Cabin = { Name = "Cabin", Spot = at(33, 565), Radius = 24, Fade = 24 },
	Dock = { Name = "Dock", Spot = at(137, 524), Radius = 8, Fade = 14, Height = 1.5 },
	Arch = { Name = "Arch", Spot = at(222, 575), Radius = 24, Fade = 24 },
	Mine = { Name = "Mine", Spot = at(228, 690), Radius = 24, Fade = 22 },
	Farm = { Name = "Farm", Spot = at(322, 620), Radius = 62, Fade = 34 },
	Windmill = { Name = "Windmill", Spot = at(309, 590), Radius = 16, Fade = 26, Height = 12 },
	-- Higher than any flood (they stop at about 2 studs).
	LaunchPad = { Name = "LaunchPad", Spot = at(345, 610), Radius = 60, Fade = 40, Height = 8 },
	Observatory = { Name = "Observatory", Spot = at(90, 690), Radius = 30, Fade = 66, Height = 26 },
} :: { [string]: Site }

EarthShape.Crater = { Spot = at(270, 610), Radius = 60, Depth = 16, Rim = 8 }

EarthShape.Lakes = {
	{ Spot = at(140, 620), Radius = 82 },
	{ Spot = at(72, 640), Radius = 40 },
	{ Spot = at(287, 395), Radius = 24 },
	{ Spot = at(243, 650), Radius = 20 },
} :: { { Spot: Spot, Radius: number } }

-- The village's pond. It is dug here so it has a real bed and real water.
local POND_LOT = table.find(VillageLayout.OuterLots, "Pond") or 1
EarthShape.DuckPond = {
	Spot = atStuds(VillageLayout.outerAngle(POND_LOT), VillageLayout.OuterLotRadius + 2),
	Radius = 21,
}

EarthShape.Waterfall = at(153, 800)
-- The hidden cave behind the waterfall, dug by RebirthCave. `Depth` is how far
-- behind the water its middle is, and `Reach` how near that counts as inside.
EarthShape.Cave = { Depth = 40, Reach = 22, Floor = 4 } -- floods stop at about 2
local RIVER_HALF_WIDTH = 9

-- Turns a few points into a smooth curve (Catmull-Rom).
local function curve(points: { Spot }): Polyline
	local line: Polyline = {}
	for i = 1, #points - 1 do
		local p0, p1, p2 = points[math.max(1, i - 1)], points[i], points[i + 1]
		local p3 = points[math.min(#points, i + 2)]
		local length = math.sqrt((p2.x - p1.x) ^ 2 + (p2.z - p1.z) ^ 2)
		local steps = math.max(1, math.ceil(length / 10))
		for s = 0, steps - 1 do
			local t = s / steps
			local t2, t3 = t * t, t * t * t
			local function axis(a: number, b: number, c: number, d: number): number
				return 0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t2 + (3 * b - a - 3 * c + d) * t3)
			end
			table.insert(line, { x = axis(p0.x, p1.x, p2.x, p3.x), z = axis(p0.z, p1.z, p2.z, p3.z) })
		end
	end
	table.insert(line, points[#points])
	return line
end

EarthShape.River = {
	curve({ at(153, 812), at(152, 760), at(146, 700), at(140, 640) }),
	curve({ at(134, 600), at(124, 535), at(112, 450), at(98, 415), at(84, 470), at(78, 560), at(73, 630) }),
} :: { Polyline }

local function buildTrails(): { Polyline }
	local trails: { Polyline } = {}
	local b = BEACON_RING
	-- Into the wilds, between the plots.
	table.insert(trails, curve({ atStuds(30, LANE_END), atStuds(30, HUB), atStuds(34, (HUB + b) / 2), atStuds(45, b) }))
	table.insert(
		trails,
		curve({ atStuds(330, LANE_END), atStuds(330, HUB), atStuds(326, (HUB + b) / 2), atStuds(315, b) })
	)
	table.insert(
		trails,
		curve({ atStuds(150, LANE_END), atStuds(150, HUB), atStuds(146, (HUB + b) / 2), atStuds(135, b) })
	)
	table.insert(
		trails,
		curve({ atStuds(210, LANE_END), atStuds(210, HUB), atStuds(214, (HUB + b) / 2), atStuds(225, b) })
	)
	table.insert(
		trails,
		curve({ atStuds(90, LANE_END), atStuds(90, HUB), at(87, 380), at(92, 480), at(88, 580), at(90, 672) })
	)
	table.insert(trails, curve({ atStuds(270, LANE_END), atStuds(270, HUB), at(274, 380), at(267, 480), at(270, 556) }))
	-- To the front of each plot, then from its back gate out to the ring trail.
	for _, plot in Config.Map.PlotSpots do
		-- Village streets end at every 30 degrees, so start at the nearest one.
		local street = math.round(plot.Angle / 30) * 30
		local front = plot.Distance - Config.Map.PlotLength / 2
		local back = plot.Distance + Config.Map.PlotLength / 2
		table.insert(
			trails,
			curve({
				atStuds(street, LANE_END),
				atStuds(street, HUB),
				atStuds(plot.Angle, math.max(front - 30, HUB + 4)),
				atStuds(plot.Angle, front),
			})
		)
		table.insert(trails, curve({ atStuds(plot.Angle, back), atStuds(plot.Angle, math.max(back + 10, b)) }))
	end
	-- From the beacons out to the landmarks.
	table.insert(trails, curve({ atStuds(45, b), at(40, 550), at(48, 636) }))
	table.insert(trails, curve({ at(40, 550), at(35, 556) }))
	table.insert(trails, curve({ atStuds(135, b), at(137, 520) }))
	table.insert(trails, curve({ atStuds(225, b), at(222, 575), at(227, 640), at(228, 684) }))
	table.insert(trails, curve({ atStuds(315, b), at(320, 540), at(320, 600) }))
	table.insert(trails, curve({ at(320, 540), at(311, 574) }))
	table.insert(trails, curve({ atStuds(345, b), at(344, 520), at(345, 552) }))
	-- The ring trail through all four beacons.
	local ring: { Spot } = {}
	for degrees = 45, 405, 7.5 do
		local wobble = math.sin(math.rad((degrees - 45) * 4)) * 16
		table.insert(ring, atStuds(degrees, b + wobble))
	end
	table.insert(trails, curve(ring))
	return trails
end

EarthShape.Trails = buildTrails()

-- Per-cell data ---------------------------------------------------------------------

local heights = buffer.create(N * N * 4)
local materials = buffer.create(N * N)
local wet = buffer.create(N * N) -- 1 = part of a lake or river
local tall = buffer.create(N * N) -- 1 = canyon mesa or mountain (nobody can walk up)
local trailDistance = buffer.create(N * N * 4)
local waterDistance = buffer.create(N * N * 4)
local gullies = buffer.create(N * N) -- on mountains: 1 on a ridge up to 255 in a gully
local FAR = 1000

local function indexOf(x: number, z: number): number
	local cx = math.clamp(math.floor((x - ORIGIN) / CELL), 0, N - 1)
	local cz = math.clamp(math.floor((z - ORIGIN) / CELL), 0, N - 1)
	return cz * N + cx
end

-- Writes the distance to a line into every cell within `reach` studs of it.
local function stampLine(target: buffer, line: Polyline, reach: number, offset: number)
	for i = 1, #line - 1 do
		local a, b = line[i], line[i + 1]
		local dx, dz = b.x - a.x, b.z - a.z
		local lengthSquared = math.max(0.001, dx * dx + dz * dz)
		local x0 = math.max(0, math.floor((math.min(a.x, b.x) - reach - ORIGIN) / CELL))
		local x1 = math.min(N - 1, math.floor((math.max(a.x, b.x) + reach - ORIGIN) / CELL))
		local z0 = math.max(0, math.floor((math.min(a.z, b.z) - reach - ORIGIN) / CELL))
		local z1 = math.min(N - 1, math.floor((math.max(a.z, b.z) + reach - ORIGIN) / CELL))
		for cz = z0, z1 do
			local z = ORIGIN + (cz + 0.5) * CELL
			for cx = x0, x1 do
				local x = ORIGIN + (cx + 0.5) * CELL
				local t = math.clamp(((x - a.x) * dx + (z - a.z) * dz) / lengthSquared, 0, 1)
				local d = math.sqrt((x - a.x - dx * t) ^ 2 + (z - a.z - dz * t) ^ 2) - offset
				local at4 = (cz * N + cx) * 4
				if d < buffer.readf32(target, at4) then
					buffer.writef32(target, at4, d)
				end
			end
		end
	end
end

-- How much each region counts at a spot (they blend where they meet).
local function regionWeights(x: number, z: number): (number, number, number, number)
	local angle = math.deg(math.atan2(z, x)) + noise(x, z, 170, 1) * 9
	local list = { 0, 0, 0, 0 }
	local total = 0
	for i = 1, 4 do
		local delta = math.abs((angle - (i * 90 - 45) + 180) % 360 - 180)
		local weight = smooth(52, 38, delta)
		list[i] = weight
		total += weight
	end
	return list[1] / total, list[2] / total, list[3] / total, list[4] / total
end

-- The region a spot belongs to.
function EarthShape.regionAt(x: number, z: number): Region
	local list = { regionWeights(x, z) }
	local best = 1
	for i = 2, 4 do
		if list[i] > list[best] then
			best = i
		end
	end
	return REGIONS[best]
end

-- Hills before lakes, rivers, mesas and flat sites are cut in.
local function hills(x: number, z: number, forest: number, lake: number, canyon: number, meadow: number): number
	local broad = noise(x, z, 150, 2) * 0.5 + 0.5
	local medium = noise(x, z, 62, 3)
	return forest * (3 + broad * broad * 20 + medium * 4)
		+ lake * (2.5 + broad * 7 + medium * 1.5)
		+ canyon * (3 + broad * 5 + medium * 1.5)
		+ meadow * (2 + broad * 9 + medium * 1.2)
end

local function hillsAt(spot: Spot): number
	local f, l, c, m = regionWeights(spot.x, spot.z)
	local r = math.sqrt(spot.x ^ 2 + spot.z ^ 2)
	return hills(spot.x, spot.z, f, l, c, m) * smooth(HUB, HUB + 70, r)
end

local function plan()
	for i = 0, N * N - 1 do
		buffer.writef32(trailDistance, i * 4, FAR)
		buffer.writef32(waterDistance, i * 4, FAR)
	end
	for _, line in EarthShape.Trails do
		stampLine(trailDistance, line, 48, 0)
	end
	for _, line in EarthShape.River do
		stampLine(waterDistance, line, 60, RIVER_HALF_WIDTH)
	end

	-- Flat places: landmarks and beacons.
	type Flat = { x: number, z: number, radius: number, fade: number, height: number }
	local flats: { Flat } = {}
	for _, site in EarthShape.Sites do
		table.insert(flats, {
			x = site.Spot.x,
			z = site.Spot.z,
			radius = site.Radius,
			fade = site.Fade,
			height = site.Height or hillsAt(site.Spot),
		})
	end
	for i = 1, Config.Map.BeaconCount do
		local spot = atStuds((i - 0.5) / Config.Map.BeaconCount * 360, BEACON_RING)
		table.insert(flats, { x = spot.x, z = spot.z, radius = 20, fade = 24, height = hillsAt(spot) })
	end

	local crater = EarthShape.Crater
	local fall = EarthShape.Waterfall
	local duckPond = EarthShape.DuckPond

	for cz = 0, N - 1 do
		local z = ORIGIN + (cz + 0.5) * CELL
		for cx = 0, N - 1 do
			local x = ORIGIN + (cx + 0.5) * CELL
			local i = cz * N + cx
			local r = math.sqrt(x * x + z * z)
			if r > EDGE then
				buffer.writef32(heights, i * 4, -100) -- outside the world: nothing here
				buffer.writeu8(tall, i, 1)
				continue
			end
			if r < HUB then
				-- The hub is perfectly flat. Trails cross it only at the gates.
				local onTrail = buffer.readf32(trailDistance, i * 4) < 5
				buffer.writeu8(materials, i, if onTrail then G.Trail else G.Grass)
				-- The duck pond: a sandy bowl.
				local fromPond = math.sqrt((x - duckPond.Spot.x) ^ 2 + (z - duckPond.Spot.z) ^ 2) / duckPond.Radius
				if fromPond < 1.02 then
					local bed = lerp(EarthShape.WATER_LEVEL - 5, 0, smooth(0.34, 1, fromPond))
					buffer.writef32(heights, i * 4, bed)
					buffer.writeu8(materials, i, if fromPond < 0.6 then G.Mud else G.Sand)
					buffer.writeu8(wet, i, if bed < EarthShape.WATER_LEVEL then 1 else 0)
				end
				continue
			end

			local forest, lake, canyon, meadow = regionWeights(x, z)
			local trail = buffer.readf32(trailDistance, i * 4)
			local h = hills(x, z, forest, lake, canyon, meadow) * smooth(HUB, HUB + 70, r)

			-- Canyon mesas: flat-topped rock with steep sides, in two steps.
			-- They keep away from trails, so there is always a way through.
			local mesa = 0
			if canyon > 0.05 and r > HUB + 60 then
				local m = noise(x, z, 88, 4) + noise(x, z, 27, 5) * 0.12
				mesa = (smooth(0.16, 0.24, m) * 24 + smooth(0.4, 0.47, m) * 20)
					* smooth(0.55, 0.8, canyon)
					* smooth(14, 32, trail)
					* smooth(HUB + 60, HUB + 110, r)
			end

			-- Water: lakes with wobbly shores, and the river.
			local water = buffer.readf32(waterDistance, i * 4)
			for _, pond in EarthShape.Lakes do
				local d = math.sqrt((x - pond.Spot.x) ^ 2 + (z - pond.Spot.z) ^ 2)
				if d < pond.Radius + 80 then
					water = math.min(water, d - pond.Radius * (1 + noise(x, z, 45, 6) * 0.16))
				end
			end
			buffer.writef32(waterDistance, i * 4, water)
			local plotAway = PlotSpots.distance(x, z)
			mesa *= smooth(8, 34, water) * smooth(20, 60, plotAway)

			-- The mountains around the edge. The cliff at the waterfall is sheer.
			local peak: number = 78 + noise(x, z, 95, 7) * 34 + math.abs(noise(x, z, 40, 8)) * 26
			local rim: number = smooth(ARENA - 32, ARENA + 72, r)
			local fallDistance = math.sqrt((x - fall.x) ^ 2 + (z - fall.z) ^ 2)
			local gully = 0 -- 0 on a ridge, 1 in the bottom of a gully
			if r > ARENA - 32 and fallDistance > 60 then
				-- Sharp ridges with gullies between them, like rock worn down by water.
				-- (Not at the waterfall: the hidden cave is dug to fit the cliff there.)
				local bentX = x + noise(x, z, 58, 22) * 20
				local bentZ = z + noise(x, z, 58, 23) * 20
				local spine = 1 - math.abs(noise(bentX, bentZ, 96, 24))
				local rib = 1 - math.abs(noise(bentX, bentZ, 44, 25))
				local edge = 1 - math.abs(noise(bentX, bentZ, 20, 26))
				local sharp = 52 + spine ^ 2 * 62 + rib ^ 1.6 * 27 * spine + edge ^ 2 * 9
				-- Gullies cut deeper into the range than the ridges between them.
				local cut = (1 - rib) * 26 + (1 - spine) * 14
				local ridged = math.clamp((r - cut - (ARENA - 26)) / 98, 0, 1) ^ 1.25
				local wild = smooth(60, 120, fallDistance)
				local mountainPeak, mountainRim = peak, rim
				peak = lerp(peak, sharp, wild)
				rim = lerp(rim, ridged, wild)
				gully = math.clamp((1 - rib) * 1.5, 0, 1) * wild
				if EarthShape.HasRange then
					-- Low foothills that dive under the range behind them.
					local hill = (12 + noise(x, z, 60, 29) * 4) * smooth(ARENA - 28, ARENA + 28, r)
					local dive = 30 * smooth(ARENA + 46, ARENA + 96, r)
					peak = 1
					rim = lerp(mountainPeak * mountainRim, hill - dive, wild)
				end
			end
			local cliff = smooth(ARENA + 1, ARENA + 9, r)
			rim = lerp(cliff * 0.72, rim, smooth(26, 56, fallDistance))
			local mountain = rim * peak
			if EarthShape.HasRange and r > ARENA - 32 and fallDistance < 160 then
				-- The painted range makes the cliffs on both sides of the waterfall. The
				-- ground only has the middle, where the hidden cave is dug.
				local beside = math.abs(x * fall.z - z * fall.x) / ARENA
				local hill = 12 * smooth(ARENA - 28, ARENA + 28, r) - 30 * smooth(ARENA + 46, ARENA + 96, r)
				mountain = math.min(mountain, 58 + noise(x, z, 16, 30) * 7)
				mountain = lerp(mountain, math.min(mountain, hill), smooth(26, 40, beside))
			end

			h += mesa
			-- Small bumps and dips, and trails worn a little into the ground.
			local bumpy = smooth(HUB, HUB + 40, r)
			h += (noise(x, z, 17, 14) * 0.9 + noise(x, z, 9, 15) * 0.45) * smooth(5, 16, trail) * bumpy
			h -= 0.55 * smooth(5.5, 2.5, trail) * bumpy
			-- Flat sites and beacons.
			for _, flat in flats do
				local d = math.sqrt((x - flat.x) ^ 2 + (z - flat.z) ^ 2)
				if d < flat.radius + flat.fade then
					h = lerp(flat.height, h, smooth(flat.radius, flat.radius + flat.fade, d))
				end
			end
			-- The giant old crater: a deep bowl with a raised rim.
			local fromCrater = math.sqrt((x - crater.Spot.x) ^ 2 + (z - crater.Spot.z) ^ 2) / crater.Radius
			if fromCrater < 1.6 then
				local bowl = if fromCrater < 1
					then lerp(-crater.Depth, crater.Rim, fromCrater ^ 2.4)
					else lerp(crater.Rim, h, smooth(1, 1.6, fromCrater))
				h = if fromCrater < 1 then bowl + noise(x, z, 14, 9) * 0.8 else bowl
			end

			-- Banks slope down to the water, then the bed drops away.
			if water < 36 then
				h = lerp(0.8, h, smooth(3, 36, water))
				-- A shallow shelf you can see the bottom of, then deep, dark water.
				h = lerp(h, EarthShape.WATER_LEVEL - 3.5, smooth(2, -5, water))
				h = lerp(h, EarthShape.WATER_LEVEL - 11, smooth(-7, -30, water))
			end
			-- Level ground for each plot, blending back into the hills around it.
			if plotAway < 60 then
				h = lerp(0, h, smooth(12, 60, plotAway))
				if plotAway < -6 then
					h = -2 -- well below the floor, so nothing pokes through
				end
			end
			h += mountain * smooth(0, 14, water + (if r > ARENA then 40 else 0))
			local isWet = water < 2 and h < EarthShape.WATER_LEVEL
			buffer.writeu8(wet, i, if isWet then 1 else 0)
			buffer.writeu8(tall, i, if mesa > 5 or rim * peak > 14 then 1 else 0)
			buffer.writef32(heights, i * 4, h)

			-- What the ground is made of.
			local launchPad = EarthShape.Sites.LaunchPad.Spot
			local fromLaunchPad = math.sqrt((x - launchPad.x) ^ 2 + (z - launchPad.z) ^ 2)
			local patch = noise(x, z, 30, 10)
			local fray = noise(x, z, 7, 11) -- frays the edges of trails
			local material = G.Grass
			if mountain > 10 + patch * 5 then
				-- Finished below, once the ground around it is known.
				material = G.Rock
				buffer.writeu8(gullies, i, 1 + math.floor(gully * 254))
			elseif fromCrater < 1.08 then
				material = if fromCrater < 0.45 then G.Scorched else G.Rock
			elseif water < 5 + patch * 2 then
				-- Silt in the deep, stones and sand in the shallows.
				if water < -16 + patch * 6 then
					material = G.Mud
				elseif water < 1 and noise(x, z, 13, 21) > 0.12 then
					material = G.Rock
				else
					material = if forest > 0.5 then G.Mud else G.Sand
				end
			elseif plotAway < 5 + patch * 2 then
				material = G.Dirt -- no grass blades next to the floor
			elseif trail < 4.2 + fray * 1.8 then
				-- Village cobbles break up into the dirt of the trail.
				local cobbled = noise(x, z, 9, 12) > smooth(200, 236, r) * 1.6 - 0.8
				material = if cobbled and r < 236 then G.Cobble else G.Trail
			elseif fromLaunchPad < 60 + patch * 3 + fray * 3 then
				-- The building work wore the grass away, out to the posts around the site. No
				-- blades may grow over the buttons and signs, which stand 54 studs out.
				material = if fray > 0.2 then G.Trail else G.Dirt
			elseif canyon > 0.5 + patch * 0.15 then
				material = if mesa > 2 then G.Sandstone elseif patch > 0.45 then G.Limestone else G.Sand
			elseif forest > 0.5 + patch * 0.15 then
				material = if patch > 0.5 then G.Dirt else G.LeafyGrass
			elseif trail > 9 and fray > 0.62 then
				material = G.Trail -- bare earth showing through the grass
			elseif noise(x, z, 46, 13) > 0.3 then
				material = G.LeafyGrass -- lusher, darker grass in patches
			end
			buffer.writeu8(materials, i, material)
		end
	end
end

-- What covers the mountains depends on how steep they are: grass climbs the gentle
-- slopes at the foot, loose stones lie above it, steep faces are bare rock, and snow
-- stays on the heights, reaching lower down the gullies.
local function coverMountains()
	for cz = 1, N - 2 do
		local z = ORIGIN + (cz + 0.5) * CELL
		for cx = 1, N - 2 do
			local i = cz * N + cx
			local mark = buffer.readu8(gullies, i)
			if mark == 0 then
				continue
			end
			local x = ORIGIN + (cx + 0.5) * CELL
			local h = buffer.readf32(heights, i * 4)
			local east = buffer.readf32(heights, (i + 1) * 4)
			local west = buffer.readf32(heights, (i - 1) * 4)
			local south = buffer.readf32(heights, (i + N) * 4)
			local north = buffer.readf32(heights, (i - N) * 4)
			if math.min(east, west, south, north) < -50 then
				continue -- the outer edge of the world, which nobody sees
			end
			local slope = math.sqrt((east - west) ^ 2 + (south - north) ^ 2) / (CELL * 2)
			local gully = (mark - 1) / 254
			local wide = noise(x, z, 34, 27)
			local fine = noise(x, z, 9, 28)
			local canyon = select(3, regionWeights(x, z))
			local snowLine = 88 - gully * 24 + wide * 9 + fine * 5
			local grassLine = 40 + gully * 16 + wide * 14 + fine * 5
			local material = G.Rock
			if h > snowLine and slope < 2.1 + fine * 0.5 then
				material = G.Snow
			elseif canyon > 0.5 + wide * 0.15 then
				-- Red rock behind the canyon.
				material = if h < 62 + wide * 16 then G.Sandstone else G.Rock
			elseif h < grassLine and slope < 1.35 + fine * 0.3 then
				material = if wide > 0.1 then G.Grass else G.LeafyGrass
			elseif h < grassLine + 16 and slope < 1.2 + fine * 0.4 then
				material = G.Trail -- bare soil and loose stones above the grass
			end
			buffer.writeu8(materials, i, material)
		end
	end
end

plan()
coverMountains()

-- Lookups ---------------------------------------------------------------------------

-- Ground height, ground code and "is this water" for one cell.
function EarthShape.cell(cx: number, cz: number): (number, number, boolean)
	local i = cz * N + cx
	return buffer.readf32(heights, i * 4), buffer.readu8(materials, i), buffer.readu8(wet, i) == 1
end

function EarthShape.heightAt(x: number, z: number): number
	return buffer.readf32(heights, indexOf(x, z) * 4)
end

function EarthShape.groundCodeAt(x: number, z: number): number
	return buffer.readu8(materials, indexOf(x, z))
end

-- Studs from the middle of the nearest trail (1000 = nowhere near one).
function EarthShape.trailDistanceAt(x: number, z: number): number
	return buffer.readf32(trailDistance, indexOf(x, z) * 4)
end

-- Studs from the nearest shore (negative = in the water).
function EarthShape.waterDistanceAt(x: number, z: number): number
	return buffer.readf32(waterDistance, indexOf(x, z) * 4)
end

-- How steep the ground is around a spot (rise over run).
function EarthShape.slopeAt(x: number, z: number, reach: number): number
	local dx = EarthShape.heightAt(x + reach, z) - EarthShape.heightAt(x - reach, z)
	local dz = EarthShape.heightAt(x, z + reach) - EarthShape.heightAt(x, z - reach)
	return math.sqrt(dx * dx + dz * dz) / (reach * 2)
end

-- True if a player can walk to this spot and stand there with `radius` studs
-- of dry, fairly level ground around it. Plots don't count as open.
function EarthShape.isOpen(x: number, z: number, radius: number): boolean
	if x * x + z * z > (ARENA - radius) ^ 2 or EarthShape.waterDistanceAt(x, z) < radius then
		return false
	end
	if PlotSpots.distance(x, z) < radius + 4 then
		return false
	end
	for i = 0, 8 do
		local a = i / 8 * math.pi * 2
		local reach = if i == 0 then 0 else radius
		if buffer.readu8(tall, indexOf(x + math.cos(a) * reach, z + math.sin(a) * reach)) == 1 then
			return false
		end
	end
	return EarthShape.slopeAt(x, z, math.max(CELL, radius * 0.6)) < 0.5
end

export type Crossing = { Spot: Spot, Direction: Spot, Length: number }

-- Every place a trail crosses the river, for building bridges.
function EarthShape.crossings(): { Crossing }
	local found: { Crossing } = {}
	for _, trail in EarthShape.Trails do
		for i = 1, #trail - 1 do
			local a, b = trail[i], trail[i + 1]
			for _, river in EarthShape.River do
				for j = 1, #river - 1 do
					local c, d = river[j], river[j + 1]
					local rx, rz = b.x - a.x, b.z - a.z
					local sx, sz = d.x - c.x, d.z - c.z
					local cross = rx * sz - rz * sx
					if math.abs(cross) < 0.001 then
						continue
					end
					local t = ((c.x - a.x) * sz - (c.z - a.z) * sx) / cross
					local u = ((c.x - a.x) * rz - (c.z - a.z) * rx) / cross
					if t >= 0 and t < 1 and u >= 0 and u < 1 then
						local length = math.sqrt(rx * rx + rz * rz)
						-- A slanted crossing needs a longer bridge.
						local slant = math.max(0.5, math.abs(cross) / (length * math.sqrt(sx * sx + sz * sz)))
						table.insert(found, {
							Spot = { x = a.x + rx * t, z = a.z + rz * t },
							Direction = { x = rx / length, z = rz / length },
							Length = (RIVER_HALF_WIDTH * 2 + 6) / slant + 10,
						})
					end
				end
			end
		end
	end
	return found
end

EarthShape.at = at
EarthShape.atStuds = atStuds

return EarthShape
