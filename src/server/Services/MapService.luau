--!strict
--[[
	MapService: builds the whole world in code.

	Layout (all sizes in Config.Map / Config.Decor):
	  - The HUB in the middle: a flat plaza with a meteor monument and the 6
	    player plots in a ring around it. Meteors never land here.
	  - The WILDS around the hub: Roblox Terrain hills, rock outcrops, glowing
	    crystals and mushrooms. Meteors land anywhere out here.
	  - DEPOSIT BEACONS in the wilds: step on one to send your ore home.
	  - A rocky rim and an invisible wall at the edge of the world.

	Built from parts and Roblox Terrain only (no free models). A hand-built
	map can replace this later if it keeps the same names (Map/Plots/PlotN
	with Floor, DepositPad, Refinery, Spawn; Map/Beacons/BeaconN with Pad).
]]

local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local World = script.Parent.Parent.World
local HubBuilder = require(World.HubBuilder)
local PlotBuilder = require(World.PlotBuilder)
local WorldParts = require(World.WorldParts)

local MapService = {}

local GROUND_TOP = WorldParts.GROUND_TOP
local terrain = Workspace.Terrain
local part = WorldParts.part
local light = WorldParts.light
local worldLabel = WorldParts.worldLabel
local polar = WorldParts.polar

MapService.groundAt = WorldParts.groundAt

-- Terrain ------------------------------------------------------------------------

local function buildMoonTerrain(random: Random)
	terrain:Clear()

	-- Alien colors for the built-in terrain materials.
	-- Space colors: dusty grey-violet regolith, dark basalt, pale salt flats.
	terrain:SetMaterialColor(Enum.Material.Ground, Color3.fromRGB(96, 88, 110))
	terrain:SetMaterialColor(Enum.Material.Basalt, Color3.fromRGB(58, 54, 70))
	terrain:SetMaterialColor(Enum.Material.Salt, Color3.fromRGB(150, 145, 165))
	terrain:SetMaterialColor(Enum.Material.Slate, Color3.fromRGB(78, 74, 92))
	terrain:SetMaterialColor(Enum.Material.Rock, Color3.fromRGB(85, 80, 100))
	terrain:SetMaterialColor(Enum.Material.CrackedLava, Color3.fromRGB(60, 35, 35))
	terrain:SetMaterialColor(Enum.Material.Pavement, Color3.fromRGB(110, 108, 125))

	local radius = Config.Map.ArenaRadius
	local hub = Config.Map.HubRadius

	-- Base ground for the whole world, top at GROUND_TOP.
	terrain:FillCylinder(CFrame.new(0, GROUND_TOP - 8, 0), 16, radius + 40, Enum.Material.Ground)

	-- Rolling hills in the wilds (balls mostly buried under the ground).
	for _ = 1, Config.Decor.HillCount do
		local r = random:NextNumber(Config.Decor.HillMinRadius, Config.Decor.HillMaxRadius)
		local distance = random:NextNumber(hub + r * 0.6, radius - 10)
		local center = polar(random:NextNumber() * math.pi * 2, distance)
		local height = random:NextNumber(0.25, 0.6) -- how much of the ball sticks up
		local roll = random:NextNumber()
		local material = if roll < 0.35
			then Enum.Material.Basalt
			elseif roll < 0.5 then Enum.Material.Slate
			else Enum.Material.Ground
		terrain:FillBall(center + Vector3.new(0, GROUND_TOP - r * (1 - height), 0), r, material)
	end

	-- Pale salt flats.
	for _ = 1, Config.Decor.SaltFlatCount do
		local center = polar(random:NextNumber() * math.pi * 2, random:NextNumber(hub + 30, radius - 30))
		terrain:FillCylinder(
			CFrame.new(center + Vector3.new(0, GROUND_TOP - 1.5, 0)),
			3,
			random:NextNumber(14, 28),
			Enum.Material.Salt
		)
	end

	-- Old, cold craters from meteors long ago: a bowl with a rocky rim.
	for _ = 1, Config.Decor.OldCraterCount do
		local size = random:NextNumber(10, 26)
		local center = polar(random:NextNumber() * math.pi * 2, random:NextNumber(hub + size * 1.5, radius - size - 10))
		local surface = Vector3.new(center.X, GROUND_TOP, center.Z)
		terrain:FillBall(surface - Vector3.new(0, size * 0.25, 0), size * 0.9, Enum.Material.Slate)
		terrain:FillBall(surface + Vector3.new(0, size * 0.4, 0), size * 0.72, Enum.Material.Air)
	end

	-- A rocky rim around the edge of the world.
	local rimCount = 70
	for i = 1, rimCount do
		local angle = (i - 1) / rimCount * math.pi * 2
		local r = random:NextNumber(22, 34)
		local center = polar(angle, radius + random:NextNumber(5, 18))
		terrain:FillBall(center + Vector3.new(0, GROUND_TOP + random:NextNumber(-4, 8), 0), r, Enum.Material.Rock)
	end

	-- Keep the hub perfectly flat (clears any hill that crept in).
	terrain:FillCylinder(CFrame.new(0, GROUND_TOP + 30, 0), 60, hub, Enum.Material.Air)
	terrain:FillCylinder(CFrame.new(0, GROUND_TOP - 2, 0), 4, hub, Enum.Material.Ground)
