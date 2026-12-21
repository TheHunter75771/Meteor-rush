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

-- A part that is only for looks: no collisions, taps or shadows.
local function trim(props: {
	Name: string,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3,
	Material: Enum.Material?,
	Shape: Enum.PartType?,
	Transparency: number?,
	Parent: Instance,
}): Part
	local p = part({
		Name = props.Name,
		Size = props.Size,
		CFrame = props.CFrame,
		Color = props.Color,
		Material = props.Material,
		Shape = props.Shape,
		Transparency = props.Transparency,
		CanCollide = false,
		Parent = props.Parent,
	})
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	return p
end

local function shade(random: Random, color: Color3, amount: number): Color3
	return color:Lerp(BLACK, random:NextNumber(0, amount))
end

local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- stands a cylinder on its end

-- Trees ---------------------------------------------------------------------------

local function newTree(folder: Instance): Model
	local tree = Instance.new("Model")
	tree.Name = "Tree"
	tree.Parent = folder
	CollectionService:AddTag(tree, "SwayTree")
	return tree
end

local function trunk(tree: Model, ground: Vector3, lean: CFrame, height: number, width: number, color: Color3): Part
	local p = part({
		Name = "Trunk",
		Size = Vector3.new(height, width, width),
		CFrame = CFrame.new(ground) * lean * CFrame.new(0, height / 2 - 0.6, 0) * UPRIGHT,
		Color = color,
		Material = Enum.Material.Wood,
		Shape = Enum.PartType.Cylinder,
		Parent = tree,
	})
	tree.PrimaryPart = p
	return p
end

local function randomLean(random: Random, amount: number): CFrame
	return CFrame.Angles(
		random:NextNumber(-amount, amount),
		random:NextNumber(0, 6.28),
		random:NextNumber(-amount, amount)
	)
end

local function buildPine(folder: Instance, random: Random, ground: Vector3)
	local tree = newTree(folder)
	local height = random:NextNumber(17, 34)
	if random:NextNumber() < 0.08 then
		height *= 1.5 -- a few old giants
	end
	local lean = randomLean(random, 0.03)
	trunk(tree, ground, lean, height * 0.9, height * 0.055, Color3.fromRGB(88, 64, 46))
	-- Square skirts, each turned from the one below, so the edges look jagged like needles.
	local green = Color3.fromRGB(random:NextInteger(34, 52), random:NextInteger(84, 108), random:NextInteger(50, 62))
	local layers = 8
	local spin = random:NextNumber(0, 6.28)
	for k = 0, layers - 1 do
		local t = k / (layers - 1)
		local width = height * (0.43 - t * 0.37) * random:NextNumber(0.92, 1.08)
		local leaves = part({
			Name = "Leaves",
			Size = Vector3.new(width, height * 0.13, width),
			CFrame = CFrame.new(ground) * lean * CFrame.new(0, height * (0.22 + t * 0.77), 0) * CFrame.Angles(
				0,
				spin + k * 0.7,
				0
			) * CFrame.Angles(random:NextNumber(-0.08, 0.08), 0, random:NextNumber(-0.08, 0.08)),
			-- Dark underneath, lighter towards the tip.
			Color = green:Lerp(BLACK, 0.24 * (1 - t)):Lerp(Color3.fromRGB(150, 190, 120), t * 0.3 + k % 2 * 0.06),
			Material = Enum.Material.LeafyGrass,
			CanCollide = false,
			Parent = tree,
		})
		leaves.CastShadow = k < 3
	end
end

local LEAF_COLORS = {
	Color3.fromRGB(86, 148, 62),
	Color3.fromRGB(70, 132, 58),
	Color3.fromRGB(110, 160, 66),
}

