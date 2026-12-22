--!strict
--[[
	MachineBuilder: the stations along the refinery belt, made from the
	mesh kit, from the hopper to the coin vault.

	The build functions make the parts that never change. The level functions
	at the bottom make what grows with upgrades: silos, motors, burners and
	crystals. RefineryBuilder calls both.

	`WhileWorking` marks effects that only run while there is ore to refine.
	`WhileBoosted` marks flames that only burn during Overdrive.
	`WorkColor` is the color a part glows in while working.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Layout = require(ReplicatedStorage.Shared.RefineryLayout)
local WayLights = require(ReplicatedStorage.Shared.WayLights)
local MeshKit = require(script.Parent.MeshKit)
local Upgrades = require(ReplicatedStorage.Shared.Upgrades)
local WorldParts = require(script.Parent.WorldParts)

local MachineBuilder = {}

local add = WorldParts.detail
local place = MeshKit.place
local spin = MeshKit.spin
local stopper = MeshKit.stopper

local METAL = Enum.Material.Metal
local PAINT = Enum.Material.SmoothPlastic
local NEON = Enum.Material.Neon

local STEEL = Color3.fromRGB(96, 102, 110)
local DARK = Color3.fromRGB(44, 46, 52)
local PALE = Color3.fromRGB(168, 173, 180)
local STAINLESS = Color3.fromRGB(196, 203, 209)
local HOPPER_PAINT = Color3.fromRGB(212, 156, 44)
local CRUSHER_PAINT = Color3.fromRGB(62, 98, 84)
local BRICK = Color3.fromRGB(142, 76, 56)
local GUNMETAL = Color3.fromRGB(78, 84, 94)
local BRASS = Color3.fromRGB(206, 160, 70)
local GOLD = Color3.fromRGB(255, 200, 70)
local YELLOW = Color3.fromRGB(226, 176, 44)
local BLACK = Color3.fromRGB(26, 26, 28)
local ORE = Color3.fromRGB(190, 120, 255)
local WORK_OFF = Color3.fromRGB(80, 66, 56)
MachineBuilder.WORK_OFF = WORK_OFF

local CYLINDER: WorldParts.DetailOptions = { Shape = Enum.PartType.Cylinder }
local HIDDEN: WorldParts.DetailOptions = { Transparency = 1 }
local BIG: MeshKit.Options = { Shadow = true }
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90))

local function turned(degrees: number): CFrame
	return CFrame.Angles(0, math.rad(degrees), 0)
end

local function onlyWhileWorking(instance: Instance)
	instance:SetAttribute("WhileWorking", true)
end

local function sparkle(parent: BasePart, name: string, color: Color3, rate: number, rise: number)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = name
	emitter.Texture = "rbxasset://textures/particles/fire_sparks_main.dds"
	emitter.Color = ColorSequence.new(color)
	emitter.LightEmission = 1
	emitter.Size = NumberSequence.new(0.4, 0)
	emitter.Lifetime = NumberRange.new(0.5, 1.1)
	emitter.Rate = rate
	emitter.Speed = NumberRange.new(2, 6)
	emitter.SpreadAngle = Vector2.new(55, 55)
	emitter.Acceleration = Vector3.new(0, rise, 0)
	emitter.Enabled = false
	emitter.Parent = parent
	onlyWhileWorking(emitter)
end

local function smoke(parent: BasePart, name: string, color: Color3, size: number, opacity: number, rise: number)
	local puff = Instance.new("Smoke")
	puff.Name = name
	puff.Color = color
	puff.Opacity = opacity
	puff.RiseVelocity = rise
	puff.Size = size
	puff.Enabled = false
	puff.Parent = parent
	onlyWhileWorking(puff)
end

local function workLight(parent: BasePart, name: string, color: Color3, range: number, brightness: number)
	local glow = Instance.new("PointLight")
	glow.Name = name
	glow.Color = color
	glow.Range = range
	glow.Brightness = brightness
	glow.Enabled = false
	glow.Parent = parent
	onlyWhileWorking(glow)
end