end

-- Wilds decoration ----------------------------------------------------------------

local beaconSpots: { Vector3 } = {}
local lakes: { { center: Vector3, radius: number } } = {}

local function inLake(position: Vector3, margin: number): boolean
	for _, lake in lakes do
		local flat = Vector3.new(position.X - lake.center.X, 0, position.Z - lake.center.Z)
		if flat.Magnitude < lake.radius + margin then
			return true
		end
	end
	return false
end

local function nearBeacon(position: Vector3, distance: number): boolean
	for _, spot in beaconSpots do
		if (spot * Vector3.new(1, 0, 1) - position * Vector3.new(1, 0, 1)).Magnitude < distance then
			return true
		end
	end
	return false
end

local function randomWildSpot(random: Random, margin: number): Vector3
	for _ = 1, 20 do
		local distance = random:NextNumber(Config.Map.HubRadius + margin, Config.Map.ArenaRadius - margin)
		local spot = polar(random:NextNumber() * math.pi * 2, distance)
		if not nearBeacon(spot, 25) and not inLake(spot, 6) then
			return spot
		end
	end
	return polar(random:NextNumber() * math.pi * 2, Config.Map.ArenaRadius - margin)
end

-- Invisible wall just inside the rocky rim, so nobody walks off the world.
local function buildWalls(folder: Instance)
	local radius = Config.Map.ArenaRadius
	local wallCount = 96
	for i = 1, wallCount do
		local angle = (i - 1) / wallCount * math.pi * 2
		local pos = polar(angle, radius + 1)
		local length = 2 * math.pi * radius / wallCount + 2
		part({
			Name = "Wall",
			Size = Vector3.new(length, 120, 2),
			CFrame = CFrame.lookAt(pos, Vector3.zero) * CFrame.new(0, 50, 0),
			Color = Color3.new(0, 0, 0),
			Transparency = 1,
			Parent = folder,
		})
	end
end

