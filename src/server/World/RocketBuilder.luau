--!strict
--[[
	RocketBuilder: the launch site in the meadow.

	Two kinds of things are made here:
	- What everyone sees the same: the gate, the posts around the site and the six
	  step-on buttons. They go in Workspace.Map.LaunchSite.
	- What a player builds: one model per group in Shared/Rocket. They wait in
	  ReplicatedStorage.RocketSite, already at their final place, and each
	  player's device shows its own copies (RocketController).

	Everything is measured from the middle of the site: X is right, -Z faces the
	entrance and the village. The rocket stands on `PAD`.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Rocket = require(ReplicatedStorage.Shared.Rocket)
local EarthShape = require(script.Parent.EarthShape)
local MeshKit = require(script.Parent.MeshKit)
local MeshAssets = require(script.Parent.Parent.Services.MeshAssets)
local PlanetKit = require(script.Parent.PlanetKit)
local RocketKit = require(script.Parent.RocketKit)
local WorldParts = require(script.Parent.WorldParts)

local RocketBuilder = {}

local place = RocketKit.place
local detail = WorldParts.detail

local M = Enum.Material
local WHITE = Color3.fromRGB(233, 232, 226)
local RED = Color3.fromRGB(200, 62, 42)
local DARK = Color3.fromRGB(62, 66, 74)
local STEEL = Color3.fromRGB(132, 138, 146)
local BELL = Color3.fromRGB(92, 84, 80)
local GLASS = Color3.fromRGB(96, 150, 190)
local TOWER_RED = Color3.fromRGB(176, 66, 46)
local GRATE = Color3.fromRGB(98, 102, 108)
local CONCRETE = Color3.fromRGB(164, 161, 153)
local OLD_CONCRETE = Color3.fromRGB(138, 134, 124)
local RUST = Color3.fromRGB(120, 72, 48)
local YELLOW = Color3.fromRGB(232, 178, 48)
local WARM = Color3.fromRGB(255, 226, 176)
local BRASS = Color3.fromRGB(196, 152, 70)
local WOOD = Color3.fromRGB(150, 110, 72)
local SCREEN = Color3.fromRGB(16, 22, 30)
local GREEN = Color3.fromRGB(120, 230, 130)
local BLUEPRINT = Color3.fromRGB(34, 84, 150)

local function turn(degrees: number): CFrame
	return CFrame.Angles(0, math.rad(degrees), 0)
end

-- Places on the site ------------------------------------------------------------------

local PAD = CFrame.new(0, 0, 8) -- the middle of the launch pad, on the ground
local PAD_TOP = 3 -- how high the concrete is
-- The rocket's three parts, stacked on the mount's ring.
local ENGINE_AT = PAD * CFrame.new(0, 5.8, 0)
local HULL_AT = ENGINE_AT * CFrame.new(0, 13.8, 0)
local CAPSULE_AT = HULL_AT * CFrame.new(0, 46, 0)
-- And where they wait before that.
local ENGINE_YARD = CFrame.new(-39, 0, 12)
local HULL_YARD = CFrame.new(0, 7, 46)
local CAPSULE_YARD = CFrame.new(40, 0, -8)

local TOWER = PAD * CFrame.new(28, 0, 0)
local TOWER_BASE = -0.4 -- the lowest section starts inside its footing
local SECTIONS, SECTION_HEIGHT = 6, 11.5
local TOWER_TOP = TOWER_BASE + SECTIONS * SECTION_HEIGHT

local HUT = CFrame.new(-39, 0, -17)
local BUTTON_ROW = -44
local BUTTON_SPOTS = { -31, -20.5, -10, 10, 20.5, 31 } -- the path runs through the gap in the middle

-- A part nobody sees, for walking on or bumping into.
local function solid(parent: Instance, size: Vector3, cframe: CFrame)
	detail(parent, "Solid", size, cframe, STEEL, M.Metal, { Solid = true, Transparency = 1, Shadow = false })
end

local function blink(parent: Instance, cframe: CFrame)
	local lamp = detail(
		parent,
		"Beacon",
		Vector3.one * 0.9,
		cframe,
		Color3.fromRGB(255, 60, 44),
		M.Neon,
		{ Shape = Enum.PartType.Ball }
	)
	lamp:SetAttribute("Blink", true)
	WorldParts.light(lamp, Color3.fromRGB(255, 70, 50), 26, 1.6)
end

-- The rocket ----------------------------------------------------------------------------

local function engine(m: Instance, at: CFrame)
	place(m, "EngineSkirt", at, WHITE, M.SmoothPlastic)
	place(m, "EngineBands", at, DARK, M.Metal)
	place(m, "EngineFins", at, RED, M.SmoothPlastic)
	place(m, "EngineBells", at, BELL, M.Metal)
	solid(m, Vector3.new(8.6, 13.4, 8.6), at * CFrame.new(0, 7, 0))
	solid(m, Vector3.new(8.6, 13.4, 8.6), at * CFrame.new(0, 7, 0) * turn(45))
end

local function hull(m: Instance, at: CFrame)
	place(m, "HullShell", at, WHITE, M.SmoothPlastic)
	place(m, "HullBands", at, RED, M.SmoothPlastic)
	place(m, "HullTrim", at, DARK, M.Metal)
	for _, angle in { 0, 45 } do
		solid(m, Vector3.new(7.8, 46, 7.8), at * CFrame.new(0, 23, 0) * turn(angle))
	end
end

local function capsule(m: Instance, at: CFrame)
	place(m, "CapsuleShell", at, WHITE, M.SmoothPlastic)
	place(m, "CapsuleTip", at, RED, M.SmoothPlastic)
	place(m, "CapsuleTrim", at, DARK, M.Metal)
	place(m, "CapsuleGlass", at, GLASS, M.Glass)
	place(m, "CapsuleShield", at, DARK, M.Slate)
	for _, angle in { 0, 45 } do
		solid(m, Vector3.new(7.2, 14, 7.2), at * CFrame.new(0, 7, 0) * turn(angle))
	end
end

-- The groups ------------------------------------------------------------------------------

type Build = (m: Model, base: CFrame) -> ()
local GROUPS: { [string]: Build } = {}

function GROUPS.Ruin(m, base)
	place(m, "RuinConcrete", base * PAD, OLD_CONCRETE, M.Concrete)
	place(m, "RuinRebar", base * PAD, RUST, M.CorrodedMetal)
end

function GROUPS.Foundation(m, base)
	local at = base * PAD
	place(m, "PadSlab", at, CONCRETE, M.Concrete)
	place(m, "PadSteel", at, STEEL, M.Metal)
	place(m, "PadPaint", at, YELLOW, M.SmoothPlastic)
	place(m, "PadMount", at * CFrame.new(0, PAD_TOP, 0), TOWER_RED, M.Metal)
	place(m, "PadDeflector", at, RUST, M.CorrodedMetal)
	-- The octagon to walk on, cut into strips on each side of the flame trench.
	local height = PAD_TOP + 1
	local function strip(x0: number, x1: number, z0: number, z1: number)
		solid(
			m,
			Vector3.new(x1 - x0, height, z1 - z0),
			at * CFrame.new((x0 + x1) / 2, PAD_TOP - height / 2, (z0 + z1) / 2)
		)
	end
	strip(-4, 4, -20, -7)
	for _, side in { -1, 1 } do
		local edges = { 4, 8.3, 11.2, 14.1, 17, 20 }
		for i = 1, #edges - 1 do
			local a, b = edges[i], edges[i + 1]
			local reach = math.min(20, 28.3 - (a + b) / 2)
			strip(math.min(a * side, b * side), math.max(a * side, b * side), -reach, reach)
		end
	end
	-- The steps are walked up as a ramp.
	local ramp = Instance.new("WedgePart")
	ramp.Name = "Solid"
	ramp.Anchored = true
	ramp.Transparency = 1
	ramp.CanTouch = false
	ramp.CastShadow = false
	ramp.Size = Vector3.new(11, PAD_TOP, 5.2)
	ramp.CFrame = at * CFrame.new(0, PAD_TOP / 2, -22.6)
	ramp.Parent = m
	for _, angle in { 45, 135, 225, 315 } do
		solid(m, Vector3.new(4, 8, 3), at * turn(angle) * CFrame.new(8.6, PAD_TOP + 4, 0) * turn(90))
	end
end

-- The control room, with the rocket's plans on a table in front.
function GROUPS.Plans(m, base)
	local at = base * HUT
	place(m, "HutWalls", at, CONCRETE, M.Concrete)
	place(m, "HutRoof", at, DARK, M.Metal)
	place(m, "HutTrim", at, TOWER_RED, M.Metal)
	detail(
		m,
		"WindowGlass",
		Vector3.new(10.8, 4.4, 0.16),
		at * CFrame.new(-2.6, 5.3, -6.7),
		GLASS,
		M.Glass,
		{ Transparency = 0.55 }
	)
	solid(m, Vector3.new(19.4, 0.7, 17.4), at * CFrame.new(0, 0.35, -1))
	solid(m, Vector3.new(18, 9.6, 0.7), at * CFrame.new(0, 4.8, 6.7))
	solid(m, Vector3.new(0.7, 9.6, 14), at * CFrame.new(-8.7, 4.8, 0))
	solid(m, Vector3.new(0.7, 9.6, 14), at * CFrame.new(8.7, 4.8, 0))
	solid(m, Vector3.new(12.8, 9.6, 0.7), at * CFrame.new(-2.6, 4.8, -6.7))
	solid(m, Vector3.new(20, 0.6, 16), at * CFrame.new(0, 9.85, 0))

	local desk = at * CFrame.new(-2.6, 0.7, -3.6)
	place(m, "HutDesk", desk, DARK, M.Metal)
	solid(m, Vector3.new(11, 3.2, 3.2), desk * CFrame.new(0, 1.6, 0))
	local words = { "WEATHER\nCLEAR", "FUEL\nREADY", "ORBIT\nPLOTTED" }
	for i, text in words do
		local screen = detail(
			m,
			"DeskScreen",
			Vector3.new(2.8, 1.9, 0.06),
			desk * CFrame.new((i - 2) * 3.8, 5, -0.76),
			SCREEN,
			M.SmoothPlastic
		)
		local gui = WorldParts.surfaceScreen(screen, "Display", Enum.NormalId.Back)
		gui.MaxDistance = 60
		WorldParts.screenText(
			gui,
			"Label",
			text,
			UDim2.fromScale(0.08, 0.15),
			UDim2.fromScale(0.84, 0.7),
			GREEN,
			Enum.Font.Code
		)
	end
	local lamp =
		detail(m, "CeilingLamp", Vector3.new(6, 0.2, 1), at * CFrame.new(0, 9.4, 0), WARM, M.Neon, { Shadow = false })
	WorldParts.light(lamp, WARM, 22, 1)

	local dish = at * CFrame.new(-4.5, 10.15, 1.5)
	place(m, "DishStand", dish, STEEL, M.Metal)
	local bowl = place(m, "Dish", dish * CFrame.new(0, 4, 0), WHITE, M.SmoothPlastic)
	if bowl then
		bowl:SetAttribute("TurnAround", dish)
	end

	local table = base * CFrame.new(-19, 0, -30)
	place(m, "DraftTable", table, WOOD, M.Wood)
	solid(m, Vector3.new(8, 4, 3.4), table * CFrame.new(0, 2, 0.2))
	-- The sheet lies on the slanted top, drawn as lines.
	local sheet = detail(
		m,
		"Blueprint",
		Vector3.new(7, 0.06, 4.2),
		table * CFrame.new(0, 3.9, 0.1) * CFrame.Angles(-0.42, 0, 0) * CFrame.new(0, 0.2, 0.1),
		BLUEPRINT,
		M.SmoothPlastic
	)
	local gui = WorldParts.surfaceScreen(sheet, "Drawing", Enum.NormalId.Top)
	gui.LightInfluence = 0.7
	gui.MaxDistance = 70
	local function line(x: number, y: number, width: number, height: number, rotation: number?)
		local frame = Instance.new("Frame")
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.Position = UDim2.fromScale(x, y)
		frame.Size = UDim2.fromScale(width, height)
		frame.Rotation = rotation or 0
		frame.BackgroundColor3 = Color3.fromRGB(214, 232, 255)
		frame.BorderSizePixel = 0
		frame.Parent = gui
	end
	for i = 1, 6 do -- grid
		line(i / 7, 0.5, 0.002, 0.94)
	end
	for i = 1, 4 do
		line(0.5, i / 5, 0.96, 0.003)
	end
	line(0.42, 0.38, 0.5, 0.014) -- the rocket, lying down
	line(0.42, 0.62, 0.5, 0.014)
	line(0.17, 0.5, 0.008, 0.25)
	line(0.67, 0.5, 0.008, 0.25)
	line(0.745, 0.44, 0.17, 0.014, 26)
	line(0.745, 0.56, 0.17, 0.014, -26)
	line(0.17, 0.27, 0.1, 0.014, -45)
	line(0.17, 0.73, 0.1, 0.014, 45)
	WorldParts.screenText(
		gui,
		"Label",
		"ROCKET No. 1",
		UDim2.fromScale(0.58, 0.8),
		UDim2.fromScale(0.38, 0.14),
		Color3.fromRGB(214, 232, 255),
		Enum.Font.Code
	)
end

function GROUPS.Tower(m, base)
	local at = base * TOWER
	place(m, "TowerFooting", at, CONCRETE, M.Concrete)
	solid(m, Vector3.new(14.4, 0.8, 14.4), at * CFrame.new(0, 0.4, 0))
	for i = 0, SECTIONS - 1 do
		local bottom = at * CFrame.new(0, TOWER_BASE + i * SECTION_HEIGHT, 0)
		place(m, "TowerSection", bottom, if i % 2 == 0 then TOWER_RED else WHITE, M.Metal)
		place(m, "TowerLadder", bottom * CFrame.new(6, 0, 0), STEEL, M.Metal)
		if i > 0 then
			place(m, "TowerFloor", bottom, GRATE, M.Metal)
			solid(m, Vector3.new(11.8, 0.4, 11.8), bottom * CFrame.new(0, -0.2, 0))
		end
	end
	for _, x in { -5.5, 5.5 } do
		for _, z in { -5.5, 5.5 } do
			solid(m, Vector3.new(1, TOWER_TOP, 1), at * CFrame.new(x, TOWER_TOP / 2, z))
		end
	end
	local top = at * CFrame.new(0, TOWER_TOP, 0)
	place(m, "TowerFloor", top, GRATE, M.Metal)
	solid(m, Vector3.new(11.8, 0.4, 11.8), top * CFrame.new(0, -0.2, 0))
	place(m, "CraneMast", top, YELLOW, M.Metal)
	place(m, "CraneJib", top * turn(-52), YELLOW, M.Metal) -- swung aside, clear of the rocket's tip
	blink(m, top * CFrame.new(0, 17.9, 0))
	-- Rails at the front and back. The rocket side opens to the bridge and the
	-- other side to the ladder.
	for _, side in { -1, 1 } do
		place(m, "TowerRail", top * CFrame.new(0, 0, side * 5.8), YELLOW, M.Metal)
		solid(m, Vector3.new(11.6, 3.6, 0.3), top * CFrame.new(0, 1.8, side * 5.8))
		solid(m, Vector3.new(0.3, 3.6, 3.4), top * CFrame.new(-5.8, 1.8, side * 4.1))
		solid(m, Vector3.new(0.3, 3.6, 4.2), top * CFrame.new(5.8, 1.8, side * 3.7))
	end
	-- What players climb. The ladder and its cage are only for looks.
	local climb = Instance.new("TrussPart")
	climb.Name = "Ladder"
	climb.Anchored = true
	climb.CanTouch = false
	climb.Transparency = 1
	climb.CastShadow = false
	climb.Size = Vector3.new(2, 70, 2)
	climb.CFrame = at * CFrame.new(6.4, 0.8 + 35, 0)
	climb.Parent = m

	local bridge = top * CFrame.new(-6, 0, 0)
	-- Its own model, because it swings aside for a launch (LaunchStage).
	local arm = Instance.new("Model")
	arm.Name = "Arm"
	arm.Parent = m
	place(arm, "ArmBridge", bridge, TOWER_RED, M.Metal)
	place(arm, "ArmRoom", bridge, WHITE, M.SmoothPlastic)
	solid(arm, Vector3.new(16.6, 0.4, 5), bridge * CFrame.new(-8.3, -0.2, 0))
	for _, side in { -1, 1 } do
		solid(arm, Vector3.new(16.6, 7.6, 0.3), bridge * CFrame.new(-8.3, 3.8, side * 2.45))
	end
	-- Closes the open end, so nobody walks off while the capsule isn't there.
	solid(arm, Vector3.new(0.3, 7.6, 5), bridge * CFrame.new(-16.7, 3.8, 0))
	local lamp = detail(
		arm,
		"RoomLamp",
		Vector3.new(2.6, 0.16, 0.7),
		bridge * CFrame.new(-13.8, 7.9, 0),
		WARM,
		M.Neon,
		{ Shadow = false }
	)
	WorldParts.light(lamp, WARM, 16, 1)
end

function GROUPS.Fuel(m, base)
	local at = base * PAD
	for i, z in { 14, 25 } do
		local tank = at * CFrame.new(34, 0, z)
		place(m, "TankShell", tank, WHITE, M.SmoothPlastic)
		place(m, "TankSteel", tank, STEEL, M.Metal)
		solid(m, Vector3.new(6.6, 21, 6.6), tank * CFrame.new(0, 10.5, 0))
		local plate = detail(
			m,
			"TankSign",
			Vector3.new(3.6, 1.8, 0.1),
			tank * CFrame.new(0, 11.6, -4.12),
			if i == 1 then RED else BLUEPRINT,
			M.SmoothPlastic
		)
		local gui = WorldParts.surfaceScreen(plate, "Words", Enum.NormalId.Front)
		gui.LightInfluence = 0.8
		WorldParts.screenText(
			gui,
			"Label",
			if i == 1 then "FUEL" else "OXYGEN",
			UDim2.fromScale(0.06, 0.12),
			UDim2.fromScale(0.88, 0.76),
			WHITE,
			Enum.Font.FredokaOne
		)
	end
	place(m, "FuelLine", at, STEEL, M.Metal)
end

function GROUPS.EngineYard(m, base)
	local at = base * ENGINE_YARD
	place(m, "EngineCradle", at, YELLOW, M.Metal)
	engine(m, at * CFrame.new(0, 1.2, 0) * turn(20))
end

function GROUPS.EnginePad(m, base)
	engine(m, base * ENGINE_AT)
end

function GROUPS.HullYard(m, base)
	local at = base * HULL_YARD
	for _, x in { -16, 0, 16 } do
		local saddle = at * CFrame.new(x, -7, 0)
		place(m, "HullSaddle", saddle, YELLOW, M.Metal)
		solid(m, Vector3.new(2.2, 3, 12), saddle * CFrame.new(0, 1.5, 0))
	end
	hull(m, at * CFrame.new(-23, 0, 0) * CFrame.Angles(0, 0, math.rad(-90)))
end

function GROUPS.HullPad(m, base)
	hull(m, base * HULL_AT)
end

function GROUPS.CapsuleYard(m, base)
	local at = base * CAPSULE_YARD
	place(m, "CapsuleStand", at, YELLOW, M.Metal)
	capsule(m, at * CFrame.new(0, 1.6, 0))
end

function GROUPS.CapsulePad(m, base)
	capsule(m, base * CAPSULE_AT)
	blink(m, base * CAPSULE_AT * CFrame.new(0, 22.8, 0))
end

function GROUPS.StarChart(m, base)
	local at = base * CFrame.new(19, 0, -30)
	place(m, "StarGlobe", at, BRASS, M.Metal)
	solid(m, Vector3.new(2.4, 9, 2.4), at * CFrame.new(0, 4.5, 0))
	local function ball(name: string, size: number, offset: Vector3, color: Color3, material: Enum.Material)
		local part = detail(
			m,
			name,
			Vector3.one * size,
			at * CFrame.new(Vector3.new(0, 6.4, 0) + offset),
			color,
			material,
			{ Shape = Enum.PartType.Ball }
		)
		part:SetAttribute("TurnAround", at)
		return part
	end
	ball("ChartEarth", 1.9, Vector3.zero, Color3.fromRGB(70, 140, 210), M.SmoothPlastic)
	ball("ChartMoon", 0.6, Vector3.new(1.9, 0.4, 0), Color3.fromRGB(214, 212, 204), M.Slate)
	local star = ball("ChartStar", 0.36, Vector3.new(-1.5, 1.2, 1), WARM, M.Neon)
	WorldParts.light(star, WARM, 10, 0.8)
end

function GROUPS.PadLine(m, base)
	place(m, "PadLine", base * PAD, STEEL, M.Metal)
end

function GROUPS.Wiring(m, base)
	local at = base * PAD
	for _, x in { -25, 25 } do
		for _, z in { -25, 25 } do
			-- Four masts that all look at the rocket.
			local foot = (at * CFrame.new(x, 0, z)).Position
			local mast = CFrame.lookAt(foot, at.Position)
			place(m, "FloodMast", mast, STEEL, M.Metal)
			solid(m, Vector3.new(3, 26, 3), mast * CFrame.new(0, 13, 0))
			local lens = place(m, "FloodLens", mast, WARM, M.Neon)
			if lens then
				lens.CastShadow = false
				WorldParts.light(lens, WARM, 58, 1.7)
				CollectionService:AddTag(lens, "NightLight") -- on at night, and never struck by lightning
			end
		end
	end
	local bank = base * CFrame.new(-26, 0, 22) * turn(90)
	place(m, "PowerBank", bank, Color3.fromRGB(104, 124, 118), M.Metal)
	solid(m, Vector3.new(9.6, 7, 3.4), bank * CFrame.new(0, 3.5, 0))
	for _, side in { -1, 1 } do -- cables along the foot of the pad
		for i = 0, 1 do
			place(m, "CableRun", at * CFrame.new(side * 22.6, 0, -6 + i * 12), DARK, M.Rubber)
		end
	end
end

function GROUPS.Umbilicals(m, base)
	place(m, "Umbilicals", base * PAD, DARK, M.Rubber)
end

-- Earth and the first planet, for the end of a launch (LaunchSpace). Nobody sees
-- these until then. Both are measured from their own middle.
local EARTH_SIZE, PLANET_SIZE = 180, 50 -- radius, the same as in make-rocket-kit.py
local PAINTED_SIZE = 100 -- radius of the painted worlds; the film makes them bigger

local function buildSpace(): Folder
	local folder = Instance.new("Folder")
	folder.Name = "Space"
	local function globe(name: string, radius: number, color: Color3, material: Enum.Material): Model
		local model = Instance.new("Model")
		model.Name = name
		detail(
			model,
			"Globe",
			Vector3.one * radius * 2,
			CFrame.identity,
			color,
			material,
			{ Shape = Enum.PartType.Ball, Shadow = false }
		)
		model.WorldPivot = CFrame.identity
		model.Parent = folder
		return model
	end
	-- The painted worlds, once they are uploaded. Until then the plain ones do.
	local sea = Color3.fromRGB(32, 92, 168)
	local earth = globe("Earth", PAINTED_SIZE * 0.98, Color3.fromRGB(24, 58, 108), M.SmoothPlastic)
	if RocketKit.globe(earth, "EarthTile", PAINTED_SIZE) then
		earth:SetAttribute("Radius", PAINTED_SIZE)
	else
		-- The meshes are only the sides you see, so the balls inside them are smaller.
		earth:ClearAllChildren()
		local ball = Vector3.one * EARTH_SIZE * 1.94
		detail(
			earth,
			"Globe",
			ball,
			CFrame.identity,
			sea,
			M.SmoothPlastic,
			{ Shape = Enum.PartType.Ball, Shadow = false }
		)
		place(earth, "EarthSea", CFrame.identity, sea, M.SmoothPlastic)
		place(earth, "EarthLand", CFrame.identity, Color3.fromRGB(86, 134, 70), M.SmoothPlastic)
		local clouds = place(earth, "EarthClouds", CFrame.identity, Color3.fromRGB(244, 247, 250), M.SmoothPlastic)
		if clouds then
			clouds.Transparency = 0.2
		end
		earth:SetAttribute("Radius", EARTH_SIZE)
	end
	local planet = globe("Planet", PAINTED_SIZE * 0.98, Color3.fromRGB(96, 90, 108), M.Slate)
	if RocketKit.globe(planet, "VesperTile", PAINTED_SIZE) then
		planet:SetAttribute("Radius", PAINTED_SIZE)
		planet:SetAttribute("Painted", true)
	else
		planet:ClearAllChildren()
		local ball = Vector3.one * PLANET_SIZE * 1.9
		local stone = Color3.fromRGB(116, 104, 118)
		detail(planet, "Globe", ball, CFrame.identity, stone, M.Slate, { Shape = Enum.PartType.Ball, Shadow = false })
		place(planet, "PlanetRock", CFrame.identity, Color3.fromRGB(134, 122, 134), M.Slate)
		place(planet, "PlanetCrystals", CFrame.identity, Color3.fromRGB(110, 230, 255), M.Neon)
		planet:SetAttribute("Radius", PLANET_SIZE)
	end
	-- LaunchSpace makes the thin air around both out of this.
	place(folder, "Halo", CFrame.identity, Color3.new(1, 1, 1), M.Neon)
	for _, model in { earth, planet } do
		for _, part in model:GetChildren() do
			if part:IsA("BasePart") then
				part.CastShadow = false
			end
		end
	end
	return folder
end

-- The inside of the capsule, measured from the middle of its floor (LaunchCabin).
local function buildCabin(): Model
	local cabin = Instance.new("Model")
	cabin.Name = "Cabin"
	local at = CFrame.identity
	place(cabin, "CabinWall", at, Color3.fromRGB(138, 141, 142), M.SmoothPlastic)
	place(cabin, "CabinFrame", at, Color3.fromRGB(74, 80, 90), M.Metal)
	place(cabin, "CabinDash", at, Color3.fromRGB(46, 52, 62), M.SmoothPlastic)
	place(cabin, "CabinSeat", at, Color3.fromRGB(58, 62, 72), M.SmoothPlastic)
	place(cabin, "CabinStraps", at, Color3.fromRGB(214, 110, 40), M.SmoothPlastic)
	return cabin
end

-- The lander, the same as the one that waits on Vesper (PlanetBuilder), measured from
-- the ground between its feet. The film shows it on its way there.
local function buildLander(): Model
	local lander = Instance.new("Model")
	lander.Name = "Lander"
	local at, scale = CFrame.identity, Vector3.one
	PlanetKit.place(lander, "LanderHull", at, scale, Color3.fromRGB(232, 232, 240), M.SmoothPlastic)
	local steel, orange = Color3.fromRGB(92, 88, 118), Color3.fromRGB(206, 122, 58)
	-- The film's own pieces, so the ramp can move. Until all are uploaded it stays down.
	local parts: { [string]: Color3 } =
		{ LanderStruts = orange, LanderBands = steel, LanderRamp = orange, LanderTreads = steel }
	local ready = true
	for piece in parts do
		ready = ready and MeshAssets.kitPiece(piece, "Planet") ~= nil
	end
	if not ready then
		parts = { LanderLegs = orange, LanderTrim = steel }
	end
	for piece, color in parts do
		PlanetKit.place(lander, piece, at, scale, color, M.Metal)
	end
	-- The mouth of the engine. Without it you look right into the empty hull from behind.
	detail(
		lander,
		"LanderNozzle",
		Vector3.new(0.12, 4.2, 4.2),
		CFrame.new(0, 1.95, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(26, 25, 32),
		M.SmoothPlastic,
		{ Shape = Enum.PartType.Cylinder, Shadow = false }
	)
	PlanetKit.place(lander, "LanderGlass", at, scale, Color3.fromRGB(56, 90, 130), M.Glass)
	PlanetKit.place(lander, "LanderGlow", at, scale, Color3.fromRGB(255, 206, 130), M.Neon)
	return lander
end

-- What everyone sees the same ----------------------------------------------------------------

-- A step-on button with a sign behind it. RocketController fills in the sign and
-- the color for each player. `at` is the middle of the button on the ground.
local function button(folder: Instance, piece: Config.RocketPiece, at: CFrame)
	MeshKit.place(folder, "ButtonPad", at, DARK, M.Metal)
	local pad = detail(folder, "Button", Vector3.new(4.3, 0.24, 4.3), at * CFrame.new(0, 0.16, 0), STEEL, M.Neon)
	pad.Transparency = 0.15
	pad:SetAttribute("RocketPiece", piece.Id)
	local paint = WorldParts.surfaceScreen(pad, "Paint", Enum.NormalId.Top)
	paint.MaxDistance = 70
	WorldParts.screenText(
		paint,
		"Price",
		"",
		UDim2.fromScale(0.06, 0.25),
		UDim2.fromScale(0.88, 0.5),
		Color3.fromRGB(18, 22, 24),
		Enum.Font.FredokaOne
	)

	local post = at * CFrame.new(0, 0, 3.4)
	for _, x in { -3, 3 } do
		detail(
			folder,
			"SignPost",
			Vector3.new(0.4, 6.6, 0.4),
			post * CFrame.new(x, 3.3, 0.2),
			DARK,
			M.Metal,
			{ Solid = true }
		)
	end
	local board = detail(folder, "SignBoard", Vector3.new(7.4, 3.8, 0.3), post * CFrame.new(0, 4.9, 0), SCREEN, M.Metal)
	board:SetAttribute("RocketSign", piece.Id)
	detail(folder, "SignTrim", Vector3.new(7.6, 0.24, 0.44), post * CFrame.new(0, 6.9, 0), RED, M.Metal)
	detail(folder, "SignTrim", Vector3.new(7.6, 0.24, 0.44), post * CFrame.new(0, 2.9, 0), RED, M.Metal)
	local gui = WorldParts.surfaceScreen(board, "Display", Enum.NormalId.Front)
	gui.PixelsPerStud = 60
	gui.MaxDistance = 140
	local rows = {
		{ "Title", 0.07, 0.36, Enum.Font.FredokaOne },
		{ "Status", 0.46, 0.18, Enum.Font.GothamBold },
		{ "Price", 0.68, 0.24, Enum.Font.FredokaOne },
	} :: { { any } }
	for _, row in rows do
		WorldParts.screenText(
			gui,
			row[1],
			if row[1] == "Title" then piece.DisplayName:upper() else "",
			UDim2.fromScale(0.04, row[2]),
			UDim2.fromScale(0.92, row[3]),
			WHITE,
			row[4]
		)
	end
end

local function buildShared(folder: Folder, base: CFrame)
	local gate = base * CFrame.new(0, 0, -55)
	place(folder, "GateFrame", gate, TOWER_RED, M.Metal)
	for _, x in { -11, 11 } do
		solid(folder, Vector3.new(1.8, 16, 1.8), gate * CFrame.new(x, 8, 0))
	end
	local board = detail(
		folder,
		"GateBoard",
		Vector3.new(18, 4.4, 0.4),
		gate * CFrame.new(0, 13.9, -1),
		Color3.fromRGB(28, 40, 62),
		M.Metal
	)
	board:SetAttribute("RocketGate", true)
	local gui = WorldParts.surfaceScreen(board, "Display", Enum.NormalId.Front)
	gui.MaxDistance = 260
	local font = Enum.Font.FredokaOne
	WorldParts.screenText(
		gui,
		"Title",
		"LAUNCH SITE",
		UDim2.fromScale(0.05, 0.08),
		UDim2.fromScale(0.9, 0.54),
		WHITE,
		font
	)
	WorldParts.screenText(gui, "Progress", "", UDim2.fromScale(0.05, 0.64), UDim2.fromScale(0.9, 0.26), YELLOW, font)

	-- Posts around the site, with a gap at the gate.
	for i = 1, 35 do
		local angle = i * 10
		local at = base * turn(angle) * CFrame.new(0, 0, -57)
		if math.abs(math.sin(math.rad(angle))) * 57 > 14 or math.cos(math.rad(angle)) < 0 then
			place(folder, "Bollard", at, if i % 2 == 0 then RED else WHITE, M.SmoothPlastic)
			solid(folder, Vector3.new(1.2, 3.6, 1.2), at * CFrame.new(0, 1.8, 0))
		end
	end

	for i, piece in Config.Rocket.Pieces do
		local x = BUTTON_SPOTS[i]
		assert(x, "Config.Rocket has more pieces than the launch site has buttons")
		button(folder, piece, base * CFrame.new(x, 0, BUTTON_ROW + math.abs(x) * 0.1))
	end
end

function RocketBuilder.build(map: Instance)
	local spot = EarthShape.Sites.LaunchPad.Spot
	local ground = WorldParts.groundAt(spot.x, spot.z)
	local base = CFrame.lookAt(ground, Vector3.new(0, ground.Y, 0))

	local old = ReplicatedStorage:FindFirstChild("RocketSite")
	if old then
		old:Destroy()
	end
	local groups = Instance.new("Folder")
	groups.Name = "RocketSite"
	for _, name in Rocket.Groups do
		local model = Instance.new("Model")
		model.Name = name
		GROUPS[name](model, base)
		model.Parent = groups
	end
	buildSpace().Parent = groups
	buildCabin().Parent = groups
	buildLander().Parent = groups
	groups.Parent = ReplicatedStorage

	local folder = Instance.new("Folder")
	folder.Name = "LaunchSite"
	buildShared(folder, base)
	-- Where things are, for the launch.
	local bridge = base * TOWER * CFrame.new(-6, TOWER_TOP, 0)
	folder:SetAttribute("PadAt", base * PAD)
	folder:SetAttribute("RocketAt", base * ENGINE_AT)
	folder:SetAttribute("CapsuleAt", base * CAPSULE_AT)
	folder:SetAttribute("ArmHinge", bridge * CFrame.new(0, 0, -2.5))
	folder:SetAttribute("HatchAt", bridge * CFrame.new(-13.8, 3, 0))
	folder.Parent = map
end

return RocketBuilder
