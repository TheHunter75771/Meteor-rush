--!strict
--[[
	EarthLandmarks: the big things you can spot from far away, plus what joins
	them up: bridges, fences, lanterns and signposts.

	Forest: lookout tower (climb it) and a cabin with a campfire.
	Lake:   waterfall, dock with rowboats.
	Canyon: rock arch (terrain, see EarthTerrain) and an old mine.
	Meadow: windmill, and a farm with a barn, crops and hay.
	Between regions: a ruined observatory and a giant old crater.

	Tags other scripts use: WindmillBlades (spins), NightLamp and NightWindow
	(light up at night), FishWater (fish jump there), StreamSound (running water).
]]

local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local PlotSpots = require(ReplicatedStorage.Shared.PlotSpots)
local EarthDecor = require(script.Parent.EarthDecor)
local EarthShape = require(script.Parent.EarthShape)
local NatureKit = require(script.Parent.NatureKit)
local WorldParts = require(script.Parent.WorldParts)

local EarthLandmarks = {}

local UPRIGHT = CFrame.Angles(0, 0, math.rad(90))
local WOOD = Color3.fromRGB(126, 92, 62)
local DARK_WOOD = Color3.fromRGB(86, 62, 44)
local STONE = Color3.fromRGB(146, 142, 136)
local METAL = Color3.fromRGB(70, 72, 80)
local WARM = Color3.fromRGB(255, 196, 120)

-- A quick way to place parts relative to one spot.
type Maker = {
	box: (
		name: string,
		size: Vector3,
		cframe: CFrame,
		color: Color3,
		material: Enum.Material?,
		solid: boolean?
	) -> Part,
	-- A cylinder standing up. Size is width, height, width.
	post: (
		name: string,
		width: number,
		height: number,
		cframe: CFrame,
		color: Color3,
		material: Enum.Material?,
		solid: boolean?
	) -> Part,
	ball: (
		name: string,
		width: number,
		cframe: CFrame,
		color: Color3,
		material: Enum.Material?,
		solid: boolean?
	) -> Part,
	wedge: (name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material?) -> WedgePart,
	folder: Instance,
}

local function maker(parent: Instance, name: string, origin: CFrame): Maker
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	local function make(
		partName: string,
		size: Vector3,
		cframe: CFrame,
		color: Color3,
		material: Enum.Material?,
		solid: boolean?,
		shape: Enum.PartType?
	): Part
		return WorldParts.part({
			Name = partName,
			Size = size,
			CFrame = origin * cframe,
			Color = color,
			Material = material or Enum.Material.WoodPlanks,
			CanCollide = solid ~= false,
			Shape = shape,
			Parent = model,
		})
	end
	return {
		folder = model,
		box = function(partName, size, cframe, color, material, solid)
			local p = make(partName, size, cframe, color, material, solid)
			if partName == "NightWindow" then
				CollectionService:AddTag(p, "NightWindow")
			end
			return p
		end,
		post = function(partName, width, height, cframe, color, material, solid)
			local size = Vector3.new(height, width, width)
			return make(partName, size, cframe * UPRIGHT, color, material, solid, Enum.PartType.Cylinder)
		end,
		ball = function(partName, width, cframe, color, material, solid)
			return make(partName, Vector3.one * width, cframe, color, material, solid, Enum.PartType.Ball)
		end,
		wedge = function(partName, size, cframe, color, material)
			local w = Instance.new("WedgePart")
			w.Name = partName
			w.Anchored = true
			w.Size = size
			w.CFrame = origin * cframe
			w.Color = color
			w.Material = material or Enum.Material.WoodPlanks
			w.Parent = model
			return w
		end,
	}
end

-- The ground at a spot, turned so its front (-Z) looks at the hub.
local function facingHub(spot: EarthShape.Spot): CFrame
	local ground = WorldParts.groundAt(spot.x, spot.z)
	return CFrame.lookAt(ground, Vector3.new(0, ground.Y, 0))
end

-- A glowing lamp. Clients switch the light on at night and off by day.
local function nightLamp(m: Maker, size: Vector3, cframe: CFrame, range: number)
	local lamp = m.box("NightLamp", size, cframe, WARM, Enum.Material.Neon, false)
	lamp.CanQuery = false
	CollectionService:AddTag(lamp, "NightLamp")
	WorldParts.light(lamp, WARM, range, 1.3)
end

-- A roof with two slopes and closed ends. `size` is width, height, depth of the
-- roof; the ridge runs along Z.
local function gableRoof(m: Maker, size: Vector3, base: CFrame, color: Color3, wall: Color3)
	local half = size.X / 2
	local slope = math.sqrt(half * half + size.Y * size.Y)
	local angle = math.atan2(size.Y, half)
	for _, side in { -1, 1 } do
		m.box(
			"Roof",
			Vector3.new(slope + 1.6, 0.7, size.Z + 3),
			base
				* CFrame.new(side * half / 2, size.Y / 2, 0)
				* CFrame.Angles(0, 0, -side * angle)
				* CFrame.new(side * 0.6, 0.2, 0),
			color,
			Enum.Material.WoodPlanks
		)
		-- Triangles that close the gable ends.
		for _, front in { -1, 1 } do
			m.wedge(
				"Gable",
				Vector3.new(0.8, size.Y, half),
				base
					* CFrame.new(side * half / 2, size.Y / 2, front * (size.Z / 2 - 0.4))
					* CFrame.Angles(0, math.rad(-90) * side, 0),
				wall
			)
		end
	end
end

-- Forest -----------------------------------------------------------------------------

local function buildTower(folder: Instance)
	local m = maker(folder, "LookoutTower", facingHub(EarthShape.Sites.Tower.Spot))
	local deck = 46
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			local foot = Vector3.new(x * 9, -1, z * 9)
			local head = Vector3.new(x * 6, deck, z * 6)
			local length = (head - foot).Magnitude
			m.box(
				"Leg",
				Vector3.new(1.4, 1.4, length),
				CFrame.lookAt((foot + head) / 2, head),
				DARK_WOOD,
				Enum.Material.Wood
			)
		end
	end
	-- Cross braces on every side, in three storeys.
	for storey = 0, 2 do
		local y0, y1 = storey * 15 + 1, storey * 15 + 15
		local r0, r1 = 9 - y0 / deck * 3, 9 - y1 / deck * 3
		for side = 0, 3 do
			local turn = CFrame.Angles(0, side * math.pi / 2, 0)
			for _, flip in { -1, 1 } do
				local a = turn * Vector3.new(-flip * r0, y0, r0)
				local b = turn * Vector3.new(flip * r1, y1, r1)
				m.box(
					"Brace",
					Vector3.new(0.6, 0.6, (b - a).Magnitude),
					CFrame.lookAt((a + b) / 2, b),
					WOOD,
					Enum.Material.Wood,
					false
				)
			end
		end
	end
	m.box("Deck", Vector3.new(18, 1, 18), CFrame.new(0, deck + 0.5, 0), WOOD)
	for side = 0, 3 do
		local turn = CFrame.Angles(0, side * math.pi / 2, 0)
		for _, y in { 2.4, 4 } do
			-- The front rail has a gap where the ladder comes up.
			if side == 0 then
				for _, x in { -1, 1 } do
					m.box("Rail", Vector3.new(6.5, 0.4, 0.4), turn * CFrame.new(x * 5.75, deck + y, -8.8), DARK_WOOD)
				end
			else
				m.box("Rail", Vector3.new(18, 0.4, 0.4), turn * CFrame.new(0, deck + y, -8.8), DARK_WOOD)
			end
		end
		m.box("RoofPost", Vector3.new(0.8, 10, 0.8), turn * CFrame.new(-8.4, deck + 6, -8.4), DARK_WOOD)
	end
	gableRoof(
		m,
		Vector3.new(19, 6, 18),
		CFrame.new(0, deck + 11, 0),
		Color3.fromRGB(70, 96, 72),
		Color3.fromRGB(120, 90, 62)
	)
	local ladder = Instance.new("TrussPart")
	ladder.Name = "Ladder"
	ladder.Anchored = true
	ladder.Size = Vector3.new(2, deck + 2, 2)
	ladder.CFrame = facingHub(EarthShape.Sites.Tower.Spot) * CFrame.new(0, (deck + 2) / 2, -10.1)
	ladder.Color = METAL
	ladder.Material = Enum.Material.Metal
	ladder.Parent = m.folder
	nightLamp(m, Vector3.new(1.4, 1.8, 1.4), CFrame.new(0, deck + 10, 0), 40)
	-- A telescope for looking out over the map.
	m.post("TelescopeStand", 0.5, 4, CFrame.new(4, deck + 3, 5), METAL, Enum.Material.Metal)
	m.post(
		"Telescope",
		1,
		4.5,
		CFrame.new(4, deck + 5.4, 5) * CFrame.Angles(math.rad(75), 0, 0),
		Color3.fromRGB(190, 150, 70),
		Enum.Material.Metal
	)
	m.box("Crate", Vector3.one * 3, CFrame.new(-5.5, deck + 2.5, 5.5) * CFrame.Angles(0, 0.3, 0), WOOD)
