--!strict
--[[
	EarthDecor: everything that grows or lies around on Earth, region by region
	(trees, bushes, flowers, rocks, cacti, crystals). Landmarks, bridges and
	signs are in EarthLandmarks.

	Amounts are in Config.Earth. Small things have CanQuery off, so they never
	block meteors, taps or the camera, and cast no shadow to stay fast.
	Trees are Models tagged "SwayTree" so clients can move them in the wind.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local PlotSpots = require(ReplicatedStorage.Shared.PlotSpots)
local EarthShape = require(script.Parent.EarthShape)
local NatureKit = require(script.Parent.NatureKit)
local WorldParts = require(script.Parent.WorldParts)

local EarthDecor = {}

local part = WorldParts.part
local BLACK = Color3.new(0, 0, 0)

-- Finding spots -------------------------------------------------------------------

type SpotRules = {
	Region: EarthShape.Region?, -- nil = anywhere
	Trail: number, -- keep this far from trails
	Water: number?, -- keep this far from water (default 4)
	Room: number, -- flat-ish open ground needed around it
	Grove: boolean?, -- true = grow in groves, leaving clearings for meteors
}

-- Places taken by EarthScenes.
local scenes: { { X: number, Z: number, Room: number } } = {}

-- True if a landmark, beacon, crater or scene needs this spot.
local function reserved(x: number, z: number, room: number): boolean
	for _, site in EarthShape.Sites do
		if (site.Spot.x - x) ^ 2 + (site.Spot.z - z) ^ 2 < (site.Radius + room + 4) ^ 2 then
			return true
		end
	end
	for i = 1, Config.Map.BeaconCount do
		local spot = EarthShape.atStuds((i - 0.5) / Config.Map.BeaconCount * 360, Config.Map.BeaconRingRadius)
		if (spot.x - x) ^ 2 + (spot.z - z) ^ 2 < (26 + room) ^ 2 then
			return true
		end
	end
	for _, scene in scenes do
		if (scene.X - x) ^ 2 + (scene.Z - z) ^ 2 < (scene.Room + room) ^ 2 then
			return true
		end
	end
	-- The traveling merchant sets up here (see MerchantService).
	local cart = Config.WorldEvents.Merchant.Spot
	local cartSpot = EarthShape.atStuds(cart.Angle, cart.Distance)
	if (cartSpot.x - x) ^ 2 + (cartSpot.z - z) ^ 2 < (13 + room) ^ 2 then
		return true
	end
	local crater = EarthShape.Crater
	return (crater.Spot.x - x) ^ 2 + (crater.Spot.z - z) ^ 2 < (crater.Radius * 1.25 + room) ^ 2
end

-- A random ground point that follows the rules, or nil if none was found.
local function findSpot(random: Random, rules: SpotRules): Vector3?
	local inner = Config.Map.HubRadius + 8 + rules.Room
	local outer = Config.Map.ArenaRadius - 6 - rules.Room
	for _ = 1, 40 do
		local r = math.sqrt(random:NextNumber(inner * inner, outer * outer))
		local a = random:NextNumber(0, math.pi * 2)
		local x, z = math.cos(a) * r, math.sin(a) * r
		if
			(rules.Region == nil or EarthShape.regionAt(x, z) == rules.Region)
			and EarthShape.trailDistanceAt(x, z) > rules.Trail
			and EarthShape.waterDistanceAt(x, z) > (rules.Water or 4)
			and (not rules.Grove or math.noise(x / 75, z / 75, 5.5) > -0.12)
			and EarthShape.isOpen(x, z, rules.Room)
			and not reserved(x, z, rules.Room)
			and PlotSpots.distance(x, z) > rules.Room * 3
		then
			return (WorldParts.groundAt(x, z))
		end
	end
	return nil
end

-- Finds and claims level ground for a scene: near a trail, but not on it.
function EarthDecor.reserveScene(random: Random, region: string, room: number): Vector3?
	local inner, outer = Config.Map.HubRadius + room + 10, Config.Map.ArenaRadius - 40
	for _ = 1, 400 do
		local r = math.sqrt(random:NextNumber(inner * inner, outer * outer))
		local a = random:NextNumber(0, math.pi * 2)
		local x, z = math.cos(a) * r, math.sin(a) * r
		local trail = EarthShape.trailDistanceAt(x, z)
		if
			trail > room + 5
			and trail < room + 30
			and EarthShape.regionAt(x, z) == region
			and EarthShape.waterDistanceAt(x, z) > room + 6
			and EarthShape.isOpen(x, z, room + 4)
			and EarthShape.slopeAt(x, z, room) < 0.12
			and PlotSpots.distance(x, z) > room + 25 -- meteors land by the plots
			and not reserved(x, z, room + 6)
		then
			table.insert(scenes, { X = x, Z = z, Room = room })
			return (WorldParts.groundAt(x, z))
		end
	end
	return nil
end

-- Runs `make` at `count` random spots (scaled by Config.Earth.Density).
local function scatter(random: Random, count: number, rules: SpotRules, make: (ground: Vector3) -> ())
	for _ = 1, math.floor(count * Config.Earth.Density + 0.5) do
		local spot = findSpot(random, rules)
		if spot then
			make(spot)
		end
	end
end

local trim = NatureKit.trim

local function shade(random: Random, color: Color3, amount: number): Color3
	return color:Lerp(BLACK, random:NextNumber(0, amount))
end

local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- stands a cylinder on its end

-- Trees ---------------------------------------------------------------------------

local trunk, randomLean = NatureKit.trunk, NatureKit.lean

local function turned(ground: Vector3, random: Random): CFrame
	return CFrame.new(ground) * CFrame.Angles(0, random:NextNumber(0, 6.28), 0)
end

-- The same, but tipped to lie flat on a slope. `reach` is how far the piece spreads.
local function onSlope(ground: Vector3, random: Random, reach: number): CFrame
	local x = WorldParts.groundAt(ground.X + reach, ground.Z) - WorldParts.groundAt(ground.X - reach, ground.Z)
	local z = WorldParts.groundAt(ground.X, ground.Z + reach) - WorldParts.groundAt(ground.X, ground.Z - reach)
	local up = z:Cross(x).Unit
	return CFrame.lookAt(ground, ground + z, up) * CFrame.Angles(0, random:NextNumber(0, 6.28), 0)
end

local place, solid, has = NatureKit.place, NatureKit.solid, NatureKit.has
local WOOD = Enum.Material.Wood
local GRASS = Enum.Material.Grass
local SANDSTONE = Enum.Material.Sandstone
local ROUND = Enum.PartType.Cylinder

local function buildDeadTree(folder: Instance, random: Random, ground: Vector3)
	local height = random:NextNumber(9, 15)
	local piece = "DeadTree" .. random:NextInteger(1, 2)
	if has(piece) then
		local size = height / 14.5
		local bark = shade(random, Color3.fromRGB(150, 132, 112), 0.25)
		place(folder, piece, turned(ground, random), Vector3.one * size, bark, WOOD, true)
		solid(folder, Vector3.new(7, 1.3, 1.3) * size, CFrame.new(ground + Vector3.yAxis * 3 * size) * UPRIGHT, ROUND)
		return
	end
	local lean = randomLean(random, 0.18)
	local color = Color3.fromRGB(142, 116, 92)
	local tree = Instance.new("Model")
	tree.Name = "DeadTree"
	tree.Parent = folder
	trunk(tree, ground, lean, height, height * 0.075, color)
	for k = 1, 4 do
		local length = height * random:NextNumber(0.25, 0.45)
		trim({
			Name = "Branch",
			Size = Vector3.new(length, height * 0.03, height * 0.03),
			CFrame = CFrame.new(ground) * lean * CFrame.new(0, height * (0.45 + k * 0.12), 0) * CFrame.Angles(
				0,
				k * 1.7 + random:NextNumber(0, 0.6),
				math.rad(35)
			) * CFrame.new(length / 2, 0, 0),
			Color = shade(random, color, 0.15),
			Material = Enum.Material.Wood,
			Shape = Enum.PartType.Cylinder,
			Parent = tree,
		})
	end
end

-- Small plants -----------------------------------------------------------------------

local function buildMushroomRing(folder: Instance, random: Random, ground: Vector3)
	local red = random:NextNumber() < 0.6
	local ring = "Mushrooms" .. random:NextInteger(1, 2)
	if has(ring .. "Caps") then
		local at, size = onSlope(ground, random, 2.5), Vector3.one * random:NextNumber(0.7, 1.15)
		local cap = if red then Color3.fromRGB(166, 52, 40) else Color3.fromRGB(150, 110, 74)
		place(folder, ring .. "Stems", at, size, Color3.fromRGB(224, 212, 190), Enum.Material.Sand)
		place(folder, ring .. "Caps", at, size, shade(random, cap, 0.15), Enum.Material.Sand)
		return
	end
	for k = 1, random:NextInteger(4, 7) do
		local a = k * 1.1 + random:NextNumber(0, 0.5)
		local spread = random:NextNumber(1.2, 3)
		local height = random:NextNumber(0.7, 1.7)
		local base = ground + Vector3.new(math.cos(a) * spread, 0, math.sin(a) * spread)
		trim({
			Name = "MushroomStem",
			Size = Vector3.new(height, height * 0.3, height * 0.3),
			CFrame = CFrame.new(base + Vector3.yAxis * height * 0.4) * UPRIGHT,
			Color = Color3.fromRGB(236, 226, 205),
			Shape = Enum.PartType.Cylinder,
			Parent = folder,
		})
		trim({
			Name = "MushroomCap",
			Size = Vector3.new(height * 0.35, height, height),
			CFrame = CFrame.new(base + Vector3.yAxis * height * 0.95) * UPRIGHT,
			Color = if red then Color3.fromRGB(206, 58, 48) else Color3.fromRGB(176, 128, 84),
			Shape = Enum.PartType.Cylinder,
			Parent = folder,
		})
	end
end

local FLOWER_COLORS = {
	Color3.fromRGB(255, 214, 70),
	Color3.fromRGB(255, 120, 160),
	Color3.fromRGB(240, 240, 255),
	Color3.fromRGB(170, 120, 255),
	Color3.fromRGB(255, 120, 70),
}

local function buildFlowers(folder: Instance, random: Random, ground: Vector3)
	local color = FLOWER_COLORS[random:NextInteger(1, #FLOWER_COLORS)]
	local kind = if random:NextNumber() < 0.5 then "Daisy" else "Poppy"
	local meshes = has(kind .. "Petals")
	for _ = 1, if meshes then 3 else 0 do
		local x, z = ground.X + random:NextNumber(-4, 4), ground.Z + random:NextNumber(-4, 4)
		local at, size = onSlope(WorldParts.groundAt(x, z), random, 1.5), Vector3.one * random:NextNumber(0.85, 1.2)
		place(folder, kind .. "Stems", at, size, Color3.fromRGB(78, 118, 54), GRASS)
		place(folder, kind .. "Petals", at, size, shade(random, color, 0.12), Enum.Material.SmoothPlastic)
		place(folder, kind .. "Hearts", at, size, Color3.fromRGB(214, 164, 50), Enum.Material.Sand)
	end
	for _ = 1, if meshes then 0 else random:NextInteger(5, 9) do
		local x, z = ground.X + random:NextNumber(-5, 5), ground.Z + random:NextNumber(-5, 5)
		local spot = WorldParts.groundAt(x, z)
		local height = random:NextNumber(0.8, 1.6)
		trim({
			Name = "Stem",
			Size = Vector3.new(0.14, height, 0.14),
			CFrame = CFrame.new(spot + Vector3.yAxis * height / 2),
			Color = Color3.fromRGB(70, 130, 55),
			Parent = folder,
		})
		trim({
			Name = "Flower",
			Size = Vector3.one * random:NextNumber(0.55, 0.85),
			CFrame = CFrame.new(spot + Vector3.yAxis * height),
			Color = color,
			Shape = Enum.PartType.Ball,
			Parent = folder,
		})
	end
	if random:NextNumber() < Config.Earth.PollenShare then
		local source = trim({
			Name = "PollenSource",
			Size = Vector3.new(8, 1, 8),
			CFrame = CFrame.new(ground + Vector3.yAxis * 1.5),
			Color = Color3.new(1, 1, 1),
			Transparency = 1,
			Parent = folder,
		})
		local motes = Instance.new("ParticleEmitter")
		motes.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		motes.Color = ColorSequence.new(color)
		motes.Size = NumberSequence.new(0.25)
		motes.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.2, 0.2),
			NumberSequenceKeypoint.new(0.8, 0.2),
			NumberSequenceKeypoint.new(1, 1),
		})
		motes.Lifetime = NumberRange.new(4, 7)
		motes.Rate = 1.5
		motes.Speed = NumberRange.new(0.5, 1.5)
		motes.SpreadAngle = Vector2.new(180, 180)
		motes.Acceleration = Vector3.new(0, 0.1, 0)
		motes.Parent = source
	end
end

local function buildLog(folder: Instance, random: Random, ground: Vector3)
	local length = random:NextNumber(8, 14)
	local width = random:NextNumber(1.6, 2.4)
	local index = random:NextInteger(1, 2)
	local piece = "Log" .. index
	if has(piece .. "Wood") then
		local made = if index == 1 then Vector3.new(11, 2, 2) else Vector3.new(9, 1.6, 1.6)
		local size = Vector3.new(length / made.X, width / made.Y, width / made.Z)
		-- Lies along the slope of the ground.
		local turn = random:NextNumber(0, 6.28)
		local along = Vector3.new(math.cos(turn), 0, math.sin(turn)) * length * 0.42
		local from = WorldParts.groundAt(ground.X - along.X, ground.Z - along.Z)
		local to = WorldParts.groundAt(ground.X + along.X, ground.Z + along.Z)
		local at = CFrame.lookAt((from + to) / 2, to) * CFrame.Angles(0, math.rad(90), 0)
		local bark = shade(random, Color3.fromRGB(104, 82, 62), 0.25)
		place(folder, piece .. "Wood", at, size, bark, WOOD, true)
		place(folder, piece .. "Moss", at, size, Color3.fromRGB(84, 112, 56), GRASS)
		solid(folder, Vector3.new(length, width, width), at * CFrame.new(0, width * 0.36, 0), ROUND)
		local side = at.LookVector * (width + 3)
		local foot = WorldParts.groundAt(to.X + side.X, to.Z + side.Z)
		local wide = width / 2.2
		place(folder, "Stump", turned(foot, random), Vector3.one * wide, bark, WOOD, true)
		solid(folder, Vector3.new(2.4, 2.1, 2.1) * wide, CFrame.new(foot + Vector3.yAxis * 0.7 * wide) * UPRIGHT, ROUND)
		return
	end
	local log = part({
		Name = "Log",
		Size = Vector3.new(length, width, width),
		CFrame = CFrame.new(ground + Vector3.yAxis * width * 0.35) * CFrame.Angles(0, random:NextNumber(0, 6.28), 0),
		Color = Color3.fromRGB(98, 72, 50),
		Material = Enum.Material.Wood,
		Shape = Enum.PartType.Cylinder,
		Parent = folder,
	})
	trim({
		Name = "Moss",
		Size = Vector3.new(length * 0.55, width * 0.3, width * 0.7),
		CFrame = log.CFrame * CFrame.new(length * 0.1, width * 0.42, 0),
		Color = Color3.fromRGB(88, 130, 62),
		Material = Enum.Material.Grass,
		Parent = folder,
	})
	part({
		Name = "Stump",
		Size = Vector3.new(width * 1.1, width * 1.4, width * 1.4),
		CFrame = log.CFrame * CFrame.new(length * 0.75, width * 0.05, 0) * UPRIGHT,
		Color = Color3.fromRGB(112, 84, 58),
		Material = Enum.Material.Wood,
		Shape = Enum.PartType.Cylinder,
		Parent = folder,
	})
end

-- Rocks ----------------------------------------------------------------------------

local function buildBoulders(folder: Instance, random: Random, ground: Vector3)
	local red = EarthShape.regionAt(ground.X, ground.Z) == "Canyon"
	local base = if red then Color3.fromRGB(190, 112, 76) else Color3.fromRGB(132, 128, 120)
	for k = 1, random:NextInteger(1, 3) do
		local size = random:NextNumber(4, 11) / math.sqrt(k)
		local x, z = ground.X + random:NextNumber(-5, 5), ground.Z + random:NextNumber(-5, 5)
		local material = if red then Enum.Material.Sandstone else Enum.Material.Slate
		local mossy = if red then 0 else 0.75
		NatureKit.rock(folder, WorldParts.groundAt(x, z), size, shade(random, base, 0.18), material, random, mossy)
	end
end

local function buildHoodoo(folder: Instance, random: Random, ground: Vector3)
	local piece = "Hoodoo" .. random:NextInteger(1, 3)
	if has(piece .. "Red") then
		-- One tall tower, often with smaller ones worn out of the same rock beside it.
		local tall = random:NextNumber(0.75, 1.2)
		for k = 1, random:NextInteger(1, 3) do
			local size = tall * (if k == 1 then 1 else random:NextNumber(0.35, 0.6))
			local foot = ground
			if k > 1 then
				local a = k * 2.4 + tall * 9
				foot = WorldParts.groundAt(ground.X + math.cos(a) * 5.5, ground.Z + math.sin(a) * 5.5)
				piece = "Hoodoo" .. random:NextInteger(1, 3)
			end
			local wide = size * random:NextNumber(0.85, 1.1)
			local scale = Vector3.new(wide, size, wide)
			local at = turned(foot, random) * CFrame.Angles(random:NextNumber(-0.04, 0.04), 0, 0)
			local red = shade(random, Color3.fromRGB(184, 112, 78), 0.12)
			place(folder, piece .. "Red", at, scale, red, SANDSTONE, true)
			place(folder, piece .. "Pale", at, scale, red:Lerp(Color3.fromRGB(226, 190, 150), 0.55), SANDSTONE, true)
			solid(
				folder,
				Vector3.new(22 * size, 6.4 * wide, 6.4 * wide),
				at * CFrame.new(0, 10 * size, 0) * UPRIGHT,
				ROUND
			)
		end
		return
	end
	local y = -1
	local width = random:NextNumber(6, 9)
	local layers = random:NextInteger(4, 6)
	for k = 1, layers do
		local height = random:NextNumber(3.5, 6)
		-- The last layer is a wide cap balanced on a thin neck.
		local size = if k == layers then width * 1.35 else width * (1 - k * 0.09)
		part({
			Name = "Hoodoo",
			Size = Vector3.new(height, size, size),
			CFrame = CFrame.new(
				ground + Vector3.new(random:NextNumber(-0.5, 0.5), y + height / 2, random:NextNumber(-0.5, 0.5))
			) * CFrame.Angles(random:NextNumber(-0.05, 0.05), 0, random:NextNumber(-0.05, 0.05)) * UPRIGHT,
			Color = if k % 2 == 0 then Color3.fromRGB(212, 146, 104) else Color3.fromRGB(188, 104, 68),
			Material = Enum.Material.Sandstone,
			Shape = Enum.PartType.Cylinder,
			Parent = folder,
		})
		y += height * 0.94
	end
end

local function buildCactus(folder: Instance, random: Random, ground: Vector3)
	local height = random:NextNumber(5, 11)
	-- Young ones have no arms yet.
	local piece = "Cactus" .. (if height < 6.5 then 1 else random:NextInteger(2, 3))
	if has(piece) then
		local size = height / 9.6
		local skin = Color3.fromRGB(random:NextInteger(82, 104), random:NextInteger(116, 130), 80)
		place(folder, piece, turned(ground, random), Vector3.one * size, skin, GRASS, true)
		solid(
			folder,
			Vector3.new(height, 1.7 * size, 1.7 * size),
			CFrame.new(ground + Vector3.yAxis * height * 0.47) * UPRIGHT,
			ROUND
		)
		if random:NextNumber() < 0.6 then
			local top = CFrame.new(ground + Vector3.yAxis * height * 1.005)
			place(folder, "Lily1Bloom", top, Vector3.one, Color3.fromRGB(226, 104, 140), GRASS)
		end
		return
	end
	local green = Color3.fromRGB(random:NextInteger(70, 92), random:NextInteger(126, 146), 78)
	local turn = CFrame.new(ground) * CFrame.Angles(0, random:NextNumber(0, 6.28), 0)
	local width = height * 0.17
	local function stick(cframe: CFrame, length: number, thick: number, main: boolean)
		local p = part({
			Name = "Cactus",
			Size = Vector3.new(length, thick, thick),
			CFrame = cframe,
			Color = green,
			Material = Enum.Material.Grass,
			Shape = Enum.PartType.Cylinder,
			CanCollide = main,
			Parent = folder,
		})
		p.CastShadow = main
	end
	stick(turn * CFrame.new(0, height / 2 - 0.4, 0) * UPRIGHT, height, width, true)
	for _, side in { -1, 1 } do
		if random:NextNumber() < 0.75 then
			local y = height * random:NextNumber(0.4, 0.6)
			local reach = height * 0.22
			local up = height * random:NextNumber(0.22, 0.36)
			stick(turn * CFrame.new(side * reach / 2, y, 0), reach, width * 0.7, false)
			stick(turn * CFrame.new(side * reach, y + up / 2 - width * 0.3, 0) * UPRIGHT, up, width * 0.7, false)
		end
	end
	trim({
		Name = "CactusFlower",
		Size = Vector3.one * width * 0.7,
		CFrame = turn * CFrame.new(0, height - 0.3, 0),
		Color = Color3.fromRGB(255, 110, 150),
		Shape = Enum.PartType.Ball,
		Parent = folder,
	})
end

function EarthDecor.crystals(folder: Instance, random: Random, ground: Vector3, scale: number, lit: boolean)
	local color = Color3.fromHSV(random:NextNumber(0.5, 0.85), 0.7, 1)
	local piece = "Crystal" .. random:NextInteger(1, 2)
	if has(piece) then
		local size = scale * random:NextNumber(0.8, 1.35)
		local deep = Color3.fromHSV(random:NextNumber(0.5, 0.8), 0.55, 0.85)
		local cluster =
			place(folder, piece, turned(ground, random), Vector3.one * size, deep, Enum.Material.Glass, true)
		if cluster then
			NatureKit.harden(cluster, ground.Y)
			cluster.Transparency = 0.12
			cluster.Reflectance = 0.08
			if lit then
				WorldParts.light(cluster, deep, 14 * scale, 1)
			end
		end
		-- Broken stone where the crystals pushed out of the ground.
		for k = 1, 3 do
			local a = k * 2.1 + size
			local spot = ground + Vector3.new(math.cos(a), -0.15, math.sin(a)) * 1.5 * size
			local stone = CFrame.new(spot) * CFrame.Angles(0, a * 3, 0)
			local block = place(
				folder,
				if has("Block" .. k) then "Block" .. k else "Rock" .. k,
				stone,
				Vector3.one * 0.24 * size,
				Color3.fromRGB(104, 100, 98),
				Enum.Material.Slate
			)
			NatureKit.harden(block, ground.Y)
		end
		return
	end
	for k = 1, random:NextInteger(3, 5) do
		local height = random:NextNumber(2, 6) * scale
		local shard = trim({
			Name = "Crystal",
			Size = Vector3.new(height * 0.28, height, height * 0.28),
			CFrame = CFrame.new(ground)
				* CFrame.new(random:NextNumber(-1.6, 1.6) * scale, height * 0.35, random:NextNumber(-1.6, 1.6) * scale)
				* CFrame.Angles(random:NextNumber(-0.4, 0.4), random:NextNumber(0, 6.28), random:NextNumber(-0.4, 0.4)),
			Color = color,
			Material = Enum.Material.Neon,
			Parent = folder,
		})
		if lit and k == 1 then
			WorldParts.light(shard, color, 12 * scale, 0.8)
		end
	end
end

-- Water plants -----------------------------------------------------------------------

-- Lets a flood lift it (see FloodController on the client).
local function floats(p: BasePart?)
	if p then
		CollectionService:AddTag(p, "Floats")
	end
end

-- True on and right beside the dock, which runs from the shore toward the middle of the lake.
local function byDock(x: number, z: number): boolean
	local dock, lake = EarthShape.Sites.Dock.Spot, EarthShape.Lakes[1].Spot
	local start = Vector3.new(dock.x, 0, dock.z)
	local along = (Vector3.new(lake.x, 0, lake.z) - start).Unit
	local from = Vector3.new(x, 0, z) - start
	local out = from:Dot(along)
	return out > -14 and out < 60 and (from - along * out).Magnitude < (if out > 14 then 15 else 9)
end

local function buildLakeLife(wilds: Instance, random: Random)
	-- What would grow through the dock goes in here and is thrown away, so that every
	-- other plant still stands where it always did.
	local waste = Instance.new("Folder")
	for _, lake in EarthShape.Lakes do
		local waterY = WorldParts.waterAt(lake.Spot.x, lake.Spot.z, EarthShape.WATER_LEVEL) + 0.1
		for _ = 1, math.floor(lake.Radius / 4 * Config.Earth.Density) do
			local a = random:NextNumber(0, 6.28)
			local r = lake.Radius * random:NextNumber(0.55, 0.85)
			local x, z = lake.Spot.x + math.cos(a) * r, lake.Spot.z + math.sin(a) * r
			if EarthShape.waterDistanceAt(x, z) > -5 then
				continue
			end
			local folder = if byDock(x, z) then waste else wilds
			local lily = "Lily" .. random:NextInteger(1, 2)
			if has(lily .. "Pads") then
				local at = turned(Vector3.new(x, waterY, z), random)
				local size = Vector3.one * random:NextNumber(0.8, 1.4)
				floats(place(folder, lily .. "Pads", at, size, Color3.fromRGB(74, 112, 56), GRASS))
				if random:NextNumber() < 0.5 then
					local pink = Color3.fromRGB(240, 206, 216)
					floats(place(folder, lily .. "Bloom", at, size, pink, Enum.Material.SmoothPlastic))
				end
				continue
			end
			local width = random:NextNumber(1.8, 3.4)
			local pad = trim({
				Name = "LilyPad",
				Size = Vector3.new(0.15, width, width),
				CFrame = CFrame.new(x, waterY, z) * UPRIGHT,
				Color = Color3.fromRGB(70, 140, 60),
				Shape = Enum.PartType.Cylinder,
				Parent = folder,
			})
			if random:NextNumber() < 0.3 then
				trim({
					Name = "LilyFlower",
					Size = Vector3.one * 0.8,
					CFrame = CFrame.new(pad.Position + Vector3.yAxis * 0.3),
					Color = Color3.fromRGB(255, 190, 220),
					Shape = Enum.PartType.Ball,
					Parent = folder,
				})
			end
		end
		for _ = 1, math.floor(lake.Radius * 0.7 * Config.Earth.Density) do
			local a = random:NextNumber(0, 6.28)
			-- Walk outwards until the shore, so reeds follow its real shape.
			local r = lake.Radius * 0.7
			while EarthShape.waterDistanceAt(lake.Spot.x + math.cos(a) * r, lake.Spot.z + math.sin(a) * r) < -1 do
				r += 2
			end
			local x, z = lake.Spot.x + math.cos(a) * r, lake.Spot.z + math.sin(a) * r
			local height = random:NextNumber(2.5, 5)
			if EarthShape.trailDistanceAt(x, z) < 8 then
				continue
			end
			local folder = if byDock(x, z) then waste else wilds
			local clump = "Reeds" .. random:NextInteger(1, 2)
			if has(clump .. "Blades") then
				local at = turned(Vector3.new(x, EarthShape.heightAt(x, z), z), random)
				local size = Vector3.one * random:NextNumber(0.7, 1.15)
				local green = Color3.fromRGB(random:NextInteger(104, 130), 124, 66)
				place(folder, clump .. "Blades", at, size, green, GRASS)
				place(folder, clump .. "Tails", at, size, Color3.fromRGB(98, 66, 42), Enum.Material.Fabric)
				continue
			end
			local lean = CFrame.Angles(random:NextNumber(-0.15, 0.15), 0, random:NextNumber(-0.15, 0.15))
			local reed = trim({
				Name = "Reed",
				Size = Vector3.new(0.22, height, 0.22),
				CFrame = CFrame.new(x, EarthShape.heightAt(x, z) + height / 2 - 0.5, z) * lean,
				Color = Color3.fromRGB(120, 140, 70),
				Material = Enum.Material.Grass,
				Parent = folder,
			})
			if random:NextNumber() < 0.5 then
				trim({
					Name = "Cattail",
					Size = Vector3.new(0.5, 1.2, 0.5),
					CFrame = reed.CFrame * CFrame.new(0, height * 0.42, 0),
					Color = Color3.fromRGB(110, 72, 44),
					Parent = folder,
				})
			end
		end
	end
	waste:Destroy()
end

local function leafy(folder: Instance, random: Random, ground: Vector3, kind: NatureKit.TreeKind)
	if kind == "Oak" and random:NextNumber() < 0.14 then
		kind = "Autumn"
	end
	NatureKit.tree(folder, kind, ground, nil, random)
end

-- Pines that climb the mountains behind the invisible wall.
local function mountainPines(folder: Instance, random: Random)
	local G = EarthShape.Ground
	local wanted = math.floor(Config.Earth.MountainPines * Config.Earth.Density + 0.5)
	local tries = wanted * 6
	if EarthShape.HasRange then
		-- The range brings its own trees (see EarthMountains); these fill the foothills.
		wanted = math.floor(wanted * 0.35)
	end
	while wanted > 0 and tries > 0 do
		tries -= 1
		local a = random:NextNumber(0, math.pi * 2)
		local r = Config.Map.ArenaRadius + random:NextNumber(8, if EarthShape.HasRange then 44 else 84)
		-- A grove: a few pines around one spot, fewer and smaller towards the top.
		for _ = 1, random:NextInteger(3, 9) do
			local x = math.cos(a) * r + random:NextNumber(-13, 13)
			local z = math.sin(a) * r + random:NextNumber(-13, 13)
			local code = EarthShape.groundCodeAt(x, z)
			local height = EarthShape.heightAt(x, z)
			local green = code == G.Grass or code == G.LeafyGrass or code == G.Trail
			local outside = x * x + z * z > (Config.Map.ArenaRadius + 5) ^ 2
			if green and outside and random:NextNumber() < 1.2 - height / 75 then
				wanted -= 1
				local size = random:NextNumber(15, 30) * (1 - math.clamp(height / 160, 0, 0.45))
				NatureKit.farPine(folder, Vector3.new(x, height - 0.5, z), size, random)
			end
		end
	end
end

function EarthDecor.build(folder: Folder)
	local amounts = Config.Earth
	local random = Random.new(Config.Decor.Seed)

	-- Pine forest.
	local forestTree: SpotRules = { Region = "Forest", Trail = 14, Room = 5, Grove = true }
	scatter(random, amounts.ForestPines, forestTree, function(ground)
		NatureKit.tree(folder, "Pine", ground, nil, random)
	end)
	scatter(random, amounts.ForestTrees, forestTree, function(ground)
		leafy(folder, random, ground, if random:NextNumber() < 0.5 then "Birch" else "Oak")
	end)
	scatter(random, amounts.Ferns, { Region = "Forest", Trail = 6, Room = 3 }, function(ground)
		NatureKit.fern(folder, ground, random)
	end)
	scatter(random, amounts.MushroomRings, { Region = "Forest", Trail = 6, Room = 3 }, function(ground)
		buildMushroomRing(folder, random, ground)
	end)
	scatter(random, amounts.FallenLogs, { Region = "Forest", Trail = 12, Room = 7 }, function(ground)
		buildLog(folder, random, ground)
	end)

	-- Lake valley.
	scatter(random, amounts.LakeTrees, { Region = "Lake", Trail = 10, Room = 4, Grove = true }, function(ground)
		local roll = random:NextNumber()
		leafy(folder, random, ground, if roll < 0.3 then "Birch" elseif roll < 0.42 then "Blossom" else "Oak")
	end)
	buildLakeLife(folder, random)

	-- Meadow.
	scatter(random, amounts.MeadowTrees, { Region = "Meadow", Trail = 10, Room = 4, Grove = true }, function(ground)
		leafy(folder, random, ground, if random:NextNumber() < 0.55 then "Apple" else "Oak")
	end)
	scatter(random, amounts.FlowerPatches * 0.65, { Region = "Meadow", Trail = 7, Room = 5 }, function(ground)
		buildFlowers(folder, random, ground)
	end)
	scatter(random, amounts.FlowerPatches * 0.35, { Region = "Lake", Trail = 7, Room = 5 }, function(ground)
		buildFlowers(folder, random, ground)
	end)

	-- Canyon.
	scatter(random, amounts.Hoodoos, { Region = "Canyon", Trail = 16, Room = 6 }, function(ground)
		buildHoodoo(folder, random, ground)
	end)
	scatter(random, amounts.Cacti, { Region = "Canyon", Trail = 8, Room = 3 }, function(ground)
		buildCactus(folder, random, ground)
	end)
	scatter(random, amounts.DeadTrees, { Region = "Canyon", Trail = 10, Room = 4 }, function(ground)
		buildDeadTree(folder, random, ground)
	end)

	-- Everywhere.
	scatter(random, amounts.Bushes, { Trail = 7, Room = 4 }, function(ground)
		if EarthShape.regionAt(ground.X, ground.Z) ~= "Canyon" then
			NatureKit.bush(folder, ground, nil, random)
		end
	end)
	scatter(random, amounts.Boulders, { Trail = 14, Room = 6 }, function(ground)
		buildBoulders(folder, random, ground)
	end)
	local index = 0
	scatter(random, amounts.CrystalClusters, { Trail = 9, Room = 5 }, function(ground)
		index += 1
		EarthDecor.crystals(folder, random, ground, 1, index % 3 == 0)
	end)
	mountainPines(folder, random) -- last, so nothing else moves
end

return EarthDecor