-- Enamel name plates on both ends of a machine, `reach` studs from its middle.
local function nameplates(
	parent: Instance,
	at: CFrame,
	y: number,
	reach: number,
	text: string,
	color: Color3,
	when: WayLights.When?
)
	for _, degrees in { 0, 180 } do
		local spot = at * turned(degrees) * CFrame.new(0, y, -reach)
		local board = add(parent, "MachineSign", Vector3.new(8.4, 1.8, 0.2), spot, BLACK, METAL)
		add(parent, "MachineSignTrim", Vector3.new(8.8, 2.2, 0.14), spot * CFrame.new(0, 0, 0.05), color, METAL)
		for _, x in { -3.9, 3.9 } do
			add(
				parent,
				"SignScrew",
				Vector3.new(0.1, 0.24, 0.24),
				spot * CFrame.new(x, 0, -0.12) * turned(90),
				PALE,
				METAL,
				CYLINDER
			)
		end
		local gui = WorldParts.surfaceScreen(board, "Sign", Enum.NormalId.Front)
		gui.LightInfluence = 0.3
		WorldParts.screenText(
			gui,
			"Label",
			text,
			UDim2.fromScale(0.1, 0.08),
			UDim2.fromScale(0.8, 0.84),
			color:Lerp(Color3.new(1, 1, 1), 0.35),
			Enum.Font.Oswald
		)
		if when then
			WayLights.mark(board, when, true)
		end
	end
end

-- Diagonal hazard paint across a face that looks along -Z.
local function hazard(parent: Instance, spot: CFrame, width: number, height: number)
	local count = math.floor(width / 0.8)
	for i = 1, count do
		add(
			parent,
			"HazardStripe",
			Vector3.new(width / count, height, 0.06),
			spot * CFrame.new((i - (count + 1) / 2) * width / count, 0, 0),
			if i % 2 == 0 then YELLOW else BLACK,
			PAINT
		)
	end
end

local function gauge(parent: Instance, at: CFrame)
	place(parent, "Gauge", at, BRASS, METAL)
	add(
		parent,
		"GaugeFace",
		Vector3.new(0.04, 0.84, 0.84),
		at * CFrame.new(0.07, 0, 0),
		Color3.fromRGB(236, 234, 224),
		PAINT,
		CYLINDER
	)
end

-- Stations -----------------------------------------------------------------------

function MachineBuilder.hopper(parent: Instance, base: CFrame)
	local at = base * CFrame.new(0, 0.1, Layout.HopperZ)
	local mouth = Layout.HopperMouthY
	place(parent, "HopperShell", at, HOPPER_PAINT, METAL, BIG)
	place(parent, "HopperFrame", at, STEEL, METAL, BIG)
	for _, x in { -5.9, 5.9 } do
		for _, z in { -5.2, 5.2 } do
			stopper(parent, "HopperFrame", STEEL, Vector3.new(1.2, 12, 1.2), at * CFrame.new(x, 6, z))
		end
	end
	-- Ore heaped inside. The client raises it as storage fills up.
	add(
		parent,
		"HopperFill",
		Vector3.new(4.4, 0.6, 4.4),
		base * CFrame.new(0, mouth - 4, Layout.HopperZ),
		ORE,
		NEON,
		{ Transparency = 0.1 }
	)
	for _, side in { -1, 1 } do
		gauge(parent, at * CFrame.new(side * 6.55, 5.4, -5.2) * turned(if side > 0 then 0 else 180))
	end
	nameplates(parent, at, 12.4, 6.75, "ORE DROP", Config.Upgrades.RefineryStorage.Color, "Carrying")
end

-- The pipe that beacon ore drops out of. It hangs from the steel frame.
function MachineBuilder.chute(parent: Instance, base: CFrame)
	local chute = base * CFrame.new(0, Layout.PortalY, Layout.HopperZ)
	place(parent, "OreChute", chute, STAINLESS, METAL, BIG)
	add(
		parent,
		"ChuteGlow",
		Vector3.new(0.2, 3.6, 3.6),
		chute * CFrame.new(0, 0.1, 0) * UPRIGHT,
		Config.Upgrades.RefineryStorage.Color,
		NEON,
		{ Shape = Enum.PartType.Cylinder, Transparency = 0.2 }
	)
end

function MachineBuilder.crusher(parent: Instance, base: CFrame)
	local at = base * CFrame.new(0, 0.1, Layout.CrusherZ)
	place(parent, "CrusherBody", at, CRUSHER_PAINT, METAL, BIG)
	for _, side in { -1, 1 } do
		stopper(parent, "CrusherBody", CRUSHER_PAINT, Vector3.new(4.4, 12.6, 10.8), at * CFrame.new(side * 6.4, 6.3, 0))
	end
	for k, z in { -2.3, 2.3 } do
		local pivot = at * CFrame.new(0, 7.1, z)
		local roller = place(parent, "CrusherRoller", pivot, PALE, METAL)
		if roller then
			spin(roller, pivot, if k == 1 then -4 else 4)
		end
	end
	for _, turn in { 0, 180 } do
		hazard(parent, at * turned(turn) * CFrame.new(0, 8.3, -5.2), 9, 0.7)
	end
	for _, side in { -1, 1 } do
		gauge(parent, at * CFrame.new(side * 8.7, 8.8, -3.4) * turned(if side > 0 then 0 else 180))
	end
	local dust = add(parent, "CrusherDust", Vector3.new(4, 0.4, 4), at * CFrame.new(0, 4.4, 0), DARK, PAINT, HIDDEN)
	sparkle(dust, "Sparks", ORE, 16, -22)
	smoke(dust, "Dust", Color3.fromRGB(150, 142, 150), 3, 0.08, 1)
	nameplates(parent, at, 11.4, 5.7, "CRUSHER", Config.Upgrades.RefinerySpeed.Color)
