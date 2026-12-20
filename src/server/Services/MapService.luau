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

local MapService = {}

local GROUND_TOP = 0 -- Y position of the hub floor
local terrain = Workspace.Terrain

local function part(props: {
	Name: string,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3,
	Material: Enum.Material?,
	Shape: Enum.PartType?,
	CanCollide: boolean?,
	Transparency: number?,
	Parent: Instance,
}): Part
	local p = Instance.new("Part")
	p.Name = props.Name
	p.Anchored = true
	p.Size = props.Size
	p.CFrame = props.CFrame
	p.Color = props.Color
	p.Material = props.Material or Enum.Material.SmoothPlastic
	p.Shape = props.Shape or Enum.PartType.Block
	p.CanCollide = if props.CanCollide == nil then true else props.CanCollide
	p.Transparency = props.Transparency or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = props.Parent
	return p
end

local function light(parent: BasePart, color: Color3, range: number, brightness: number)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Parent = parent
end

local function billboard(adornee: BasePart, name: string, text: string, offsetY: number, size: UDim2): TextLabel
	local gui = Instance.new("BillboardGui")
	gui.Name = name
	gui.Size = size
	gui.StudsOffset = Vector3.new(0, offsetY, 0)
	gui.AlwaysOnTop = false
	gui.MaxDistance = 200
	gui.Adornee = adornee
	gui.Parent = adornee

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.Parent = gui
	return label
end

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.FilterDescendantsInstances = { terrain }

-- The ground point and surface normal at (x, z).
function MapService.groundAt(x: number, z: number): (Vector3, Vector3)
	local result = Workspace:Raycast(Vector3.new(x, 300, z), Vector3.new(0, -600, 0), groundParams)
	if result then
		return result.Position, result.Normal
	end
	return Vector3.new(x, GROUND_TOP, z), Vector3.yAxis
end

local function polar(angle: number, distance: number): Vector3
	return Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance)
end

-- Terrain ------------------------------------------------------------------------

local function buildTerrain(random: Random)
	terrain:Clear()

	-- Alien colors for the built-in terrain materials.
	terrain:SetMaterialColor(Enum.Material.Ground, Color3.fromRGB(92, 72, 104))
	terrain:SetMaterialColor(Enum.Material.Grass, Color3.fromRGB(70, 150, 140))
	terrain:SetMaterialColor(Enum.Material.Rock, Color3.fromRGB(85, 80, 100))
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
		local material = if random:NextNumber() < 0.45 then Enum.Material.Grass else Enum.Material.Ground
		terrain:FillBall(center + Vector3.new(0, GROUND_TOP - r * (1 - height), 0), r, material)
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
		if not nearBeacon(spot, 25) then
			return spot
		end
	end
	return polar(random:NextNumber() * math.pi * 2, Config.Map.ArenaRadius - margin)
end

local function buildWilds(map: Folder, random: Random)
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

	-- Invisible wall just inside the rocky rim.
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

-- Hub ------------------------------------------------------------------------------

local function buildHub(map: Folder)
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
	billboard(pedestal, "Title", "METEOR RUSH", 22, UDim2.fromOffset(320, 70))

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

-- Plots ------------------------------------------------------------------------------

