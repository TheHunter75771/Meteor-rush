--!strict
--[[
	PlanetBuilder: fills the first planet with things to see and use.

	- The landing site: a platform with the lander that flies home, a board that
	  explains the ores, crates and lamps.
	- Cargo pads that send ore to your refinery on Earth.
	- Crystals, stone needles, arches, boulders, glowing plants, gas vents and
	  rocks that float.

	The ground is made by PlanetTerrain. How much of everything: Config.Planet.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local PlanetKit = require(script.Parent.PlanetKit)
local PlanetShape = require(script.Parent.PlanetShape)
local WorldParts = require(script.Parent.WorldParts)

local PlanetBuilder = {}

local settings = Config.Planet
local M = Enum.Material
local place, solid = PlanetKit.place, PlanetKit.solid
local detail, light = WorldParts.detail, WorldParts.light
local ONE = Vector3.one
local UP = Vector3.yAxis
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90))
local BLACK = Color3.new()

local CYAN = Color3.fromRGB(84, 236, 240)
local CRYSTALS = { CYAN, Color3.fromRGB(96, 200, 255), Color3.fromRGB(150, 130, 255), Color3.fromRGB(255, 130, 220) }
local STONE = Color3.fromRGB(104, 76, 138)
local METAL = Color3.fromRGB(196, 200, 214)
local DARK = Color3.fromRGB(58, 56, 76)
local ORANGE = Color3.fromRGB(255, 150, 54)

-- The ground at a spot measured from the middle of the planet.
local function ground(x: number, z: number): (Vector3, Vector3)
	return WorldParts.groundAt(settings.Center.X + x, settings.Center.Z + z)
end

local function newFolder(parent: Instance, name: string): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

-- Picks spots for one kind of thing, away from flat places and from each other.
local taken: { Vector3 } = {} -- X, Z, and the room it needs as Y
local function scatter(
	random: Random,
	count: number,
	room: number,
	flattest: number, -- how level the ground must be, 0 to 1
	build: (at: Vector3, normal: Vector3, index: number) -> ()
)
	for i = 1, math.floor(count * settings.Density + 0.5) do
		for _ = 1, 12 do
			local angle = random:NextNumber(0, math.pi * 2)
			local away = math.sqrt(random:NextNumber()) * (settings.Radius - room)
			local x, z = math.cos(angle) * away, math.sin(angle) * away
			local free = PlanetShape.flatDistance(x, z) > room + 8
			if free then
				for _, other in taken do
					if (other.X - x) ^ 2 + (other.Z - z) ^ 2 < (other.Y + room) ^ 2 then
						free = false
						break
					end
				end
			end
			if free then
				local at, normal = ground(x, z)
				if normal.Y >= flattest then
					table.insert(taken, Vector3.new(x, room, z))
					build(at, normal, i)
					break
				end
			end
		end
	end
end

local function turned(random: Random, at: Vector3, tilt: number): CFrame
	return CFrame.new(at)
		* CFrame.Angles(
			random:NextNumber(-tilt, tilt),
			random:NextNumber(0, math.pi * 2),
			random:NextNumber(-tilt, tilt)
		)
end

local function shade(random: Random, color: Color3, amount: number): Color3
	return color:Lerp(BLACK, random:NextNumber(0, amount))
end

-- Wild things ------------------------------------------------------------------------