local function buildMoonWilds(map: Folder, random: Random)
	local folder = Instance.new("Folder")
	folder.Name = "Decor"
	folder.Parent = map

	-- Rock outcrops: clusters of tilted slabs.
	for _ = 1, Config.Decor.OutcropCount do
		local spot = randomWildSpot(random, 15)
		local ground = MapService.groundAt(spot.X, spot.Z)
		for _ = 1, random:NextInteger(2, 4) do
			local scale = random:NextNumber(4, 11)
			part({
				Name = "Rock",
				Size = Vector3.new(scale * random:NextNumber(0.6, 1.3), scale * random:NextNumber(0.8, 1.6), scale),
				CFrame = CFrame.new(
					ground + Vector3.new(random:NextNumber(-6, 6), scale * 0.3, random:NextNumber(-6, 6))
				) * CFrame.Angles(
					random:NextNumber(-0.4, 0.4),
					random:NextNumber(0, 6.28),
					random:NextNumber(-0.4, 0.4)
				),
				Color = Color3.fromRGB(
					random:NextInteger(70, 95),
					random:NextInteger(62, 78),
					random:NextInteger(85, 108)
				),
				Material = Enum.Material.Slate,
				Parent = folder,
			})
		end
	end

	-- Crystal clusters: tall glowing shards pointing out of the ground.
	for i = 1, Config.Decor.CrystalClusterCount do
		local spot = randomWildSpot(random, 10)
		local ground, normal = MapService.groundAt(spot.X, spot.Z)
		local color = Color3.fromHSV(random:NextNumber(0.5, 0.85), 0.7, 1)
		local base = CFrame.lookAt(ground, ground + normal) * CFrame.Angles(math.rad(-90), 0, 0)
		local tallest: Part? = nil
		for _ = 1, random:NextInteger(3, 6) do
			local height = random:NextNumber(2.5, 8)
			local shard = part({
				Name = "Crystal",
				Size = Vector3.new(height * 0.3, height, height * 0.3),
				CFrame = base
					* CFrame.new(random:NextNumber(-2, 2), height * 0.4, random:NextNumber(-2, 2))
					* CFrame.Angles(
						random:NextNumber(-0.5, 0.5),
						random:NextNumber(0, 3.14),
						random:NextNumber(-0.5, 0.5)
					),
				Color = color,
				Material = Enum.Material.Neon,
				CanCollide = false,
				Parent = folder,
			})
			if tallest == nil or height > tallest.Size.Y then
				tallest = shard
			end
		end
		-- Only some clusters cast light, to keep phones fast.
		if tallest and i % 3 == 0 then
			light(tallest, color, 18, 1.2)
		end
	end

	-- Glowing mushrooms: stem, cap and spots.
	for i = 1, Config.Decor.MushroomCount do
		local spot = randomWildSpot(random, 10)
		local ground = MapService.groundAt(spot.X, spot.Z)
		local height = random:NextNumber(3, 9)
		local capColor = Color3.fromHSV(random:NextNumber(0.75, 0.95), 0.6, 1)
		local stem = part({
			Name = "MushroomStem",
			Size = Vector3.new(height * 0.18, height, height * 0.18),
			CFrame = CFrame.new(ground + Vector3.new(0, height / 2, 0))
				* CFrame.Angles(random:NextNumber(-0.15, 0.15), 0, random:NextNumber(-0.15, 0.15)),
			Color = Color3.fromRGB(220, 210, 230),
			Material = Enum.Material.SmoothPlastic,
			Parent = folder,
		})
		local cap = part({
			Name = "MushroomCap",
			Size = Vector3.new(height * 0.9, height * 0.35, height * 0.9),
			CFrame = stem.CFrame * CFrame.new(0, height / 2, 0),
			Color = capColor,
			Material = Enum.Material.Neon,
			Shape = Enum.PartType.Ball,
			CanCollide = false,
			Parent = folder,
		})
		for _ = 1, 3 do
			local a = random:NextNumber() * math.pi * 2
			part({
				Name = "MushroomSpot",
				Size = Vector3.one * height * 0.12,
				CFrame = cap.CFrame * CFrame.new(math.cos(a) * height * 0.3, height * 0.12, math.sin(a) * height * 0.3),
				Color = Color3.new(1, 1, 1),
				Material = Enum.Material.Neon,
				Shape = Enum.PartType.Ball,
				CanCollide = false,
				Parent = folder,
			})
		end
		if i % 4 == 0 then
			light(cap, capColor, 14, 1)
		end
	end

	buildWalls(folder)
	-- Asteroids floating in the sky, so it feels like space.
	local sky = Instance.new("Folder")
	sky.Name = "Asteroids"
	sky.Parent = map
	for _ = 1, Config.Decor.AsteroidCount do
		local center = polar(random:NextNumber() * math.pi * 2, random:NextNumber(120, Config.Map.ArenaRadius + 250))
			+ Vector3.new(0, random:NextNumber(140, 300), 0)
		local size = random:NextNumber(8, 30)
		local rockColor =
			Color3.fromRGB(random:NextInteger(60, 85), random:NextInteger(55, 70), random:NextInteger(70, 90))
		local core = part({
			Name = "Asteroid",
			Size = Vector3.one * size,
			CFrame = CFrame.new(center),
			Color = rockColor,
			Material = Enum.Material.Basalt,
			Shape = Enum.PartType.Ball,
			CanCollide = false,
			Parent = sky,
		})
		core.CanQuery = false
		core.CastShadow = false
		for _ = 1, random:NextInteger(2, 4) do
			local lump = part({
				Name = "AsteroidLump",
				Size = Vector3.one * size * random:NextNumber(0.4, 0.7),
				CFrame = CFrame.new(center + random:NextUnitVector() * size * 0.4),
				Color = rockColor:Lerp(Color3.new(0, 0, 0), 0.2),
				Material = Enum.Material.Slate,
				Shape = Enum.PartType.Ball,
				CanCollide = false,
				Parent = sky,
			})
			lump.CanQuery = false
			lump.CastShadow = false
		end
	end
end

-- Earth --------------------------------------------------------------------------