end

-- Washer: sprays the crushed ore clean. One more water tank per level.
function MachineBuilder.washer(parent: Instance, base: CFrame, level: number)
	local at = base * CFrame.new(0, 0.1, Layout.WasherZ)
	local color = Config.Upgrades.Washer.Color
	place(parent, "WasherBody", at, Color3.fromRGB(58, 98, 128), METAL, BIG)
	place(parent, "WasherPipes", at, STAINLESS, METAL, BIG)
	for _, side in { -1, 1 } do
		stopper(parent, "WasherBody", STEEL, Vector3.new(4.2, 8, 9.8), at * CFrame.new(side * 6.3, 4, 0))
		gauge(parent, at * CFrame.new(side * 8, 6.9, -4.1) * turned(if side > 0 then 0 else 180))
		add(
			parent,
			"WasherBand",
			Vector3.new(0.1, 0.5, 9),
			at * CFrame.new(side * 7.96, 0.95, 0),
			color:Lerp(DARK, 0.2),
			PAINT
		)
	end
	-- Tanks stand in a row on top of the drum's deck, full of water.
	for i = 1, level - 1 do
		local side = if i % 2 == 0 then -1 else 1
		local x = side * (1.6 + math.floor((i - 1) / 2) * 2.7)
		local tank = at * CFrame.new(if level == 2 then 0 else x, 15.2, 0)
		add(
			parent,
			"WasherTank",
			Vector3.new(2.6, 2.1, 2.1),
			tank * UPRIGHT,
			color:Lerp(Color3.fromRGB(180, 220, 235), 0.4),
			Enum.Material.Glass,
			{ Shape = Enum.PartType.Cylinder, Transparency = 0.25 }
		)
		for _, y in { -1.4, 1.4 } do
			add(
				parent,
				"WasherTankCap",
				Vector3.new(0.3, 2.4, 2.4),
				tank * CFrame.new(0, y, 0) * UPRIGHT,
				STAINLESS,
				METAL,
				CYLINDER
			)
		end
	end
	local spray = add(parent, "WasherSpray", Vector3.new(6, 0.4, 6), at * CFrame.new(0, 6.6, 0), DARK, PAINT, HIDDEN)
	sparkle(spray, "Drops", Color3.fromRGB(170, 215, 240), 40, -45)
	smoke(spray, "Mist", Color3.fromRGB(215, 232, 240), 3, 0.1, 1)
	-- Wet floor on both sides.
	for _, side in { -1, 1 } do
		place(
			parent,
			"Stain",
			at * CFrame.new(side * 10.4, 0.08, 1) * turned(side * 70),
			Color3.fromRGB(70, 88, 100),
			Enum.Material.Glass,
			{ Scale = Vector3.new(0.45, 1, 0.5), Transparency = 0.45 }
		)
	end
	nameplates(parent, at, 11.4, 5.2, "WASHER", color)
end

-- Press: stamps what the belt brings into heavy bars. It gets more gold with each level.
function MachineBuilder.press(parent: Instance, base: CFrame, level: number)
	local at = base * CFrame.new(0, 0.1, Layout.PressZ)
	local color = Config.Upgrades.Press.Color
	local t = (level - 1) / math.max(1, Upgrades.maxLevel("Press") - 1)
	place(parent, "PressBody", at, Color3.fromRGB(150, 98, 44):Lerp(GOLD, t * 0.6), METAL, BIG)
	for _, x in { -5.8, 5.8 } do
		stopper(parent, "PressBody", STEEL, Vector3.new(2.6, 14, 9.2), at * CFrame.new(x, 7, 0))
	end
	-- The head stamps while the refinery works.
	local head = place(parent, "PressHead", at * CFrame.new(0, 6.6, 0), STAINLESS, METAL, BIG)
	if head then
		MeshKit.glide(head, base, Vector3.new(0, 1.7, 0), Vector3.new(0, 1.6, 0))
		MeshKit.glideWhileWorking(head)
	end
	for _, turn in { 0, 180 } do
		hazard(parent, at * turned(turn) * CFrame.new(0, 14.1, -4.86), 13, 0.5)
	end
	for _, side in { -1, 1 } do
		gauge(parent, at * CFrame.new(side * 7.35, 15.4, 2.6) * turned(if side > 0 then 0 else 180))
		-- A pressure lamp per level on each side of the crown.
		for i = 1, level - 1 do
			local lamp = add(
				parent,
				"PressLamp",
				Vector3.new(0.3, 0.7, 0.7),
				at * CFrame.new(side * 7.35, 15.4, 1 - i * 1),
				WORK_OFF,
				NEON,
				CYLINDER
			)
			lamp:SetAttribute("WorkColor", color)
		end
	end
	local sparks = add(parent, "PressSparks", Vector3.new(4, 0.3, 4), at * CFrame.new(0, 4.3, 0), DARK, PAINT, HIDDEN)
	sparkle(sparks, "Sparks", color, 18, -20)
	nameplates(parent, at, 15.6, 4.9, "PRESS", color)