local function buildCrystals(folder: Instance, random: Random)
	scatter(random, settings.Crystals, 7, 0.75, function(at, _, i)
		local kind = if i % 6 == 0 then 3 elseif i % 2 == 0 then 1 else 2
		local scale = random:NextNumber(0.7, 1.35)
		local cframe = turned(random, at, 0.1)
		local color = CRYSTALS[if random:NextNumber() < 0.6 then 1 else random:NextInteger(2, #CRYSTALS)]
		local glow = place(folder, `Crystals{kind}`, cframe, ONE * scale, color, M.Neon)
		place(folder, `Crystals{kind}Base`, cframe, ONE * scale, shade(random, STONE, 0.3), M.Slate)
		if glow then
			glow.CastShadow = false
			if i % 3 == 0 then
				light(glow, color, 26 * scale, 1.6)
			end
		end
		local wide = (if kind == 3 then 7 elseif kind == 1 then 5 else 3.6) * scale
		solid(folder, Vector3.new(wide, wide * 1.6, wide), cframe * CFrame.new(0, wide * 0.7, 0), true)
	end)
end

local function buildSpires(folder: Instance, random: Random)
	local wide = { 6.5, 5.2, 8 }
	local tall = { 32, 24, 42 }
	scatter(random, settings.Spires, 13, 0.7, function(at)
		local kind = random:NextInteger(1, 3)
		local scale = random:NextNumber(0.7, 1.3)
		local cframe = turned(random, at, 0.05)
		place(folder, `Spire{kind}`, cframe, ONE * scale, shade(random, STONE, 0.25), M.Slate)
		-- Two cylinders, thinner on top, follow its shape closely enough.
		local w, h = wide[kind] * scale, tall[kind] * scale
		solid(folder, Vector3.new(w * 1.7, h * 0.4, w * 1.7), cframe * CFrame.new(0, h * 0.2, 0), true)
		solid(folder, Vector3.new(w, h * 0.6, w), cframe * CFrame.new(0, h * 0.7, 0), true)
	end)
end

local function buildArches(folder: Instance, random: Random)
	scatter(random, settings.Arches, 34, 0.8, function(at, _, i)
		local kind = 1 + i % 2
		local span, rise, thick =
			if kind == 1 then 46 else 34, if kind == 1 then 30 else 20, if kind == 1 then 6 else 4.6
		local cframe = CFrame.new(at - UP * 3) * CFrame.Angles(0, random:NextNumber(0, math.pi * 2), 0)
		place(folder, `Arch{kind}`, cframe, ONE, shade(random, STONE, 0.2), M.Slate)
		-- Solid blocks along the curve, so you can climb over it and walk under it.
		local steps = 14
		for k = 1, steps do
			local a, b = math.pi * (k - 1) / steps, math.pi * k / steps
			local from = Vector3.new(math.cos(a) * span / 2, math.sin(a) * rise - 1, 0)
			local to = Vector3.new(math.cos(b) * span / 2, math.sin(b) * rise - 1, 0)
			local across = thick * (1 + 0.9 * math.abs(math.cos((a + b) / 2)) ^ 1.5) * 0.95
			local middle = cframe
				* CFrame.new((from + to) / 2)
				* CFrame.Angles(0, 0, math.atan2(to.Y - from.Y, to.X - from.X))
			solid(folder, Vector3.new((to - from).Magnitude + 1, across, across), middle)
		end
	end)
end

local function buildBoulders(folder: Instance, random: Random)
	scatter(random, settings.Boulders, 6, 0.6, function(at)
		local kind = random:NextInteger(1, 3)
		local scale = random:NextNumber(0.4, 1.5)
		local rock =
			place(folder, `Boulder{kind}`, turned(random, at, 0.2), ONE * scale, shade(random, STONE, 0.35), M.Slate)
		if rock then
			rock.CanCollide = true
			rock.CanQuery = true
		end
	end)
end

local function buildPlants(folder: Instance, random: Random)
	scatter(random, settings.Plants, 2.5, 0.75, function(at)
		local bulbs = random:NextNumber() < 0.55
		local piece = `{if bulbs then "Bulbs" else "Coral"}{random:NextInteger(1, 2)}`
		local scale = random:NextNumber(0.8, 1.9)
		local cframe = turned(random, at, 0.08)
		local stalk = if bulbs then Color3.fromRGB(58, 96, 116) else Color3.fromRGB(126, 62, 128)
		local glow = if bulbs then CYAN else Color3.fromRGB(255, 142, 214)
		place(folder, piece .. "Stalk", cframe, ONE * scale, shade(random, stalk, 0.25), M.Grass)
		local pods = place(folder, piece .. "Glow", cframe, ONE * scale, glow, M.Neon)
		if pods then
			pods.CastShadow = false
		end
	end)
	-- Tendrils grow in patches, also between other things.
	for _ = 1, math.floor(settings.Tufts * settings.Density) do
		local angle, away = random:NextNumber(0, math.pi * 2), math.sqrt(random:NextNumber()) * settings.Radius
		local x, z = math.cos(angle) * away, math.sin(angle) * away
		if PlanetShape.flatDistance(x, z) > 3 then
			local at, normal = ground(x, z)
			if normal.Y > 0.8 then
				local color = Color3.fromRGB(96, 70, 160):Lerp(Color3.fromRGB(70, 170, 178), random:NextNumber())
				place(
					folder,
					`Tufts{random:NextInteger(1, 2)}`,
					turned(random, at, 0.1),
					ONE * random:NextNumber(0.9, 1.8),
					color,
					M.Grass
				)
			end
		end
	end
end

local function buildVents(folder: Instance, random: Random)
	scatter(random, settings.Vents, 8, 0.85, function(at)
		local scale = random:NextNumber(0.9, 1.5)
		local cframe = turned(random, at, 0.05)
		place(folder, "Vent", cframe, ONE * scale, Color3.fromRGB(84, 62, 104), M.Slate)
		solid(folder, Vector3.new(5, 2.4, 5) * scale, cframe * CFrame.new(0, 1.2 * scale, 0), true)
		local mouth = detail(
			folder,
			"VentMouth",
			Vector3.new(0.3, 1.5, 1.5) * scale,
			cframe * CFrame.new(0, 2.1 * scale, 0) * UPRIGHT,
			CYAN,
			M.Neon,
			{
				Shape = Enum.PartType.Cylinder,
			}
		)
		light(mouth, CYAN, 16, 1.2)
		local source = Instance.new("Attachment")
		source.CFrame = UPRIGHT:Inverse()
		source.Parent = mouth
		local gas = Instance.new("ParticleEmitter")
		gas.Name = "Gas"
		gas.Texture = "rbxasset://textures/particles/smoke_main.dds"
		gas.Color = ColorSequence.new(Color3.fromRGB(150, 240, 240), Color3.fromRGB(150, 110, 210))
		gas.LightEmission = 0.5
		gas.Size = NumberSequence.new(1.6 * scale, 8 * scale)
		gas.Transparency = NumberSequence.new(0.55, 1)
		gas.Lifetime = NumberRange.new(3, 5)
		gas.Rate = 5
		gas.Speed = NumberRange.new(7, 11)
		gas.SpreadAngle = Vector2.new(9, 9)
		gas.Parent = source
	end)
end

-- Rocks that hang in the air. Each player's device makes them bob (PlanetController).
local function buildFloating(folder: Instance, random: Random)
	for i = 1, math.floor(settings.FloatingRocks * settings.Density + 0.5) do
		local angle = i / settings.FloatingRocks * math.pi * 2 + random:NextNumber(-0.2, 0.2)
		local away = random:NextNumber(0.25, 0.85) * settings.Radius
		local x, z = math.cos(angle) * away, math.sin(angle) * away
		if PlanetShape.flatDistance(x, z) < 45 then
			continue
		end
		local under = ground(x, z)
		local model = Instance.new("Model")
		model.Name = "FloatingRock"
		local scale = random:NextNumber(0.8, 1.7)
		local cframe = CFrame.new(under + UP * random:NextNumber(26, 58))
			* CFrame.Angles(0, random:NextNumber(0, 6.28), 0)
		local rock =
			place(model, `FloatRock{random:NextInteger(1, 2)}`, cframe, ONE * scale, shade(random, STONE, 0.2), M.Slate)
		place(
			model,
			"Crystals2",
			cframe * CFrame.new(1.2 * scale, 0, 0.4),
			ONE * scale * 0.6,
			CRYSTALS[random:NextInteger(1, #CRYSTALS)],
			M.Neon
		)
		place(model, "Tufts1", cframe * CFrame.new(-2.4 * scale, 0.3, 1), ONE, Color3.fromRGB(70, 160, 170), M.Grass)
		model.PrimaryPart = rock
		model.Parent = folder
		CollectionService:AddTag(model, "PlanetFloat")
	end
end

-- The landing site ----------------------------------------------------------------------

local function lamp(folder: Instance, at: CFrame)
	detail(folder, "LampPost", Vector3.new(0.4, 5, 0.4), at * CFrame.new(0, 2.5, 0), DARK, M.Metal)
	detail(folder, "LampArm", Vector3.new(0.3, 0.3, 1.6), at * CFrame.new(0, 4.9, -0.6), DARK, M.Metal)
	local bulb = detail(
		folder,
		"LampLight",
		Vector3.new(0.7, 0.3, 0.9),
		at * CFrame.new(0, 4.65, -1),
		Color3.fromRGB(255, 214, 150),
		M.Neon
	)
	light(bulb, Color3.fromRGB(255, 206, 140), 22, 1.5)
	solid(folder, Vector3.new(0.6, 5, 0.6), at * CFrame.new(0, 2.5, 0))
end

local function crate(folder: Instance, at: CFrame, color: Color3)
	place(folder, "CrateBox", at, ONE, color, M.Metal)
	place(folder, "CrateFrame", at, ONE, DARK, M.Metal)
	solid(folder, Vector3.new(3.5, 3.45, 3.5), at * CFrame.new(0, 1.72, 0))
end

-- One side of the ore board: every ore of the planet, what it pays and which
-- pickaxe it needs.
local function oreList(folder: Instance, at: CFrame)
	local face = detail(
		folder,
		"OreBoard",
		Vector3.new(10.8, 6, 0.2),
		at * CFrame.new(0, 5.4, -0.3),
		Color3.fromRGB(26, 20, 48),
		M.SmoothPlastic
	)
	local screen = WorldParts.surfaceScreen(face, "Screen", Enum.NormalId.Front)
	local function line(name: string, text: string, y: number, height: number, color: Color3, bold: boolean)
		WorldParts.screenText(
			screen,
			name,
			text,
			UDim2.fromScale(0.05, y),
			UDim2.fromScale(0.9, height),
			color,
			if bold then Enum.Font.FredokaOne else Enum.Font.GothamBold
		)
	end
	line("Title", `WELCOME TO {settings.Name:upper()}`, 0.05, 0.19, CYAN, true)
	for i, ore in settings.Ores do
		local y = 0.29 + (i - 1) * 0.2
		local needs = `needs {Config.Pickaxes[ore.Pickaxe].DisplayName} or better`
		line(ore.Id, `{ore.DisplayName}  x{ore.Worth} Coins`, y, 0.11, ore.Color, true)
		line(ore.Id .. "Needs", needs, y + 0.105, 0.065, Color3.fromRGB(214, 208, 236), false)
	end
	line("Foot", "Cargo pads send ore to your refinery on Earth", 0.9, 0.065, Color3.fromRGB(255, 214, 120), false)
end

local function oreBoard(folder: Instance, at: CFrame)
	for side = -1, 1, 2 do
		local post = at * CFrame.new(side * 5.95, 4.5, 0)
		detail(folder, "BoardPost", Vector3.new(0.5, 9, 0.5), post, DARK, M.Metal, { Solid = true })
	end
	detail(
		folder,
		"BoardBack",
		Vector3.new(11.4, 6.6, 0.4),
		at * CFrame.new(0, 5.4, 0),
		DARK,
		M.Metal,
		{ Solid = true }
	)
	oreList(folder, at)
	oreList(folder, at * CFrame.Angles(0, math.pi, 0)) -- also for those walking back
end

local function buildLander(folder: Instance, at: CFrame): Part
	place(folder, "LanderHull", at, ONE, Color3.fromRGB(232, 232, 240), M.SmoothPlastic)
	place(folder, "LanderTrim", at, ONE, Color3.fromRGB(92, 88, 118), M.Metal)
	place(folder, "LanderLegs", at, ONE, ORANGE, M.Metal)
	place(folder, "LanderGlass", at, ONE, Color3.fromRGB(56, 90, 130), M.Glass)
	place(folder, "LanderGlow", at, ONE, Color3.fromRGB(255, 206, 130), M.Neon)
	solid(folder, Vector3.new(9.6, 8, 9.6), at * CFrame.new(0, 8, 0), true)
	solid(folder, Vector3.new(4.4, 2.6, 4.4), at * CFrame.new(0, 3, 0), true)
	for k = 1, 4 do
		local leg = at * CFrame.Angles(0, math.rad(45 + k * 90), 0)
		solid(folder, Vector3.new(0.8, 6, 0.8), leg * CFrame.new(0, 2.8, -7.2) * CFrame.Angles(math.rad(35), 0, 0))
	end
	-- The ramp, from the ground up to the door.
	local low, high = Vector3.new(0, 0.05, -11), Vector3.new(0, 4.45, -4.8)
	local slope = CFrame.lookAt((low + high) / 2, low)
	solid(folder, Vector3.new(2.8, 0.3, (high - low).Magnitude), at * slope)

	local door =
		detail(folder, "LanderDoor", ONE, at * CFrame.new(0, 5.6, -6), BLACK, M.SmoothPlastic, { Transparency = 1 })
	light(door, Color3.fromRGB(255, 206, 140), 18, 1.6)
	WorldParts.worldLabel({
		Adornee = door,
		Name = "Hint",
		Title = "FLY HOME",
		Subtitle = "The lander takes you back to Earth",
		OffsetY = 11,
		Width = 13,
		Height = 3.8,
		MaxDistance = 90,
		Accent = ORANGE,
	})
	return door
end

local function buildSite(folder: Instance): (Part, CFrame)
	local spot = settings.LandingSite
	local at = CFrame.new((ground(spot.X, spot.Z))) -- its front (-Z) faces the middle of the planet
	place(folder, "PadDeck", at, ONE, Color3.fromRGB(122, 118, 142), M.DiamondPlate)
	place(folder, "PadEdge", at, ONE, Color3.fromRGB(82, 78, 104), M.Metal)
	for _, step in { Vector3.new(34.4, 1.35, 34.4), Vector3.new(38, 0.75, 38), Vector3.new(41, 0.35, 41) } do
		solid(folder, step + UP * 3, at * CFrame.new(0, step.Y / 2 - 1.5, 0), true)
	end
	for k = 1, 8 do -- lights in the rim
		local a = (k - 0.5) / 8 * math.pi * 2
		detail(
			folder,
			"RimLight",
			Vector3.new(0.25, 0.7, 0.7),
			at * CFrame.new(math.cos(a) * 18.2, 2.3, math.sin(a) * 18.2) * UPRIGHT,
			if k % 2 == 0 then CYAN else ORANGE,
			M.Neon,
			{
				Shape = Enum.PartType.Cylinder,
			}
		)
	end
	local door = buildLander(folder, at * CFrame.new(0, 1.3, 2))

	oreBoard(folder, at * CFrame.new(-19, 0, -21) * CFrame.Angles(0, math.rad(-140), 0))
	lamp(folder, at * CFrame.new(-26, 0, -14) * CFrame.Angles(0, math.rad(-90), 0))
	lamp(folder, at * CFrame.new(22, 0, -20) * CFrame.Angles(0, math.rad(60), 0))
	lamp(folder, at * CFrame.new(26, 0, 12) * CFrame.Angles(0, math.rad(90), 0))
	crate(folder, at * CFrame.new(-22, 0, 8), Color3.fromRGB(214, 122, 52))
	crate(folder, at * CFrame.new(-22.6, 0, 12.4) * CFrame.Angles(0, 0.3, 0), Color3.fromRGB(86, 148, 190))
	crate(folder, at * CFrame.new(-22.2, 3.45, 9.8) * CFrame.Angles(0, 0.7, 0), Color3.fromRGB(196, 190, 204))
	crate(folder, at * CFrame.new(23.5, 0, 20) * CFrame.Angles(0, 0.4, 0), Color3.fromRGB(214, 122, 52))
	-- A flag, held out by a bar because there is hardly any wind.
	detail(
		folder,
		"FlagPole",
		Vector3.new(12, 0.3, 0.3),
		at * CFrame.new(20, 6, -25) * UPRIGHT,
		METAL,
		M.Metal,
		{ Shape = Enum.PartType.Cylinder }
	)
	detail(folder, "FlagBar", Vector3.new(5.4, 0.15, 0.15), at * CFrame.new(22.7, 11.8, -25), METAL, M.Metal)
	detail(folder, "Flag", Vector3.new(5.2, 3.2, 0.08), at * CFrame.new(22.7, 10.1, -25), ORANGE, M.Fabric)
	detail(
		folder,
		"FlagMark",
		Vector3.new(0.12, 1.7, 1.7),
		at * CFrame.new(22.7, 10.1, -25) * CFrame.Angles(0, math.rad(90), 0),
		Color3.new(1, 1, 1),
		M.Fabric,
		{
			Shape = Enum.PartType.Cylinder,
		}
	)
	return door, at * CFrame.new(0, 1.35, 0)
end

-- Works like the ore beacons on Earth, but needs no unlocking.
local function buildCargoPad(folder: Instance, spot: Vector3, index: number): Part
	local model = Instance.new("Model")
	model.Name = "CargoPad" .. index
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent -- the guide beam points here from anywhere
	local at =
		CFrame.lookAt((ground(spot.X, spot.Z)), (ground(0, 0)) * Vector3.new(1, 0, 1) + UP * (ground(spot.X, spot.Z)).Y)
	place(model, "CargoRing", at, ONE, Color3.fromRGB(98, 94, 122), M.Metal)
	local pad = WorldParts.part({
		Name = "Pad",
		Size = Vector3.new(1, 14.6, 14.6),
		CFrame = at * CFrame.new(0, 0.1, 0) * UPRIGHT,
		Color = CYAN,
		Material = M.Neon,
		Shape = Enum.PartType.Cylinder,
		Parent = model,
	})
	solid(model, Vector3.new(17.6, 1.6, 17.6), at * CFrame.new(0, -0.35, 0), true)
	place(model, "CargoMast", at * CFrame.new(0, 0, 10.4), ONE, ORANGE, M.Metal)
	solid(model, Vector3.new(1.4, 10, 1.4), at * CFrame.new(0, 5, 11))
	local dish =
		detail(model, "MastLight", ONE * 1.3, at * CFrame.new(0, 12.4, 9), CYAN, M.Neon, { Shape = Enum.PartType.Ball })
	light(dish, CYAN, 34, 1.8)
	detail(model, "LightColumn", Vector3.new(150, 2.2, 2.2), at * CFrame.new(0, 78, 0) * UPRIGHT, CYAN, M.Neon, {
		Shape = Enum.PartType.Cylinder,
		Transparency = 0.75,
	})
	crate(model, at * CFrame.new(-11.5, 0, 3.5) * CFrame.Angles(0, 0.5, 0), Color3.fromRGB(214, 122, 52))
	WorldParts.worldLabel({
		Adornee = pad,
		Name = "Hint",
		Title = "CARGO PAD",
		Subtitle = "Step on to send ore to Earth",
		OffsetY = 17,
		Width = 15,
		Height = 4.6,
		MaxDistance = 90,
		Accent = CYAN,
	})
	model.PrimaryPart = pad
	model.Parent = folder
	return pad
end

-- An invisible wall in front of the mountains, so nobody jumps off the planet.
local function buildWalls(folder: Instance)
	local count = 60
	local radius = settings.Radius + 14
	for i = 1, count do
		local angle = i / count * math.pi * 2
		local middle = settings.Center
			+ Vector3.new(math.cos(angle) * radius, settings.Ground + 90, math.sin(angle) * radius)
		local inward = Vector3.new(settings.Center.X, middle.Y, settings.Center.Z)
		local wall = solid(folder, Vector3.new(2 * math.pi * radius / count + 2, 260, 2), CFrame.lookAt(middle, inward))
		wall.Name = "Wall"
		wall.CanQuery = false
	end
end

-- The ringed giant in the sky. Each player's device draws its own copy, around the
-- camera (PlanetController), so this only shares the pieces.
local function shareSky()
	local old = ReplicatedStorage:FindFirstChild("PlanetSky")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "PlanetSky"
	local at, scale = CFrame.identity, ONE * 2
	place(folder, "GiantBall", at, scale, Color3.fromRGB(226, 158, 170), M.SmoothPlastic)
	place(folder, "GiantBands", at, scale, Color3.fromRGB(180, 98, 140), M.SmoothPlastic)
	local rings = place(folder, "GiantRings", at, scale, Color3.fromRGB(240, 208, 190), M.SmoothPlastic)
	if rings then
		rings.Transparency = 0.35
	end
	for _, piece in folder:GetChildren() do
		if piece:IsA("BasePart") then
			piece.CastShadow = false
		end
	end
	folder.Parent = ReplicatedStorage
end

export type Built = {
	Folder: Folder,
	Solids: { Instance }, -- what meteors must not land on
	Door: Part, -- the lander's door, for the way home
	Site: CFrame, -- on the platform, facing the middle of the planet
	Pads: { BasePart },
}

function PlanetBuilder.build(map: Instance): Built
	table.clear(taken)
	local random = Random.new(settings.Seed + 1)
	local folder = newFolder(map, "Planet")
	local site = newFolder(folder, "Site")
	local door, at = buildSite(site)
	local cargo = newFolder(folder, "CargoPads")
	local pads: { BasePart } = {}
	for i, spot in settings.CargoPads do
		table.insert(pads, buildCargoPad(cargo, spot, i))
	end
	local decor = newFolder(folder, "Decor")
	for _, build in { buildArches, buildSpires, buildVents, buildCrystals, buildBoulders, buildPlants } do
		build(decor, random)
		task.wait() -- players are already on Earth while this runs
	end
	buildFloating(newFolder(folder, "Floating"), random)
	buildWalls(newFolder(folder, "Walls"))
	shareSky()
	return { Folder = folder, Solids = { decor, site, cargo }, Door = door, Site = at, Pads = pads }
end

return PlanetBuilder
