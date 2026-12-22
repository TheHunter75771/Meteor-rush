--!strict
--[[
	MapService: builds the whole world in code.

	Layout (all sizes in Config.Map / Config.Decor):
	  - The HUB in the middle: a flat plaza with a meteor monument and the 6
	    player plots in a ring around it. Meteors never land here.
	  - The WILDS around the hub, where meteors land. On Earth: four regions
	    planned in World/EarthShape, turned into ground by World/EarthTerrain
	    and filled by World/EarthLandmarks and World/EarthDecor. The Moon's
	    wilds are still built in this file.
	  - DEPOSIT BEACONS in the wilds: step on one to send your ore home.
	  - Mountains and an invisible wall at the edge of the world.

	Built from parts and Roblox Terrain only (no free models). A hand-built
	map can replace this later if it keeps the same names (Map/Plots/PlotN
	with Floor, DepositPad, Refinery, Spawn; Map/Beacons/BeaconN with Pad).
]]

local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local PlotSpots = require(ReplicatedStorage.Shared.PlotSpots)

local World = script.Parent.Parent.World
local BareGround = require(World.BareGround)
local EarthDecor = require(World.EarthDecor)
local EarthLandmarks = require(World.EarthLandmarks)
local EarthMountains = require(World.EarthMountains)
local EarthScenes = require(World.EarthScenes)
local EarthShape = require(World.EarthShape)
local EarthTerrain = require(World.EarthTerrain)
local EarthWater = require(World.EarthWater)
local HubBuilder = require(World.HubBuilder)
local NatureKit = require(World.NatureKit)
local RebirthCave = require(World.RebirthCave)
local RocketBuilder = require(World.RocketBuilder)
local VillagerKit = require(World.VillagerKit)
local WildlifeKit = require(World.WildlifeKit)
local PlotBuilder = require(World.PlotBuilder)
local WorldParts = require(World.WorldParts)
local MeshAssets = require(script.Parent.MeshAssets)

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
	-- The same under every plot.
	for i = 1, Config.Map.PlotCount do
		local at = CFrame.lookAt(PlotSpots.center(i), Vector3.zero)
		local size, length = Config.Map.PlotSize + 24, Config.Map.PlotLength + 24
		terrain:FillBlock(at * CFrame.new(0, GROUND_TOP + 30, 0), Vector3.new(size, 60, length), Enum.Material.Air)
		terrain:FillBlock(at * CFrame.new(0, GROUND_TOP - 2, 0), Vector3.new(size, 4, length), Enum.Material.Ground)
	end
end

-- Wilds decoration ----------------------------------------------------------------

local beaconSpots: { Vector3 } = {}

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
		if not nearBeacon(spot, 25) and PlotSpots.distance(spot.X, spot.Z) > margin then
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
		local at = CFrame.lookAt(pos, Vector3.zero)
		-- A piece of wall from x0 to x1 along it and y0 to y1 up.
		local function wall(x0: number, x1: number, y0: number, y1: number)
			part({
				Name = "Wall",
				Size = Vector3.new(x1 - x0, y1 - y0, 2),
				CFrame = at * CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, 0),
				Color = Color3.new(0, 0, 0),
				Transparency = 1,
				Parent = folder,
			})
		end
		local half = length / 2
		local mouth = at:PointToObjectSpace(RebirthCave.mouth())
		local x0, x1 = mouth.X - RebirthCave.Width / 2, mouth.X + RebirthCave.Width / 2
		if Config.Map.World == "Earth" and math.abs(mouth.Z) < 20 and x0 > -half and x1 < half then
			-- Leave the way into the cave open.
			wall(-half, x0, -10, 110)
			wall(x1, half, -10, 110)
			wall(x0, x1, RebirthCave.Height, 110)
		else
			wall(-half, half, -10, 110)
		end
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
		-- Always loaded for everyone: which ones are unlocked depends on all of them.
		beacon.ModelStreamingMode = Enum.ModelStreamingMode.Persistent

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
	Lighting.Ambient = Color3.new():Lerp(look.OutdoorAmbient, 0.62) -- see SkyController
	-- Natural light: soft shadows, and shade that picks up the color of the sky.
	-- LightingStyle and PrioritizeLightingQuality are set in default.project.json,
	-- because game scripts aren't allowed to change them.
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.25
	Lighting.EnvironmentDiffuseScale = if world == "Earth" then 0.7 else 0
	Lighting.EnvironmentSpecularScale = if world == "Earth" then 0.8 else 0
	for _, child in Lighting:GetChildren() do
		if child:IsA("Sky") or child:IsA("Atmosphere") or child:IsA("PostEffect") then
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
	if world == "Earth" then
		local rays = Instance.new("SunRaysEffect")
		rays.Intensity = 0.07
		rays.Spread = 0.7
		rays.Parent = Lighting
		-- Natural colors: a touch more contrast and warmth.
		local grade = Instance.new("ColorCorrectionEffect")
		grade.Saturation = 0.02
		grade.Contrast = 0.1
		grade.TintColor = Color3.fromRGB(255, 249, 238)
		grade.Parent = Lighting
	end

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