end

-- Sorter: a magnet belt lifts rich ore off the line and drops it into the bins,
-- which hold more with each level.
function MachineBuilder.sorter(parent: Instance, base: CFrame, level: number)
	local at = base * CFrame.new(0, 0.1, Layout.SorterZ)
	local color = Config.Upgrades.Sorter.Color
	local t = (level - 1) / math.max(1, Upgrades.maxLevel("Sorter") - 1)
	place(parent, "SorterBody", at, Color3.fromRGB(92, 78, 120), METAL, BIG)
	place(parent, "SorterLoop", at, Color3.fromRGB(40, 40, 44), PAINT, BIG)
	for _, z in { -2.3, 2.3 } do
		local pivot = at * CFrame.new(0, 10.6, z)
		local drum = place(parent, "SorterDrum", pivot, STAINLESS, METAL)
		if drum then
			spin(drum, pivot, 2.4)
		end
	end
	for _, side in { -1, 1 } do
		stopper(parent, "SorterBody", STEEL, Vector3.new(3.8, 8, 8.2), at * CFrame.new(side * 6.2, 4, 0))
		gauge(parent, at * CFrame.new(side * 7.95, 7.2, 2.6) * turned(if side > 0 then 0 else 180))
		-- Under the ends of the magnet's gantry.
		local bin = base * CFrame.new(side * 9.8, 0.1, Layout.WorkZ.Sorter)
		place(parent, "SorterBin", bin, color:Lerp(DARK, 0.35), METAL, { Solid = true, Shadow = true })
		place(
			parent,
			"SorterNuggets",
			bin * CFrame.new(0, 0.6 + t * 1.3, 0) * turned(side * 90 + 90),
			GOLD:Lerp(ORE, 0.25),
			METAL,
			{ Scale = Vector3.new(0.95, 0.8 + t * 0.6, 0.95) }
		)
	end
	-- A row of scanner eyes on both ends. Each level lights more of them.
	for _, turn in { 0, 180 } do
		for i = 1, 6 do
			if i > level then
				break
			end
			local eye = add(
				parent,
				"SorterEye",
				Vector3.new(0.1, 0.5, 0.5),
				at * turned(turn) * CFrame.new(-3.25 + (i - 1) * 1.3, 6.72, -3.95) * UPRIGHT,
				WORK_OFF,
				NEON,
				CYLINDER
			)
			eye:SetAttribute("WorkColor", color)
		end
	end
	local glow = add(parent, "SorterGlow", Vector3.new(6, 0.3, 6), at * CFrame.new(0, 7, 0), DARK, PAINT, HIDDEN)
	workLight(glow, "WorkLight", color, 12, 1.2)
	sparkle(glow, "Glitter", color, 12, -8)
	nameplates(parent, at, 9.3, 4.2, "SORTER", color)
end

-- Belt motor: drives the line. One more motor on its deck per level.
function MachineBuilder.beltMotor(parent: Instance, base: CFrame, level: number)
	local at = base * CFrame.new(0, 0.1, Layout.BeltMotorZ)
	local color = Config.Upgrades.BeltMotor.Color
	place(parent, "BeltMotorBody", at, Color3.fromRGB(72, 104, 66), METAL, BIG)
	for _, side in { -1, 1 } do
		stopper(parent, "BeltMotorBody", STEEL, Vector3.new(3.4, 8, 6.6), at * CFrame.new(side * 6, 4, 0))
		local hub = at * CFrame.new(side * 8.5, 3.2, -1)
		local wheel = place(parent, "Flywheel", hub, color:Lerp(DARK, 0.25), METAL, BIG)
		if wheel then
			spin(wheel, hub, 5)
		end
		local top = at * CFrame.new(side * 8.2, 6.2, 1.5)
		local sprocket = place(parent, "DriveSprocket", top, BRASS, METAL)
		if sprocket then
			spin(sprocket, top, 7)
		end
		place(parent, "DriveChain", hub * CFrame.new(side * -0.3, 0, 0), DARK, METAL)
		gauge(parent, at * CFrame.new(side * 7.5, 6.6, -1.6) * turned(if side > 0 then 0 else 180))
	end
	local count = level - 1
	for i = 1, count do
		local spot = at * CFrame.new((i - (count + 1) / 2) * 3, 8.85, 0)
		place(parent, "MotorUnit", spot, color:Lerp(STEEL, 0.3), METAL, BIG)
		local lamp = add(
			parent,
			"MotorLamp",
			Vector3.new(0.16, 0.4, 0.4),
			spot * CFrame.new(0, 0.15, -3.33) * turned(90),
			WORK_OFF,
			NEON,
			CYLINDER
		)
		lamp:SetAttribute("WorkColor", color)
	end
	nameplates(parent, at, 7.4, 3.6, "BELT MOTOR", color)