local function buildLeafy(
	folder: Instance,
	random: Random,
	ground: Vector3,
	kind: "Oak" | "Birch" | "Apple" | "Blossom"
)
	local tree = newTree(folder)
	local height = random:NextNumber(11, 19)
	local lean = randomLean(random, 0.07)
	local birch = kind == "Birch"
	trunk(
		tree,
		ground,
		lean,
		height,
		height * (if birch then 0.055 else 0.09),
		if birch then Color3.fromRGB(222, 218, 206) else Color3.fromRGB(105, 75, 50)
	)
	local base = if kind == "Blossom" then Color3.fromRGB(245, 170, 200) else LEAF_COLORS[random:NextInteger(1, 3)]
	if kind == "Oak" and random:NextNumber() < 0.14 then
		base = Color3.fromRGB(214, random:NextInteger(116, 156), 52) -- a few autumn trees
	end
	local top = (CFrame.new(ground) * lean * CFrame.new(0, height, 0)).Position
	-- The crown: a shaded ring below, a big middle, and sunlit clumps on top.
	type Clump = { Out: number, Up: number, Size: number, Shade: number }
	local clumps: { Clump } = {}
	local low, high = if birch then 2 else 4, if birch then 2 else 3
	table.insert(clumps, { Out = 0, Up = 0.05, Size = 0.6, Shade = 0 })
	for _ = 1, low do
		table.insert(clumps, { Out = 0.25, Up = random:NextNumber(-0.12, -0.02), Size = 0.44, Shade = -0.2 })
	end
	for _ = 1, high do
		table.insert(clumps, { Out = 0.15, Up = random:NextNumber(0.16, 0.26), Size = 0.36, Shade = 0.16 })
	end
	local spin = random:NextNumber(0, 6.28)
	for k, clump in clumps do
		local size = height * clump.Size * random:NextNumber(0.88, 1.12) * (if birch then 0.8 else 1)
		-- The golden angle, so clumps never line up.
		local a = spin + k * 2.4
		local out = height * clump.Out
		local color = if clump.Shade < 0
			then base:Lerp(BLACK, -clump.Shade)
			else base:Lerp(Color3.fromRGB(255, 246, 180), clump.Shade)
		local leaves = part({
			Name = "Leaves",
			Size = Vector3.one * size,
			CFrame = CFrame.new(top + Vector3.new(math.cos(a) * out, height * clump.Up, math.sin(a) * out)),
			Color = shade(random, color, 0.08),
			Material = Enum.Material.Grass,
			Shape = Enum.PartType.Ball,
			CanCollide = false,
			Parent = tree,
		})
		leaves.CastShadow = k <= 3
		if kind == "Apple" then
			local direction = Vector3.new(math.cos(a * 2.3), -0.35, math.sin(a * 2.3)).Unit
			trim({
				Name = "Apple",
				Size = Vector3.one * 0.9,
				CFrame = CFrame.new(leaves.Position + direction * size * 0.5),
				Color = Color3.fromRGB(214, 50, 46),
				Shape = Enum.PartType.Ball,
				Parent = tree,
			})
		end
	end
	if not birch then
		-- Roots that spread into the ground, and a branch reaching into the leaves.
		local bark = Color3.fromRGB(94, 67, 45)
		for k = 1, 3 do
			trim({
				Name = "Root",
				Size = Vector3.new(height * 0.17, height * 0.05, height * 0.05),
				CFrame = CFrame.new(ground)
					* CFrame.Angles(0, spin + k * 2.1, 0)
					* CFrame.new(height * 0.07, 0.15, 0)
					* CFrame.Angles(0, 0, math.rad(-28)),
				Color = bark,
				Material = Enum.Material.Wood,
				Parent = tree,
			})
		end
		trim({
			Name = "Branch",
			Size = Vector3.new(height * 0.34, height * 0.04, height * 0.04),
			CFrame = CFrame.new(ground)
				* lean
				* CFrame.new(0, height * 0.6, 0)
				* CFrame.Angles(0, spin, math.rad(42))
				* CFrame.new(height * 0.15, 0, 0),
			Color = bark,
			Material = Enum.Material.Wood,
			Shape = Enum.PartType.Cylinder,
			Parent = tree,
		})
	end
	if birch then
		-- Dark bands on the white bark.
		for k = 1, 3 do
			trim({
				Name = "Bark",
				Size = Vector3.new(0.3, height * 0.058, height * 0.058),
				CFrame = CFrame.new(ground) * lean * CFrame.new(0, height * (0.12 + k * 0.17), 0) * UPRIGHT,
				Color = Color3.fromRGB(60, 56, 52),
				Shape = Enum.PartType.Cylinder,
				Parent = tree,
			})
		end
	end
end

local function buildDeadTree(folder: Instance, random: Random, ground: Vector3)
	local height = random:NextNumber(9, 15)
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

local function buildBush(folder: Instance, random: Random, ground: Vector3)
	local green = Color3.fromRGB(random:NextInteger(55, 85), random:NextInteger(115, 148), 55)
	local berries = random:NextNumber() < 0.3
	for k = 1, random:NextInteger(2, 4) do
		local size = random:NextNumber(2.4, 4.6)
		local bush = trim({
			Name = "Bush",
			Size = Vector3.one * size,
			CFrame = CFrame.new(ground + Vector3.new(random:NextNumber(-2, 2), size * 0.3, random:NextNumber(-2, 2))),
			Color = shade(random, green, 0.12),
			Material = Enum.Material.Grass,
			Shape = Enum.PartType.Ball,
			Parent = folder,
		})
		if berries and k <= 2 then
			for _ = 1, 3 do
				local direction = (random:NextUnitVector() + Vector3.yAxis).Unit
				trim({
					Name = "Berry",
					Size = Vector3.one * 0.4,
					CFrame = CFrame.new(bush.Position + direction * size * 0.5),
					Color = Color3.fromRGB(200, 40, 70),
					Shape = Enum.PartType.Ball,
					Parent = folder,
				})
			end
		end
	end
end

local function buildFern(folder: Instance, random: Random, ground: Vector3)
	local turn = random:NextNumber(0, 6.28)
	local color = Color3.fromRGB(random:NextInteger(64, 88), random:NextInteger(128, 150), 62)
	for k = 1, 5 do
		trim({
			Name = "Fern",
			Size = Vector3.new(0.7, 0.12, random:NextNumber(2.4, 3.6)),
			CFrame = CFrame.new(ground)
				* CFrame.Angles(0, turn + k / 5 * math.pi * 2, 0)
				* CFrame.Angles(math.rad(32), 0, 0)
				* CFrame.new(0, 0.2, -1.4),
			Color = shade(random, color, 0.2),
			Material = Enum.Material.Grass,
			Parent = folder,
		})
	end