end

local function buildCampfire(m: Maker, center: CFrame)
	for k = 1, 9 do
		local a = k / 9 * math.pi * 2
		m.ball(
			"FireStone",
			1.5,
			center * CFrame.new(math.cos(a) * 2.6, 0.3, math.sin(a) * 2.6),
			STONE,
			Enum.Material.Slate
		)
	end
	for k = 0, 2 do
		m.post(
			"Firewood",
			0.7,
			4,
			center * CFrame.new(0, 0.9, 0) * CFrame.Angles(0, k * 2.1, 0) * CFrame.Angles(math.rad(68), 0, 0),
			DARK_WOOD,
			Enum.Material.Wood,
			false
		)
	end
	local ember =
		m.ball("Embers", 1.8, center * CFrame.new(0, 0.5, 0), Color3.fromRGB(255, 110, 40), Enum.Material.Neon, false)
	local fire = Instance.new("Fire")
	fire.Size = 5
	fire.Heat = 8
	fire.Parent = ember
	WorldParts.light(ember, Color3.fromRGB(255, 150, 70), 24, 1.6)
	for k = 0, 2 do
		m.post(
			"Seat",
			2,
			7,
			center * CFrame.Angles(0, k * 2.1 + 0.6, 0) * CFrame.new(0, 0.8, 7.5) * CFrame.Angles(0, 0, math.rad(90)),
			DARK_WOOD,
			Enum.Material.Wood
		)
	end
end

local function buildCabin(folder: Instance)
	local m = maker(folder, "Cabin", facingHub(EarthShape.Sites.Cabin.Spot))
	local wall = Color3.fromRGB(140, 100, 66)
	local w, d, h = 22, 16, 9
	m.box("Floor", Vector3.new(w + 2, 1, d + 8), CFrame.new(0, 0.3, -3), WOOD)
	-- Log walls: stacked round logs. The front has a doorway.
	for row = 0, 5 do
		local y = 1.5 + row * 1.5
		local color = wall:Lerp(DARK_WOOD, (row % 2) * 0.3)
		local along = CFrame.Angles(0, 0, math.rad(90))
		local deep = CFrame.Angles(math.rad(90), 0, 0)
		m.post("LogWall", 1.6, w + 2, CFrame.new(0, y, d / 2) * along, color, Enum.Material.Wood)
		for _, x in { -1, 1 } do
			m.post("LogWall", 1.6, d + 2, CFrame.new(x * w / 2, y, 0) * deep, color, Enum.Material.Wood)
			if row < 5 then
				m.post("LogWall", 1.6, 8.5, CFrame.new(x * 7.25, y, -d / 2) * along, color, Enum.Material.Wood)
			end
		end
	end
	m.post("Lintel", 1.6, w + 2, CFrame.new(0, 9, -d / 2) * CFrame.Angles(0, 0, math.rad(90)), wall, Enum.Material.Wood)
	gableRoof(
		m,
		Vector3.new(d + 3, 7, w + 1),
		CFrame.new(0, h + 1, 0) * CFrame.Angles(0, math.rad(90), 0),
		Color3.fromRGB(92, 60, 48),
		wall
	)
	-- Porch.
	for _, x in { -1, 1 } do
		m.box("PorchPost", Vector3.new(0.9, 8, 0.9), CFrame.new(x * 10, 4.5, -13), DARK_WOOD, Enum.Material.Wood)
		local window =
			m.box("NightWindow", Vector3.new(3.4, 3, 0.4), CFrame.new(x * 7, 5.4, -8.9), WARM, Enum.Material.Glass)
		window.CanQuery = false
		m.box("WindowFrame", Vector3.new(4.2, 0.5, 0.7), CFrame.new(x * 7, 3.7, -8.9), DARK_WOOD)
	end
	m.box(
		"PorchRoof",
		Vector3.new(w + 2, 0.6, 7),
		CFrame.new(0, 9.2, -11.2) * CFrame.Angles(math.rad(-10), 0, 0),
		Color3.fromRGB(92, 60, 48)
	)
	nightLamp(m, Vector3.new(0.9, 1.3, 0.9), CFrame.new(0, 7.8, -11), 22)
	-- Stone chimney with smoke.
	m.box("Chimney", Vector3.new(3.6, 21, 3.6), CFrame.new(w / 2 + 2.2, 10, 1), STONE, Enum.Material.Cobblestone)
	local top = m.box(
		"ChimneyTop",
		Vector3.new(4.4, 1, 4.4),
		CFrame.new(w / 2 + 2.2, 21, 1),
		Color3.fromRGB(110, 106, 102),
		Enum.Material.Cobblestone
	)
	local smoke = Instance.new("Smoke")
	smoke.Color = Color3.fromRGB(215, 215, 220)
	smoke.Opacity = 0.12
	smoke.RiseVelocity = 5
	smoke.Size = 2
	smoke.Parent = top
	-- Inside: a bed and a table.
	m.box("Bed", Vector3.new(5, 1.6, 8), CFrame.new(-7.5, 1.7, 3), Color3.fromRGB(150, 60, 54), Enum.Material.Fabric)
	m.box(
		"Pillow",
		Vector3.new(4, 0.8, 2),
		CFrame.new(-7.5, 2.8, 6),
		Color3.fromRGB(235, 230, 220),
		Enum.Material.Fabric
	)
	m.box("Table", Vector3.new(6, 0.5, 4), CFrame.new(6, 3.4, 3), WOOD)
	m.box("TableLeg", Vector3.new(1, 2.6, 1), CFrame.new(6, 2, 3), DARK_WOOD, Enum.Material.Wood)
	-- Woodpile.
	for row = 0, 2 do
		for k = 0, 4 - row do
			m.post(
				"Woodpile",
				1.5,
				5,
				CFrame.new(-w / 2 - 3.5, 0.7 + row * 1.3, -4 + k * 1.5 + row * 0.75) * CFrame.Angles(0, 0, math.rad(90)),
				if (k + row) % 2 == 0 then WOOD else DARK_WOOD,
				Enum.Material.Wood
			)
		end
	end
	buildCampfire(m, CFrame.new(4, 0, -21))