end

-- Overdrive engine: a big engine over the belt. Flames shoot from its exhausts
-- during Overdrive. One more gas tank per level.
function MachineBuilder.engine(parent: Instance, base: CFrame, level: number)
	local at = base * CFrame.new(0, 0.1, Layout.EngineZ)
	local color = Config.Upgrades.OverdriveEngine.Color
	place(parent, "EngineBody", at, Color3.fromRGB(150, 44, 38), METAL, BIG)
	place(parent, "EnginePipes", at, STAINLESS, METAL, BIG)
	for _, side in { -1, 1 } do
		stopper(parent, "EngineBody", STEEL, Vector3.new(3.4, 8, 6.6), at * CFrame.new(side * 6.6, 4, 0))
		local hub = at * CFrame.new(side * 6.5, 10, 0)
		local fan = place(parent, "TurbineFan", hub * turned(if side > 0 then 0 else 180), STAINLESS, METAL)
		if fan then
			spin(fan, hub, 14)
		end
		local mouth = add(
			parent,
			"EngineFlame",
			Vector3.new(0.6, 0.2, 0.6),
			at * CFrame.new(side * 7.4, 17.1, side * 3),
			DARK,
			PAINT,
			HIDDEN
		)
		smoke(mouth, "Exhaust", Color3.fromRGB(90, 90, 96), 1.5, 0.08, 5)
		local fire = Instance.new("Fire")
		fire.Size = 5
		fire.Heat = 14
		fire.Color = Config.Overdrive.Color
		fire.SecondaryColor = color
		fire.Enabled = false
		fire:SetAttribute("WhileBoosted", true)
		fire.Parent = mouth
		gauge(parent, at * CFrame.new(side * 7.8, 7.6, 2.4) * turned(if side > 0 then 0 else 180))
	end
	for i = 1, level - 1 do
		local side = if i % 2 == 1 then 1 else -1
		local foot = at * CFrame.new(side * 7.6, 1.05, if i <= 2 then -1.2 else 1.2)
		place(parent, "BoostTank", foot, color:Lerp(Color3.fromRGB(60, 90, 200), 0.7), METAL, BIG)
		local band = add(
			parent,
			"TankBand",
			Vector3.new(0.5, 1.54, 1.54),
			foot * CFrame.new(0, 2, 0) * UPRIGHT,
			WORK_OFF,
			NEON,
			CYLINDER
		)
		band:SetAttribute("WorkColor", color)
	end
	nameplates(parent, at, 7.7, 3.7, "OVERDRIVE", color)
end