local function buildEarthTerrain(random: Random)
	terrain:Clear()
	terrain:SetMaterialColor(Enum.Material.Grass, Color3.fromRGB(96, 150, 70))
	terrain:SetMaterialColor(Enum.Material.LeafyGrass, Color3.fromRGB(80, 135, 60))
	terrain:SetMaterialColor(Enum.Material.Ground, Color3.fromRGB(120, 95, 70))
	terrain:SetMaterialColor(Enum.Material.Rock, Color3.fromRGB(120, 118, 115))
	terrain:SetMaterialColor(Enum.Material.Sand, Color3.fromRGB(214, 198, 150))
	terrain:SetMaterialColor(Enum.Material.CrackedLava, Color3.fromRGB(60, 35, 35))
	terrain:SetMaterialColor(Enum.Material.Pavement, Color3.fromRGB(150, 148, 140))

	local radius = Config.Map.ArenaRadius
	local hub = Config.Map.HubRadius

	-- Grassy ground for the whole world, top at GROUND_TOP.
	terrain:FillCylinder(CFrame.new(0, GROUND_TOP - 8, 0), 16, radius + 40, Enum.Material.Grass)

	-- Rolling green hills.
	for _ = 1, Config.Decor.HillCount do
		local r = random:NextNumber(Config.Decor.HillMinRadius, Config.Decor.HillMaxRadius)
		local distance = random:NextNumber(hub + r * 0.6, radius - 10)
		local center = polar(random:NextNumber() * math.pi * 2, distance)
		local height = random:NextNumber(0.2, 0.5)
		local roll = random:NextNumber()
		local material = if roll < 0.6
			then Enum.Material.Grass
			elseif roll < 0.85 then Enum.Material.LeafyGrass
			else Enum.Material.Ground
		terrain:FillBall(center + Vector3.new(0, GROUND_TOP - r * (1 - height), 0), r, material)
	end

	-- Mountains around the edge of the world, rocky with grassy feet.
	local rimCount = 60
	for i = 1, rimCount do
		local angle = (i - 1) / rimCount * math.pi * 2
		local r = random:NextNumber(30, 48)
		local center = polar(angle, radius + random:NextNumber(12, 28))
		terrain:FillBall(center + Vector3.new(0, GROUND_TOP + random:NextNumber(-6, 14), 0), r, Enum.Material.Rock)
		terrain:FillBall(center * 0.97 + Vector3.new(0, GROUND_TOP - r * 0.6, 0), r * 0.9, Enum.Material.Grass)
	end

	-- Lakes with sandy beaches.
	for _ = 1, Config.Decor.LakeCount do
		local r = random:NextNumber(16, 28)
		local center = Vector3.zero
		for _ = 1, 20 do
			center = polar(random:NextNumber() * math.pi * 2, random:NextNumber(hub + r + 20, radius - r - 30))
			if not inLake(center, r + 20) then
				break
			end
		end
		table.insert(lakes, { center = center, radius = r })
		-- Clear any hill, lay a beach, dig the bowl, then fill it with water.
		terrain:FillCylinder(CFrame.new(center + Vector3.new(0, GROUND_TOP + 20, 0)), 40, r + 8, Enum.Material.Air)
		terrain:FillCylinder(CFrame.new(center + Vector3.new(0, GROUND_TOP - 2, 0)), 4, r + 8, Enum.Material.Sand)
		terrain:FillCylinder(CFrame.new(center + Vector3.new(0, GROUND_TOP - 3, 0)), 10, r, Enum.Material.Air)
		terrain:FillBall(center + Vector3.new(0, GROUND_TOP - r * 0.9, 0), r * 0.7, Enum.Material.Sand)
		terrain:FillCylinder(CFrame.new(center + Vector3.new(0, GROUND_TOP - 4.5, 0)), 7, r, Enum.Material.Water)
	end

	-- Keep the hub perfectly flat.
	terrain:FillCylinder(CFrame.new(0, GROUND_TOP + 30, 0), 60, hub, Enum.Material.Air)
	terrain:FillCylinder(CFrame.new(0, GROUND_TOP - 2, 0), 4, hub, Enum.Material.Grass)
end

local function buildTree(folder: Instance, random: Random, ground: Vector3)
	local height = random:NextNumber(10, 20)
	local pine = random:NextNumber() < 0.35
	local trunk = part({
		Name = "Trunk",
		Size = Vector3.new(height, height * 0.09, height * 0.09),
		CFrame = CFrame.new(ground + Vector3.new(0, height / 2 - 0.5, 0))
			* CFrame.Angles(0, random:NextNumber(0, 6.28), math.rad(90) + random:NextNumber(-0.08, 0.08)),
		Color = Color3.fromRGB(105, 75, 50),
		Material = Enum.Material.Wood,
		Shape = Enum.PartType.Cylinder,
		Parent = folder,
	})
	local top = trunk.Position + Vector3.new(0, height / 2, 0)
	if pine then
		-- Pine: stacked, shrinking layers.
		local green = Color3.fromRGB(45, random:NextInteger(95, 115), 55)
		for k = 0, 3 do
			local size = height * (0.75 - k * 0.15)
			part({
				Name = "Leaves",
				Size = Vector3.new(size, height * 0.18, size),
				CFrame = CFrame.new(top + Vector3.new(0, -height * 0.25 + k * height * 0.17, 0))
					* CFrame.Angles(0, random:NextNumber(0, 6.28), 0),
				Color = green:Lerp(Color3.new(0, 0, 0), k * 0.04),
				Material = Enum.Material.Grass,
				CanCollide = false,
				Parent = folder,
			})
		end
	else
		-- Leafy tree: a cluster of overlapping balls, sometimes autumn colored.
		local autumn = random:NextNumber() < 0.15
		local base = if autumn
			then Color3.fromRGB(210, random:NextInteger(110, 150), 50)
			else Color3.fromRGB(random:NextInteger(60, 90), random:NextInteger(130, 160), 60)
		for _ = 1, random:NextInteger(3, 5) do
			local size = height * random:NextNumber(0.4, 0.6)
			part({
				Name = "Leaves",
				Size = Vector3.one * size,
				CFrame = CFrame.new(top + random:NextUnitVector() * height * 0.18 + Vector3.new(0, height * 0.05, 0)),
				Color = base:Lerp(Color3.new(0, 0, 0), random:NextNumber(0, 0.15)),
				Material = Enum.Material.Grass,
				Shape = Enum.PartType.Ball,
				CanCollide = false,
				Parent = folder,
			})
		end
	end