end

-- Lake -------------------------------------------------------------------------------

local function buildRowboat(m: Maker, at: CFrame, color: Color3)
	m.box("BoatFloor", Vector3.new(4, 0.5, 9), at, WOOD)
	for _, x in { -1, 1 } do
		m.box(
			"BoatSide",
			Vector3.new(0.4, 1.8, 9.4),
			at * CFrame.new(x * 2.2, 0.7, 0) * CFrame.Angles(0, 0, math.rad(-x * 14)),
			color
		)
	end
	m.box("BoatBack", Vector3.new(4.4, 1.8, 0.4), at * CFrame.new(0, 0.7, 4.6), color)
	for _, x in { -1, 1 } do
		m.box(
			"BoatBow",
			Vector3.new(0.4, 1.8, 3.4),
			at * CFrame.new(x * 1.2, 0.8, -5.8) * CFrame.Angles(0, math.rad(-x * 40), 0),
			color
		)
	end
	for _, z in { -1.5, 2 } do
		m.box("BoatSeat", Vector3.new(4.2, 0.3, 1.4), at * CFrame.new(0, 1.1, z), DARK_WOOD)
	end
	m.box(
		"Oar",
		Vector3.new(0.3, 0.3, 8),
		at * CFrame.new(1.2, 1.5, 0) * CFrame.Angles(0, 0.2, 0),
		DARK_WOOD,
		Enum.Material.Wood,
		false
	)
end

local function buildDock(folder: Instance)
	local lake = EarthShape.Lakes[1]
	local spot = EarthShape.Sites.Dock.Spot
	local ground = WorldParts.groundAt(spot.x, spot.z)
	-- -Z points out over the water.
	local y = EarthShape.WATER_LEVEL + 2.6
	local start = Vector3.new(spot.x, y, spot.z)
	local toLake = CFrame.lookAt(start, Vector3.new(lake.Spot.x, y, lake.Spot.z))
	-- Find how far the shore is, so the dock always reaches deep water.
	local shore = 0
	while shore < 60 do
		local p = (toLake * CFrame.new(0, 0, -shore)).Position
		if EarthShape.waterDistanceAt(p.X, p.Z) < 0 then
			break
		end
		shore += 2
	end
	local m = maker(folder, "Dock", toLake * CFrame.new(0, 0, -shore + 8))
	local length = 40
	for k = 0, length / 2 - 1 do
		m.box("Plank", Vector3.new(7, 0.5, 1.8), CFrame.new(0, 0, -k * 2), WOOD:Lerp(DARK_WOOD, ((k * 7) % 5) / 12))
	end
	m.box("Step", Vector3.new(7, 0.5, 4), CFrame.new(0, -0.8, 2.4), WOOD)
	m.box("DockEnd", Vector3.new(18, 0.5, 9), CFrame.new(0, 0, -length - 3.5), WOOD)
	for k = 0, 5 do
		for _, x in { -1, 1 } do
			m.post("DockPost", 0.9, 9, CFrame.new(x * 3.4, -2.8, -2 - k * 7.4), DARK_WOOD, Enum.Material.Wood)
		end
	end
	for _, x in { -1, 1 } do
		m.post("EndPost", 1, 13, CFrame.new(x * 8.4, -0.8, -length - 7), DARK_WOOD, Enum.Material.Wood)
		nightLamp(m, Vector3.new(1.2, 1.4, 1.2), CFrame.new(x * 8.4, 6.2, -length - 7), 26)
	end
	m.box("Barrel", Vector3.new(2.4, 3, 2.4), CFrame.new(6, 1.7, -length - 1.4), WOOD)
	local boatY = EarthShape.WATER_LEVEL + 0.4 - y
	buildRowboat(m, CFrame.new(7.4, boatY, -length + 9), Color3.fromRGB(190, 62, 52))
	buildRowboat(m, CFrame.new(-7.4, boatY, -length + 14) * CFrame.Angles(0, 0.14, 0), Color3.fromRGB(58, 116, 170))
	return ground
end

local function buildWaterfall(folder: Instance)
	local fall = EarthShape.Waterfall
	local water = EarthShape.WATER_LEVEL
	local out = Vector3.new(fall.x, 0, fall.z).Unit
	local base = Vector3.new(fall.x, water, fall.z) + out * 3
	-- The top is wherever the cliff behind it is.
	local behind = base + out * 14
	local topY = WorldParts.groundAt(behind.X, behind.Z).Y
	local height = math.clamp(topY - water, 30, 120)
	local m = maker(folder, "Waterfall", CFrame.lookAt(base, Vector3.new(0, water, 0)))
	for k, layer in { { 22, 0, 0.35 }, { 14, -1, 0.55 }, { 7, -1.8, 0.6 } } do
		local sheet = m.box(
			"WaterfallSheet",
			Vector3.new(layer[1], height, 0.8),
			CFrame.new((k - 2) * 2, height / 2, layer[2]),
			Color3.fromRGB(150, 205, 235),
			Enum.Material.Glass,
			false
		)
		sheet.Transparency = layer[3]
		sheet.CanQuery = false
		sheet.CastShadow = false
	end
	-- White streaks running down the sheet.
	local lip = m.box(
		"WaterfallLip",
		Vector3.new(24, 1.6, 8),
		CFrame.new(0, height, 3.4),
		Color3.fromRGB(150, 205, 235),
		Enum.Material.Glass,
		false
	)
	lip.Transparency = 0.3
	for k = -2, 2 do
		local from, to = Instance.new("Attachment"), Instance.new("Attachment")
		from.WorldCFrame = CFrame.identity
		from.Position = Vector3.new(k * 4.4, 0, -4.2)
		to.Position = Vector3.new(k * 4.6, -height, -5.6)
		from.Parent = lip
		to.Parent = lip
		local streak = Instance.new("Beam")
		streak.Name = "WaterfallStreak"
		streak.Attachment0 = from
		streak.Attachment1 = to
		streak.Width0 = 5
		streak.Width1 = 6.5
		streak.FaceCamera = true
		streak.Texture = "rbxasset://textures/particles/smoke_main.dds"
		streak.TextureMode = Enum.TextureMode.Wrap
		streak.TextureLength = 14
		streak.TextureSpeed = 2.2 + (k % 2) * 0.5
		streak.Color = ColorSequence.new(Color3.fromRGB(235, 248, 255))
		streak.Transparency = NumberSequence.new(0.25)
		streak.LightInfluence = 1
		streak.Segments = 1
		streak.Parent = lip
	end
	-- Mist at the bottom.
	local pool = m.box("Mist", Vector3.new(24, 1, 6), CFrame.new(0, 0.6, -4), Color3.new(1, 1, 1), nil, false)
	pool.Transparency = 1
	pool.CanQuery = false
	local mist = Instance.new("ParticleEmitter")
	mist.Texture = "rbxasset://textures/particles/smoke_main.dds"
	mist.Color = ColorSequence.new(Color3.fromRGB(235, 245, 255))
	mist.Size = NumberSequence.new(5, 13)
	mist.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.2, 0.72),
		NumberSequenceKeypoint.new(1, 1),
	})
	mist.Lifetime = NumberRange.new(2, 3.6)
	mist.Rate = 12
	mist.Speed = NumberRange.new(4, 9)
	mist.SpreadAngle = Vector2.new(50, 50)
	mist.Parent = pool
	-- Boulders on both sides of the pool.
	local random = Random.new(77)
	for k = 1, 12 do
		local side = if k % 2 == 0 then 1 else -1
		local size = random:NextNumber(5, 12)
		m.box(
			"FallRock",
			Vector3.new(size, size * 0.8, size),
			CFrame.new(side * random:NextNumber(14, 24), random:NextNumber(-2, 2), random:NextNumber(-10, 2))
				* CFrame.Angles(random:NextNumber(-0.4, 0.4), random:NextNumber(0, 6), random:NextNumber(-0.4, 0.4)),
			Color3.fromRGB(112, 112, 112),
			Enum.Material.Slate
		)
	end
