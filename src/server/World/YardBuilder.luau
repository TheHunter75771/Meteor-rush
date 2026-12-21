--!strict
--[[
	YardBuilder: the grounds around the refinery on each plot.

	  Front (village side)  paved path, flower beds, lawns with trees, benches
	  Left                  loading yard: crates, ore cart on rails
	  Right                 power yard: solar panels, generator, fuel barrels
	  Edges                 low wall with a fence in the plot's color, lamps

	Everything here is decoration. Positions are measured like
	Shared.RefineryLayout: from the middle of the plot, on top of its floor.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Layout = require(ReplicatedStorage.Shared.RefineryLayout)
local WorldParts = require(script.Parent.WorldParts)

local YardBuilder = {}

local add = WorldParts.detail

local STONE = Color3.fromRGB(134, 130, 142)
local DARK = Color3.fromRGB(46, 48, 58)
local STEEL = Color3.fromRGB(150, 154, 168)
local WOOD = Color3.fromRGB(126, 92, 60)
local SOIL = Color3.fromRGB(78, 58, 44)
local GRASS = Color3.fromRGB(94, 148, 78)
local LEAF = Color3.fromRGB(74, 138, 70)
local YELLOW = Color3.fromRGB(255, 200, 60)
local ORE = Color3.fromRGB(190, 120, 255)

local SOLID: WorldParts.DetailOptions = { Solid = true }
local CYLINDER: WorldParts.DetailOptions = { Shape = Enum.PartType.Cylinder }
local SOLID_CYLINDER: WorldParts.DetailOptions = { Shape = Enum.PartType.Cylinder, Solid = true }
local BALL: WorldParts.DetailOptions = { Shape = Enum.PartType.Ball }
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- stands a cylinder up

-- Paths, lawns and beds -----------------------------------------------------------

local function buildPaths(parent: Instance, base: CFrame, half: number)
	local front = -half
	local depth = Layout.FrontZ - front
	local paving = Color3.fromRGB(150, 144, 152)
	add(
		parent,
		"FrontPath",
		Vector3.new(16, 0.2, depth),
		base * CFrame.new(0, 0.06, front + depth / 2),
		paving,
		Enum.Material.Pavement,
		SOLID
	)
	-- Darker slabs give the path a rhythm.
	for i = 0, 3 do
		add(
			parent,
			"PathInlay",
			Vector3.new(10, 0.06, 2.4),
			base * CFrame.new(0, 0.18, front + 6 + i * 6.4),
			STONE,
			Enum.Material.Cobblestone
		)
	end
	for _, side in { -1, 1 } do
		add(
			parent,
			"PathCurb",
			Vector3.new(0.7, 0.5, depth - 2),
			base * CFrame.new(side * 8.3, 0.2, front + depth / 2 + 1),
			STONE,
			Enum.Material.Slate
		)
		-- Side path from the hall's side door out into the yard.
		add(
			parent,
			"SidePath",
			Vector3.new(28, 0.2, 10),
			base * CFrame.new(side * (Layout.Width / 2 + 14), 0.06, -3.5),
			paving,
			Enum.Material.Pavement,
			SOLID
		)
	end
end

local function buildTree(parent: Instance, at: CFrame, scale: number)
	add(
		parent,
		"TreeTrunk",
		Vector3.new(7 * scale, 1.3 * scale, 1.3 * scale),
		at * CFrame.new(0, 3.5 * scale, 0) * UPRIGHT,
		WOOD,
		Enum.Material.Wood,
		SOLID_CYLINDER
	)
	for i, blob in { Vector3.new(0, 8.4, 0), Vector3.new(1.7, 7, 0.9), Vector3.new(-1.6, 7.2, -0.8) } do
		add(
			parent,
			"TreeLeaves",
			Vector3.one * (if i == 1 then 5.6 else 4.4) * scale,
			at * CFrame.new(blob * scale),
			LEAF:Lerp(Color3.fromRGB(130, 186, 90), (i - 1) * 0.25),
			Enum.Material.Grass,
			{ Shape = Enum.PartType.Ball, Shadow = true }
		)
	end
end

local function buildGarden(parent: Instance, base: CFrame, trim: Color3, random: Random)
	for _, side in { -1, 1 } do
		-- Lawn.
		add(
			parent,
			"Lawn",
			Vector3.new(38, 0.3, 22),
			base * CFrame.new(side * 37.5, 0.1, -46),
			GRASS,
			Enum.Material.Grass,
			SOLID
		)
		-- Raised flower bed along the path.
		local bed = base * CFrame.new(side * 13.2, 0, -46)
		add(parent, "BedWall", Vector3.new(5, 1.5, 20), bed * CFrame.new(0, 0.75, 0), STONE, Enum.Material.Brick, SOLID)
		add(parent, "BedSoil", Vector3.new(4, 0.2, 19), bed * CFrame.new(0, 1.55, 0), SOIL, Enum.Material.Ground)
		for i = 0, 3 do
			local z = -7.5 + i * 5
			add(
				parent,
				"BedBush",
				Vector3.one * random:NextNumber(2.2, 2.9),
				bed * CFrame.new(random:NextNumber(-0.5, 0.5), 2.1, z),
				LEAF,
				Enum.Material.Grass,
				BALL
			)
			-- Flowers in the plot's color, and white ones between.
			for k = 0, 1 do
				add(
					parent,
					"Flower",
					Vector3.one * 0.75,
					bed * CFrame.new(if k == 0 then -1.2 else 1.2, 2.1 + random:NextNumber(0, 0.4), z + 2.4),
					if (i + k) % 2 == 0 then trim else Color3.fromRGB(245, 240, 250),
					Enum.Material.SmoothPlastic,
					BALL
				)
			end
		end
		buildTree(parent, base * CFrame.new(side * 48, 0.2, -50), 1.15)
		buildTree(parent, base * CFrame.new(side * 34, 0.2, -39.5), 0.9)

		-- Bench looking toward the path.
		local bench = base * CFrame.new(side * 27, 0.2, -52) * CFrame.Angles(0, math.rad(side * 90), 0)
		add(
			parent,
			"BenchSeat",
			Vector3.new(6, 0.4, 1.8),
			bench * CFrame.new(0, 1.7, 0),
			WOOD,
			Enum.Material.WoodPlanks,
			SOLID
		)
		add(
			parent,
			"BenchBack",
			Vector3.new(6, 1.5, 0.3),
			bench * CFrame.new(0, 2.9, 0.9) * CFrame.Angles(math.rad(10), 0, 0),
			WOOD,
			Enum.Material.WoodPlanks
		)
		for _, x in { -2.5, 2.5 } do
			add(
				parent,
				"BenchLeg",
				Vector3.new(0.4, 1.5, 1.6),
				bench * CFrame.new(x, 0.75, 0),
				DARK,
				Enum.Material.Metal
			)
		end
	end
end

-- Working yards --------------------------------------------------------------------

local function buildLoadingYard(parent: Instance, base: CFrame, random: Random)
	-- Crates by the side path.
	for k, spot in
		{ Vector3.new(-40, 0, -14), Vector3.new(-40, 0, -18.4), Vector3.new(-40, 4, -16.2), Vector3.new(-44.6, 0, -15) }
	do
		local crate = base
			* CFrame.new(spot + Vector3.new(0, 2, 0))
			* CFrame.Angles(0, random:NextNumber(-0.08, 0.08), 0)
		add(parent, "Crate", Vector3.one * 4, crate, Color3.fromRGB(134, 104, 66), Enum.Material.WoodPlanks, SOLID)
		for _, y in { -1.6, 1.6 } do
			add(
				parent,
				"CrateBand",
				Vector3.new(4.1, 0.35, 4.1),
				crate * CFrame.new(0, y, 0),
				DARK,
				Enum.Material.Metal
			)
		end
		if k == 4 then
			add(parent, "CrateOre", Vector3.new(3, 0.8, 3), crate * CFrame.new(0, 2.2, 0), ORE, Enum.Material.Neon)
		end
	end

	-- Rails with a loaded ore cart.
	local track = base * CFrame.new(-47, 0, 26)
	local length = 40
	add(
		parent,
		"TrackBed",
		Vector3.new(8, 0.25, length),
		track * CFrame.new(0, 0.08, 0),
		Color3.fromRGB(98, 94, 98),
		Enum.Material.Pebble,
		SOLID
	)
	for i = 0, 9 do
		add(
			parent,
			"TrackTie",
			Vector3.new(6.4, 0.3, 0.9),
			track * CFrame.new(0, 0.3, -length / 2 + 2 + i * 4),
			WOOD,
			Enum.Material.Wood
		)
	end
	for _, side in { -1, 1 } do
		add(
			parent,
			"TrackRail",
			Vector3.new(0.35, 0.45, length),
			track * CFrame.new(side * 2.1, 0.6, 0),
			STEEL,
			Enum.Material.Metal
		)
		add(
			parent,
			"TrackStop",
			Vector3.new(5.4, 2, 0.8),
			track * CFrame.new(0, 1.4, side * (length / 2 - 0.4)),
			YELLOW,
			Enum.Material.Metal,
			SOLID
		)
	end
	local cart = track * CFrame.new(0, 0, -4)
	add(
		parent,
		"CartBody",
		Vector3.new(5.4, 3, 7.5),
		cart * CFrame.new(0, 3.1, 0),
		Color3.fromRGB(200, 100, 45),
		Enum.Material.Metal,
		SOLID
	)
	add(parent, "CartRim", Vector3.new(6, 0.5, 8.1), cart * CFrame.new(0, 4.6, 0), DARK, Enum.Material.Metal)
	for _, x in { -2.4, 2.4 } do
		for _, z in { -2.4, 2.4 } do
			add(
				parent,
				"CartWheel",
				Vector3.new(0.6, 1.7, 1.7),
				cart * CFrame.new(x, 1.5, z),
				DARK,
				Enum.Material.Metal,
				CYLINDER
			)
		end
	end
	for i = 1, 6 do
		add(
			parent,
			"CartOre",
			Vector3.one * random:NextNumber(1.6, 2.3),
			cart
				* CFrame.new(((i % 2) - 0.5) * 2.4, 5 + random:NextNumber(0, 0.5), -2.6 + math.floor((i - 1) / 2) * 2.6)
				* CFrame.Angles(random:NextNumber(0, 3), random:NextNumber(0, 3), 0),
			if i % 3 == 0 then ORE else Color3.fromRGB(110, 84, 130),
			if i % 3 == 0 then Enum.Material.Neon else Enum.Material.Slate
		)
	end
end

local function buildPowerYard(parent: Instance, base: CFrame, trim: Color3)
	add(
		parent,
		"PowerPad",
		Vector3.new(26, 0.3, 40),
		base * CFrame.new(45, 0.1, 26),
		Color3.fromRGB(104, 108, 120),
		Enum.Material.Concrete,
		SOLID
	)
	-- Solar panels tilted toward the sun.
	for i = 0, 2 do
		local at = base * CFrame.new(49, 0, 14 + i * 9)
		add(parent, "SolarPost", Vector3.new(0.8, 4, 0.8), at * CFrame.new(0, 2, 0), DARK, Enum.Material.Metal, SOLID)
		local panel = at * CFrame.new(0, 4.6, 0) * CFrame.Angles(math.rad(-28), 0, 0)
		add(parent, "SolarFrame", Vector3.new(13, 0.35, 6.4), panel, STEEL, Enum.Material.Metal, SOLID)
		for k = -1, 1 do
			add(
				parent,
				"SolarCell",
				Vector3.new(3.9, 0.1, 5.8),
				panel * CFrame.new(k * 4.2, 0.2, 0),
				Color3.fromRGB(34, 62, 128),
				Enum.Material.Glass
			)
		end
	end
	-- Generator with a fan that turns while the refinery works.
	local generator = base * CFrame.new(36, 0, 39)
	add(
		parent,
		"Generator",
		Vector3.new(7, 5, 5),
		generator * CFrame.new(0, 2.8, 0),
		Color3.fromRGB(220, 175, 60),
		Enum.Material.Metal,
		SOLID
	)
	add(
		parent,
		"GeneratorTop",
		Vector3.new(7.4, 0.5, 5.4),
		generator * CFrame.new(0, 5.5, 0),
		DARK,
		Enum.Material.Metal
	)
	add(parent, "GeneratorTrim", Vector3.new(7.1, 0.3, 5.1), generator * CFrame.new(0, 1, 0), trim, Enum.Material.Neon)
	local fan = generator * CFrame.new(0, 3, -2.7) * CFrame.Angles(0, math.rad(90), 0)
	add(parent, "FanRing", Vector3.new(0.3, 3.8, 3.8), fan, DARK, Enum.Material.Metal, CYLINDER)
	for turn = 0, 1 do
		local pivot = fan * CFrame.new(0.25, 0, 0)
		local blade = add(
			parent,
			"GeneratorBlade",
			Vector3.new(0.15, 3.3, 0.7),
			pivot * CFrame.Angles(turn * math.pi / 2, 0, 0),
			STEEL,
			Enum.Material.Metal
		)
		blade:SetAttribute("SpinPivot", pivot)
		blade:SetAttribute("SpinSpeed", 7)
		CollectionService:AddTag(blade, "RefinerySpin")
	end
	-- Cable duct into the hall.
	add(
		parent,
		"PowerDuct",
		Vector3.new(6, 1, 1),
		base * CFrame.new(30.5, 1.2, 39),
		DARK,
		Enum.Material.Metal,
		CYLINDER
	)
	-- Fuel barrels by the side path.
	for k = 0, 4 do
		local barrel = base * CFrame.new(38 + (k % 3) * 2.9, 1.8, -16 + math.floor(k / 3) * 3) * UPRIGHT
		add(
			parent,
			"Barrel",
			Vector3.new(3.6, 2.6, 2.6),
			barrel,
			if k % 2 == 1 then Color3.fromRGB(200, 60, 60) else Color3.fromRGB(70, 140, 200),
			Enum.Material.Metal,
			SOLID_CYLINDER
		)
		add(parent, "BarrelBand", Vector3.new(0.3, 2.75, 2.75), barrel, YELLOW, Enum.Material.Metal, CYLINDER)
	end
end

-- Edges ----------------------------------------------------------------------------

local function buildEdges(parent: Instance, base: CFrame, half: number, trim: Color3)
	local size = half * 2
	local gate = Layout.BackGateWidth
	local back = (size - gate) / 2
	local entrance = 24 -- opening under the arch
	local front = (size - entrance) / 2
	local walls = {
		{ X = half, Z = 0, Length = size, Turned = true },
		{ X = -half, Z = 0, Length = size, Turned = true },
		{ X = (gate + back) / 2, Z = half, Length = back, Turned = false },
		{ X = -(gate + back) / 2, Z = half, Length = back, Turned = false },
		{ X = (entrance + front) / 2, Z = -half, Length = front, Turned = false },
		{ X = -(entrance + front) / 2, Z = -half, Length = front, Turned = false },
	}
	for _, wall in walls do
		-- Along X in the wall's own space.
		local at = base * CFrame.new(wall.X, 0, wall.Z) * CFrame.Angles(0, if wall.Turned then math.rad(90) else 0, 0)
		add(
			parent,
			"Wall",
			Vector3.new(wall.Length, 1.8, 1.2),
			at * CFrame.new(0, 0.9, 0),
			STONE,
			Enum.Material.Brick,
			SOLID
		)
		add(
			parent,
			"WallCap",
			Vector3.new(wall.Length, 0.3, 1.5),
			at * CFrame.new(0, 1.95, 0),
			DARK,
			Enum.Material.Concrete
		)
		-- Nothing taller at the front, so the refinery is easy to see from the village.
		if wall.Z < 0 then
			add(
				parent,
				"WallTrim",
				Vector3.new(wall.Length, 0.2, 1.3),
				at * CFrame.new(0, 2.2, 0),
				trim,
				Enum.Material.Neon
			)
			continue
		end
		add(
			parent,
			"FenceRail",
			Vector3.new(wall.Length, 0.3, 0.3),
			at * CFrame.new(0, 3.2, 0),
			DARK,
			Enum.Material.Metal
		)
		add(
			parent,
			"FenceTrim",
			Vector3.new(wall.Length, 0.3, 0.4),
			at * CFrame.new(0, 4.5, 0),
			trim,
			Enum.Material.Neon
		)
		local count = math.max(2, math.floor(wall.Length / 12))
		for i = 0, count do
			add(
				parent,
				"FencePost",
				Vector3.new(0.7, 3.2, 0.7),
				at * CFrame.new(-wall.Length / 2 + 0.6 + i * (wall.Length - 1.2) / count, 3.4, 0),
				DARK,
				Enum.Material.Metal
			)
		end
	end

	-- Lamps in the corners and beside the path.
	for _, spot in
		{
			Vector3.new(-half + 2.5, 0, -half + 2.5),
			Vector3.new(half - 2.5, 0, -half + 2.5),
			Vector3.new(-half + 2.5, 0, half - 2.5),
			Vector3.new(half - 2.5, 0, half - 2.5),
			Vector3.new(-18, 0, -34.5),
			Vector3.new(18, 0, -34.5),
		}
	do
		local at = base * CFrame.new(spot)
		add(
			parent,
			"LampFoot",
			Vector3.new(1, 2, 2),
			at * CFrame.new(0, 0.5, 0) * UPRIGHT,
			DARK,
			Enum.Material.Metal,
			SOLID_CYLINDER
		)
		add(
			parent,
			"LampPost",
			Vector3.new(11, 0.7, 0.7),
			at * CFrame.new(0, 6, 0) * UPRIGHT,
			DARK,
			Enum.Material.Metal,
			SOLID_CYLINDER
		)
		add(
			parent,
			"LampHood",
			Vector3.new(0.4, 2.8, 2.8),
			at * CFrame.new(0, 13, 0) * UPRIGHT,
			DARK,
			Enum.Material.Metal,
			CYLINDER
		)
		local bulb = add(
			parent,
			"Lamp",
			Vector3.new(1.3, 1.7, 1.7),
			at * CFrame.new(0, 12.1, 0) * UPRIGHT,
			trim,
			Enum.Material.Neon,
			CYLINDER
		)
		WorldParts.light(bulb, trim, 24, 1.2)
	end
end

-- Stone entrance arch. PlotBuilder hangs the name sign on it.
local function buildArch(parent: Instance, base: CFrame, half: number, trim: Color3)
	local z = -half + 1.2
	for _, side in { -1, 1 } do
		local at = base * CFrame.new(side * 11, 0, z)
		add(parent, "ArchFoot", Vector3.new(4.6, 2, 4.6), at * CFrame.new(0, 1, 0), DARK, Enum.Material.Slate, SOLID)
		add(
			parent,
			"ArchPillar",
			Vector3.new(3.2, 16, 3.2),
			at * CFrame.new(0, 9.5, 0),
			STONE,
			Enum.Material.Brick,
			SOLID
		)
		add(parent, "ArchBand", Vector3.new(3.5, 0.35, 3.5), at * CFrame.new(0, 4.4, 0), trim, Enum.Material.Neon)
		add(parent, "ArchCap", Vector3.new(4.4, 1, 4.4), at * CFrame.new(0, 18, 0), DARK, Enum.Material.Slate, SOLID)
		-- Banner in the plot's color, facing the village.
		add(parent, "Banner", Vector3.new(2, 6.4, 0.2), at * CFrame.new(0, 9.4, -1.75), trim, Enum.Material.Fabric)
		add(
			parent,
			"BannerOre",
			Vector3.new(1, 1, 0.15),
			at * CFrame.new(0, 10, -1.9) * CFrame.Angles(0, 0, math.rad(45)),
			Color3.fromRGB(250, 245, 255),
			Enum.Material.SmoothPlastic
		)
		add(
			parent,
			"ArchLantern",
			Vector3.new(1.6, 1.8, 1.6),
			at * CFrame.new(0, 21, 0),
			Color3.fromRGB(255, 190, 110),
			Enum.Material.Neon
		)
	end
	add(parent, "ArchBeam", Vector3.new(26, 1.6, 3), base * CFrame.new(0, 19.3, z), DARK, Enum.Material.Metal, SOLID)
	-- A small meteor on top, trailing embers of the plot's color.
	add(
		parent,
		"ArchMeteor",
		Vector3.one * 3.6,
		base * CFrame.new(0, 21.6, z),
		Color3.fromRGB(92, 72, 70),
		Enum.Material.Slate,
		BALL
	)
	for i, spot in
		{
			Vector3.new(0.9, 0.7, -1.3),
			Vector3.new(-0.8, -0.2, -1.5),
			Vector3.new(0.3, 1.3, 1),
			Vector3.new(-1.1, 0.8, 0.9),
		}
	do
		add(
			parent,
			"ArchMeteorGlow",
			Vector3.one * (if i % 2 == 0 then 0.9 else 1.1),
			base * CFrame.new(Vector3.new(0, 21.6, z) + spot),
			trim,
			Enum.Material.Neon,
			BALL
		)
	end
end

function YardBuilder.build(plot: Model, floor: BasePart, trim: Color3, random: Random)
	local base = Layout.base(floor)
	local half = floor.Size.X / 2
	local yard = Instance.new("Folder")
	yard.Name = "Yard"
	buildPaths(yard, base, half)
	buildGarden(yard, base, trim, random)
	buildLoadingYard(yard, base, random)
	buildPowerYard(yard, base, trim)
	buildEdges(yard, base, half, trim)
	buildArch(yard, base, half, trim)
	yard.Parent = plot
end

return YardBuilder
