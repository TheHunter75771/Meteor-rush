--!strict
--[[
	HubBuilder: the flat plaza in the middle of the world (monument, paths,
	lamps, benches and the fallback spawn).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local WorldParts = require(script.Parent.WorldParts)

local GROUND_TOP = WorldParts.GROUND_TOP
local light = WorldParts.light
local part = WorldParts.part
local polar = WorldParts.polar
local worldLabel = WorldParts.worldLabel

local HubBuilder = {}

function HubBuilder.build(map: Folder)
	local folder = Instance.new("Folder")
	folder.Name = "Hub"
	folder.Parent = map

	-- Stone plaza with a glowing ring.
	part({
		Name = "Plaza",
		Size = Vector3.new(1, 100, 100),
		CFrame = CFrame.new(0, GROUND_TOP + 0.5, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(105, 100, 120),
		Material = Enum.Material.Cobblestone,
		Shape = Enum.PartType.Cylinder,
		Parent = folder,
	})
	part({
		Name = "PlazaRing",
		Size = Vector3.new(1.05, 102, 102),
		CFrame = CFrame.new(0, GROUND_TOP + 0.45, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(255, 160, 60),
		Material = Enum.Material.Neon,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = folder,
	})

	-- Monument: a big meteor on a pedestal with two glowing rings.
	local pedestal = part({
		Name = "Pedestal",
		Size = Vector3.new(14, 6, 14),
		CFrame = CFrame.new(0, GROUND_TOP + 4, 0),
		Color = Color3.fromRGB(70, 65, 85),
		Material = Enum.Material.Marble,
		Parent = folder,
	})
	local rock = part({
		Name = "MonumentMeteor",
		Size = Vector3.one * 12,
		CFrame = pedestal.CFrame * CFrame.new(0, 10, 0),
		Color = Color3.fromRGB(80, 60, 55),
		Material = Enum.Material.Basalt,
		Shape = Enum.PartType.Ball,
		Parent = folder,
	})
	local fire = Instance.new("Fire")
	fire.Size = 8
	fire.Heat = 6
	fire.Parent = rock
	light(rock, Color3.fromRGB(255, 140, 50), 40, 2)
	for i, tilt in { 20, -35 } do
		part({
			Name = "MonumentRing" .. i,
			Size = Vector3.new(0.6, 20 + i * 3, 20 + i * 3),
			CFrame = rock.CFrame * CFrame.Angles(math.rad(tilt), math.rad(i * 50), math.rad(90)),
			Color = Color3.fromRGB(120, 200, 255),
			Material = Enum.Material.ForceField,
			Shape = Enum.PartType.Cylinder,
			CanCollide = false,
			Parent = folder,
		})
	end
	worldLabel({
		Adornee = pedestal,
		Name = "Title",
		Title = "METEOR RUSH",
		Subtitle = "Mine meteors. Refine ore. Get rich.",
		OffsetY = 24,
		Width = 26,
		Height = 7,
		MaxDistance = 220,
		Accent = Color3.fromRGB(255, 170, 60),
	})

	-- Paved paths from the plaza to each plot and out toward each beacon.
	local function path(angle: number, from: number, to: number)
		local length = to - from
		local mid = polar(angle, from + length / 2)
		part({
			Name = "Path",
			Size = Vector3.new(10, 0.4, length),
			CFrame = CFrame.lookAt(mid, mid + polar(angle, 1)) + Vector3.new(0, GROUND_TOP + 0.2, 0),
			Color = Color3.fromRGB(120, 115, 135),
			Material = Enum.Material.Pavement,
			Parent = folder,
		})
	end
	for i = 1, Config.Map.PlotCount do
		path((i - 1) / Config.Map.PlotCount * math.pi * 2, 50, Config.Map.PlotRingRadius - Config.Map.PlotSize / 2)
	end
	for i = 1, Config.Map.BeaconCount do
		path((i - 0.5) / Config.Map.BeaconCount * math.pi * 2, 50, Config.Map.HubRadius)
	end

	-- Edging stones along the paths, so they read as real paths.
	local edgeRandom = Random.new(7)
	local function edgeStones(angle: number, from: number, to: number)
		local across = polar(angle + math.pi / 2, 1)
		for d = from + 4, to - 2, 6 do
			for _, side in { -1, 1 } do
				local at = polar(angle, d) + across * side * 5.6
				part({
					Name = "PathStone",
					Size = Vector3.new(
						edgeRandom:NextNumber(1, 1.8),
						edgeRandom:NextNumber(0.5, 0.9),
						edgeRandom:NextNumber(1, 1.8)
					),
					CFrame = CFrame.new(at + Vector3.new(0, GROUND_TOP + 0.3, 0))
						* CFrame.Angles(0, edgeRandom:NextNumber(0, 6.28), 0),
					Color = Color3.fromRGB(150, 145, 140):Lerp(Color3.new(0, 0, 0), edgeRandom:NextNumber(0, 0.2)),
					Material = Enum.Material.Slate,
					CanCollide = false,
					Parent = folder,
				})
			end
		end
	end
	for i = 1, Config.Map.PlotCount do
		edgeStones(
			(i - 1) / Config.Map.PlotCount * math.pi * 2,
			50,
			Config.Map.PlotRingRadius - Config.Map.PlotSize / 2
		)
	end
	for i = 1, Config.Map.BeaconCount do
		edgeStones((i - 0.5) / Config.Map.BeaconCount * math.pi * 2, 50, Config.Map.HubRadius)
	end

	-- Lamp posts and benches around the plaza.
	for i = 1, Config.Decor.HubLampCount do
		local angle = (i - 0.5) / Config.Decor.HubLampCount * math.pi * 2
		local spot = polar(angle, 46)
		local post = part({
			Name = "HubLamp",
			Size = Vector3.new(0.8, 10, 0.8),
			CFrame = CFrame.new(spot + Vector3.new(0, GROUND_TOP + 6, 0)),
			Color = Color3.fromRGB(50, 50, 62),
			Material = Enum.Material.Metal,
			Parent = folder,
		})
		local bulb = part({
			Name = "HubLampBulb",
			Size = Vector3.new(2.2, 1.2, 2.2),
			CFrame = post.CFrame * CFrame.new(0, 5.4, 0),
			Color = Color3.fromRGB(255, 190, 110),
			Material = Enum.Material.Neon,
			CanCollide = false,
			Parent = folder,
		})
		light(bulb, Color3.fromRGB(255, 190, 110), 22, 1.2)
		if i % 2 == 0 then
			local benchAt = polar(angle + 0.12, 42)
			local bench = part({
				Name = "Bench",
				Size = Vector3.new(6, 0.5, 2),
				CFrame = CFrame.lookAt(benchAt, Vector3.zero) + Vector3.new(0, GROUND_TOP + 2.2, 0),
				Color = Color3.fromRGB(120, 85, 55),
				Material = Enum.Material.WoodPlanks,
				Parent = folder,
			})
			for _, side in { -1, 1 } do
				part({
					Name = "BenchLeg",
					Size = Vector3.new(0.5, 1.6, 1.8),
					CFrame = bench.CFrame * CFrame.new(side * 2.5, -1, 0),
					Color = Color3.fromRGB(50, 50, 62),
					Material = Enum.Material.Metal,
					Parent = folder,
				})
			end
		end
	end

	-- Neutral spawn in the plaza, used only if a plot is missing.
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "CenterSpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(8, 1, 8)
	spawn.CFrame = CFrame.new(0, GROUND_TOP + 0.6, 20)
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.Neutral = true
	spawn.Parent = folder
end

return HubBuilder