end

local function buildEarthWilds(map: Folder, random: Random)
	local folder = Instance.new("Folder")
	folder.Name = "Decor"
	folder.Parent = map

	for _ = 1, Config.Decor.TreeCount do
		local spot = randomWildSpot(random, 12)
		buildTree(folder, random, (MapService.groundAt(spot.X, spot.Z)))
	end

	-- Bushes: low clumps of leaves.
	for _ = 1, Config.Decor.BushCount do
		local spot = randomWildSpot(random, 8)
		local ground = MapService.groundAt(spot.X, spot.Z)
		local green = Color3.fromRGB(random:NextInteger(55, 85), random:NextInteger(120, 150), 55)
		for _ = 1, random:NextInteger(2, 4) do
			local size = random:NextNumber(2.5, 4.5)
			part({
				Name = "Bush",
				Size = Vector3.one * size,
				CFrame = CFrame.new(
					ground + Vector3.new(random:NextNumber(-2, 2), size * 0.3, random:NextNumber(-2, 2))
				),
				Color = green,
				Material = Enum.Material.Grass,
				Shape = Enum.PartType.Ball,
				CanCollide = false,
				Parent = folder,
			})
		end
	end

	-- Flower patches: little colored dots in the grass.
	local flowerColors = {
		Color3.fromRGB(255, 220, 70),
		Color3.fromRGB(255, 120, 160),
		Color3.fromRGB(240, 240, 255),
		Color3.fromRGB(170, 120, 255),
	}
	for _ = 1, Config.Decor.FlowerPatchCount do
		local spot = randomWildSpot(random, 6)
		local color = flowerColors[random:NextInteger(1, #flowerColors)]
		-- Floating pollen and little bugs drifting above the patch.
		local pollenGround = MapService.groundAt(spot.X, spot.Z)
		local pollen = part({
			Name = "PollenSource",
			Size = Vector3.new(8, 1, 8),
			CFrame = CFrame.new(pollenGround + Vector3.new(0, 1.5, 0)),
			Color = Color3.new(1, 1, 1),
			Transparency = 1,
			CanCollide = false,
			Parent = folder,
		})
		pollen.CanQuery = false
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
		motes.Parent = pollen
		for _ = 1, random:NextInteger(6, 12) do
			local offset = Vector3.new(random:NextNumber(-5, 5), 0, random:NextNumber(-5, 5))
			local ground = MapService.groundAt(spot.X + offset.X, spot.Z + offset.Z)
			local flower = part({
				Name = "Flower",
				Size = Vector3.new(0.6, 0.6, 0.6),
				CFrame = CFrame.new(ground + Vector3.new(0, 0.6, 0)),
				Color = color,
				Material = Enum.Material.SmoothPlastic,
				Shape = Enum.PartType.Ball,
				CanCollide = false,
				Parent = folder,
			})
			flower.CanQuery = false
			flower.CastShadow = false
		end
	end

	-- Lake details: lily pads, reeds around the shore and a little wooden dock.
	for _, lake in lakes do
		local waterY = GROUND_TOP - 0.9
		for _ = 1, math.floor(lake.radius / 3) do
			local at = lake.center + polar(random:NextNumber() * math.pi * 2, random:NextNumber(2, lake.radius - 3))
			local pad = part({
				Name = "LilyPad",
				Size = Vector3.new(0.15, random:NextNumber(1.8, 3), random:NextNumber(1.8, 3)),
				CFrame = CFrame.new(at.X, waterY, at.Z) * CFrame.Angles(0, random:NextNumber(0, 6.28), math.rad(90)),
				Color = Color3.fromRGB(70, 140, 60),
				Material = Enum.Material.SmoothPlastic,
				Shape = Enum.PartType.Cylinder,
				CanCollide = false,
				Parent = folder,
			})
			pad.CanQuery = false
			if random:NextNumber() < 0.3 then
				local bloom = part({
					Name = "LilyFlower",
					Size = Vector3.one * 0.7,
					CFrame = CFrame.new(pad.Position + Vector3.new(0, 0.3, 0)),
					Color = Color3.fromRGB(255, 190, 220),
					Material = Enum.Material.SmoothPlastic,
					Shape = Enum.PartType.Ball,
					CanCollide = false,
					Parent = folder,
				})
				bloom.CanQuery = false
			end
		end
		for _ = 1, math.floor(lake.radius * 1.2) do
			local at = lake.center + polar(random:NextNumber() * math.pi * 2, lake.radius + random:NextNumber(-1, 2))
			local height = random:NextNumber(2, 4)
			local reed = part({
				Name = "Reed",
				Size = Vector3.new(0.2, height, 0.2),
				CFrame = CFrame.new(at.X, GROUND_TOP - 1 + height / 2, at.Z)
					* CFrame.Angles(random:NextNumber(-0.2, 0.2), 0, random:NextNumber(-0.2, 0.2)),
				Color = Color3.fromRGB(120, 140, 70),
				Material = Enum.Material.Grass,
				CanCollide = false,
				Parent = folder,
			})
			reed.CanQuery = false
		end
		-- Dock pointing at the hub side of the lake.
		local toward = (Vector3.zero - lake.center).Unit
		local shore = lake.center + toward * (lake.radius + 3)
		local dockCFrame = CFrame.lookAt(shore, lake.center) + Vector3.new(0, GROUND_TOP + 0.2, 0)
		local length = math.min(14, lake.radius * 0.6)
		for k = 0, math.floor(length / 1.6) do
			part({
				Name = "DockPlank",
				Size = Vector3.new(5, 0.4, 1.4),
				CFrame = dockCFrame * CFrame.new(0, 0, -k * 1.6),
				Color = Color3.fromRGB(140, 105, 70):Lerp(Color3.new(0, 0, 0), random:NextNumber(0, 0.15)),
				Material = Enum.Material.WoodPlanks,
				Parent = folder,
			})
		end
		for _, x in { -2.3, 2.3 } do
			for k = 1, 3 do
				part({
					Name = "DockPost",
					Size = Vector3.new(0.5, 5, 0.5),
					CFrame = dockCFrame * CFrame.new(x, -1.8, -k * length / 3),
					Color = Color3.fromRGB(90, 65, 45),
					Material = Enum.Material.Wood,
					Parent = folder,
				})
			end
		end
	end

	-- Grey boulders.
	for _ = 1, Config.Decor.OutcropCount do
		local spot = randomWildSpot(random, 15)
		local ground = MapService.groundAt(spot.X, spot.Z)
		for _ = 1, random:NextInteger(1, 3) do
			local scale = random:NextNumber(3, 9)
			part({
				Name = "Rock",
				Size = Vector3.new(scale * random:NextNumber(0.8, 1.3), scale * random:NextNumber(0.6, 1.0), scale),
				CFrame = CFrame.new(
					ground + Vector3.new(random:NextNumber(-5, 5), scale * 0.2, random:NextNumber(-5, 5))
				) * CFrame.Angles(
					random:NextNumber(-0.3, 0.3),
					random:NextNumber(0, 6.28),
					random:NextNumber(-0.3, 0.3)
				),
				Color = Color3.fromRGB(
					random:NextInteger(110, 135),
					random:NextInteger(108, 128),
					random:NextInteger(100, 120)
				),
				Material = Enum.Material.Slate,
				Parent = folder,
			})
		end
	end

	-- Meteor crystals: glowing shards left by old impacts.
	for i = 1, Config.Decor.EarthCrystalCount do
		local spot = randomWildSpot(random, 10)
		local ground, normal = MapService.groundAt(spot.X, spot.Z)
		local color = Color3.fromHSV(random:NextNumber(0.5, 0.85), 0.7, 1)
		local base = CFrame.lookAt(ground, ground + normal) * CFrame.Angles(math.rad(-90), 0, 0)
		for _ = 1, random:NextInteger(3, 5) do
			local height = random:NextNumber(2, 6)
			local shard = part({
				Name = "Crystal",
				Size = Vector3.new(height * 0.3, height, height * 0.3),
				CFrame = base
					* CFrame.new(random:NextNumber(-1.5, 1.5), height * 0.35, random:NextNumber(-1.5, 1.5))
					* CFrame.Angles(
						random:NextNumber(-0.4, 0.4),
						random:NextNumber(0, 6.28),
						random:NextNumber(-0.4, 0.4)
					),
				Color = color,
				Material = Enum.Material.Neon,
				CanCollide = false,
				Parent = folder,
			})
			if i % 3 == 0 then
				light(shard, color, 10, 0.8)
			end
		end
	end

	buildWalls(folder)
end

-- Beacons --------------------------------------------------------------------------

local function buildBeacons(map: Folder)
	local folder = Instance.new("Folder")
	folder.Name = "Beacons"
	folder.Parent = map

	for i = 1, Config.Map.BeaconCount do
		local angle = (i - 0.5) / Config.Map.BeaconCount * math.pi * 2
		local spot = polar(angle, Config.Map.BeaconRingRadius)
		local ground = MapService.groundAt(spot.X, spot.Z)
		-- Flatten a small area so the beacon sits level.
		terrain:FillCylinder(CFrame.new(spot.X, ground.Y + 20, spot.Z), 40, 16, Enum.Material.Air)
		terrain:FillCylinder(CFrame.new(spot.X, ground.Y - 2, spot.Z), 4, 16, Enum.Material.Pavement)
		local base = CFrame.new(spot.X, ground.Y, spot.Z)
		table.insert(beaconSpots, base.Position)

		local beacon = Instance.new("Model")
		beacon.Name = "Beacon" .. i

		local pad = part({
			Name = "Pad",
			Size = Vector3.new(1, 14, 14),
			CFrame = base * CFrame.new(0, 0.6, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(80, 200, 255),
			Material = Enum.Material.Neon,
			Shape = Enum.PartType.Cylinder,
			Parent = beacon,
		})
		beacon.PrimaryPart = pad
		part({
			Name = "PadRim",
			Size = Vector3.new(0.9, 16, 16),
			CFrame = pad.CFrame * CFrame.new(-0.1, 0, 0),
			Color = Color3.fromRGB(45, 45, 60),
			Material = Enum.Material.Metal,
			Shape = Enum.PartType.Cylinder,
			Parent = beacon,
		})
		for k = 1, 3 do
			local a = k / 3 * math.pi * 2
			part({
				Name = "Pylon",
				Size = Vector3.new(1.4, 16, 1.4),
				CFrame = base
					* CFrame.new(math.cos(a) * 8.5, 8, math.sin(a) * 8.5)
					* CFrame.Angles(math.cos(a) * 0.2, 0, math.sin(a) * -0.2),
				Color = Color3.fromRGB(60, 60, 75),
				Material = Enum.Material.Metal,
				Parent = beacon,
			})
		end
		local core = part({
			Name = "Core",
			Size = Vector3.new(3, 5, 3),
			CFrame = base * CFrame.new(0, 17, 0) * CFrame.Angles(0, math.rad(45), math.rad(45)),
			Color = Color3.fromRGB(120, 220, 255),
			Material = Enum.Material.Neon,
			CanCollide = false,
			Parent = beacon,
		})
		light(core, Color3.fromRGB(120, 220, 255), 40, 2)
		-- Tall faint light column so beacons are easy to find from far away.
		part({
			Name = "LightColumn",
			Size = Vector3.new(160, 2.5, 2.5),
			CFrame = base * CFrame.new(0, 100, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(120, 220, 255),
			Material = Enum.Material.Neon,
			Shape = Enum.PartType.Cylinder,
			Transparency = 0.7,
			CanCollide = false,
			Parent = beacon,
		})
		-- Two rings of glowing segments around the core. Clients spin them.
		local ringHub = part({
			Name = "RingHub",
			Size = Vector3.one,
			CFrame = base * CFrame.new(0, 12, 0),
			Color = Color3.new(1, 1, 1),
			Transparency = 1,
			CanCollide = false,
			Parent = beacon,
		})
		ringHub.CanQuery = false
		for ring, ringData in { { radius = 5.5, y = -2, count = 12 }, { radius = 4, y = 3, count = 9 } } do
			for k = 1, ringData.count do
				local a = k / ringData.count * math.pi * 2
				local segment = Instance.new("Part")
				segment.Name = "RingSegment"
				segment.Size = Vector3.new(0.5, 0.5, 2 * math.pi * ringData.radius / ringData.count * 0.7)
				segment.CFrame = ringHub.CFrame * CFrame.Angles(0, -a, 0) * CFrame.new(ringData.radius, ringData.y, 0)
				segment.Color = if ring == 1 then Color3.fromRGB(120, 220, 255) else Color3.fromRGB(200, 140, 255)
				segment.Material = Enum.Material.Neon
				segment.Anchored = false
				segment.CanCollide = false
				segment.CanQuery = false
				segment.CanTouch = false
				segment.Massless = true
				segment.Parent = beacon
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = ringHub
				weld.Part1 = segment
				weld.Parent = segment
			end
		end

		worldLabel({
			Adornee = pad,
			Name = "Hint",
			Title = "ORE BEACON",
			Subtitle = "Step on to send ore home",
			OffsetY = 23,
			Width = 16,
			Height = 5,
			MaxDistance = 90,
			Accent = Color3.fromRGB(120, 220, 255),
		})
		beacon.Parent = folder
	end
end

-- Lighting -------------------------------------------------------------------------

local function buildLighting()
	local world = Config.Map.World
	local look = Config.Worlds[world]
	Lighting.ClockTime = look.ClockTime
	Lighting.Brightness = look.Brightness
	Lighting.OutdoorAmbient = look.OutdoorAmbient
	for _, child in Lighting:GetChildren() do
		if child:IsA("Sky") or child:IsA("Atmosphere") or child:IsA("BloomEffect") then
			child:Destroy()
		end
	end
	local sky = Instance.new("Sky")
	if world == "Moon" then
		sky.StarCount = 5000
		sky.CelestialBodiesShown = true
		sky.MoonTextureId = "rbxasset://sky/moon.jpg"
		sky.MoonAngularSize = 28 -- a huge moon hanging over the map
	end
	sky.Parent = Lighting
	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Density = look.AtmosphereDensity
	atmosphere.Color = look.AtmosphereColor
	atmosphere.Decay = look.AtmosphereDecay
	atmosphere.Glare = look.AtmosphereGlare
	atmosphere.Haze = look.AtmosphereHaze
	atmosphere.Parent = Lighting
	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = if world == "Moon" then 0.6 else 0.35
	bloom.Size = 24
	bloom.Threshold = if world == "Moon" then 1.6 else 2
	bloom.Parent = Lighting

	local old = terrain:FindFirstChildOfClass("Clouds")
	if old then
		old:Destroy()
	end
	if look.Clouds > 0 then
		local clouds = Instance.new("Clouds")
		clouds.Cover = look.Clouds
		clouds.Density = 0.6
		clouds.Color = Color3.new(1, 1, 1)
		clouds.Parent = terrain
	end
end

function MapService.init()
	-- Remove the default Baseplate template parts if this is a fresh place.
	for _, name in { "Baseplate", "SpawnLocation" } do
		local existing = Workspace:FindFirstChild(name)
		if existing then
			existing:Destroy()
		end
	end
	local old = Workspace:FindFirstChild("Map")
	if old then
		old:Destroy()
	end

	local random = Random.new(Config.Decor.Seed)
	local isMoon = Config.Map.World == "Moon"
	if isMoon then
		buildMoonTerrain(random)
	else
		buildEarthTerrain(random)
	end

	local map = Instance.new("Folder")
	map.Name = "Map"

	HubBuilder.build(map)
	local plots = Instance.new("Folder")
	plots.Name = "Plots"
	plots.Parent = map
	for i = 1, Config.Map.PlotCount do
		PlotBuilder.build(i, plots)
	end
	buildBeacons(map)
	if isMoon then
		buildMoonWilds(map, random)
	else
		buildEarthWilds(map, random)
	end

	local meteors = Instance.new("Folder")
	meteors.Name = "Meteors"
	meteors.Parent = map

	map.Parent = Workspace
	buildLighting()
end

-- True if this point is too close to a beacon for a meteor to land.
function MapService.isNearBeacon(position: Vector3, distance: number): boolean
	return nearBeacon(position, distance)
end

-- True if a lake or decoration (rocks, trees, crystals) is within `radius` studs
-- of this spot, ignoring height. Meteors use it to avoid landing on rocks.
local blockParams = OverlapParams.new()
blockParams.FilterType = Enum.RaycastFilterType.Include
function MapService.isBlocked(position: Vector3, radius: number): boolean
	if inLake(position, radius) then
		return true
	end
	local map = Workspace:FindFirstChild("Map")
	local decor = map and map:FindFirstChild("Decor")
	if decor == nil then
		return false
	end
	blockParams.FilterDescendantsInstances = { decor }
	local ground = MapService.groundAt(position.X, position.Z)
	-- A tall box so rocks on a slope above or below still count.
	local hits = Workspace:GetPartBoundsInBox(CFrame.new(ground), Vector3.new(radius * 2, 80, radius * 2), blockParams)
	for _, hit in hits do
		if hit.Name ~= "Wall" then
			return true
		end
	end
	return false
end

function MapService.getPlots(): { Model }
	local map = Workspace:WaitForChild("Map")
	local list: { Model } = {}
	for _, child in map:WaitForChild("Plots"):GetChildren() do
		if child:IsA("Model") then
			table.insert(list, child)
		end
	end
	table.sort(list, function(a, b)
		return (a:GetAttribute("Index") :: number) < (b:GetAttribute("Index") :: number)
	end)
	return list
end

function MapService.getBeaconPads(): { BasePart }
	local list: { BasePart } = {}
	local map = Workspace:WaitForChild("Map")
	for _, beacon in map:WaitForChild("Beacons"):GetChildren() do
		local pad = beacon:FindFirstChild("Pad")
		if pad and pad:IsA("BasePart") then
			table.insert(list, pad)
		end
	end
	return list
end

function MapService.getMeteorFolder(): Folder
	return Workspace:WaitForChild("Map"):WaitForChild("Meteors") :: Folder
end

return MapService