function MachineBuilder.smelter(parent: Instance, base: CFrame)
	local at = base * CFrame.new(0, 0.1, Layout.SmelterZ)
	place(parent, "SmelterBody", at, BRICK, Enum.Material.Brick, BIG)
	place(parent, "SmelterFrame", at, DARK, METAL, BIG)
	for _, side in { -1, 1 } do
		stopper(parent, "SmelterBody", BRICK, Vector3.new(4.4, 13, 11), at * CFrame.new(side * 6.5, 6.5, 0))
		-- A round hatch on each side with the fire behind its grate.
		local door = at * CFrame.new(side * 7.85, 5.6, 0) * turned(if side > 0 then 0 else 180)
		place(parent, "FurnaceDoor", door, DARK, METAL)
		add(parent, "SmelterGlow", Vector3.new(0.3, 3.3, 3.3), door * CFrame.new(0.06, 0, 0), WORK_OFF, NEON, CYLINDER)
		gauge(parent, at * CFrame.new(side * 8.95, 6.8, 4.6) * turned(if side > 0 then 0 else 180))
		-- Hot strips along the inside of the tunnel.
		add(parent, "SmelterGlow", Vector3.new(0.16, 0.5, 9.4), at * CFrame.new(side * 4.36, 4.9, 0), WORK_OFF, NEON)
	end
	add(parent, "SmelterGlow", Vector3.new(3.4, 0.16, 9.4), at * CFrame.new(0, 7.72, 0), WORK_OFF, NEON)

	-- Ladle of molten metal under the fume hood. The duct runs to the stack.
	local ladle = at * CFrame.new(0, 13.3, 0)
	place(parent, "Crucible", ladle, Color3.fromRGB(86, 74, 68), Enum.Material.CorrodedMetal, BIG)
	local melt = add(
		parent,
		"SmelterGlow",
		Vector3.new(0.3, 4.6, 4.6),
		ladle * CFrame.new(0, 3.75, 0) * UPRIGHT,
		WORK_OFF,
		NEON,
		CYLINDER
	)
	sparkle(melt, "Embers", Color3.fromRGB(255, 170, 70), 14, 4)
	workLight(melt, "MeltLight", Color3.fromRGB(255, 150, 70), 24, 1.6)
	local hood = at * CFrame.new(0, 19.9, 0)
	place(parent, "FumeHood", hood, STEEL, METAL, BIG)
	for _, x in { -5, 5 } do
		for _, z in { -4, 4 } do
			add(parent, "HoodRod", Vector3.new(0.16, 12, 0.16), hood * CFrame.new(x, 6.4, z), DARK, METAL)
		end
	end
	local duct = at * CFrame.new(0, 29.3, 0) * turned(-90)
	place(parent, "DuctElbow", duct, PALE, METAL)
	local run = Layout.Width / 2 - 3
	for i = 1, 5 do
		place(
			parent,
			"DuctStraight",
			duct * CFrame.new(0, 0, 3 + (i - 0.5) * run / 5),
			PALE,
			METAL,
			{ Scale = Vector3.new(1, 1, run / 50) }
		)
	end

	local heart = add(parent, "SmelterHeart", Vector3.new(1, 1, 1), at * CFrame.new(0, 6, 0), DARK, PAINT, HIDDEN)
	workLight(heart, "FurnaceLight", Color3.fromRGB(255, 130, 60), 22, 2.4)
	nameplates(parent, at, 11.4, 5.75, "SMELTER", Config.Upgrades.Smelter.Color)
end

function MachineBuilder.polisher(parent: Instance, base: CFrame)
	local at = base * CFrame.new(0, 0.1, Layout.PolisherZ)
	local color = Config.Upgrades.Polisher.Color
	place(parent, "PolisherBody", at, STAINLESS, METAL, BIG)
	for k, z in { -2, 2 } do
		local pivot = at * CFrame.new(0, 5.9, z)
		local brush = place(parent, "BrushRoller", pivot, color:Lerp(DARK, 0.25), Enum.Material.Fabric)
		if brush then
			spin(brush, pivot, if k == 1 then -9 else 9)
		end
	end
	for _, side in { -1, 1 } do
		stopper(parent, "PolisherBody", STAINLESS, Vector3.new(4, 9, 9.8), at * CFrame.new(side * 6.2, 4.5, 0))
		add(
			parent,
			"PolisherBand",
			Vector3.new(0.1, 0.5, 9.4),
			at * CFrame.new(side * 8.02, 7.7, 0),
			color:Lerp(DARK, 0.2),
			PAINT
		)
		-- Water tanks on the roof, and a pump that feeds them.
		local tank = at * CFrame.new(side * 4.6, 9.8, 0) * turned(if side > 0 then 0 else 180)
		place(parent, "TankFrame", tank, PALE, METAL)
		add(
			parent,
			"TankGlass",
			Vector3.new(4.1, 3.2, 3.2),
			tank * CFrame.new(0, 2.6, 0) * UPRIGHT,
			Color3.fromRGB(190, 225, 235),
			Enum.Material.Glass,
			{ Shape = Enum.PartType.Cylinder, Transparency = 0.6 }
		)
		add(
			parent,
			"TankWater",
			Vector3.new(3, 2.9, 2.9),
			tank * CFrame.new(0, 2.05, 0) * UPRIGHT,
			color:Lerp(Color3.fromRGB(40, 120, 150), 0.4),
			Enum.Material.Glass,
			{ Shape = Enum.PartType.Cylinder, Transparency = 0.25 }
		)
		local pump = at * CFrame.new(side * 9.75, 0, 4.7) * turned(if side > 0 then 180 else 0)
		place(parent, "PumpSkid", pump, Color3.fromRGB(56, 96, 126), METAL, BIG)
		stopper(parent, "PumpSkid", Color3.fromRGB(56, 96, 126), Vector3.new(3, 4, 6), pump * CFrame.new(0, 2, 0))
	end
	local mist = add(parent, "PolisherMist", Vector3.new(4, 0.4, 5), at * CFrame.new(0, 4, 0), DARK, PAINT, HIDDEN)
	sparkle(mist, "Glitter", color, 14, 0)
	smoke(mist, "Steam", Color3.fromRGB(225, 240, 245), 3, 0.1, 2)
	nameplates(parent, at, 9, 5.35, "POLISHER", color)