local function buildPlot(index: number, plotsFolder: Folder)
	local angle = (index - 1) / Config.Map.PlotCount * math.pi * 2
	local center = polar(angle, Config.Map.PlotRingRadius)
	-- Local -Z faces the hub center (the plot's open front).
	local facing = CFrame.lookAt(center, Vector3.zero)
	local size = Config.Map.PlotSize
	local half = size / 2
	local trimColor = Color3.fromHSV((index - 1) / Config.Map.PlotCount, 0.6, 1)

	local plot = Instance.new("Model")
	plot.Name = "Plot" .. index
	plot:SetAttribute("Index", index)
	plot:SetAttribute("OwnerUserId", 0)
	plot:SetAttribute("TrimColor", trimColor)

	local floor = part({
		Name = "Floor",
		Size = Vector3.new(size, 1, size),
		CFrame = facing * CFrame.new(0, GROUND_TOP + 0.5, 0),
		Color = Color3.fromRGB(70, 75, 90),
		Material = Enum.Material.Concrete,
		Parent = plot,
	})
	plot.PrimaryPart = floor

	-- Faint build grid (10-stud tiles) marking space for future base items.
	for offset = -half + 10, half - 10, 10 do
		for _, alongX in { true, false } do
			part({
				Name = "GridLine",
				Size = if alongX then Vector3.new(size - 2, 0.05, 0.2) else Vector3.new(0.2, 0.05, size - 2),
				CFrame = facing
					* CFrame.new(if alongX then 0 else offset, GROUND_TOP + 1.03, if alongX then offset else 0),
				Color = Color3.fromRGB(95, 100, 118),
				Material = Enum.Material.SmoothPlastic,
				CanCollide = false,
				Parent = plot,
			})
		end
	end

	-- Refinery complex at the back of the plot -------------------------------
	local back = half - 12
	local refinery = part({
		Name = "Refinery",
		Size = Vector3.new(22, 16, 14),
		CFrame = facing * CFrame.new(0, GROUND_TOP + 9, back),
		Color = Color3.fromRGB(230, 120, 40),
		Material = Enum.Material.DiamondPlate,
		Parent = plot,
	})
	part({
		Name = "Roof",
		Size = Vector3.new(24, 1.2, 16),
		CFrame = refinery.CFrame * CFrame.new(0, 8.6, 0),
		Color = Color3.fromRGB(60, 60, 72),
		Material = Enum.Material.Metal,
		Parent = plot,
	})
	for _, side in { -1, 1 } do
		-- Side tanks with glowing bands.
		local tank = part({
			Name = "Tank",
			Size = Vector3.new(12, 6, 6),
			CFrame = refinery.CFrame * CFrame.new(side * 14.5, -2, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(150, 150, 165),
			Material = Enum.Material.Metal,
			Shape = Enum.PartType.Cylinder,
			Parent = plot,
		})
		for _, y in { -3, 3 } do
			part({
				Name = "TankBand",
				Size = Vector3.new(0.6, 6.3, 6.3),
				CFrame = tank.CFrame * CFrame.new(y, 0, 0),
				Color = trimColor,
				Material = Enum.Material.Neon,
				Shape = Enum.PartType.Cylinder,
				CanCollide = false,
				Parent = plot,
			})
		end
		part({
			Name = "Pipe",
			Size = Vector3.new(4, 1.2, 1.2),
			CFrame = refinery.CFrame * CFrame.new(side * 11.5, 4, 0),
			Color = Color3.fromRGB(110, 110, 125),
			Material = Enum.Material.Metal,
			Parent = plot,
		})
	end

	local chimney = part({
		Name = "Chimney",
		Size = Vector3.new(3.5, 12, 3.5),
		CFrame = refinery.CFrame * CFrame.new(6, 14, 2),
		Color = Color3.fromRGB(90, 90, 100),
		Material = Enum.Material.Metal,
		Parent = plot,
	})
	part({
		Name = "ChimneyCap",
		Size = Vector3.new(4.5, 0.8, 4.5),
		CFrame = chimney.CFrame * CFrame.new(0, 6.2, 0),
		Color = trimColor,
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = plot,
	})
	-- Turned on by RefineryService while ore is being refined.
	local smoke = Instance.new("Smoke")
	smoke.Name = "Smoke"
	smoke.Color = Color3.fromRGB(200, 190, 210)
	smoke.Opacity = 0.25
	smoke.RiseVelocity = 7
	smoke.Size = 4
	smoke.Enabled = false
	smoke.Parent = chimney

	-- Glowing window strip that lights up with the smoke.
	part({
		Name = "Window",
		Size = Vector3.new(16, 1.6, 0.2),
		CFrame = refinery.CFrame * CFrame.new(0, 3, -7.05),
		Color = Color3.fromRGB(90, 70, 60),
		Material = Enum.Material.Glass,
		CanCollide = false,
		Parent = plot,
	})
	-- Hopper and conveyor from the deposit pad up into the refinery.
	part({
		Name = "Hopper",
		Size = Vector3.new(8, 4, 4),
		CFrame = refinery.CFrame * CFrame.new(0, -4, -9),
		Color = Color3.fromRGB(70, 70, 82),
		Material = Enum.Material.Metal,
		Parent = plot,
	})
	part({
		Name = "Conveyor",
		Size = Vector3.new(4, 0.6, 10),
		CFrame = facing * CFrame.new(0, GROUND_TOP + 2.5, back - 15) * CFrame.Angles(math.rad(12), 0, 0),
		Color = Color3.fromRGB(40, 40, 48),
		Material = Enum.Material.Rubber,
		Parent = plot,
	})
	billboard(refinery, "Status", "Refinery", 13, UDim2.fromOffset(240, 64))

	-- Deposit pad in front of the conveyor. Step on it to unload ore.
	local pad = part({
		Name = "DepositPad",
		Size = Vector3.new(12, 1, 10),
		CFrame = facing * CFrame.new(0, GROUND_TOP + 1.1, back - 24),
		Color = Color3.fromRGB(255, 200, 60),
		Material = Enum.Material.Neon,
		Parent = plot,
	})
	part({
		Name = "PadFrame",
		Size = Vector3.new(13.5, 0.9, 11.5),
		CFrame = pad.CFrame * CFrame.new(0, -0.1, 0),
		Color = Color3.fromRGB(45, 45, 55),
		Material = Enum.Material.Metal,
		Parent = plot,
	})
	billboard(pad, "Hint", "Drop ore here", 4, UDim2.fromOffset(180, 40))

	-- Low border on three sides, trimmed in the plot's color.
	for _, edge in { { 0, half }, { half, 0 }, { -half, 0 } } do
		local x, z = edge[1], edge[2]
		local alongX = z ~= 0
		part({
			Name = "Border",
			Size = if alongX then Vector3.new(size, 1.6, 1.2) else Vector3.new(1.2, 1.6, size),
			CFrame = facing * CFrame.new(x, GROUND_TOP + 1.8, z),
			Color = Color3.fromRGB(55, 58, 70),
			Material = Enum.Material.Concrete,
			Parent = plot,
		})
		part({
			Name = "Trim",
			Size = if alongX then Vector3.new(size, 0.25, 1.25) else Vector3.new(1.25, 0.25, size),
			CFrame = facing * CFrame.new(x, GROUND_TOP + 2.7, z),
			Color = trimColor,
			Material = Enum.Material.Neon,
			CanCollide = false,
			Parent = plot,
		})
	end

	-- Lamp posts in the four corners.
	for _, corner in { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } } do
		local post = part({
			Name = "LampPost",
			Size = Vector3.new(0.8, 12, 0.8),
			CFrame = facing * CFrame.new(corner[1] * (half - 2), GROUND_TOP + 7, corner[2] * (half - 2)),
			Color = Color3.fromRGB(50, 50, 60),
			Material = Enum.Material.Metal,
			Parent = plot,
		})
		local bulb = part({
			Name = "Lamp",
			Size = Vector3.one * 1.8,
			CFrame = post.CFrame * CFrame.new(0, 6.6, 0),
			Color = trimColor,
			Material = Enum.Material.Neon,
			Shape = Enum.PartType.Ball,
			CanCollide = false,
			Parent = plot,
		})
		light(bulb, trimColor, 24, 1.3)
	end

	-- Entrance arch at the front with the owner's name.
	for _, side in { -1, 1 } do
		part({
			Name = "ArchPillar",
			Size = Vector3.new(2, 14, 2),
			CFrame = facing * CFrame.new(side * 9, GROUND_TOP + 8, -half + 1),
			Color = Color3.fromRGB(60, 62, 75),
			Material = Enum.Material.Concrete,
			Parent = plot,
		})
	end
	local sign = part({
		Name = "Sign",
		Size = Vector3.new(20, 3, 1.2),
		CFrame = facing * CFrame.new(0, GROUND_TOP + 15.5, -half + 1),
		Color = Color3.fromRGB(40, 40, 50),
		Material = Enum.Material.Metal,
		Parent = plot,
	})
	part({
		Name = "SignTrim",
		Size = Vector3.new(20.4, 0.3, 1.3),
		CFrame = sign.CFrame * CFrame.new(0, -1.6, 0),
		Color = trimColor,
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = plot,
	})
	billboard(sign, "Owner", "Free plot", 3, UDim2.fromOffset(240, 56))

	-- Where the owner spawns (invisible, no collision).
	part({
		Name = "Spawn",
		Size = Vector3.new(4, 1, 4),
		CFrame = facing * CFrame.new(0, GROUND_TOP + 4, -half + 10),
		Color = Color3.new(1, 1, 1),
		Transparency = 1,
		CanCollide = false,
		Parent = plot,
	})

	plot.Parent = plotsFolder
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
		billboard(pad, "Hint", "Send ore home", 22, UDim2.fromOffset(200, 44))
		beacon.Parent = folder
	end
end

-- Lighting -------------------------------------------------------------------------

local function buildLighting()
	Lighting.ClockTime = 19.5
	Lighting.Brightness = 2
	Lighting.OutdoorAmbient = Color3.fromRGB(120, 110, 150)
	for _, child in Lighting:GetChildren() do
		if child:IsA("Sky") or child:IsA("Atmosphere") or child:IsA("BloomEffect") then
			child:Destroy()
		end
	end
	local sky = Instance.new("Sky")
	sky.StarCount = 3000
	sky.Parent = Lighting
	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Density = 0.32
	atmosphere.Color = Color3.fromRGB(150, 120, 190)
	atmosphere.Decay = Color3.fromRGB(80, 60, 120)
	atmosphere.Glare = 0.2
	atmosphere.Haze = 1.6
	atmosphere.Parent = Lighting
	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = 0.6
	bloom.Size = 24
	bloom.Threshold = 1.6
	bloom.Parent = Lighting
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
	buildTerrain(random)

	local map = Instance.new("Folder")
	map.Name = "Map"

	buildHub(map)
	local plots = Instance.new("Folder")
	plots.Name = "Plots"
	plots.Parent = map
	for i = 1, Config.Map.PlotCount do
		buildPlot(i, plots)
	end
	buildBeacons(map)
	buildWilds(map, random)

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