-- Builds one piece of the world. If it breaks, the error shows in red and the rest
-- still gets built, so one mistake can never leave players without a world.
type Timing = { Name: string, Seconds: number }
local timings: { Timing } = {}
local function stage(name: string, build: () -> ())
	local started = os.clock()
	local ok, problem = xpcall(function(): any
		build()
		return nil
	end, debug.traceback)
	table.insert(timings, { Name = name, Seconds = os.clock() - started })
	if not ok then
		task.spawn(error, `[MapService] Could not build the {name}: {problem}`, 0)
	end
	task.wait() -- let the server breathe, so slow computers never time out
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
	stage("ground", function()
		if isMoon then
			buildMoonTerrain(random)
		else
			EarthTerrain.build()
		end
	end)
	stage("3D pieces", MeshAssets.waitForKit) -- the ground is built while they load

	local map = Instance.new("Folder")
	map.Name = "Map"

	stage("village", function()
		HubBuilder.build(map)
	end)
	stage("villager pieces", VillagerKit.share)
	stage("animal pieces", WildlifeKit.share)
	local plots = Instance.new("Folder")
	plots.Name = "Plots"
	plots.Parent = map
	for i = 1, Config.Map.PlotCount do
		stage(`plot {i}`, function()
			PlotBuilder.build(i, plots)
		end)
	end
	stage("beacons", function()
		buildBeacons(map)
	end)
	if isMoon then
		stage("wilds", function()
			buildMoonWilds(map, random)
		end)
	else
		local decor = Instance.new("Folder")
		decor.Name = "Decor"
		decor.Parent = map
		stage("shared nature pieces", NatureKit.share)
		stage("mountains", function()
			EarthMountains.build(decor)
		end)
		stage("landmarks", function()
			EarthLandmarks.build(decor)
		end)
		stage("launch site", function()
			RocketBuilder.build(map)
		end)
		stage("water", function()
			EarthWater.build(decor)
		end)
		stage("hidden cave", function()
			RebirthCave.build(decor)
		end)
		stage("scenes", function()
			EarthScenes.build(decor)
		end)
		stage("bare ground", function()
			local places: { Instance } = { decor }
			table.insert(places, map:FindFirstChild("LaunchSite") :: Instance)
			table.insert(places, ReplicatedStorage:FindFirstChild("RocketSite") :: Instance)
			BareGround.under(places)
			local cart = Config.WorldEvents.Merchant.Spot
			local spot = EarthShape.atStuds(cart.Angle, cart.Distance)
			BareGround.spot(spot.x, spot.z, 9)
		end)
		stage("plants and rocks", function()
			EarthDecor.build(decor)
		end)
		stage("walls", function()
			buildWalls(decor)
		end)
	end

	local meteors = Instance.new("Folder")
	meteors.Name = "Meteors"
	meteors.Parent = map

	map.Parent = Workspace
	stage("lighting", buildLighting)

	-- Players wait for all of this, so show where the time goes.
	table.sort(timings, function(a: Timing, b: Timing)
		return a.Seconds > b.Seconds
	end)
	local slowest: { string } = {}
	for i = 1, math.min(5, #timings) do
		table.insert(slowest, string.format("%s %.1f s", timings[i].Name, timings[i].Seconds))
	end
	print(`[MapService] Slowest parts of the world: {table.concat(slowest, ", ")}`)
end

-- True if this point is too close to a beacon for a meteor to land.
function MapService.isNearBeacon(position: Vector3, distance: number): boolean
	return nearBeacon(position, distance)
end

-- True if a meteor should not land here: a plot, water, a cliff or a mesa top nobody
-- can reach, or decoration (rocks, trees, buildings) within `radius` studs.
local blockParams = OverlapParams.new()
blockParams.FilterType = Enum.RaycastFilterType.Include
function MapService.isBlocked(position: Vector3, radius: number): boolean
	if PlotSpots.distance(position.X, position.Z) < radius + 4 then
		return true
	end
	if Config.Map.World == "Earth" then
		if not EarthShape.isOpen(position.X, position.Z, radius) then
			return true
		end
		local pad = EarthShape.Sites.LaunchPad
		if
			(Vector2.new(position.X, position.Z) - Vector2.new(pad.Spot.x, pad.Spot.z)).Magnitude
			< pad.Radius + radius
		then
			return true
		end
	end
	local map = Workspace:FindFirstChild("Map")
	local decor = map and map:FindFirstChild("Decor")
	if decor == nil then
		return false
	end
	-- The plots count too, for the lamps outside their back gates.
	local plots = map and map:FindFirstChild("Plots")
	blockParams.FilterDescendantsInstances = if plots then { decor, plots } else { decor }
	local ground = MapService.groundAt(position.X, position.Z)
	-- A tall box so rocks on a slope above or below still count.
	local hits = Workspace:GetPartBoundsInBox(CFrame.new(ground), Vector3.new(radius * 2, 80, radius * 2), blockParams)
	for _, hit in hits do
		-- The box has corners but a crater is round, so leave out what only sits in a corner.
		local away = (hit.Position - ground) * Vector3.new(1, 0, 1)
		if hit.Name ~= "Wall" and away.Magnitude < radius + hit.Size.Magnitude / 2 then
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