end

local function buildMushroomRing(folder: Instance, random: Random, ground: Vector3)
	local red = random:NextNumber() < 0.6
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
	for _ = 1, random:NextInteger(5, 9) do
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
		local scale = random:NextNumber(3, 9) / math.sqrt(k)
		local x, z = ground.X + random:NextNumber(-5, 5), ground.Z + random:NextNumber(-5, 5)
		local middle = CFrame.new(WorldParts.groundAt(x, z) + Vector3.yAxis * scale * 0.18)
			* CFrame.Angles(0, random:NextNumber(0, 6.28), 0)
		-- Three blocks pushed through each other give a rough, many-sided rock.
		for side = 1, 3 do
			local flat = 1 - side * 0.12
			part({
				Name = "Rock",
				Size = Vector3.new(
					scale * flat * random:NextNumber(0.9, 1.2),
					scale * random:NextNumber(0.55, 0.85),
					scale * flat * random:NextNumber(0.75, 1)
				),
				CFrame = middle
					* CFrame.Angles(random:NextNumber(-0.45, 0.45), side * 0.95, random:NextNumber(-0.45, 0.45)),
				Color = shade(random, base, 0.16),
				Material = if red then Enum.Material.Sandstone else Enum.Material.Slate,
				Parent = folder,
			})
		end
		if not red then
			-- Moss around the foot and a few small stones that broke off.
			for _ = 1, 3 do
				local a = random:NextNumber(0, 6.28)
				local size = scale * random:NextNumber(0.14, 0.26)
				local reach = scale * random:NextNumber(0.65, 0.95)
				local spot = WorldParts.groundAt(x + math.cos(a) * reach, z + math.sin(a) * reach)
				local mossy = random:NextNumber() < 0.5
				trim({
					Name = "Pebble",
					Size = Vector3.new(size * 1.3, size, size),
					CFrame = CFrame.new(spot + Vector3.yAxis * size * 0.2) * CFrame.Angles(a, a * 2, 0.3),
					Color = if mossy then Color3.fromRGB(92, 128, 66) else shade(random, base, 0.2),
					Material = if mossy then Enum.Material.Grass else Enum.Material.Slate,
					Parent = folder,
				})
			end
		end
	end
end

local function buildHoodoo(folder: Instance, random: Random, ground: Vector3)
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
	local green = Color3.fromRGB(random:NextInteger(70, 92), random:NextInteger(126, 146), 78)
	local turn = CFrame.new(ground) * CFrame.Angles(0, random:NextNumber(0, 6.28), 0)
	local width = height * 0.17
	local function stick(cframe: CFrame, length: number, thick: number, solid: boolean)
		local p = part({
			Name = "Cactus",
			Size = Vector3.new(length, thick, thick),
			CFrame = cframe,
			Color = green,
			Material = Enum.Material.Grass,
			Shape = Enum.PartType.Cylinder,
			CanCollide = solid,
			Parent = folder,
		})
		p.CastShadow = solid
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

local function buildLakeLife(folder: Instance, random: Random)
	local waterY = EarthShape.WATER_LEVEL + 0.1
	for _, lake in EarthShape.Lakes do
		for _ = 1, math.floor(lake.Radius / 4 * Config.Earth.Density) do
			local a = random:NextNumber(0, 6.28)
			local r = lake.Radius * random:NextNumber(0.55, 0.85)
			local x, z = lake.Spot.x + math.cos(a) * r, lake.Spot.z + math.sin(a) * r
			if EarthShape.waterDistanceAt(x, z) > -5 then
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
end

function EarthDecor.build(folder: Folder)
	local amounts = Config.Earth
	local random = Random.new(Config.Decor.Seed)

	-- Pine forest.
	local forestTree: SpotRules = { Region = "Forest", Trail = 14, Room = 5, Grove = true }
	scatter(random, amounts.ForestPines, forestTree, function(ground)
		buildPine(folder, random, ground)
	end)
	scatter(random, amounts.ForestTrees, forestTree, function(ground)
		buildLeafy(folder, random, ground, if random:NextNumber() < 0.5 then "Birch" else "Oak")
	end)
	scatter(random, amounts.Ferns, { Region = "Forest", Trail = 6, Room = 3 }, function(ground)
		buildFern(folder, random, ground)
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
		buildLeafy(folder, random, ground, if roll < 0.3 then "Birch" elseif roll < 0.42 then "Blossom" else "Oak")
	end)
	buildLakeLife(folder, random)

	-- Meadow.
	scatter(random, amounts.MeadowTrees, { Region = "Meadow", Trail = 10, Room = 4, Grove = true }, function(ground)
		buildLeafy(folder, random, ground, if random:NextNumber() < 0.55 then "Apple" else "Oak")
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
			buildBush(folder, random, ground)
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
end

return EarthDecor
