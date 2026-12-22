--!strict
--[[
	EarthWater: what makes the lakes, the river and the waterfall look like real
	water. The water itself is Terrain (see EarthTerrain); this adds foam and wet
	stones along the shores, and builds the waterfall.

	The foam is meshes from the nature kit. Until those are uploaded the shores
	have stones only, and the waterfall uses plain sheets.

	Tags for clients (see WaterController): ShoreFoam (laps at the shore), FallFoam
	(swirls under the waterfall), FishWater (a lake; fish jump there), StreamSound
	(running water). ReplicatedStorage.WaterPaths holds the line of each river.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local EarthShape = require(script.Parent.EarthShape)
local NatureKit = require(script.Parent.NatureKit)
local Waterfall = require(script.Parent.Waterfall)
local WorldParts = require(script.Parent.WorldParts)

local EarthWater = {}

local FOAM = Color3.fromRGB(226, 236, 236)
local FOAM_LENGTH = 12 -- studs one piece of shore foam covers
local SHEET = Color3.fromRGB(142, 172, 176) -- the water of the waterfall
local WET_STONES = {
	Color3.fromRGB(74, 74, 70),
	Color3.fromRGB(88, 82, 74),
	Color3.fromRGB(66, 74, 60), -- mossy
}

-- The height of the water, measured, because terrain is drawn a little higher
-- than it was filled.
local surface = EarthShape.WATER_LEVEL

-- Shores -----------------------------------------------------------------------------

-- Stands for "no shore found here". It is far from everything, so it ends a line.
local NOWHERE = Vector3.new(0, -1000, 0)

type ShoreLine = { Vector3 } -- points along a shore, all at water height

-- Walks from a spot in the water until the ground rises out of it.
local function findShore(x: number, z: number, dx: number, dz: number, reach: number): Vector3?
	local last = 0
	for step = 2, reach, 2 do
		if WorldParts.bedAt(x + dx * step, z + dz * step).Y > surface then
			-- Narrow it down between the last two steps.
			local low, high = last, step
			for _ = 1, 4 do
				local middle = (low + high) / 2
				if WorldParts.bedAt(x + dx * middle, z + dz * middle).Y > surface then
					high = middle
				else
					low = middle
				end
			end
			return Vector3.new(x + dx * low, surface, z + dz * low)
		end
		last = step
	end
	return nil
end

local function insideLake(x: number, z: number, share: number): boolean
	for _, lake in EarthShape.Lakes do
		if (x - lake.Spot.x) ^ 2 + (z - lake.Spot.z) ^ 2 < (lake.Radius * share) ^ 2 then
			return true
		end
	end
	return false
end

-- Lakes are walked around from the middle, rivers along both banks. A line ends
-- where the shore jumps, such as where a river runs into a lake.
local function findShores(): { ShoreLine }
	local lines: { ShoreLine } = {}
	local function trace(points: { Vector3 })
		local line: ShoreLine = {}
		for _, point in points do
			local before = line[#line]
			if before and (point - before).Magnitude > FOAM_LENGTH * 1.6 then
				table.insert(lines, line)
				line = {}
			end
			table.insert(line, point)
		end
		table.insert(lines, line)
	end
	for _, lake in EarthShape.Lakes do
		local steps = math.ceil(lake.Radius * math.pi * 2 / (FOAM_LENGTH * 0.85))
		local points: { Vector3 } = {}
		for k = 0, steps do
			local a = k / steps * math.pi * 2
			local found = findShore(lake.Spot.x, lake.Spot.z, math.cos(a), math.sin(a), lake.Radius * 1.3)
			table.insert(points, found or NOWHERE)
		end
		trace(points)
	end
	for _, river in EarthShape.River do
		for _, side in { -1, 1 } do
			local points: { Vector3 } = {}
			for i = 1, #river - 1 do
				local a, b = river[i], river[i + 1]
				local along = Vector3.new(b.x - a.x, 0, b.z - a.z).Unit
				local found = if insideLake(a.x, a.z, 0.95)
					then nil
					else findShore(a.x, a.z, -along.Z * side, along.X * side, 18)
				table.insert(points, found or NOWHERE)
			end
			trace(points)
		end
	end
	return lines
end

-- Under a bridge, dock or trail, and at the foot of the waterfall, keep it clear.
local function crowded(point: Vector3): boolean
	local fall = EarthShape.Waterfall
	local dock = EarthShape.Sites.Dock.Spot
	return EarthShape.trailDistanceAt(point.X, point.Z) < 8
		or (point.X - fall.x) ^ 2 + (point.Z - fall.z) ^ 2 < 24 ^ 2
		or (point.X - dock.x) ^ 2 + (point.Z - dock.z) ^ 2 < 26 ^ 2
end

local function addFoam(folder: Instance, from: Vector3, to: Vector3, random: Random)
	local middle = (from + to) / 2
	local along = to - from
	-- The piece runs along X and its +Z side faces the water, which is lower.
	local side = Vector3.new(-along.Z, 0, along.X).Unit
	local left, right = middle + side * 3, middle - side * 3
	if WorldParts.bedAt(left.X, left.Z).Y > WorldParts.bedAt(right.X, right.Z).Y then
		side = -side
	end
	local up = Vector3.yAxis
	local at = CFrame.fromMatrix(middle + up * 0.08, up:Cross(side), up, side)
	local scale = Vector3.new(along.Magnitude / FOAM_LENGTH, 1, random:NextNumber(0.8, 1.35))
	local foam = NatureKit.place(
		folder,
		"FoamShore" .. random:NextInteger(1, 3),
		at,
		scale,
		FOAM,
		Enum.Material.SmoothPlastic,
		false
	)
	if foam then
		foam.Transparency = 0.5
		foam:SetAttribute("Out", side) -- the way the foam slides when it laps
		CollectionService:AddTag(foam, "ShoreFoam")
	end
end

local function addStones(folder: Instance, at: Vector3, random: Random)
	for _ = 1, random:NextInteger(1, 4) do
		local x, z = at.X + random:NextNumber(-3.5, 3.5), at.Z + random:NextNumber(-3.5, 3.5)
		local bed = WorldParts.bedAt(x, z)
		local size = random:NextNumber(0.8, 2.4)
		if random:NextNumber() < 0.16 then
			size = random:NextNumber(3, 5)
		end
		-- Only stones that break the surface or lie just under it are worth having.
		if bed.Y > surface + 1 or bed.Y < surface - size then
			continue
		end
		local color = WET_STONES[random:NextInteger(1, #WET_STONES)]
		NatureKit.rock(folder, bed - Vector3.yAxis * size * 0.12, size, color, Enum.Material.Slate, random)
	end
end

local function buildShores(folder: Instance, random: Random)
	for _, line in findShores() do
		for i, point in line do
			if point.Y < surface - 1 or crowded(point) then
				continue
			end
			if random:NextNumber() < 0.6 * Config.Water.ShoreStones then
				addStones(folder, point, random)
			end
			local following = line[i + 1]
			if following and (following - point).Magnitude > 2 then
				addFoam(folder, point, following, random)
			end
		end
	end
end

-- Waterfall ----------------------------------------------------------------------------

local clearPart = Waterfall.clearPart

local function buildWaterfall(folder: Instance, random: Random)
	local fall = EarthShape.Waterfall
	local out = Vector3.new(fall.x, 0, fall.z).Unit
	local base = Vector3.new(fall.x, surface, fall.z) + out * 3
	-- The top is wherever the cliff behind it is.
	local behind = base + out * 14
	local height = math.clamp(WorldParts.groundAt(behind.X, behind.Z).Y - surface, 30, 120)
	-- Looks at the hub: -Z is the way the water pours.
	local foot = CFrame.lookAt(base, Vector3.new(0, surface, 0))
	local model = Instance.new("Model")
	model.Name = "Waterfall"
	model.Parent = folder

	Waterfall.build(model, foot, height, 1.15, SHEET, random)

	-- Wet rock: big on both sides, and a few in the pool the water breaks over.
	for k = 1, 18 do
		local side = if k % 2 == 0 then 1 else -1
		local inPool = k > 14
		local size = if inPool then random:NextNumber(3, 5) else random:NextNumber(5, 13)
		local x = if inPool then random:NextNumber(-8, 8) else side * random:NextNumber(13, 24)
		local z = if inPool then random:NextNumber(-9, -5) else random:NextNumber(-13, 3)
		local spot = (foot * CFrame.new(x, 0, z)).Position
		local low = Vector3.new(spot.X, surface - size * 0.35, spot.Z)
		NatureKit.rock(model, low, size, WET_STONES[random:NextInteger(1, #WET_STONES)], Enum.Material.Slate, random)
	end
end

-- For clients --------------------------------------------------------------------------

local function markWater(folder: Instance)
	local function marker(tag: string, x: number, z: number, radius: number)
		local p = clearPart(folder, tag, Vector3.one, CFrame.new(x, surface, z))
		p:SetAttribute("Radius", radius)
		CollectionService:AddTag(p, tag)
	end
	for _, lake in EarthShape.Lakes do
		marker("FishWater", lake.Spot.x, lake.Spot.z, lake.Radius * 0.6)
	end
	for _, river in EarthShape.River do
		for i = 4, #river, 9 do
			marker("StreamSound", river[i].x, river[i].z, 0)
		end
	end

	-- The middle of each river from start to end, as "x,z x,z ...".
	local old = ReplicatedStorage:FindFirstChild("WaterPaths")
	if old then
		old:Destroy()
	end
	local paths = Instance.new("Folder")
	paths.Name = "WaterPaths"
	paths:SetAttribute("Surface", surface)
	for i, river in EarthShape.River do
		local points: { string } = {}
		for _, point in river do
			if not insideLake(point.x, point.z, 0.8) then
				table.insert(points, string.format("%.1f,%.1f", point.x, point.z))
			end
		end
		local value = Instance.new("StringValue")
		value.Name = "River" .. i
		value.Value = table.concat(points, " ")
		value.Parent = paths
	end
	paths.Parent = ReplicatedStorage
end

function EarthWater.build(parent: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "Water"
	folder.Parent = parent
	local lake = EarthShape.Lakes[1].Spot
	surface = WorldParts.waterAt(lake.x, lake.z, EarthShape.WATER_LEVEL)
	-- Its own dice, so nothing else on the map moves when the water changes.
	local random = Random.new(Config.Decor.Seed + 31)
	markWater(folder)
	buildShores(folder, random)
	buildWaterfall(folder, random)
end

return EarthWater
