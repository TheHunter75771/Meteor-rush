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

-- A sign that floats above a part. It is sized in studs (not pixels), so it
-- looks like a real sign: big up close, small far away, and hidden past
-- maxDistance so labels from across the map don't clutter the screen.
local function worldLabel(props: {
	Adornee: BasePart,
	Name: string,
	Title: string,
	Subtitle: string?,
	OffsetY: number,
	Width: number,
	Height: number,
	MaxDistance: number,
	Accent: Color3,
}): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Name = props.Name
	gui.Size = UDim2.fromScale(props.Width, props.Height)
	gui.StudsOffset = Vector3.new(0, props.OffsetY, 0)
	gui.LightInfluence = 0
	gui.MaxDistance = props.MaxDistance
	gui.Adornee = props.Adornee
	gui.Parent = props.Adornee

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.Size = UDim2.fromScale(1, 1)
	panel.BackgroundColor3 = Color3.fromRGB(20, 18, 32)
	panel.BackgroundTransparency = 0.2
	panel.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.25, 0)
	corner.Parent = panel
	local stroke = Instance.new("UIStroke")
	stroke.Color = props.Accent
	stroke.Thickness = 2
	stroke.Parent = panel

	local hasSubtitle = props.Subtitle ~= nil
	local title = Instance.new("TextLabel")
	title.Name = "Label"
	title.BackgroundTransparency = 1
	title.AnchorPoint = Vector2.new(0.5, 0)
	title.Position = UDim2.fromScale(0.5, if hasSubtitle then 0.08 else 0.15)
	title.Size = UDim2.fromScale(0.9, if hasSubtitle then 0.5 else 0.7)
	title.Text = props.Title
	title.TextScaled = true
	title.Font = Enum.Font.FredokaOne
	title.TextColor3 = props.Accent
	title.Parent = panel
	if hasSubtitle then
		local sub = Instance.new("TextLabel")
		sub.Name = "Subtitle"
		sub.BackgroundTransparency = 1
		sub.AnchorPoint = Vector2.new(0.5, 0)
		sub.Position = UDim2.fromScale(0.5, 0.58)
		sub.Size = UDim2.fromScale(0.9, 0.32)
		sub.Text = props.Subtitle :: string
		sub.TextScaled = true
		sub.Font = Enum.Font.GothamBold
		sub.TextColor3 = Color3.fromRGB(225, 225, 240)
		sub.Parent = panel
	end
	return gui
end

-- A screen printed on a face of a part (like a monitor or a painted sign).
local function surfaceScreen(host: BasePart, name: string, face: Enum.NormalId): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Name = name
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.MaxDistance = 150
	gui.Parent = host
	return gui
end

local function screenText(
	parent: Instance,
	name: string,
	text: string,
	position: UDim2,
	size: UDim2,
	color: Color3,
	font: Enum.Font
): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Position = position
	label.Size = size
	label.Text = text
	label.TextScaled = true
	label.Font = font
	label.TextColor3 = color
	label.Parent = parent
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

-- Plots ------------------------------------------------------------------------------

