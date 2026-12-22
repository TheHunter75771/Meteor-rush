--!strict
--[[
	PlanetBuilder: fills the first planet with things to see and use.

	- The landing site: a platform with the lander that flies home, a board that
	  explains the ores, crates and lamps.
	- Cargo pads that send ore to your refinery on Earth.
	- The special places: the Heart (a giant crystal), the glow forest, the old
	  ruins, the hot pools, the bones and the outpost.
	- The glowing river with its bridge, and trails with lamps.
	- Crystals, stone needles, arches, boulders, glowing plants, gas vents, rocks
	  that float and creatures that drift through the air.

	The ground is made by PlanetTerrain, and the small things on the ground by each
	player's device (GroundCoverController). How much of everything: Config.Planet.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local PlanetKit = require(script.Parent.PlanetKit)
local PlanetShape = require(script.Parent.PlanetShape)
local Waterfall = require(script.Parent.Waterfall)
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

local CYAN = Color3.fromRGB(56, 142, 152)
-- What glows is darker than it looks: Neon shows a color much brighter than it is.
local CRYSTALS = {
	Color3.fromRGB(110, 174, 182),
	Color3.fromRGB(112, 146, 184),
	Color3.fromRGB(138, 126, 180),
	Color3.fromRGB(186, 124, 154),
}
local STONE = Color3.fromRGB(150, 139, 146)
local METAL = Color3.fromRGB(196, 200, 214)
local DARK = Color3.fromRGB(58, 56, 76)
local ORANGE = Color3.fromRGB(206, 122, 58)
local PINK = Color3.fromRGB(158, 84, 124)
local PALE_STONE = Color3.fromRGB(186, 176, 168)
local MOSS = Color3.fromRGB(112, 142, 98)
local BONE = Color3.fromRGB(214, 200, 178)
local WARM = Color3.fromRGB(255, 206, 140)
local places = settings.Places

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
				and PlanetShape.riverDistance(x, z) > room + 4
				and PlanetShape.trailDistance(x, z) > room + 1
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

-- Where a rock as wide as `size` boulders rests: never with a side in the air on a
-- slope, but sunk into it.
local function rest(at: Vector3, size: number): Vector3
	local low = at.Y
	for k = 0, 5 do
		local angle = k * math.pi / 3
		low = math.min(low, WorldParts.bedAt(at.X + math.cos(angle) * 3 * size, at.Z + math.sin(angle) * 3 * size).Y)
	end
	return Vector3.new(at.X, math.max(low + 0.4 * size, at.Y - 4 * size), at.Z)
end

local function shade(random: Random, color: Color3, amount: number): Color3
	return color:Lerp(BLACK, random:NextNumber(0, amount))
end

-- Wild things ------------------------------------------------------------------------

-- A crystal: a glowing core deep inside colored glass, so light falls on its faces.
local function shell(folder: Instance, piece: string, cframe: CFrame, scale: Vector3, color: Color3): BasePart?
	local core = place(folder, piece, cframe, scale * Vector3.new(0.42, 0.8, 0.42), color:Lerp(BLACK, 0.45), M.Neon)
	if core then
		core.CastShadow = false
	end
	local glass = place(folder, piece, cframe, scale, color, M.Glass)
	if glass then
		glass.Transparency = 0.18
		glass.Reflectance = 0.08
		glass.CastShadow = false
	end
	return core
end

local function buildCrystals(folder: Instance, random: Random)
	scatter(random, settings.Crystals, 7, 0.75, function(at, _, i)
		local kind = if i % 6 == 0 then 3 elseif i % 2 == 0 then 1 else 2
		local scale = random:NextNumber(0.7, 1.35)
		local cframe = turned(random, at, 0.1)
		local color = CRYSTALS[if random:NextNumber() < 0.6 then 1 else random:NextInteger(2, #CRYSTALS)]
		local glow = shell(folder, `Crystals{kind}`, cframe, ONE * scale, color)
		place(folder, `Crystals{kind}Base`, cframe, ONE * scale, shade(random, STONE, 0.3), M.Slate)
		if glow and i % 3 == 0 then
			light(glow, color, 24 * scale, 0.8)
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
		local stone = shade(random, STONE:Lerp(PALE_STONE, 0.5), 0.2)
		place(folder, `Spire{kind}`, cframe, ONE * scale, stone, M.Slate)
		-- Smaller ones lean on it, and what fell off lies around its foot.
		for k = 1, 5 do
			local angle = k * 1.25 + random:NextNumber(-0.4, 0.4)
			local away = wide[kind] * scale * random:NextNumber(0.75, 1.05)
			local foot = WorldParts.bedAt(at.X + math.cos(angle) * away, at.Z + math.sin(angle) * away) - UP
			if k < 3 then
				local size = Vector3.new(0.6, random:NextNumber(0.3, 0.6), 0.6) * scale
				place(folder, `Spire{1 + (kind + k) % 3}`, turned(random, rest(foot, 1.5), 0.12), size, stone, M.Slate)
			else
				local size = random:NextNumber(0.3, 0.6) * scale
				place(
					folder,
					`Boulder{random:NextInteger(1, 3)}`,
					turned(random, rest(foot, size), 0.4),
					ONE * size,
					stone,
					M.Slate
				)
			end
		end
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
		local rock = place(
			folder,
			`Boulder{kind}`,
			turned(random, rest(at, scale), 0.2),
			ONE * scale,
			shade(random, STONE, 0.35),
			M.Slate
		)
		if rock then
			rock.CanCollide = true
			rock.CanQuery = true
		end
	end)
end

-- Rocks that broke off the mountains and rolled to their foot, in heaps.
local function buildScree(folder: Instance, random: Random)
	for _ = 1, math.floor(settings.RockFalls * settings.Density + 0.5) do
		local angle = random:NextNumber(0, math.pi * 2)
		for k = 1, 5 do
			local turn = angle + random:NextNumber(-0.05, 0.05)
			local away = settings.Radius + random:NextNumber(-30, 10)
			local x, z = math.cos(turn) * away, math.sin(turn) * away
			if PlanetShape.riverDistance(x, z) < 10 or PlanetShape.flatDistance(x, z) < 8 then
				continue
			end
			local size = if k == 1 then random:NextNumber(1.6, 2.8) else random:NextNumber(0.4, 1.2)
			local rock = place(
				folder,
				`Boulder{random:NextInteger(1, 3)}`,
				turned(random, rest((ground(x, z)), size) - UP * size * 0.6, 0.5),
				ONE * size,
				shade(random, STONE, 0.3),
				M.Slate
			)
			if rock then
				rock.CanCollide = true
				rock.CanQuery = true
			end
		end
	end
end

local function buildPlants(folder: Instance, random: Random)
	scatter(random, settings.Plants, 2.5, 0.75, function(at)
		local bulbs = random:NextNumber() < 0.55
		local piece = `{if bulbs then "Bulbs" else "Coral"}{random:NextInteger(1, 2)}`
		local scale = random:NextNumber(0.8, 1.9)
		local cframe = turned(random, at, 0.08)
		local stalk = if bulbs then Color3.fromRGB(104, 124, 104) else Color3.fromRGB(156, 112, 116)
		local glow = if bulbs then CYAN else PINK
		place(folder, piece .. "Stalk", cframe, ONE * scale, shade(random, stalk, 0.25), M.Sand)
		local pods = place(folder, piece .. "Glow", cframe, ONE * scale, glow, M.Neon)
		if pods then
			pods.CastShadow = false
		end
	end)
end

local function buildVents(folder: Instance, random: Random)
	scatter(random, settings.Vents, 8, 0.85, function(at)
		local scale = random:NextNumber(0.9, 1.5)
		local cframe = turned(random, at, 0.05)
		place(folder, "Vent", cframe, ONE * scale, Color3.fromRGB(134, 122, 126), M.Slate)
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
		gas.Color = ColorSequence.new(Color3.fromRGB(176, 204, 206), Color3.fromRGB(140, 126, 150))
		gas.LightEmission = 0.2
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
		if PlanetShape.flatDistance(x, z) < 45 or PlanetShape.trailDistance(x, z) < 26 then
			continue
		end
		local under = ground(x, z)
		local model = Instance.new("Model")
		model.Name = "FloatingRock"
		local scale = random:NextNumber(0.8, 1.7)
		local cframe = CFrame.new(under + UP * random:NextNumber(26, 58))
			* CFrame.Angles(0, random:NextNumber(0, 6.28), 0)
		local rock = place(
			model,
			`FloatRock{random:NextInteger(1, 2)}`,
			cframe,
			ONE * scale,
			shade(random, STONE:Lerp(PALE_STONE, 0.4), 0.2),
			M.Slate
		)
		place(
			model,
			"Crystals2",
			cframe * CFrame.new(1.2 * scale, 0, 0.4),
			ONE * scale * 0.6,
			CRYSTALS[random:NextInteger(1, #CRYSTALS)],
			M.Neon
		)
		place(model, "Tufts1", cframe * CFrame.new(-2.4 * scale, 0.3, 1), ONE, MOSS, M.Sand)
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
	line(
		"Foot",
		"Sell it at your refinery here, or by cargo pad on Earth",
		0.9,
		0.065,
		Color3.fromRGB(255, 214, 120),
		false
	)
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
	-- Low enough to stay on screen when you stand at the door. Not AlwaysOnTop: with
	-- that on, Studio didn't draw it at all.
	WorldParts.worldLabel({
		Adornee = door,
		Name = "Hint",
		Title = "FLY HOME",
		Subtitle = "The lander takes you back to Earth",
		OffsetY = 4.5,
		Width = 10,
		Height = 2.9,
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

-- Special places ------------------------------------------------------------------------

local function middleOf(place_: Config.PlanetPlace): Vector3
	return (ground(place_.X, place_.Z))
end

-- Even spots all over a round place, each with its distance from the middle.
local function spread(
	random: Random,
	spot: Config.PlanetPlace,
	count: number,
	from: number,
	to: number,
	build: (x: number, z: number, index: number) -> ()
)
	local turn = random:NextNumber(0, math.pi * 2)
	for i = 1, count do
		local away = math.sqrt(from * from + (to * to - from * from) * (i - 0.5) / count)
		local angle = turn + i * 2.39996 + random:NextNumber(-0.2, 0.2)
		build(spot.X + math.cos(angle) * away, spot.Z + math.sin(angle) * away, i)
	end
end

local function buildHeart(folder: Instance, _: Random)
	local at = CFrame.new(middleOf(places.Heart) + UP)
	place(folder, "HeartBase", at, ONE, Color3.fromRGB(134, 122, 130), M.Slate)
	shell(folder, "HeartCore", at, ONE, CRYSTALS[1])
	shell(folder, "HeartRing", at, ONE, CRYSTALS[4])
	for _, tier in { Vector3.new(54, 4, 54), Vector3.new(47, 7, 47), Vector3.new(37, 9.7, 37) } do
		solid(folder, tier, at * CFrame.new(0, tier.Y / 2, 0), true)
	end
	solid(folder, Vector3.new(22, 70, 22), at * CFrame.new(0, 40, 0), true)
	solid(folder, Vector3.new(14, 44, 14), at * CFrame.new(2, 92, 1), true)
	for _, spec in { { 14, CYAN, 60 }, { 70, CYAN, 60 } } do
		local height, color, range = spec[1] :: number, spec[2] :: Color3, spec[3] :: number
		for side = -1, 1, 2 do
			local spot = detail(
				folder,
				"HeartLight",
				ONE,
				at * CFrame.new(side * 26, height, side * 14),
				color,
				M.SmoothPlastic,
				{ Transparency = 1 }
			)
			light(spot, color, range, 2.2)
		end
	end
	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "Sparks"
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(CYAN, PINK)
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new(1.6, 0)
	sparks.Lifetime = NumberRange.new(5, 9)
	sparks.Rate = 10
	sparks.Speed = NumberRange.new(5, 12)
	sparks.SpreadAngle = Vector2.new(30, 30)
	sparks.Parent = detail(
		folder,
		"HeartSparks",
		Vector3.new(56, 6, 56),
		at * CFrame.new(0, 10, 0),
		CYAN,
		M.SmoothPlastic,
		{ Transparency = 1 }
	)
end

local LANTERNS = {
	{ Tall = 34, Wide = 13, Foot = 4.4 },
	{ Tall = 24, Wide = 10, Foot = 3.2 },
	{ Tall = 14, Wide = 6, Foot = 2 },
}

local function buildForest(folder: Instance, random: Random)
	local caps = { Color3.fromRGB(158, 108, 122), Color3.fromRGB(122, 116, 146), Color3.fromRGB(182, 126, 102) }
	-- Lit by the lamp inside instead of Neon, which would make the gills one flat color.
	local glows = { Color3.fromRGB(128, 204, 206), Color3.fromRGB(158, 206, 160), Color3.fromRGB(226, 164, 170) }
	local count = math.floor(settings.LanternTrees * settings.Density + 0.5)
	spread(random, places.Forest, count, 12, places.Forest.Radius - 4, function(x, z, i)
		local kind = if i % 4 == 0 then 1 elseif i % 4 == 2 then 2 else 3
		local tree = LANTERNS[kind]
		if PlanetShape.riverDistance(x, z) < 7 or PlanetShape.trailDistance(x, z) < tree.Foot + 1 then
			return
		end
		local scale = random:NextNumber(0.85, 1.2)
		local cframe = CFrame.new((ground(x, z))) * CFrame.Angles(0, random:NextNumber(0, 6.28), 0)
		local pick = random:NextInteger(1, #caps)
		local name = `Lantern{kind}`
		place(folder, name .. "Trunk", cframe, ONE * scale, shade(random, Color3.fromRGB(172, 156, 146), 0.3), M.Wood)
		place(folder, name .. "Cap", cframe, ONE * scale, shade(random, caps[pick], 0.25), M.SmoothPlastic)
		local glow = place(folder, name .. "Glow", cframe, ONE * scale, glows[pick], M.SmoothPlastic)
		if glow then
			glow.CastShadow = false
			if kind < 3 then
				light(glow, glows[pick], 34 * scale, 1.6)
			end
		end
		solid(
			folder,
			Vector3.new(tree.Foot, tree.Tall, tree.Foot) * scale,
			cframe * CFrame.new(0, tree.Tall / 2 * scale, 0),
			true
		)
		-- You can stand on the caps: the low ones are one jump up.
		local top = Vector3.new(tree.Wide * 1.7, tree.Wide * 0.36, tree.Wide * 1.7) * scale
		solid(folder, top, cframe * CFrame.new(0, (tree.Tall + tree.Wide * 0.1) * scale, 0), true)
	end)
end

local function buildRuins(folder: Instance, random: Random)
	local middle = middleOf(places.Ruins)
	local at = CFrame.lookAt(middle, middle - Vector3.xAxis) -- its front faces the trail
	local gate = at * CFrame.new(0, -1.4, 6)
	place(folder, "RuinGate", gate, ONE, PALE_STONE, M.Slate)
	place(folder, "RuinGateRunes", gate, ONE, CYAN, M.Neon)
	for k = 0, 21 do
		if k < 3 or k > 5 then -- three blocks have fallen out
			local angle = (k + 0.5) / 22 * math.pi * 2
			solid(
				folder,
				Vector3.new(5, 5.4, 5.6),
				gate * CFrame.new(0, 15.5, 0) * CFrame.Angles(0, 0, angle) * CFrame.new(17.9, 0, 0)
			)
		end
	end
	local stone = place(
		folder,
		"CrateBox",
		gate * CFrame.new(23, 1, -6) * CFrame.Angles(0.3, 0.6, 0.5),
		ONE * 1.5,
		PALE_STONE,
		M.Slate
	)
	if stone then
		stone.CanCollide = true
	end
	for k = 1, 9 do -- a ring of carved stones, open towards the trail
		local angle = math.rad(-90 + 38 + (k - 1) * 35.5)
		local kind = if k % 3 == 2 then 2 else 1
		local spot = at * CFrame.Angles(0, -angle - math.rad(90), 0) * CFrame.new(0, 0, -29)
		local foot = (ground(spot.X - settings.Center.X, spot.Z - settings.Center.Z))
		local cframe = CFrame.new(foot)
			* spot.Rotation
			* CFrame.Angles(random:NextNumber(-0.08, 0.08), 0, random:NextNumber(-0.09, 0.09))
		place(folder, `Monolith{kind}`, cframe, ONE, shade(random, PALE_STONE, 0.25), M.Slate)
		local runes = place(folder, `Monolith{kind}Runes`, cframe, ONE, if k % 2 == 0 then PINK else CYAN, M.Neon)
		if runes and k % 2 == 1 then
			light(runes, CYAN, 22, 0.8)
		end
		local size = if kind == 1 then Vector3.new(6.2, 17, 3) else Vector3.new(4.8, 11, 2.6)
		solid(folder, size, cframe * CFrame.new(0, size.Y / 2, 0))
	end
	-- Worn stairs up the front of the plateau.
	for k = 1, 7 do
		detail(
			folder,
			"RuinStair",
			Vector3.new(11 - k * 0.3, 3, 4.6),
			at
				* CFrame.new((k % 3 - 1) * 0.25, k * 2 - 1.5 - settings.PlateauHeight, k * 2.9 - 57)
				* CFrame.Angles(0, (k % 2 - 0.5) * 0.05, 0),
			shade(random, PALE_STONE, 0.25),
			M.Slate,
			{ Solid = true }
		)
	end
	-- Two rows of pillars lead to the gate. Some broke, and one lies on the ground.
	for row = 0, 2 do
		for side = -1, 1, 2 do
			local kind = if (row + side) % 3 == 0 then 2 else 1
			local spot = at * CFrame.new(side * 10, 0, -8 - row * 9)
			local foot = (ground(spot.X - settings.Center.X, spot.Z - settings.Center.Z))
			local cframe = CFrame.new(foot) * CFrame.Angles(0, random:NextNumber(-0.1, 0.1), 0)
			local tall = if kind == 1 then 16 else 9
			place(folder, `Column{kind}`, cframe, ONE, shade(random, PALE_STONE, 0.2), M.Slate)
			solid(folder, Vector3.new(3.6, tall, 3.6), cframe * CFrame.new(0, tall / 2, 0), true)
		end
	end
	local fallen = at * CFrame.new(-20, 1.9, -9) * CFrame.Angles(0, 0.7, 0) * CFrame.Angles(math.rad(90), 0, 0)
	place(folder, "Column1", fallen, ONE, shade(random, PALE_STONE, 0.2), M.Slate)
	solid(folder, Vector3.new(3.6, 16, 3.6), fallen * CFrame.new(0, 8, 0), true)
	-- Moss and creepers took over: thick at the feet of the stones, thin in between.
	for k = 1, 26 do
		local angle = k * 2.39996
		local away = if k % 2 == 0 then 27 + random:NextNumber(-2, 4) else random:NextNumber(9, 24)
		local x, z = places.Ruins.X + math.cos(angle) * away, places.Ruins.Z + math.sin(angle) * away
		local cframe = turned(random, (ground(x, z)) - UP * 0.2, 0.06)
		local green = MOSS:Lerp(STONE, random:NextNumber(0, 0.4))
		place(folder, `Moss{1 + k % 2}`, cframe, ONE * random:NextNumber(1.2, 2.6), green, M.Sand)
		if k % 3 == 0 then
			place(folder, `Tufts{1 + k % 2}`, cframe, ONE * random:NextNumber(1.2, 2), green, M.Sand)
		end
	end
	spread(random, places.Ruins, 10, 12, 40, function(x, z)
		local size = random:NextNumber(0.3, 0.75)
		local cframe = turned(random, (ground(x, z)) - UP * 0.3, 0.35)
		place(folder, "CrateBox", cframe, Vector3.new(1.4, 0.8, 1) * size, shade(random, PALE_STONE, 0.3), M.Slate)
	end)
end

local function buildPools(folder: Instance, random: Random)
	local crusts = { Color3.fromRGB(214, 192, 178), Color3.fromRGB(196, 152, 132), Color3.fromRGB(222, 208, 184) }
	spread(random, places.Pools, 13, 8, places.Pools.Radius - 14, function(x, z, i)
		local kind = if i % 3 == 1 then 1 else 2
		local scale = random:NextNumber(0.75, 1.15)
		local wide = (if kind == 1 then 18 else 11) * scale
		if PlanetShape.trailDistance(x, z) < wide * 0.7 then
			return
		end
		local cframe = CFrame.new((ground(x, z))) * CFrame.Angles(0, random:NextNumber(0, 6.28), 0)
		place(folder, `Pool{kind}`, cframe, ONE * scale, crusts[1 + i % 3], M.Sandstone)
		local water = place(folder, `Pool{kind}Water`, cframe, ONE * scale, Color3.fromRGB(52, 142, 150), M.Glass)
		if water then
			water.Transparency = 0.12
			water.Reflectance = 0.2
			water.CastShadow = false
		end
		if water and i % 2 == 1 then
			light(water, CYAN, 24, 1.4)
		end
		solid(folder, Vector3.new(wide, 2.4 * scale, wide), cframe * CFrame.new(0, 1.2 * scale, 0), true)
	end)
end

-- Ribs you can walk through and a spine you can walk on.
local function buildBones(folder: Instance, random: Random)
	local spot = places.Bones
	local middle = middleOf(spot)
	local at = CFrame.new(middle) * CFrame.Angles(0, math.rad(-58), 0) -- the head looks at the trail
	local function onGround(z: number, x: number?): Vector3
		local place_ = at * CFrame.new(x or 0, 0, z)
		return (ground(place_.X - settings.Center.X, place_.Z - settings.Center.Z))
	end
	local function bone(piece: string, cframe: CFrame, scale: number)
		place(folder, piece, cframe, ONE * scale, shade(random, BONE, 0.18), M.Limestone)
	end
	local head = CFrame.new(onGround(-44)) * at.Rotation * CFrame.Angles(0.06, 0.14, 0.05)
	bone("Skull", head, 1.35)
	place(folder, "SkullEyes", head, ONE * 1.35, Color3.fromRGB(40, 26, 56), M.SmoothPlastic)
	solid(folder, Vector3.new(13, 14, 17), head * CFrame.new(0, 8, 4))
	solid(folder, Vector3.new(7, 7, 14), head * CFrame.new(0, 4, -12))
	local pairs_ = 8
	for k = 1, pairs_ do
		local z = -22 + (k - 1) * 7.4
		local scale = 0.72 + 0.36 * math.sin((k - 0.4) / pairs_ * math.pi)
		local foot = CFrame.new(onGround(z)) * at.Rotation
		for side = 0, 1 do
			if not (k == 6 and side == 1) then -- one rib is gone
				local rib = foot * CFrame.Angles(0, side * math.pi, random:NextNumber(-0.04, 0.04))
				bone("Rib", rib, scale)
				solid(folder, Vector3.new(2.6, 16, 3) * scale, rib * CFrame.new(13 * scale, 8 * scale, 2 * scale))
			end
		end
		bone("Vertebra", foot * CFrame.new(0, 20.6 * scale, 0), scale)
		solid(folder, Vector3.new(4, 3.4, 7.6) * scale, foot * CFrame.new(0, 20.6 * scale, 0))
	end
	for k = 1, 9 do -- the tail lies on the ground and curls away
		local z = 40 + k * 4.4
		local scale = 0.95 - k * 0.075
		bone(
			"Vertebra",
			CFrame.new(onGround(z, (k / 9) ^ 2 * 16) + UP * scale) * at.Rotation * CFrame.Angles(0, k * 0.07, 0),
			scale
		)
	end
end

local function buildOutpost(folder: Instance)
	local spot = places.Outpost
	local at = CFrame.new(middleOf(spot)) * CFrame.Angles(0, math.rad(-90), 0) -- the airlock faces the landing site
	local white = Color3.fromRGB(226, 226, 236)
	place(folder, "DomeShell", at, ONE, white, M.SmoothPlastic)
	place(folder, "DomeFrame", at, ONE, Color3.fromRGB(96, 92, 122), M.Metal)
	local windows = place(folder, "DomeGlow", at, ONE, WARM, M.Neon)
	if windows then
		light(windows, WARM, 30, 1.6)
	end
	for _, tier in { Vector3.new(19, 4, 19), Vector3.new(15.6, 7, 15.6), Vector3.new(9, 9, 9) } do
		solid(folder, tier, at * CFrame.new(0, tier.Y / 2, 0), true)
	end
	solid(folder, Vector3.new(5, 5.2, 6), at * CFrame.new(0, 2.6, -10.4))
	for k = 0, 3 do
		local panel = at * CFrame.new(-15 + (k % 2) * 14, 0, 17 + math.floor(k / 2) * 8) * CFrame.Angles(0, math.pi, 0)
		place(folder, "SolarStand", panel, ONE, METAL, M.Metal)
		place(folder, "SolarCells", panel, ONE, Color3.fromRGB(38, 62, 150), M.Glass)
		solid(folder, Vector3.new(12.4, 0.4, 5.6), panel * CFrame.new(0, 4.6, 0) * CFrame.Angles(math.rad(-29), 0, 0))
		solid(folder, Vector3.new(0.7, 4, 0.7), panel * CFrame.new(0, 2, 0))
	end
	local rover = at * CFrame.new(11, 0, -17) * CFrame.Angles(0, 0.7, 0)
	place(folder, "RoverBody", rover, ONE, ORANGE, M.Metal)
	place(folder, "RoverDark", rover, ONE, Color3.fromRGB(44, 42, 56), M.Rubber)
	local beams = place(folder, "RoverLight", rover, ONE, WARM, M.Neon)
	if beams then
		light(beams, WARM, 16, 1.2)
	end
	solid(folder, Vector3.new(6.8, 2.6, 8.4), rover * CFrame.new(0, 1.3, 0))
	solid(folder, Vector3.new(3.8, 1.4, 3), rover * CFrame.new(0, 3.3, 2.1))
	local mast = at * CFrame.new(-17, 0, -6)
	place(folder, "CommsMast", mast, ONE, METAL, M.Metal)
	place(folder, "CommsDish", mast, ONE, Color3.fromRGB(122, 120, 138), M.Metal) -- white glares at night
	solid(folder, Vector3.new(4, 24, 4), mast * CFrame.new(0, 12, 0), true)
	light(
		detail(folder, "MastLamp", ONE * 0.9, mast * CFrame.new(0, 30.4, 0), Color3.fromRGB(255, 84, 84), M.Neon, {
			Shape = Enum.PartType.Ball,
		}),
		Color3.fromRGB(255, 84, 84),
		26,
		1.6
	)
	for k = 0, 1 do
		local tank = at * CFrame.new(16.5, 0, 2 + k * 8) * CFrame.Angles(0, math.rad(180), 0)
		place(folder, "FuelTank", tank, ONE, if k == 0 then white else ORANGE, M.Metal)
		solid(folder, Vector3.new(5.6, 8.4, 5.6), tank * CFrame.new(0, 4.2, 0), true)
	end
	crate(folder, at * CFrame.new(-8, 0, -14) * CFrame.Angles(0, 0.3, 0), Color3.fromRGB(86, 148, 190))
	crate(folder, at * CFrame.new(-12, 0, -13) * CFrame.Angles(0, 1, 0), Color3.fromRGB(214, 122, 52))
end

-- River and trails ------------------------------------------------------------------------

-- The water itself is Terrain (PlanetTerrain). Here is what lies in it and lights it.
local function buildRiver(folder: Instance, random: Random)
	local base = Vector3.new(settings.Center.X, settings.Ground + PlanetShape.RIVER_LEVEL, settings.Center.Z)
	for i, piece in PlanetShape.River do
		local a, b = Vector3.new(piece.AX, 0, piece.AZ), Vector3.new(piece.BX, 0, piece.BZ)
		local long = (b - a).Magnitude
		local at = CFrame.lookAt(base + (a + b) / 2, base + b)
		local function onBed(side: number, along: number): Vector3
			local spot = at * CFrame.new(side * piece.From, 0, along * long)
			return WorldParts.bedAt(spot.X, spot.Z)
		end
		-- Glowing shards on the bottom shine up through the water.
		for k = 1, 3 do
			local color = CRYSTALS[if k == 1 then random:NextInteger(2, #CRYSTALS) else 1]
			local shards = `Slivers{random:NextInteger(1, 2)}`
			local cframe = turned(random, onBed(random:NextNumber(-0.7, 0.7), (k - 2) / 3), 0.2)
			local glow = place(folder, shards, cframe, ONE * random:NextNumber(1.8, 3), color, M.Neon)
			if glow then
				glow.CastShadow = false
			end
		end
		-- Stones along the edges, half in the water, and a few large ones farther in.
		for k = 1, 4 do
			local side = if k == 1 then random:NextNumber(0.4, 0.8) else random:NextNumber(1.05, 1.5)
			local foot = onBed(if random:NextNumber() < 0.5 then -side else side, random:NextNumber(-0.5, 0.5))
			local size = if k == 1 then random:NextNumber(1, 1.7) else random:NextNumber(0.35, 0.9)
			place(
				folder,
				`Boulder{random:NextInteger(1, 3)}`,
				turned(random, rest(foot, size) - UP * 0.5 * size, 0.3),
				ONE * size,
				shade(random, STONE, 0.35),
				M.Slate
			)
		end
		if i % 6 == 3 then
			local lamp_ =
				detail(folder, "RiverGlow", ONE, at * CFrame.new(0, 4, 0), CYAN, M.SmoothPlastic, { Transparency = 1 })
			light(lamp_, CYAN, 40, 1.5)
		end
	end
	local last = PlanetShape.River[#PlanetShape.River]
	local lake = CFrame.new(base + Vector3.new(last.BX, 0, last.BZ))
	for k = 1, 7 do -- crystals growing out of it
		local angle = k / 7 * math.pi * 2
		local away = settings.LakeRadius * (0.45 + 0.3 * (k % 2))
		local spot = lake.Position + Vector3.new(math.cos(angle), 0, math.sin(angle)) * away
		local cframe = turned(random, WorldParts.bedAt(spot.X, spot.Z), 0.15)
		local size = random:NextNumber(1.7, 2.6) -- their tips stand out of the water
		shell(folder, `Crystals{1 + k % 2}`, cframe, ONE * size, CRYSTALS[1 + k % #CRYSTALS])
		place(folder, `Crystals{1 + k % 2}Base`, cframe, ONE * size, shade(random, STONE, 0.4), M.Slate)
		solid(folder, Vector3.new(4, 7, 4) * size, cframe * CFrame.new(0, 3.5 * size, 0), true)
	end
	local shine =
		detail(folder, "LakeShine", ONE, lake * CFrame.new(0, 7, 0), CYAN, M.SmoothPlastic, { Transparency = 1 })
	light(shine, CYAN, 55, 1)
	-- Water falls out of the mountains where the river begins.
	local start = PlanetShape.Fall
	local uphill = Vector3.new(start.DX, 0, start.DZ)
	local mouth = base + Vector3.new(start.X, 0, start.Z) + uphill * start.Edge
	local foot = CFrame.lookAt(mouth - uphill * 2.5, mouth - uphill * 10)
	local model = Instance.new("Model")
	model.Name = "Waterfall"
	model.Parent = folder
	-- Its own dice, so nothing else on the planet moves when the waterfall changes.
	Waterfall.build(model, foot, start.Height + 1.2, 1, Color3.fromRGB(132, 176, 184), Random.new(settings.Seed + 77))
	-- The stream that feeds it, on the floor of the ravine.
	detail(
		folder,
		"FallStream",
		Vector3.new(17, 0.4, 40),
		foot * CFrame.new(0, start.Height + 0.4, 2) * CFrame.Angles(math.atan(0.3), 0, 0) * CFrame.new(0, 0, 20),
		settings.Water.Color,
		M.Glass,
		{ Transparency = 0.25 }
	)

	-- The bridge, where the first trail crosses. The ground on both sides is level.
	local crossing = settings.Center + Vector3.new(0, settings.Ground, 135)
	local at = CFrame.new(crossing)
	place(folder, "BridgeDeck", at, ONE, Color3.fromRGB(150, 146, 170), M.DiamondPlate)
	place(folder, "BridgeRail", at, ONE, ORANGE, M.Metal)
	local function rise(z: number): number
		return 2.6 * (1 - (z / 22) ^ 2) + 0.25
	end
	for k = 0, 7 do
		local z0, z1 = -22 + k * 5.5, -16.5 + k * 5.5
		local from, to = Vector3.new(0, rise(z0), z0), Vector3.new(0, rise(z1), z1)
		local slope = at * CFrame.lookAt((from + to) / 2, to)
		solid(folder, Vector3.new(7, 0.6, (to - from).Magnitude + 0.2), slope * CFrame.new(0, -0.3, 0))
		for side = -1, 1, 2 do
			solid(folder, Vector3.new(0.4, 3.4, (to - from).Magnitude), slope * CFrame.new(side * 3.4, 1.6, 0))
		end
	end
end

local function buildTrails(folder: Instance)
	local spacing = settings.LampSpacing
	for _, trail in settings.Trails do
		local left = spacing * 0.5
		local side = 1
		for i = 1, #trail - 1 do
			local a, b = trail[i], trail[i + 1]
			local long = (b - a).Magnitude
			local along = (b - a).Unit
			while left < long do
				local spot = a + along * left + Vector3.new(-along.Z, 0, along.X) * side * 5.6
				left += spacing
				side = -side
				if
					PlanetShape.riverDistance(spot.X, spot.Z) < 12
					or PlanetShape.flatDistance(spot.X, spot.Z) < 0
					or (spot - Vector3.new(places.Ruins.X, 0, places.Ruins.Z)).Magnitude < places.Ruins.Radius
				then
					continue
				end
				local at = CFrame.new((ground(spot.X, spot.Z)))
				place(folder, "TrailPost", at, ONE, DARK, M.Metal)
				local glow = place(folder, "TrailLamp", at, ONE, WARM, M.Neon)
				if glow then
					glow.CastShadow = false
					light(glow, WARM, 22, 1.5)
				end
				solid(folder, Vector3.new(1.3, 5, 1.3), at * CFrame.new(0, 2.5, 0), true)
			end
			left -= long
		end
	end
end

-- Huge crystals that break out of the mountains, and one on top of every mesa.
local function buildGiantCrystals(folder: Instance, random: Random)
	local count = math.floor(settings.WallCrystals * settings.Density + 0.5)
	for i = 1, count do
		local angle = (i + random:NextNumber(-0.3, 0.3)) / count * math.pi * 2
		local away = settings.Radius + random:NextNumber(2, 34)
		local x, z = math.cos(angle) * away, math.sin(angle) * away
		if PlanetShape.riverDistance(x, z) < 34 then
			continue
		end
		local scale = random:NextNumber(2.6, 5)
		local at = ground(x, z)
		local outward = Vector3.new(x, 0, z).Unit
		local inward = CFrame.lookAt(at, at - outward)
			* CFrame.new(0, -3.5 * scale, 3 * scale) -- its foot is inside the rock
			* CFrame.Angles(random:NextNumber(-0.55, -0.2), random:NextNumber(-0.5, 0.5), 0)
		shell(folder, "Crystals3", inward, ONE * scale, CRYSTALS[1 + i % #CRYSTALS])
	end
	for i, mesa in settings.Mesas do
		local at = ground(mesa.X, mesa.Z)
		local color = CRYSTALS[1 + i % #CRYSTALS]
		local cframe = turned(random, at, 0.08)
		shell(folder, "Crystals3", cframe, ONE * 1.25, color)
		place(folder, "Crystals3Base", cframe, ONE * 1.25, shade(random, STONE, 0.3), M.Slate)
		solid(folder, Vector3.new(8, 15, 8), cframe * CFrame.new(0, 7, 0), true)
		light(
			detail(folder, "MesaLight", ONE, CFrame.new(at + UP * 14), color, M.SmoothPlastic, { Transparency = 1 }),
			color,
			44,
			1.8
		)
	end
end

-- Glowing creatures that hang in the air. They move like the floating rocks.
local function buildDrifters(folder: Instance, random: Random)
	local colors = { Color3.fromRGB(88, 132, 112), PINK, CYAN, Color3.fromRGB(110, 98, 146) }
	for i = 1, math.floor(settings.Drifters * settings.Density + 0.5) do
		local x, z
		if i % 3 == 0 then -- some follow the river
			local piece = PlanetShape.River[random:NextInteger(8, #PlanetShape.River - 6)]
			x, z = piece.AX + random:NextNumber(-10, 10), piece.AZ + random:NextNumber(-10, 10)
		else
			local angle, away = random:NextNumber(0, 6.28), random:NextNumber(10, places.Forest.Radius)
			x, z = places.Forest.X + math.cos(angle) * away, places.Forest.Z + math.sin(angle) * away
		end
		local at = CFrame.new((ground(x, z)) + UP * random:NextNumber(17, 46))
			* CFrame.Angles(0.12, random:NextNumber(0, 6.28), 0)
		local model = Instance.new("Model")
		model.Name = "Drifter"
		local scale = ONE * random:NextNumber(0.7, 1.7)
		local color = colors[1 + i % #colors]
		local bell = place(model, "DrifterBell", at, scale, color, M.Neon)
		local arms = place(model, "DrifterArms", at, scale, color, M.Neon)
		for _, part in { bell, arms } do
			if part then
				part.Transparency = 0.45
				part.CastShadow = false
			end
		end
		model.PrimaryPart = bell
		model.Parent = folder
		CollectionService:AddTag(model, "PlanetFloat")
	end
end

-- Works like the ore beacons on Earth, but needs no unlocking.
local function buildCargoPad(folder: Instance, spot: Vector3, index: number): Part
	local model = Instance.new("Model")
	model.Name = "CargoPad" .. index
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent -- the guide trail points here from anywhere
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
		Transparency = 0.92,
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
	place(folder, "GiantBall", at, scale, Color3.fromRGB(196, 160, 146), M.SmoothPlastic)
	local bands = place(folder, "GiantBands", at, scale, Color3.fromRGB(176, 136, 126), M.SmoothPlastic)
	if bands then
		bands.Transparency = 0.35 -- soft, like clouds
	end
	local rings = place(folder, "GiantRings", at, scale, Color3.fromRGB(206, 186, 168), M.SmoothPlastic)
	if rings then
		rings.Transparency = 0.45
	end
	-- Two small moons beside it.
	local near = CFrame.new(330, 150, 120)
	place(folder, "Moon", near, ONE * 0.42, Color3.fromRGB(196, 206, 236), M.SmoothPlastic)
	local far = CFrame.new(-250, 190, 60) * CFrame.Angles(0.6, 2, 0)
	place(folder, "Moon", far, ONE * 0.2, Color3.fromRGB(240, 190, 160), M.SmoothPlastic)
	for _, piece in folder:GetChildren() do
		if piece:IsA("BasePart") then
			piece.CastShadow = false
		end
	end
	folder.Parent = ReplicatedStorage
end

-- One of every small thing that grows on the ground. Each player's device lays them
-- out around the player (GroundCoverController).
local COVER = {
	"Pebbles1",
	"Pebbles2",
	"Slivers1",
	"Slivers2",
	"Moss1",
	"Moss2",
	"CapsStems",
	"CapsTops",
	"Buttons",
	"Tufts1",
	"Tufts2",
}
local function shareCover()
	local old = ReplicatedStorage:FindFirstChild("PlanetCover")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "PlanetCover"
	for _, piece in COVER do
		local part = place(folder, piece, CFrame.identity, ONE, STONE, M.Slate)
		if part then
			part.CastShadow = false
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
	for _, place_ in places do -- wild things stay out of the special places
		table.insert(taken, Vector3.new(place_.X, place_.Radius * 0.85, place_.Z))
	end
	for _, mesa in settings.Mesas do
		table.insert(taken, Vector3.new(mesa.X, 14, mesa.Z))
	end
	buildOutpost(site)
	buildTrails(decor)
	for _, build in
		{
			buildHeart,
			buildForest,
			buildRuins,
			buildPools,
			buildBones,
			buildRiver,
			buildGiantCrystals,
			buildArches,
			buildSpires,
			buildVents,
			buildCrystals,
			buildBoulders,
			buildScree,
			buildPlants,
		}
	do
		build(decor, random)
		task.wait() -- players are already on Earth while this runs
	end
	local floating = newFolder(folder, "Floating")
	buildFloating(floating, random)
	buildDrifters(floating, random)
	buildWalls(newFolder(folder, "Walls"))
	shareSky()
	shareCover()
	return { Folder = folder, Solids = { decor, site, cargo }, Door = door, Site = at, Pads = pads }
end

return PlanetBuilder