end

function MachineBuilder.vault(plot: Model, parent: Instance, base: CFrame, trim: Color3)
	local at = base * CFrame.new(0, 0.1, Layout.VaultZ)
	add(plot, "CoinVault", Vector3.new(14, 9.6, 6.8), at * CFrame.new(0, 5, 0), GUNMETAL, METAL, { Solid = true })
	place(parent, "VaultBody", at, GUNMETAL:Lerp(PALE, 0.25), METAL, BIG)
	add(parent, "VaultMouth", Vector3.new(7.2, 4.8, 0.2), at * CFrame.new(0, 4.6, 3.42), BLACK, PAINT)
	-- Round safe door on the front. Its wheel turns while coins come in.
	local door = at * CFrame.new(0, 5, -3.45) * turned(90)
	place(parent, "VaultDoor", door, BRASS, METAL, BIG)
	local wheelAt = door * CFrame.new(1.25, 0, 0)
	local wheel = place(parent, "VaultWheel", wheelAt, DARK, METAL)
	if wheel then
		spin(wheel, wheelAt, 1.2)
	end
	for i, spot in
		{ Vector3.new(-9.6, 0, -1.5), Vector3.new(9.8, 0, -2.2), Vector3.new(-9.9, 0, 3), Vector3.new(10, 0, 2.6) }
	do
		place(parent, "CoinStack", at * CFrame.new(spot) * turned(i * 80), GOLD, METAL)
	end
	for _, side in { -1, 1 } do
		-- Warning lamps that light up while coins come in.
		local lamp = add(
			parent,
			"WorkLamp",
			Vector3.new(0.9, 0.9, 0.9),
			at * CFrame.new(side * 6.6, 10.9, -3) * UPRIGHT,
			WORK_OFF,
			NEON,
			CYLINDER
		)
		lamp:SetAttribute("WorkColor", GOLD)
		workLight(lamp, "WorkLight", GOLD, 16, 1)
		add(parent, "VaultStripe", Vector3.new(0.1, 0.6, 6.6), at * CFrame.new(side * 7.02, 7.3, 0), trim, PAINT)
	end
end

-- Machinery that grows with levels ------------------------------------------------

