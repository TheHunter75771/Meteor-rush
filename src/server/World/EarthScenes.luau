--!strict
--[[
	EarthScenes: little places to stumble on between the landmarks: campsites,
	picnics, broken wagons, standing stones, ruins, beehives, wood piles, cairns
	and giant bones in the canyon. They stand a short way off the trails.
	How many of each is in Config.Earth.Scenes.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local NaturePieces = require(ReplicatedStorage.Shared.NaturePieces)
local EarthDecor = require(script.Parent.EarthDecor)
local NatureKit = require(script.Parent.NatureKit)
local WorldParts = require(script.Parent.WorldParts)

local EarthScenes = {}

local detail = WorldParts.detail
local M = Enum.Material
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- stands a cylinder on its end
local SOLID: WorldParts.DetailOptions = { Solid = true }
local ROUND: WorldParts.DetailOptions = { Shape = Enum.PartType.Cylinder }
local ROUND_SOLID: WorldParts.DetailOptions = { Shape = Enum.PartType.Cylinder, Solid = true }
local BALL: WorldParts.DetailOptions = { Shape = Enum.PartType.Ball }

local WOOD = Color3.fromRGB(126, 92, 62)
local DARK_WOOD = Color3.fromRGB(86, 62, 44)
local STONE = Color3.fromRGB(150, 146, 138)
local MOSS = Color3.fromRGB(92, 130, 66)
local EMBER = Color3.fromRGB(255, 140, 50)

local function rad(degrees: number): number
	return math.rad(degrees)
end

-- A ring of stones with crossed logs and a small fire.
local function campfire(m: Instance, at: CFrame)
	for k = 1, 8 do
		local turn = at * CFrame.Angles(0, k / 8 * math.pi * 2, 0)
		detail(m, "FireStone", Vector3.new(1, 0.8, 0.8), turn * CFrame.new(0, 0.2, -1.7), STONE, M.Slate)
	end
	for k = 1, 3 do
		local log = at * CFrame.Angles(0, k * 2.1, 0) * CFrame.new(0, 0.5, 0) * CFrame.Angles(0, 0, rad(18))
		detail(m, "FireLog", Vector3.new(2.6, 0.45, 0.45), log, DARK_WOOD, M.Wood, ROUND)
	end
	local ember =
		detail(m, "Embers", Vector3.new(0.3, 1.8, 1.8), at * CFrame.new(0, 0.2, 0) * UPRIGHT, EMBER, M.Neon, ROUND)
	local fire = Instance.new("Fire")
	fire.Size = 3.5
	fire.Heat = 6
	fire.Parent = ember
	WorldParts.light(ember, EMBER, 22, 1.4)
end

local function camp(m: Instance, at: CFrame, random: Random)
	local cloths = { Color3.fromRGB(196, 92, 60), Color3.fromRGB(70, 122, 150), Color3.fromRGB(206, 164, 84) }
	local cloth = cloths[random:NextInteger(1, #cloths)]
	-- A ridge tent: two sloping sides over a pole.
	local tent = at * CFrame.new(0, 0, 6)
	for _, side in { -1, 1 } do
		detail(
			m,
			"TentSide",
			Vector3.new(0.25, 6.6, 8),
			tent * CFrame.new(side * 1.9, 2.5, 0) * CFrame.Angles(0, 0, rad(side * 36)),
			cloth,
			M.Fabric,
			SOLID
		)
		detail(m, "TentPole", Vector3.new(0.3, 5.6, 0.3), tent * CFrame.new(0, 2.6, side * 4.1), WOOD, M.Wood)
	end
	detail(m, "Bedroll", Vector3.new(2, 0.5, 5.5), tent * CFrame.new(0, 0.3, 0), Color3.fromRGB(94, 110, 84), M.Fabric)
	campfire(m, at * CFrame.new(0, 0, -2.5))
	for _, side in { -1, 1 } do
		detail(
			m,
			"LogSeat",
			Vector3.new(4.6, 1.3, 1.3),
			at * CFrame.new(side * 5, 0.5, -3) * CFrame.Angles(0, rad(90 + side * 14), 0),
			DARK_WOOD,
			M.Wood,
			ROUND_SOLID
		)
	end
	detail(
		m,
		"Crate",
		Vector3.new(1.9, 1.9, 1.9),
		at * CFrame.new(5, 0.9, 5) * CFrame.Angles(0, 0.4, 0),
		WOOD,
		M.WoodPlanks,
		SOLID
	)
	detail(m, "Backpack", Vector3.new(1.4, 1.7, 0.9), at * CFrame.new(-4.4, 0.8, 4), cloth, M.Fabric)
end

local function picnic(m: Instance, at: CFrame, random: Random)
	detail(m, "TableTop", Vector3.new(7, 0.4, 3.2), at * CFrame.new(0, 2.8, 0), WOOD, M.WoodPlanks, SOLID)
	for _, side in { -1, 1 } do
		detail(m, "Bench", Vector3.new(7, 0.35, 1.2), at * CFrame.new(0, 1.6, side * 2.9), WOOD, M.WoodPlanks, SOLID)
		local leg = at * CFrame.new(side * 2.5, 1.3, 0)
		detail(m, "TableBeam", Vector3.new(0.4, 0.4, 6.4), leg * CFrame.new(0, 0, 0), DARK_WOOD, M.Wood)
		for _, tilt in { -1, 1 } do
			detail(
				m,
				"TableLeg",
				Vector3.new(0.4, 3.2, 0.4),
				leg * CFrame.new(0, 0, tilt * 1.3) * CFrame.Angles(rad(tilt * -28), 0, 0),
				DARK_WOOD,
				M.Wood
			)
		end
	end
	detail(m, "Cloth", Vector3.new(3.4, 0.08, 3.3), at * CFrame.new(0, 3.05, 0), Color3.fromRGB(214, 84, 76), M.Fabric)
	detail(
		m,
		"Basket",
		Vector3.new(1.5, 1, 1),
		at * CFrame.new(-0.5, 3.5, 0.3),
		Color3.fromRGB(176, 130, 78),
		M.WoodPlanks
	)
	detail(
		m,
		"Pie",
		Vector3.new(0.35, 1.2, 1.2),
		at * CFrame.new(1, 3.25, -0.4) * UPRIGHT,
		Color3.fromRGB(214, 160, 86),
		M.Sand,
		ROUND
	)
	for k = 1, 3 do
		local x = 1.9 + random:NextNumber(0, 0.9)
		detail(
			m,
			"Apple",
			Vector3.one * 0.45,
			at * CFrame.new(x, 3.25, k * 0.55 - 1),
			Color3.fromRGB(206, 52, 46),
			M.SmoothPlastic,
			BALL
		)
	end
end

local function wagon(m: Instance, at: CFrame, random: Random)
	-- One wheel is off, so the whole wagon leans on that corner.
	local bed = at * CFrame.new(0, 1.9, 0) * CFrame.Angles(rad(5), 0, rad(-9))
	detail(m, "WagonBed", Vector3.new(5, 0.5, 9), bed, WOOD, M.WoodPlanks, SOLID)
	for _, side in { -1, 1 } do
		detail(
			m,
			"WagonSide",
			Vector3.new(0.35, 1.7, 9),
			bed * CFrame.new(side * 2.5, 0.9, 0),
			DARK_WOOD,
			M.WoodPlanks,
			SOLID
		)
	end
	detail(m, "WagonEnd", Vector3.new(5, 1.7, 0.35), bed * CFrame.new(0, 0.9, 4.4), DARK_WOOD, M.WoodPlanks, SOLID)
	detail(
		m,
		"WagonPole",
		Vector3.new(0.4, 0.4, 6),
		bed * CFrame.new(0, -0.6, -7) * CFrame.Angles(rad(-12), 0, 0),
		DARK_WOOD,
		M.Wood
	)
	local function wheel(cframe: CFrame)
		detail(m, "Wheel", Vector3.new(0.4, 3.6, 3.6), cframe, DARK_WOOD, M.Wood, ROUND)
		detail(m, "WheelRim", Vector3.new(0.5, 2.7, 2.7), cframe, WOOD, M.WoodPlanks, ROUND)
		detail(m, "WheelHub", Vector3.new(0.7, 0.8, 0.8), cframe, Color3.fromRGB(80, 80, 86), M.Metal, ROUND)
	end
	wheel(bed * CFrame.new(-3, -0.4, 3))
	wheel(bed * CFrame.new(-3, -0.4, -3))
	wheel(bed * CFrame.new(3, -0.1, -3))
	wheel(at * CFrame.new(6.5, 0.4, 4) * CFrame.Angles(0, 0.5, rad(84))) -- the lost one
	-- Its load of meteor ore, partly spilled.
	for k = 1, 5 do
		local size = random:NextNumber(1, 1.9)
		detail(
			m,
			"SpilledOre",
			Vector3.new(size, size * 0.8, size),
			bed * CFrame.new(random:NextNumber(-1.5, 1.5), 0.8, k * 1.4 - 4) * CFrame.Angles(k, k * 2, 0),
			Color3.fromRGB(92, 80, 100),
			M.Slate
		)
	end
	EarthDecor.crystals(m, random, (at * CFrame.new(5, 0, -3)).Position, 0.45, false)
end

local function standingStones(m: Instance, at: CFrame, random: Random)
	local count = 7
	for k = 1, count do
		local turn = at * CFrame.Angles(0, k / count * math.pi * 2, 0) * CFrame.new(0, 0, -9)
		local height = random:NextNumber(5, 9)
		local stone = detail(
			m,
			"StandingStone",
			Vector3.new(2.6, height, 1.5),
			turn
				* CFrame.new(0, height / 2 - 0.8, 0)
				* CFrame.Angles(random:NextNumber(-0.1, 0.1), 0, random:NextNumber(-0.08, 0.08)),
			STONE:Lerp(Color3.new(0, 0, 0), random:NextNumber(0, 0.18)),
			M.Slate,
			SOLID
		)
		-- A rune on the inner face that glows at night.
		local rune = detail(
			m,
			"Rune",
			Vector3.new(0.9, 1.4, 0.1),
			stone.CFrame * CFrame.new(0, height * 0.12, 0.78),
			Color3.fromRGB(120, 225, 255),
			M.Glass
		)
		CollectionService:AddTag(rune, "NightLamp")
		detail(
			m,
			"StoneMoss",
			Vector3.new(2.7, 0.5, 1.6),
			stone.CFrame * CFrame.new(0, height / 2 - 0.1, 0),
			MOSS,
			M.Grass
		)
	end
	detail(m, "Altar", Vector3.new(1.4, 6, 6), at * CFrame.new(0, 0.3, 0) * UPRIGHT, STONE, M.Slate, ROUND_SOLID)
	local heart = detail(
		m,
		"AltarGlow",
		Vector3.new(0.12, 3.6, 3.6),
		at * CFrame.new(0, 1.05, 0) * UPRIGHT,
		Color3.fromRGB(120, 225, 255),
		M.Glass,
		ROUND
	)
	WorldParts.light(heart, Color3.fromRGB(120, 225, 255), 20, 1.2)
	CollectionService:AddTag(heart, "NightLamp")
end

local function ruins(m: Instance, at: CFrame, random: Random)
	detail(m, "RuinFloor", Vector3.new(16, 0.6, 14), at, STONE, M.Cobblestone, SOLID)
	for _, x in { -7, 7 } do
		for z = -1, 1 do
			-- Broken pillars, each snapped at a different height.
			local height = random:NextNumber(2.5, 10)
			local base = at * CFrame.new(x, 0, z * 5.6)
			detail(m, "PillarBase", Vector3.new(2.6, 1, 2.6), base * CFrame.new(0, 0.7, 0), STONE, M.Limestone, SOLID)
			detail(
				m,
				"Pillar",
				Vector3.new(height, 1.8, 1.8),
				base * CFrame.new(0, height / 2 + 1, 0) * UPRIGHT,
				Color3.fromRGB(196, 188, 170),
				M.Limestone,
				ROUND_SOLID
			)
			if height > 7 then
				detail(
					m,
					"PillarTop",
					Vector3.new(2.5, 0.8, 2.5),
					base * CFrame.new(0, height + 1.3, 0),
					STONE,
					M.Limestone
				)
			else
				detail(
					m,
					"Ivy",
					Vector3.new(0.5, height * 0.8, 1),
					base * CFrame.new(0.8, height * 0.45, 0),
					MOSS,
					M.LeafyGrass
				)
			end
		end
	end
	detail(
		m,
		"FallenPillar",
		Vector3.new(8, 1.8, 1.8),
		at * CFrame.new(1, 1.1, 1) * CFrame.Angles(0, 0.7, 0),
		Color3.fromRGB(196, 188, 170),
		M.Limestone,
		ROUND_SOLID
	)
	for _ = 1, 7 do
		local size = random:NextNumber(0.8, 2)
		detail(
			m,
			"Rubble",
			Vector3.new(size, size * 0.7, size),
			at * CFrame.new(random:NextNumber(-9, 9), 0.4, random:NextNumber(-8, 8)) * CFrame.Angles(0, size * 7, 0.2),
			STONE,
			M.Limestone
		)
	end
end

local function beehives(m: Instance, at: CFrame)
	for k = -1, 1 do
		local hive = at * CFrame.new(k * 4, 0, math.abs(k) * 1.2) * CFrame.Angles(0, k * -0.25, 0)
		detail(m, "HiveStand", Vector3.new(2.6, 0.3, 2.6), hive * CFrame.new(0, 1, 0), DARK_WOOD, M.WoodPlanks, SOLID)
		for _, x in { -1, 1 } do
			detail(m, "HiveLeg", Vector3.new(0.3, 1.4, 2.2), hive * CFrame.new(x, 0.4, 0), DARK_WOOD, M.Wood)
		end
		for layer = 0, 2 do
			detail(
				m,
				"Hive",
				Vector3.new(2.2, 1.05, 2.2),
				hive * CFrame.new(0, 1.7 + layer * 1.1, 0),
				if layer % 2 == 0 then Color3.fromRGB(240, 226, 180) else Color3.fromRGB(230, 190, 96),
				M.WoodPlanks,
				SOLID
			)
		end
		local lid = detail(
			m,
			"HiveLid",
			Vector3.new(2.6, 0.35, 2.6),
			hive * CFrame.new(0, 4.6, 0),
			Color3.fromRGB(120, 130, 140),
			M.Metal
		)
		detail(
			m,
			"HiveDoor",
			Vector3.new(1, 0.25, 0.1),
			hive * CFrame.new(0, 1.4, -1.12),
			Color3.fromRGB(40, 30, 24),
			M.SmoothPlastic
		)
		-- Bees: tiny gold specks wandering around the hive.
		local bees = Instance.new("ParticleEmitter")
		bees.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		bees.Color = ColorSequence.new(Color3.fromRGB(250, 196, 50))
		bees.Size = NumberSequence.new(0.22)
		bees.Lifetime = NumberRange.new(2, 4)
		bees.Rate = 4
		bees.Speed = NumberRange.new(1, 3)
		bees.SpreadAngle = Vector2.new(180, 180)
		bees.Parent = lid
	end
end

local function woodPile(m: Instance, at: CFrame, random: Random)
	for row = 0, 2 do
		for k = 0, 4 - row do
			local x = (k - (4 - row) / 2) * 1.35
			local log = at * CFrame.new(x, 0.7 + row * 1.15, 0) * CFrame.Angles(0, rad(90), 0)
			detail(
				m,
				"CutLog",
				Vector3.new(6 + random:NextNumber(-0.4, 0.4), 1.3, 1.3),
				log,
				DARK_WOOD,
				M.Wood,
				ROUND_SOLID
			)
			detail(m, "CutEnd", Vector3.new(6.5, 1.05, 1.05), log, Color3.fromRGB(206, 170, 118), M.Wood, ROUND)
		end
	end
	local stump = at * CFrame.new(6, 0.8, -1)
	detail(m, "Stump", Vector3.new(1.8, 2.4, 2.4), stump * UPRIGHT, DARK_WOOD, M.Wood, ROUND_SOLID)
	detail(
		m,
		"AxeHandle",
		Vector3.new(0.25, 2.8, 0.25),
		stump * CFrame.new(0.6, 1.8, 0) * CFrame.Angles(0, 0, rad(-28)),
		WOOD,
		M.Wood
	)
	detail(
		m,
		"AxeHead",
		Vector3.new(1, 0.7, 0.25),
		stump * CFrame.new(0.1, 1, 0) * CFrame.Angles(0, 0, rad(-28)),
		Color3.fromRGB(168, 172, 180),
		M.Metal
	)
end

local function cairn(m: Instance, at: CFrame, random: Random)
	if NatureKit.has("Rock2") then
		local up = -0.5
		for k = 1, 6 do
			local width = 3.8 - k * 0.5
			local info = NaturePieces.Rock2
			local thick = width * random:NextNumber(0.34, 0.44)
			local scale = Vector3.new(width / info.Size.X, thick / info.Size.Y, width * 0.85 / info.Size.Z)
			local turn = CFrame.new(random:NextNumber(-0.12, 0.12), up, 0) * CFrame.Angles(0, k * 1.3, 0)
			local color = STONE:Lerp(Color3.new(0, 0, 0), random:NextNumber(0, 0.25))
			NatureKit.place(m, "Rock2", at * turn, scale, color, M.Slate, true)
			up += thick * 0.72
		end
		NatureKit.solid(m, Vector3.new(2.6, up, 2.6), at * CFrame.new(0, up / 2, 0))
		return
	end
	local y = -0.3
	for k = 1, 6 do
		local width = 3.4 - k * 0.45
		local height = random:NextNumber(0.6, 1.1)
		detail(
			m,
			"CairnStone",
			Vector3.new(width, height, width * 0.85),
			at * CFrame.new(random:NextNumber(-0.15, 0.15), y + height / 2, 0) * CFrame.Angles(0, k * 1.3, 0),
			STONE:Lerp(Color3.new(0, 0, 0), random:NextNumber(0, 0.2)),
			M.Slate,
			SOLID
		)
		y += height
	end
end

-- The ribs and skull of something huge, half buried in the sand.
local function bones(m: Instance, at: CFrame)
	local bone = Color3.fromRGB(232, 222, 200)
	for k = 0, 5 do
		local size = 5.5 - math.abs(k - 2) * 0.7
		for _, side in { -1, 1 } do
			-- Each rib bends inwards in three pieces.
			for piece = 0, 2 do
				local a = rad(12 + piece * 34)
				local x = side * math.cos(a) * size * 0.75
				detail(
					m,
					"Rib",
					Vector3.new(0.55, size * 0.52, 0.65),
					at * CFrame.new(x, math.sin(a) * size, k * 3 - 6) * CFrame.Angles(0, 0, side * a),
					bone,
					M.Limestone,
					SOLID
				)
			end
		end
		detail(
			m,
			"Spine",
			Vector3.new(1.2, 1, 2.2),
			at * CFrame.new(0, size * 1.08, k * 3 - 6),
			bone,
			M.Limestone,
			SOLID
		)
	end
	local skull = at * CFrame.new(0, 1.5, -12) * CFrame.Angles(rad(12), 0.2, 0)
	detail(m, "Skull", Vector3.new(4.4, 3.6, 4.6), skull, bone, M.Limestone, SOLID)
	detail(m, "Snout", Vector3.new(3, 2, 3.6), skull * CFrame.new(0, -0.7, -3.6), bone, M.Limestone, SOLID)
	for _, side in { -1, 1 } do
		detail(
			m,
			"EyeSocket",
			Vector3.one * 1.3,
			skull * CFrame.new(side * 1.7, 0.4, -1.7),
			Color3.fromRGB(58, 46, 40),
			M.Slate,
			BALL
		)
		detail(
			m,
			"Horn",
			Vector3.new(4, 0.8, 0.8),
			skull * CFrame.new(side * 3.4, 1.9, 0.6) * CFrame.Angles(0, 0, rad(side * 32)),
			bone,
			M.Limestone,
			ROUND
		)
	end
end

type Scene = {
	Name: string,
	Regions: { string },
	Room: number, -- flat ground needed around it
	Build: (m: Instance, at: CFrame, random: Random) -> (),
}

local SCENES: { Scene } = {
	{ Name = "Ruins", Regions = { "Lake", "Forest", "Meadow" }, Room = 13, Build = ruins },
	{ Name = "StandingStones", Regions = { "Forest", "Lake" }, Room = 13, Build = standingStones },
	{ Name = "Bones", Regions = { "Canyon" }, Room = 13, Build = bones },
	{ Name = "Camp", Regions = { "Forest", "Canyon", "Meadow", "Lake" }, Room = 11, Build = camp },
	{ Name = "Wagon", Regions = { "Canyon", "Meadow", "Forest", "Lake" }, Room = 9, Build = wagon },
	{ Name = "Picnic", Regions = { "Meadow", "Lake" }, Room = 7, Build = picnic },
	{ Name = "Beehives", Regions = { "Meadow", "Lake" }, Room = 7, Build = beehives },
	{ Name = "WoodPile", Regions = { "Forest" }, Room = 8, Build = woodPile },
	{ Name = "Cairn", Regions = { "Canyon", "Forest", "Lake", "Meadow" }, Room = 4, Build = cairn },
}

-- Builds every scene. Runs before the trees, which then keep clear of them.
function EarthScenes.build(folder: Folder)
	local random = Random.new(Config.Decor.Seed + 7)
	for _, scene in SCENES do
		for i = 1, Config.Earth.Scenes[scene.Name] or 0 do
			local region = scene.Regions[(i - 1) % #scene.Regions + 1]
			local ground = EarthDecor.reserveScene(random, region, scene.Room)
			if ground then
				local m = Instance.new("Model")
				m.Name = scene.Name
				scene.Build(m, CFrame.new(ground) * CFrame.Angles(0, random:NextNumber(0, 6.28), 0), random)
				m.Parent = folder
			end
		end
	end
end

return EarthScenes