end

-- Canyon -------------------------------------------------------------------------------

local function buildMine(folder: Instance)
	local origin = facingHub(EarthShape.Sites.Mine.Spot)
	-- A rock hill with a tunnel mouth.
	local terrain = Workspace.Terrain
	for _, blob in { { 0, 4, 26, 19 }, { -15, 1, 28, 15 }, { 16, 2, 27, 15 }, { 0, 14, 32, 14 } } do
		terrain:FillBall((origin * CFrame.new(blob[1], blob[2], blob[3])).Position, blob[4], Enum.Material.Sandstone)
	end
	terrain:FillBlock(origin * CFrame.new(0, 6, 12), Vector3.new(14, 12, 24), Enum.Material.Air)
	local m = maker(folder, "OldMine", origin)
	m.box(
		"Tunnel",
		Vector3.new(14, 13, 1),
		CFrame.new(0, 6, 22),
		Color3.fromRGB(12, 10, 12),
		Enum.Material.SmoothPlastic
	)
	for k = 0, 3 do
		local z = -1 + k * 6
		for _, x in { -1, 1 } do
			m.box("Timber", Vector3.new(1.4, 12, 1.4), CFrame.new(x * 6, 6, z), DARK_WOOD, Enum.Material.Wood)
		end
		m.box("TimberTop", Vector3.new(15, 1.6, 1.6), CFrame.new(0, 12.4, z), DARK_WOOD, Enum.Material.Wood)
	end
	nightLamp(m, Vector3.new(1, 1.4, 1), CFrame.new(0, 10.6, -1.6), 26)
	-- Rails with sleepers, and a cart full of ore.
	for _, x in { -1, 1 } do
		m.box("Rail", Vector3.new(0.35, 0.4, 44), CFrame.new(x * 1.7, 0.75, 0), METAL, Enum.Material.Metal)
	end
	for k = 0, 14 do
		m.box("Sleeper", Vector3.new(5.4, 0.4, 1), CFrame.new(0, 0.4, -21 + k * 3), DARK_WOOD, Enum.Material.Wood)
	end
	local cart = CFrame.new(0, 2.8, -10)
	m.box("CartBottom", Vector3.new(4.2, 0.4, 6), cart * CFrame.new(0, -1, 0), METAL, Enum.Material.Metal)
	for _, x in { -1, 1 } do
		m.box(
			"CartSide",
			Vector3.new(0.4, 2.8, 6.4),
			cart * CFrame.new(x * 2.2, 0.3, 0),
			METAL,
			Enum.Material.CorrodedMetal
		)
		m.box(
			"CartEnd",
			Vector3.new(4.4, 2.8, 0.4),
			cart * CFrame.new(0, 0.3, x * 3),
			METAL,
			Enum.Material.CorrodedMetal
		)
		for _, z in { -2, 2 } do
			m.post(
				"Wheel",
				1.6,
				0.4,
				cart * CFrame.new(x * 1.9, -1.4, z) * CFrame.Angles(0, 0, math.rad(90)),
				Color3.fromRGB(40, 40, 46),
				Enum.Material.Metal
			)
		end
	end
	local random = Random.new(31)
	for _ = 1, 8 do
		m.ball(
			"CartOre",
			random:NextNumber(1.2, 2),
			cart * CFrame.new(random:NextNumber(-1.3, 1.3), random:NextNumber(0.8, 1.6), random:NextNumber(-2.2, 2.2)),
			Color3.fromRGB(190, 120, 255),
			Enum.Material.Neon,
			false
		)
	end
	for k, spot in { { 11, -4 }, { 14, -6 }, { 12.5, -5 } } do
		m.box(
			"Crate",
			Vector3.one * 3.4,
			CFrame.new(spot[1], if k == 3 then 5.1 else 1.7, spot[2]) * CFrame.Angles(0, k * 0.4, 0),
			WOOD
		)
	end
	m.box("Shovel", Vector3.new(0.3, 5, 0.3), CFrame.new(-8, 2.4, -2.5) * CFrame.Angles(0.25, 0, 0.1), WOOD)
	m.box(
		"ShovelBlade",
		Vector3.new(1.2, 1.6, 0.2),
		CFrame.new(-8.2, 0.6, -3.1) * CFrame.Angles(0.25, 0, 0.1),
		METAL,
		Enum.Material.Metal
	)
end

-- Meadow -------------------------------------------------------------------------------

local function buildWindmill(folder: Instance)
	local m = maker(folder, "Windmill", facingHub(EarthShape.Sites.Windmill.Spot))
	local cream = Color3.fromRGB(232, 222, 200)
	m.post("MillBase", 19, 4, CFrame.new(0, 1, 0), STONE, Enum.Material.Cobblestone)
	for k = 0, 5 do
		m.post(
			"MillWall",
			16 - k * 1.3,
			6,
			CFrame.new(0, 6 + k * 5.8, 0),
			cream:Lerp(STONE, (k % 2) * 0.12),
			Enum.Material.Plaster
		)
	end
	m.post("MillGallery", 16, 0.8, CFrame.new(0, 15.6, 0), WOOD)
	for k = 1, 14 do
		local a = k / 14 * math.pi * 2
		m.box(
			"MillRail",
			Vector3.new(0.4, 3, 0.4),
			CFrame.new(math.cos(a) * 7.6, 17.4, math.sin(a) * 7.6),
			DARK_WOOD,
			Enum.Material.Wood
		)
	end
	-- Cap: shrinking rings make a rounded roof.
	for k = 0, 4 do
		m.post(
			"MillCap",
			11.5 - k * k * 0.55,
			1.6,
			CFrame.new(0, 39.6 + k * 1.5, 0),
			Color3.fromRGB(168, 62, 48),
			Enum.Material.WoodPlanks
		)
	end
	m.box("MillDoor", Vector3.new(5, 8, 1), CFrame.new(0, 7, -8), DARK_WOOD)
	for k = 0, 1 do
		m.box(
			"NightWindow",
			Vector3.new(2.4, 3.2, 1),
			CFrame.new(0, 21 + k * 10, -6 + k * 1),
			WARM,
			Enum.Material.Glass
		)
	end
	-- The blades turn around this hub (clients spin the model).
	local axle = CFrame.new(0, 39, -8.4)
	m.post("Axle", 1.6, 6, axle * CFrame.new(0, 0, 2) * CFrame.Angles(math.rad(90), 0, 0), METAL, Enum.Material.Metal)
	local blades = maker(m.folder, "Blades", facingHub(EarthShape.Sites.Windmill.Spot) * axle)
	local hub = blades.ball("Hub", 3, CFrame.new(0, 0, -0.6), DARK_WOOD, Enum.Material.Wood)
	local model = blades.folder :: Model
	model.PrimaryPart = hub
	for k = 0, 3 do
		local arm = CFrame.Angles(0, 0, k * math.pi / 2 + 0.4)
		blades.box("Arm", Vector3.new(0.7, 25, 0.5), arm * CFrame.new(0, 12.5, 0), DARK_WOOD, Enum.Material.Wood, false)
		blades.box(
			"Sail",
			Vector3.new(4.6, 19, 0.25),
			arm * CFrame.new(2.6, 14.5, 0.1) * CFrame.Angles(0, 0.16, 0),
			Color3.fromRGB(240, 234, 218),
			Enum.Material.Fabric,
			false
		)
		for j = 0, 3 do
			blades.box(
				"SailBar",
				Vector3.new(4.8, 0.3, 0.4),
				arm * CFrame.new(2.6, 6.5 + j * 5.2, 0) * CFrame.Angles(0, 0.16, 0),
				DARK_WOOD,
				Enum.Material.Wood,
				false
			)
		end
	end
	-- One piece, so a far-away client never sees half a sail.
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	CollectionService:AddTag(model, "WindmillBlades")
end