local function buildPlot(index: number, plotsFolder: Folder)
	local random = Random.new(index * 101)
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
	-- Status screen on the front of the refinery, above the hopper.
	local screen = part({
		Name = "Screen",
		Size = Vector3.new(14, 5.5, 0.4),
		CFrame = refinery.CFrame * CFrame.new(0, 3.2, -7.2),
		Color = Color3.fromRGB(15, 15, 22),
		Material = Enum.Material.SmoothPlastic,
		Parent = plot,
	})
	part({
		Name = "ScreenFrame",
		Size = Vector3.new(14.8, 6.3, 0.3),
		CFrame = screen.CFrame * CFrame.new(0, 0, 0.2),
		Color = Color3.fromRGB(50, 50, 60),
		Material = Enum.Material.Metal,
		Parent = plot,
	})
	local display = surfaceScreen(screen, "Display", Enum.NormalId.Front)
	screenText(
		display,
		"Title",
		"REFINERY",
		UDim2.fromScale(0.04, 0.04),
		UDim2.fromScale(0.6, 0.26),
		Color3.fromRGB(255, 170, 60),
		Enum.Font.FredokaOne
	).TextXAlignment =
		Enum.TextXAlignment.Left
	screenText(
		display,
		"Owner",
		"Free plot",
		UDim2.fromScale(0.5, 0.06),
		UDim2.fromScale(0.46, 0.2),
		Color3.fromRGB(200, 200, 215),
		Enum.Font.GothamBold
	).TextXAlignment =
		Enum.TextXAlignment.Right
	screenText(
		display,
		"Status",
		"Idle",
		UDim2.fromScale(0.04, 0.34),
		UDim2.fromScale(0.92, 0.26),
		Color3.new(1, 1, 1),
		Enum.Font.GothamBold
	).TextXAlignment =
		Enum.TextXAlignment.Left
	local barBack = Instance.new("Frame")
	barBack.Name = "BarBack"
	barBack.Position = UDim2.fromScale(0.04, 0.68)
	barBack.Size = UDim2.fromScale(0.92, 0.12)
	barBack.BackgroundColor3 = Color3.fromRGB(45, 45, 60)
	barBack.Parent = display
	local barCorner = Instance.new("UICorner")
	barCorner.CornerRadius = UDim.new(0.5, 0)
	barCorner.Parent = barBack
	local barFill = Instance.new("Frame")
	barFill.Name = "Fill"
	barFill.Size = UDim2.fromScale(0, 1)
	barFill.BackgroundColor3 = Color3.fromRGB(190, 120, 255)
	barFill.Parent = barBack
	barCorner:Clone().Parent = barFill
	screenText(
		display,
		"Rate",
		"",
		UDim2.fromScale(0.04, 0.84),
		UDim2.fromScale(0.92, 0.13),
		Color3.fromRGB(150, 220, 150),
		Enum.Font.Gotham
	)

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
	-- Painted on the pad itself, readable as you walk up.
	local padText = surfaceScreen(pad, "Paint", Enum.NormalId.Top)
	padText.PixelsPerStud = 30
	screenText(
		padText,
		"Label",
		"DROP ORE",
		UDim2.fromScale(0.1, 0.3),
		UDim2.fromScale(0.8, 0.4),
		Color3.fromRGB(60, 40, 10),
		Enum.Font.FredokaOne
	)
	-- Hazard stripes around the pad.
	for i = -5, 5 do
		part({
			Name = "Stripe",
			Size = Vector3.new(0.8, 0.06, 1.4),
			CFrame = pad.CFrame * CFrame.new(i * 1.2, -0.07, -6.3) * CFrame.Angles(0, math.rad(35), 0),
			Color = if i % 2 == 0 then Color3.fromRGB(255, 200, 40) else Color3.fromRGB(30, 30, 30),
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			Parent = plot,
		})
	end

	-- Props: an ore pile by the hopper, crates, fuel barrels, a roof dish.
	for _ = 1, 9 do
		part({
			Name = "OrePile",
			Size = Vector3.one * random:NextNumber(0.8, 1.6),
			CFrame = refinery.CFrame * CFrame.new(
				random:NextNumber(-5, 5),
				-7.6 + random:NextNumber(0, 0.8),
				-9 + random:NextNumber(-1.5, 1.5)
			),
			Color = Color3.fromRGB(190, 120, 255),
			Material = Enum.Material.Neon,
			Shape = Enum.PartType.Ball,
			CanCollide = false,
			Parent = plot,
		})
	end
	for k, spot in { { -16, 6 }, { -16, 10 }, { -13, 8 } } do
		local crate = part({
			Name = "Crate",
			Size = Vector3.one * 3.5,
			CFrame = facing
				* CFrame.new(spot[1], GROUND_TOP + 1 + 1.75 + (if k == 3 then 3.5 else 0), spot[2] + 12)
				* CFrame.Angles(0, random:NextNumber(-0.3, 0.3), 0),
			Color = Color3.fromRGB(120, 95, 60),
			Material = Enum.Material.WoodPlanks,
			Parent = plot,
		})
		for _, y in { -1.5, 1.5 } do
			part({
				Name = "CrateBand",
				Size = Vector3.new(3.6, 0.3, 3.6),
				CFrame = crate.CFrame * CFrame.new(0, y, 0),
				Color = Color3.fromRGB(60, 60, 70),
				Material = Enum.Material.Metal,
				CanCollide = false,
				Parent = plot,
			})
		end
	end
	for k = 0, 2 do
		local barrel = part({
			Name = "Barrel",
			Size = Vector3.new(3.4, 2.2, 2.2),
			CFrame = facing * CFrame.new(16 - k * 2.6, GROUND_TOP + 2.7, 18) * CFrame.Angles(0, 0, math.rad(90)),
			Color = if k == 1 then Color3.fromRGB(200, 60, 60) else Color3.fromRGB(70, 140, 200),
			Material = Enum.Material.Metal,
			Shape = Enum.PartType.Cylinder,
			Parent = plot,
		})
		part({
			Name = "BarrelBand",
			Size = Vector3.new(0.3, 2.3, 2.3),
			CFrame = barrel.CFrame,
			Color = Color3.fromRGB(255, 200, 40),
			Material = Enum.Material.Neon,
			Shape = Enum.PartType.Cylinder,
			CanCollide = false,
			Parent = plot,
		})
	end
	local mast = part({
		Name = "DishMast",
		Size = Vector3.new(0.6, 5, 0.6),
		CFrame = refinery.CFrame * CFrame.new(-7, 11.5, 3),
		Color = Color3.fromRGB(60, 60, 70),
		Material = Enum.Material.Metal,
		Parent = plot,
	})
	local dish = part({
		Name = "Dish",
		Size = Vector3.new(0.5, 5, 5),
		CFrame = mast.CFrame * CFrame.new(0, 2.8, 0) * CFrame.Angles(0, math.rad(-90), math.rad(-60)),
		Color = Color3.fromRGB(210, 210, 220),
		Material = Enum.Material.SmoothPlastic,
		Shape = Enum.PartType.Cylinder,
		Parent = plot,
	})
	local dishTip = part({
		Name = "DishTip",
		Size = Vector3.one * 0.6,
		CFrame = dish.CFrame * CFrame.new(-1.6, 0, 0),
		Color = Color3.fromRGB(255, 60, 60),
		Material = Enum.Material.Neon,
		Shape = Enum.PartType.Ball,
		CanCollide = false,
		Parent = plot,
	})
	light(dishTip, Color3.fromRGB(255, 60, 60), 8, 1)

	-- Upgrade terminal: walk up and press E (or tap) to open the Upgrades panel.
	local terminal = part({
		Name = "UpgradeTerminal",
		Size = Vector3.new(5, 6, 2.5),
		CFrame = facing * CFrame.new(-14, GROUND_TOP + 4, -8) * CFrame.Angles(0, math.rad(30), 0),
		Color = Color3.fromRGB(55, 58, 75),
		Material = Enum.Material.Metal,
		Parent = plot,
	})
	local terminalScreen = part({
		Name = "TerminalScreen",
		Size = Vector3.new(4.2, 3.2, 0.2),
		CFrame = terminal.CFrame * CFrame.new(0, 0.9, -1.3) * CFrame.Angles(math.rad(-15), 0, 0),
		Color = Color3.fromRGB(15, 15, 22),
		Material = Enum.Material.SmoothPlastic,
		Parent = plot,
	})
	local terminalGui = surfaceScreen(terminalScreen, "Display", Enum.NormalId.Front)
	terminalGui.PixelsPerStud = 50
	screenText(
		terminalGui,
		"Title",
		"UPGRADES",
		UDim2.fromScale(0.05, 0.12),
		UDim2.fromScale(0.9, 0.4),
		Color3.fromRGB(120, 255, 170),
		Enum.Font.FredokaOne
	)
	screenText(
		terminalGui,
		"Hint",
		"Backpack - Refinery",
		UDim2.fromScale(0.05, 0.6),
		UDim2.fromScale(0.9, 0.25),
		Color3.fromRGB(200, 200, 215),
		Enum.Font.GothamBold
	)
	part({
		Name = "TerminalBase",
		Size = Vector3.new(6, 0.6, 3.5),
		CFrame = terminal.CFrame * CFrame.new(0, -2.9, 0),
		Color = Color3.fromRGB(120, 255, 170),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = plot,
	})
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "UpgradePrompt"
	prompt.ActionText = "Upgrades"
	prompt.ObjectText = "Terminal"
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = terminal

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
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = surfaceScreen(sign, if face == Enum.NormalId.Front then "Owner" else "OwnerBack", face)
		gui.PixelsPerStud = 30
		screenText(
			gui,
			"Label",
			"Free plot",
			UDim2.fromScale(0.04, 0.1),
			UDim2.fromScale(0.92, 0.8),
			trimColor,
			Enum.Font.FredokaOne
		)
	end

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

	buildHub(map)
	local plots = Instance.new("Folder")
	plots.Name = "Plots"
	plots.Parent = map
	for i = 1, Config.Map.PlotCount do
		buildPlot(i, plots)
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