-- Storage: one more silo beside the hopper per level.
function MachineBuilder.silos(parent: Instance, base: CFrame, level: number)
	local color = Config.Upgrades.RefineryStorage.Color
	local spots = {
		Vector3.new(-24, 0, 44),
		Vector3.new(24, 0, 44),
		Vector3.new(-24, 0, 35.5),
		Vector3.new(24, 0, 35.5),
		Vector3.new(-24, 0, 27),
	}
	for i = 1, math.min(level - 1, #spots) do
		local at = base * CFrame.new(spots[i]) * CFrame.new(0, 0.1, 0)
		place(parent, "Silo", at, STAINLESS, METAL, BIG)
		add(
			parent,
			"SiloStop",
			Vector3.new(18, 6.4, 6.4),
			at * CFrame.new(0, 9, 0) * UPRIGHT,
			STAINLESS,
			PAINT,
			{ Shape = Enum.PartType.Cylinder, Solid = true, Transparency = 1, Shadow = false }
		)
		add(
			parent,
			"SiloBand",
			Vector3.new(0.7, 6.86, 6.86),
			at * CFrame.new(0, 14.2, 0) * UPRIGHT,
			color:Lerp(DARK, 0.2),
			PAINT,
			CYLINDER
		)
		-- A level glass that shows the ore inside, facing the belt.
		local inward = if spots[i].X < 0 then 1 else -1
		add(parent, "SiloGlass", Vector3.new(0.3, 6.6, 1), at * CFrame.new(inward * 3.25, 10, 0), DARK, METAL)
		add(parent, "SiloOre", Vector3.new(0.34, 5.6, 0.6), at * CFrame.new(inward * 3.27, 9.7, 0), ORE, NEON)
	end
	-- Feed pipes to the hopper, once there is a silo to feed them.
	for _, side in { -1, 1 } do
		if level >= (if side < 0 then 2 else 3) then
			place(
				parent,
				"DuctStraight",
				base * CFrame.new(side * 13.6, 13.6, Layout.HopperZ + 2.4) * turned(90),
				PALE,
				METAL,
				{ Scale = Vector3.new(0.4, 0.4, 1.48) }
			)
		end
	end
end

-- Speed: one more motor on the crusher per level, and painted flywheels.
function MachineBuilder.motors(parent: Instance, base: CFrame, level: number)
	local color = Config.Upgrades.RefinerySpeed.Color
	local at = base * CFrame.new(0, 0.1, Layout.CrusherZ)
	for i = 1, level - 1 do
		local column = (i - 1) % 4
		local back = i <= 4
		local spot = at
			* CFrame.new(-5.7 + column * 3.8, 12.65, if back then 2.7 else -2.7)
			* turned(if back then 0 else 180)
		place(parent, "MotorUnit", spot, color:Lerp(DARK, if i % 2 == 0 then 0.35 else 0.15), METAL, BIG)
		local pivot = spot * CFrame.new(0, 1.5, 1.75) * turned(90)
		local fan =
			place(parent, "FanBlades", pivot * turned(-90), PALE, METAL, { Scale = Vector3.new(0.54, 0.54, 0.6) })
		if fan then
			spin(fan, pivot, 12)
		end
	end
	for _, side in { -1, 1 } do
		local pivot = at * CFrame.new(side * 9.5, 7.1, 2.3)
		local wheel =
			place(parent, "Flywheel", pivot, if level >= 7 then GOLD elseif level >= 4 then color else STEEL, METAL)
		if wheel then
			spin(wheel, pivot, side * 4)
		end
	end
end

-- The furnace burns hotter with each level: dull red, then orange, then near white.
function MachineBuilder.heat(level: number): Color3
	local t = (level - 1) / math.max(1, Upgrades.maxLevel("Smelter") - 1)
	local red = Color3.fromRGB(205, 60, 35)
	local orange = Color3.fromRGB(255, 150, 45)
	local white = Color3.fromRGB(255, 236, 170)
	return if t < 0.5 then red:Lerp(orange, t * 2) else orange:Lerp(white, t * 2 - 1)
end

-- Smelter: one more roof burner per level.
function MachineBuilder.burners(parent: Instance, base: CFrame, level: number)
	local heat = MachineBuilder.heat(level)
	local at = base * CFrame.new(0, 13.4, Layout.SmelterZ)
	for i = 1, level - 1 do
		local side = if i % 2 == 0 then -1 else 1
		local z = ({ 0, 4, -4 })[math.ceil(i / 2)]
		local spot = at * CFrame.new(side * 5.4, 0, z) * turned(if side > 0 then 0 else 180)
		place(parent, "Burner", spot, if level >= 5 then BRASS else STEEL, METAL)
		local flame = add(
			parent,
			"BurnerFlame",
			Vector3.new(0.4, 1.4, 1.4),
			spot * CFrame.new(0, 2.9, 0) * UPRIGHT,
			WORK_OFF,
			NEON,
			CYLINDER
		)
		flame:SetAttribute("WorkColor", heat)
		local fire = Instance.new("Fire")
		fire.Name = "Flame"
		fire.Size = 3
		fire.Heat = 7
		fire.Color = heat
		fire.SecondaryColor = Color3.fromRGB(255, 200, 120)
		fire.Enabled = false
		fire.Parent = flame
		onlyWhileWorking(fire)
	end
end

-- Polisher: one more turning crystal in the row on its roof per level.
function MachineBuilder.crystals(parent: Instance, base: CFrame, level: number)
	local color = Config.Upgrades.Polisher.Color
	local count = level - 1
	for i = 1, count do
		local z = (i - (count + 1) / 2) * 1.9
		local size = 1 + level * 0.08
		local at = base * CFrame.new(0, 13, Layout.PolisherZ + z)
		add(
			parent,
			"CrystalStand",
			Vector3.new(1.6, 0.7, 0.7),
			at * CFrame.new(0, -1.9, 0) * UPRIGHT,
			STEEL,
			METAL,
			CYLINDER
		)
		add(
			parent,
			"CrystalCup",
			Vector3.new(0.2, 1.3, 1.3),
			at * CFrame.new(0, -1.05, 0) * UPRIGHT,
			BRASS,
			METAL,
			CYLINDER
		)
		add(
			parent,
			"CrystalCore",
			Vector3.new(0.5, 0.9, 0.5) * size,
			at * CFrame.new(0, 0.25, 0),
			color:Lerp(Color3.new(1, 1, 1), 0.3),
			NEON
		)
		-- Spinners turn around their pivot's X axis, so point that axis up.
		local crystal = place(
			parent,
			"Crystal",
			at * CFrame.new(0, 0.25, 0),
			color:Lerp(Color3.fromRGB(40, 130, 150), 0.25),
			Enum.Material.Glass,
			{ Scale = Vector3.one * size, Transparency = 0.25 }
		)
		if crystal then
			crystal.Reflectance = 0.15
			spin(crystal, at * UPRIGHT, 2)
		end
	end
end

return MachineBuilder