local function buildFarm(folder: Instance)
	local origin = facingHub(EarthShape.Sites.Farm.Spot)
	local m = maker(folder, "Farm", origin)
	local red = Color3.fromRGB(170, 48, 40)
	local white = Color3.fromRGB(238, 232, 222)

	-- Barn, at the back.
	local barn = CFrame.new(-14, 0, 30)
	local w, d, h = 34, 40, 18
	m.box("BarnBase", Vector3.new(w + 2, 1.4, d + 2), barn * CFrame.new(0, 0, 0), STONE, Enum.Material.Cobblestone)
	m.box("BarnBack", Vector3.new(w, h, 1), barn * CFrame.new(0, h / 2, d / 2), red)
	for _, x in { -1, 1 } do
		m.box("BarnSide", Vector3.new(1, h, d), barn * CFrame.new(x * w / 2, h / 2, 0), red)
		m.box("BarnFront", Vector3.new(10, h, 1), barn * CFrame.new(x * 12, h / 2, -d / 2), red)
		m.box("BarnTrim", Vector3.new(1.2, h, 1.4), barn * CFrame.new(x * w / 2, h / 2, -d / 2), white)
		-- Big open doors with white crosses.
		local door = barn * CFrame.new(x * 11, 7, -d / 2 - 1)
		m.box("BarnDoor", Vector3.new(7.4, 13, 0.6), door, red)
		for _, tilt in { -1, 1 } do
			m.box(
				"DoorCross",
				Vector3.new(0.8, 14, 0.3),
				door * CFrame.new(0, 0, -0.4) * CFrame.Angles(0, 0, tilt * 0.46),
				white,
				nil,
				false
			)
		end
		for k = -1, 1 do
			m.box("BarnBeam", Vector3.new(0.8, h, 0.8), barn * CFrame.new(x * (w / 2 - 0.8), h / 2, k * 13), DARK_WOOD)
		end
	end
	m.box("BarnLintel", Vector3.new(14, 4, 1), barn * CFrame.new(0, h - 2, -d / 2), red)
	gableRoof(m, Vector3.new(w + 2, 13, d + 1), barn * CFrame.new(0, h, 0), Color3.fromRGB(84, 78, 80), red)
	m.box("HayDoor", Vector3.new(5, 5, 0.5), barn * CFrame.new(0, h + 4, -d / 2 - 0.8), white)
	nightLamp(m, Vector3.new(1.6, 1.2, 1.2), barn * CFrame.new(0, h - 0.6, -d / 2 - 1.2), 30)

	-- Silo.
	local silo = CFrame.new(12, 0, 40)
	for k = 0, 4 do
		m.post(
			"Silo",
			12,
			6,
			silo * CFrame.new(0, 3 + k * 6, 0),
			if k % 2 == 0 then white else Color3.fromRGB(206, 204, 200),
			Enum.Material.Metal
		)
	end
	m.ball("SiloDome", 12, silo * CFrame.new(0, 30, 0), Color3.fromRGB(170, 172, 180), Enum.Material.Metal)

	-- Crop fields: wheat, corn and pumpkins in rows.
	local random = Random.new(9)
	local function field(center: CFrame, rows: number, length: number, crop: string)
		for row = 1, rows do
			local z = (row - (rows + 1) / 2) * 3.4
			local soil = m.box(
				"Soil",
				Vector3.new(length, 0.5, 2.4),
				center * CFrame.new(0, 0.1, z),
				Color3.fromRGB(94, 70, 50),
				Enum.Material.Mud
			)
			soil.CastShadow = false
			if crop == "Pumpkin" then
				for k = 0, math.floor(length / 5) - 1 do
					local x = -length / 2 + 2.5 + k * 5 + random:NextNumber(-0.8, 0.8)
					local size = random:NextNumber(1.4, 2.4)
					m.ball(
						"Pumpkin",
						size,
						center * CFrame.new(x, 0.8, z),
						Color3.fromRGB(230, 126, 40),
						Enum.Material.SmoothPlastic,
						false
					)
				end
			else
				local tall = if crop == "Corn" then 5.5 else 2.8
				local color = if crop == "Corn" then Color3.fromRGB(104, 148, 62) else Color3.fromRGB(226, 190, 92)
				for k = 0, 3 do
					local crops = m.box(
						crop,
						Vector3.new(length / 4 - 0.4, tall * random:NextNumber(0.88, 1.08), 1.3),
						center * CFrame.new(-length / 2 + (k + 0.5) * length / 4, tall / 2, z),
						color:Lerp(Color3.new(0, 0, 0), random:NextNumber(0, 0.12)),
						Enum.Material.Grass,
						false
					)
					crops.CanQuery = false
				end
			end
		end
	end
	field(CFrame.new(-36, 0, -14), 9, 34, "Wheat")
	field(CFrame.new(32, 0, -18), 7, 34, "Corn")
	field(CFrame.new(38, 0, 14), 5, 28, "Pumpkin")

	-- Scarecrow in the wheat.
	local crow = CFrame.new(-36, 0, -31)
	m.box("ScarecrowPole", Vector3.new(0.5, 8, 0.5), crow * CFrame.new(0, 4, 0), DARK_WOOD, Enum.Material.Wood)
	m.box(
		"ScarecrowArms",
		Vector3.new(7, 1.2, 1.2),
		crow * CFrame.new(0, 5.6, 0),
		Color3.fromRGB(80, 110, 160),
		Enum.Material.Fabric
	)
	m.box(
		"ScarecrowBody",
		Vector3.new(2.4, 3.2, 1.4),
		crow * CFrame.new(0, 4.8, 0),
		Color3.fromRGB(80, 110, 160),
		Enum.Material.Fabric
	)
	m.ball("ScarecrowHead", 2.1, crow * CFrame.new(0, 7.8, 0), Color3.fromRGB(222, 190, 130), Enum.Material.Fabric)
	m.post("ScarecrowHat", 3.6, 0.3, crow * CFrame.new(0, 8.6, 0), DARK_WOOD)
	m.post("ScarecrowHatTop", 1.8, 1.4, crow * CFrame.new(0, 9.4, 0), DARK_WOOD)

	-- Round hay bales.
	for k, spot in { { 8, 12 }, { 13, 14 }, { 10, 20 }, { -44, 14 }, { -40, 20 }, { 2, -40 } } do
		m.post(
			"HayBale",
			5,
			4.4,
			CFrame.new(spot[1], 2.4, spot[2]) * CFrame.Angles(0, k * 1.3, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(222, 186, 96),
			Enum.Material.Grass
		)
	end
end

-- Between regions -------------------------------------------------------------------------

local function buildObservatory(folder: Instance)
	local m = maker(folder, "RuinedObservatory", facingHub(EarthShape.Sites.Observatory.Spot))
	local marble = Color3.fromRGB(206, 200, 188)
	local moss = Color3.fromRGB(96, 128, 74)
	local random = Random.new(5)
	-- Round steps up to the floor.
	for k = 0, 2 do
		m.post("Steps", 50 - k * 4, 1, CFrame.new(0, 0.2 + k, 0), marble:Lerp(STONE, k * 0.2), Enum.Material.Marble)
	end
	-- A star map painted on the floor.
	for k = 0, 11 do
		local a = k / 12 * math.pi * 2
		local r = 6 + (k * 5) % 11
		local star = m.ball(
			"FloorStar",
			0.9,
			CFrame.new(math.cos(a) * r, 2.75, math.sin(a) * r),
			Color3.fromRGB(150, 210, 255),
			Enum.Material.Neon,
			false
		)
		star.CanQuery = false
	end
	-- A ring of columns, some broken.
	for k = 0, 11 do
		local a = (k + 0.5) / 12 * math.pi * 2
		local broken = k % 3 == 1
		local height = if broken then random:NextNumber(5, 11) else 18
		local spot = CFrame.new(math.cos(a) * 18, 2.7, math.sin(a) * 18)
		m.box(
			"ColumnFoot",
			Vector3.new(4, 1.2, 4),
			spot * CFrame.new(0, 0.6, 0) * CFrame.Angles(0, -a, 0),
			marble,
			Enum.Material.Marble
		)
		m.post("Column", 2.8, height, spot * CFrame.new(0, height / 2 + 1, 0), marble, Enum.Material.Marble)
		if broken then
			m.post(
				"FallenColumn",
				2.8,
				7,
				CFrame.new(math.cos(a) * 24, 1.8, math.sin(a) * 24)
					* CFrame.Angles(0, a * 2, 0)
					* CFrame.Angles(0, 0, math.rad(84)),
				marble,
				Enum.Material.Marble
			)
		else
			m.box(
				"ColumnHead",
				Vector3.new(4, 1.2, 4),
				spot * CFrame.new(0, height + 1.6, 0) * CFrame.Angles(0, -a, 0),
				marble,
				Enum.Material.Marble
			)
		end
		if k % 2 == 0 then
			m.box(
				"Ivy",
				Vector3.new(3.1, height * 0.6, 1),
				spot * CFrame.Angles(0, -a, 0) * CFrame.new(-1.1, height * 0.35 + 1, 0.4),
				moss,
				Enum.Material.Grass,
				false
			)
		end
	end
	-- What is left of the dome: curved ribs and plates, open to the sky.
	for k = 0, 11 do
		if k % 3 == 1 then
			continue
		end
		local a = (k + 0.5) / 12 * math.pi * 2
		local reach = if k % 3 == 0 then 5 else 3
		for step = 0, reach do
			local p0, p1 = step / 6 * math.pi / 2, (step + 1) / 6 * math.pi / 2
			local function onDome(p: number): Vector3
				return Vector3.new(
					math.cos(a) * math.cos(p) * 18,
					22.4 + math.sin(p) * 15,
					math.sin(a) * math.cos(p) * 18
				)
			end
			local from, to = onDome(p0), onDome(p1)
			local width = 9 * math.cos((p0 + p1) / 2)
			local plate = CFrame.lookAt((from + to) / 2, to, Vector3.new(math.cos(a), 0.6, math.sin(a)))
			m.box(
				"DomePlate",
				Vector3.new(if step == reach then width * 0.5 else width, 0.8, (to - from).Magnitude + 0.3),
				plate,
				Color3.fromRGB(96, 132, 128):Lerp(moss, random:NextNumber(0, 0.4)),
				Enum.Material.CorrodedMetal
			)
		end
	end
	-- The great telescope, still pointing at the stars.
	local mount = CFrame.new(0, 2.7, 0)
	m.post("TelescopeBase", 8, 2, mount * CFrame.new(0, 1, 0), METAL, Enum.Material.Metal)
	for _, x in { -1, 1 } do
		m.box("TelescopeFork", Vector3.new(1, 8, 2.4), mount * CFrame.new(x * 2.8, 5.8, 0), METAL, Enum.Material.Metal)
	end
	local tube = mount * CFrame.new(0, 9, 0) * CFrame.Angles(math.rad(-42), 0, 0)
	m.post("TelescopeTube", 4, 17, tube * CFrame.new(0, 3, 0), Color3.fromRGB(176, 140, 72), Enum.Material.Metal)
	m.post("TelescopeRim", 4.8, 1, tube * CFrame.new(0, 11.4, 0), METAL, Enum.Material.Metal)
	m.post(
		"TelescopeLens",
		3.8,
		0.3,
		tube * CFrame.new(0, 11.9, 0),
		Color3.fromRGB(150, 210, 255),
		Enum.Material.Neon,
		false
	)
	m.post("Eyepiece", 1.6, 3, tube * CFrame.new(0, -6.8, 0), METAL, Enum.Material.Metal)
	for k = 1, 10 do
		local a = random:NextNumber(0, 6.28)
		local size = random:NextNumber(1.5, 3.6)
		m.box(
			"Rubble",
			Vector3.new(size, size * 0.7, size * 1.2),
			CFrame.new(math.cos(a) * (27 + k % 4), 0.4, math.sin(a) * (27 + k % 4)) * CFrame.Angles(0.3, a, 0.2),
			marble,
			Enum.Material.Marble
		)
	end
end

local function buildOldCrater(folder: Instance)
	local crater = EarthShape.Crater
	local center = WorldParts.groundAt(crater.Spot.x, crater.Spot.z)
	local m = maker(folder, "OldCrater", CFrame.new(center))
	local random = Random.new(13)
	-- The meteor that made it, half buried and still glowing inside.
	local rock = Color3.fromRGB(66, 56, 60)
	m.ball("AncientMeteor", 24, CFrame.new(0, 4, 0), rock, Enum.Material.Basalt)
	for _ = 1, 14 do
		local direction = random:NextUnitVector()
		if direction.Y < -0.2 then
			direction = -direction
		end
		local size = random:NextNumber(5, 10)
		m.box(
			"AncientChunk",
			Vector3.new(size, size * 0.8, size),
			CFrame.new(Vector3.new(0, 4, 0) + direction * 10.5) * CFrame.Angles(size, size * 2, size * 3),
			rock:Lerp(Color3.new(0, 0, 0), random:NextNumber(0, 0.3)),
			Enum.Material.Basalt
		)
	end
	for k = 1, 7 do
		local a = k / 7 * math.pi * 2
		local tilt = CFrame.new(0, 4, 0)
			* CFrame.Angles(0, a, 0)
			* CFrame.Angles(0, 0, math.rad(random:NextNumber(20, 60)))
		m.box(
			"AncientVein",
			Vector3.new(0.6, 0.5, 11),
			tilt * CFrame.new(12.2, 0, 0),
			Color3.fromRGB(150, 110, 255),
			Enum.Material.Neon,
			false
		)
	end
	local heart =
		m.ball("AncientGlow", 2, CFrame.new(0, 18, 0), Color3.fromRGB(150, 110, 255), Enum.Material.Neon, false)
	heart.Transparency = 1
	heart.CanQuery = false
	WorldParts.light(heart, Color3.fromRGB(150, 110, 255), 50, 1.4)
	for k = 1, 9 do
		local a = k / 9 * math.pi * 2 + random:NextNumber(-0.2, 0.2)
		local r = crater.Radius * random:NextNumber(0.42, 0.7)
		local ground = WorldParts.groundAt(crater.Spot.x + math.cos(a) * r, crater.Spot.z + math.sin(a) * r)
		EarthDecor.crystals(m.folder, random, ground, random:NextNumber(1.3, 2.4), k % 3 == 0)
	end
end

-- Along the trails ----------------------------------------------------------------------------

local function buildBridges(folder: Instance)
	for _, crossing in EarthShape.crossings() do
		local spot, direction = crossing.Spot, crossing.Direction
		local middle = Vector3.new(spot.x, 0, spot.z)
		local along = Vector3.new(direction.x, 0, direction.z)
		local half = crossing.Length / 2
		local function bank(side: number): number
			local p = middle + along * side * half
			return math.max(0, EarthShape.heightAt(p.X, p.Z))
		end
		-- Start and end level with the banks, with a gentle hump in between.
		local a, b = bank(-1), bank(1)
		local m = maker(folder, "Bridge", CFrame.identity)
		local count = math.ceil(crossing.Length / 2)
		local function deck(t: number): Vector3
			return middle
				+ along * (t * 2 - 1) * half
				+ Vector3.yAxis * (a + (b - a) * t + math.sin(t * math.pi) * 3 + 0.1)
		end
		for k = 0, count - 1 do
			local from, to = deck(k / count), deck((k + 1) / count)
			m.box(
				"BridgePlank",
				Vector3.new(10, 0.7, (to - from).Magnitude + 0.05),
				CFrame.lookAt((from + to) / 2, to),
				WOOD:Lerp(DARK_WOOD, ((k * 7) % 5) / 11)
			)
		end
		local posts = math.max(2, math.ceil(crossing.Length / 8))
		for _, side in { -1, 1 } do
			for k = 0, posts do
				local at = deck(k / posts)
				local frame = CFrame.lookAt(at, at + along) * CFrame.new(side * 5, 0, 0)
				m.box(
					"BridgePost",
					Vector3.new(0.8, 5, 0.8),
					frame * CFrame.new(0, 1.7, 0),
					DARK_WOOD,
					Enum.Material.Wood
				)
				if k < posts then
					local nextAt = deck((k + 1) / posts)
					local shift = (frame.Position - at) + Vector3.yAxis * 3.6
					m.box(
						"BridgeRail",
						Vector3.new(0.4, 0.5, (nextAt - at).Magnitude),
						CFrame.lookAt((at + nextAt) / 2 + shift, nextAt + shift),
						DARK_WOOD,
						Enum.Material.Wood
					)
				end
				-- Posts in the river hold it up.
				if k > 0 and k < posts and k % 2 == 1 then
					m.box(
						"BridgePile",
						Vector3.new(1.2, 14, 1.2),
						frame * CFrame.new(-side * 0.6, -6.6, 0),
						DARK_WOOD,
						Enum.Material.Wood
					)
				end
			end
		end
	end
end

local function clearForProp(x: number, z: number): boolean
	if x * x + z * z < (Config.Map.HubRadius + 12) ^ 2 or EarthShape.waterDistanceAt(x, z) < 12 then
		return false
	end
	for i = 1, Config.Map.BeaconCount do
		local spot = EarthShape.atStuds((i - 0.5) / Config.Map.BeaconCount * 360, Config.Map.BeaconRingRadius)
		if (spot.x - x) ^ 2 + (spot.z - z) ^ 2 < 24 ^ 2 then
			return false
		end
	end
	if PlotSpots.distance(x, z) < 8 then
		return false
	end
	return EarthShape.trailDistanceAt(x, z) > 5.2 -- never on another trail
end

-- Walks every trail and calls `visit` each `spacing` studs.
local function walkTrails(spacing: number, visit: (point: Vector3, along: Vector3, index: number) -> ())
	local index = 0
	for _, trail in EarthShape.Trails do
		local travelled = spacing / 2
		for i = 1, #trail - 1 do
			local a = Vector3.new(trail[i].x, 0, trail[i].z)
			local b = Vector3.new(trail[i + 1].x, 0, trail[i + 1].z)
			local length = (b - a).Magnitude
			travelled += length
			if travelled >= spacing and length > 0.01 then
				travelled -= spacing
				index += 1
				visit(a, (b - a).Unit, index)
			end
		end
	end
end

local function buildLanterns(folder: Instance)
	walkTrails(Config.Earth.LanternSpacing, function(point, along, index)
		local side = Vector3.new(-along.Z, 0, along.X) * (if index % 2 == 0 then 7 else -7)
		local at = point + side
		if not clearForProp(at.X, at.Z) then
			return
		end
		local ground = WorldParts.groundAt(at.X, at.Z)
		-- The arm hangs over the trail.
		local m = maker(folder, "Lantern", CFrame.lookAt(ground, ground - side))
		if NatureKit.has("LampWood") then
			local post = CFrame.lookAt(ground, ground - side)
			NatureKit.place(m.folder, "LampWood", post, Vector3.one, DARK_WOOD, Enum.Material.Wood, true)
			NatureKit.place(m.folder, "LampIron", post, Vector3.one, METAL, Enum.Material.CorrodedMetal)
			NatureKit.solid(m.folder, Vector3.new(0.8, 9, 0.8), post * CFrame.new(0, 4, 0))
			local glass = NatureKit.place(m.folder, "LampGlass", post, Vector3.one, WARM, Enum.Material.Glass)
			if glass then
				glass.Transparency = 0.55
			end
			nightLamp(m, Vector3.new(0.34, 0.7, 0.34), CFrame.new(0, 6.65, -2.3), 26) -- the flame
			return
		end
		m.box("LanternPost", Vector3.new(0.7, 9, 0.7), CFrame.new(0, 4, 0), DARK_WOOD, Enum.Material.Wood)
		m.box("LanternArm", Vector3.new(0.5, 0.5, 3), CFrame.new(0, 8, -1.2), DARK_WOOD, Enum.Material.Wood, false)
		nightLamp(m, Vector3.new(1, 1.4, 1), CFrame.new(0, 6.9, -2.3), 26)
		m.box("LanternCap", Vector3.new(1.4, 0.3, 1.4), CFrame.new(0, 7.7, -2.3), METAL, Enum.Material.Metal, false)
	end)
end

-- Wooden fences beside the meadow trails, with gaps to walk through.
local function buildFences(folder: Instance)
	walkTrails(10, function(point, along, index)
		if EarthShape.regionAt(point.X, point.Z) ~= "Meadow" or index % 6 >= 4 then
			return
		end
		local side = Vector3.new(-along.Z, 0, along.X) * (if (index // 6) % 2 == 0 then 8 else -8)
		local a, b = point + side - along * 5, point + side + along * 5
		if not clearForProp(a.X, a.Z) or not clearForProp(b.X, b.Z) then
			return
		end
		local from, to = WorldParts.groundAt(a.X, a.Z), WorldParts.groundAt(b.X, b.Z)
		local m = maker(folder, "Fence", CFrame.identity)
		if NatureKit.has("FencePost") then
			local wood = Enum.Material.Wood
			local tint = WOOD:Lerp(Color3.fromRGB(128, 122, 112), 0.35 + index % 3 * 0.12) -- greyed by the weather
			local function post(foot: Vector3, turn: number)
				local cframe = CFrame.new(foot) * CFrame.Angles(0, turn, 0)
				NatureKit.place(m.folder, "FencePost", cframe, Vector3.one, tint:Lerp(DARK_WOOD, 0.4), wood, true)
			end
			post(from, index * 1.7)
			-- The next stretch brings its own first post.
			if index % 6 == 3 or index % 6 == 0 then
				post(to, index * 2.3)
			end
			local size = (to - from).Magnitude
			local line = CFrame.lookAt((from + to) / 2, to)
			for k, y in { 1.4, 2.9 } do
				local flip = CFrame.Angles(0, if (index + k) % 2 == 0 then math.pi else 0, 0)
				local rail = line * CFrame.new(0, y, 0) * flip
				NatureKit.place(m.folder, "FenceRail", rail, Vector3.new(1, 1, size / 10), tint, wood, true)
			end
			NatureKit.solid(m.folder, Vector3.new(0.6, 4.4, size), line * CFrame.new(0, 1.7, 0))
			return
		end
		m.box(
			"FencePost",
			Vector3.new(0.7, 4.4, 0.7),
			CFrame.new(from + Vector3.yAxis * 1.6),
			DARK_WOOD,
			Enum.Material.Wood
		)
		m.box(
			"FencePost",
			Vector3.new(0.7, 4.4, 0.7),
			CFrame.new(to + Vector3.yAxis * 1.6),
			DARK_WOOD,
			Enum.Material.Wood
		)
		for _, y in { 1.5, 3 } do
			local lift = Vector3.yAxis * y
			m.box(
				"FenceRail",
				Vector3.new(0.3, 0.6, (to - from).Magnitude),
				CFrame.lookAt((from + to) / 2 + lift, to + lift),
				WOOD,
				Enum.Material.Wood
			)
		end
	end)
end

-- One signpost: a pole with a board per place, each pointing the right way.
local function buildSign(folder: Instance, spot: EarthShape.Spot, places: { { Name: string, Spot: EarthShape.Spot } })
	local ground = WorldParts.groundAt(spot.x, spot.z)
	local m = maker(folder, "Signpost", CFrame.new(ground))
	local height = 5 + #places * 2
	m.box(
		"SignPole",
		Vector3.new(0.9, height + 1, 0.9),
		CFrame.new(0, height / 2 - 0.5, 0),
		DARK_WOOD,
		Enum.Material.Wood
	)
	for i, place in places do
		local y = height - i * 2 + 0.6
		local target = Vector3.new(place.Spot.x, ground.Y, place.Spot.z)
		-- The board sticks out from the pole towards the place.
		local aim = CFrame.lookAt(Vector3.zero, target - ground) * CFrame.Angles(0, math.rad(90), 0)
		local board =
			m.box("SignBoard", Vector3.new(9, 1.7, 0.4), CFrame.new(0, y, 0) * aim * CFrame.new(4, 0, 0), WOOD)
		m.wedge(
			"SignTip",
			Vector3.new(0.4, 0.85, 1.2),
			CFrame.new(0, y, 0) * aim * CFrame.new(9.1, 0.425, 0) * CFrame.Angles(0, math.rad(-90), 0),
			WOOD
		)
		m.wedge(
			"SignTip",
			Vector3.new(0.4, 0.85, 1.2),
			CFrame.new(0, y, 0) * aim * CFrame.new(9.1, -0.425, 0) * CFrame.Angles(0, math.rad(-90), math.rad(180)),
			WOOD
		)
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			local gui = WorldParts.surfaceScreen(board, "Text", face)
			gui.LightInfluence = 0.6
			gui.MaxDistance = 110
			WorldParts.screenText(
				gui,
				"Label",
				place.Name,
				UDim2.fromScale(0.05, 0.12),
				UDim2.fromScale(0.9, 0.76),
				Color3.fromRGB(255, 240, 212),
				Enum.Font.FredokaOne
			)
		end
	end
end

local function buildSigns(folder: Instance)
	local sites = EarthShape.Sites
	local village = { Name = "Village", Spot = { x = 0, z = 0 } }
	local tower = { Name = "Lookout Tower", Spot = sites.Tower.Spot }
	local cabin = { Name = "Forest Cabin", Spot = sites.Cabin.Spot }
	local waterfall = { Name = "Waterfall", Spot = EarthShape.Waterfall }
	local dock = { Name = "Mirror Lake", Spot = sites.Dock.Spot }
	local mine = { Name = "Old Mine", Spot = sites.Mine.Spot }
	local farm = { Name = "Sunny Farm", Spot = sites.Farm.Spot }
	local windmill = { Name = "Windmill", Spot = sites.Windmill.Spot }
	local observatory = { Name = "Observatory", Spot = sites.Observatory.Spot }
	local crater = { Name = "Giant Crater", Spot = EarthShape.Crater.Spot }
	local edge = Config.Map.HubRadius + 6
	local ring = Config.Map.BeaconRingRadius - 26
	-- Where each trail leaves the hub, a little to the side of it.
	for _, sign in
		{
			{ 30, edge, { tower, cabin } },
			{ 90, edge, { observatory } },
			{ 150, edge, { dock, waterfall } },
			{ 210, edge, { mine } },
			{ 270, edge, { crater } },
			{ 330, edge, { farm, windmill } },
			-- By the beacons, where the ring trail crosses.
			{ 45, ring, { tower, cabin, village } },
			{ 135, ring, { dock, waterfall, village } },
			{ 225, ring, { mine, crater, village } },
			{ 315, ring, { farm, windmill, village } },
		} :: { { any } }
	do
		local spot = EarthShape.atStuds(sign[1], sign[2])
		-- Step sideways until it is off the trail.
		local across = EarthShape.atStuds(sign[1] + 90, 1)
		for step = 8, 24, 2 do
			local x, z = spot.x + across.x * step, spot.z + across.z * step
			if EarthShape.trailDistanceAt(x, z) > 7 then
				spot = { x = x, z = z }
				break
			end
		end
		buildSign(folder, spot, sign[3])
	end
end

-- Invisible markers that tell clients where the water is.
local function markWater(folder: Instance)
	local function marker(tag: string, x: number, z: number, radius: number)
		local p = WorldParts.part({
			Name = tag,
			Size = Vector3.one,
			CFrame = CFrame.new(x, EarthShape.WATER_LEVEL, z),
			Color = Color3.new(1, 1, 1),
			Transparency = 1,
			CanCollide = false,
			Parent = folder,
		})
		p.CanQuery = false
		p.CanTouch = false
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
end

function EarthLandmarks.build(folder: Folder)
	markWater(folder)
	buildTower(folder)
	buildCabin(folder)
	buildDock(folder)
	buildWaterfall(folder)
	buildMine(folder)
	buildWindmill(folder)
	buildFarm(folder)
	buildObservatory(folder)
	buildOldCrater(folder)
	buildBridges(folder)
	buildLanterns(folder)
	buildFences(folder)
	buildSigns(folder)
end

return EarthLandmarks
