--!strict
--[[
	DroneDecor: what is added on top of a mining drone's painted model.

	Two kinds of pieces: the owner's upgrades, which grow with every level, and the
	ornaments of the skin that is on. All of it is small parts, placed by the measurements
	in Shape, so they are in the model's own units (DroneModel scales them). The drone
	looks along -Z. DroneController only shows these up close.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Drones = require(ReplicatedStorage.Shared.Drones)
local DroneShape = require(ReplicatedStorage.Shared.DroneShape)

local DroneDecor = {}

export type Add = (
	size: Vector3,
	at: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
) -> BasePart

local M = Enum.Material
local PLASTIC, METAL, NEON = M.SmoothPlastic, M.Metal, M.Neon
local BALL, CYLINDER, WEDGE = Enum.PartType.Ball, Enum.PartType.Cylinder, Enum.PartType.Wedge
local rgb = Color3.fromRGB
local WHITE, BLACK = rgb(250, 250, 250), rgb(30, 28, 32)
local STEEL, DARK = rgb(150, 156, 166), rgb(48, 52, 62)

-- The same colors as the lights at the Drone Bay.
local DRILL, SCANNER, BATTERY = rgb(255, 140, 60), rgb(190, 120, 255), rgb(110, 235, 120)

local SIDES = { -1, 1 }
local S = DroneShape

local function at(x: number, y: number, z: number): CFrame
	return CFrame.new(x, y, z)
end

local function turn(x: number, y: number, z: number): CFrame
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end

local UP = turn(0, 0, 90) -- a cylinder lies along X: this stands it up
local ALONG = turn(0, 90, 0) -- and this points it along Z

-- A hoop of short bars around Y.
local function hoop(
	add: Add,
	middle: CFrame,
	radius: number,
	count: number,
	thick: number,
	color: Color3,
	material: Enum.Material
)
	local length = 2 * math.pi * radius / count * 1.1
	for i = 1, count do
		local spot = middle * CFrame.Angles(0, i / count * math.pi * 2, 0) * at(0, 0, radius)
		add(Vector3.new(length, thick, thick), spot, color, material)
	end
end

-- Two wedges back to back: a flat triangle that points up, `deep` along Z.
local function spike(
	add: Add,
	foot: CFrame,
	high: number,
	deep: number,
	thick: number,
	color: Color3,
	material: Enum.Material
)
	for _, side in SIDES do
		local half = foot * at(0, high / 2, side * deep / 4) * CFrame.Angles(0, if side > 0 then 0 else math.pi, 0)
		-- A wedge is tall at its +Z end, so turn each so the tall ends meet.
		add(Vector3.new(thick, high, deep / 2), half * CFrame.Angles(0, math.pi, 0), color, material, WEDGE)
	end
end

-- Upgrades --------------------------------------------------------------------------

local function drill(add: Add, level: number)
	local tip = CFrame.new(S.Drill)
	if level >= 1 then
		hoop(add, tip * at(0, 0.32, 0), S.DrillRadius + 0.1, 8, 0.12, DRILL, NEON)
	end
	if level >= 2 then
		for _, side in SIDES do
			local gun = tip * at(side * (S.DrillRadius + 0.38), 0.35, 0)
			add(Vector3.new(0.95, 0.32, 0.32), gun * UP, DARK, METAL, CYLINDER)
			add(Vector3.new(0.18, 0.24, 0.24), gun * at(0, -0.52, 0) * UP, DRILL, NEON, CYLINDER)
			add(Vector3.new(0.5, 0.16, 0.2), gun * at(-side * 0.25, 0.25, 0), STEEL, METAL)
		end
	end
	if level >= 3 then
		for i = 0, 3 do
			local fin = tip * turn(0, 45 + i * 90, 0) * at(0, 0.75, -(S.DrillRadius + 0.2))
			add(Vector3.new(0.1, 0.62, 0.34), fin, rgb(255, 196, 70), METAL)
		end
	end
	if level >= 4 then
		hoop(add, tip * at(0, 0.62, 0), S.DrillRadius + 0.16, 8, 0.12, rgb(255, 214, 90), NEON)
	end
	if level >= 5 then
		for i = 0, 5 do
			local claw = tip * turn(0, i * 60, 0) * at(0, 0.02, -(S.DrillRadius + 0.05)) * turn(-24, 0, 0)
			add(Vector3.new(0.13, 0.5, 0.13), claw, rgb(255, 230, 150), NEON)
		end
	end
end

local function scanner(add: Add, level: number)
	local spot = CFrame.new(S.Mast)
	if level >= 1 then
		add(Vector3.new(0.09, 0.95, 0.09), spot * at(0, 0.45, 0), STEEL, METAL)
		add(Vector3.one * 0.26, spot * at(0, 0.98, 0), SCANNER, NEON, BALL)
	end
	if level >= 2 then
		local dish = spot * at(0, 0.5, -0.12) * turn(28, 0, 0)
		add(Vector3.new(0.1, 0.8, 0.8), dish * ALONG, WHITE, PLASTIC, CYLINDER)
		add(Vector3.new(0.12, 0.3, 0.3), dish * at(0, 0, -0.03) * ALONG, SCANNER, NEON, CYLINDER)
	end
	if level >= 3 then
		hoop(add, spot * at(0, 0.98, 0), 0.34, 8, 0.07, SCANNER, NEON)
	end
	if level >= 4 then
		for _, side in SIDES do
			local pod = at(side * (S.Wide + 0.08), S.Side.Y + 0.15, S.Side.Z - 0.2)
			add(Vector3.new(0.7, 0.3, 0.3), pod * ALONG, DARK, METAL, CYLINDER)
			add(Vector3.one * 0.3, pod * at(0, 0, -0.35), SCANNER, NEON, BALL)
		end
	end
	if level >= 5 then
		hoop(add, spot * at(0, 0.98, 0) * turn(62, 0, 24), 0.52, 10, 0.06, rgb(236, 206, 255), NEON)
	end
end

local function battery(add: Add, level: number)
	if level == 0 then
		return
	end
	local rack = CFrame.new(S.Tail)
	add(Vector3.new(0.34 * level + 0.16, 0.18, 0.5), rack * at(0, -0.36, 0.18), DARK, METAL)
	add(Vector3.new(0.34 * level + 0.16, 0.14, 0.1), rack * at(0, 0.16, 0.42), STEEL, METAL)
	for i = 1, level do
		local cell = rack * at((i - (level + 1) / 2) * 0.34, 0, 0.2)
		add(Vector3.new(0.62, 0.28, 0.28), cell * UP, WHITE, PLASTIC, CYLINDER)
		add(Vector3.new(0.2, 0.3, 0.3), cell * UP, BATTERY, NEON, CYLINDER)
		add(Vector3.new(0.1, 0.14, 0.14), cell * at(0, 0.36, 0) * UP, STEEL, METAL, CYLINDER)
	end
end

function DroneDecor.upgrades(add: Add, levels: Drones.Levels)
	drill(add, Drones.levelOf(levels, "Drill"))
	scanner(add, Drones.levelOf(levels, "Scanner"))
	battery(add, Drones.levelOf(levels, "Battery"))
end

-- Skins -----------------------------------------------------------------------------
-- Every one changes the outline of the drone, so skins can be told apart from far away.

local SKINS: { [string]: (add: Add) -> () } = {}

-- A round spot lying on the drone's back or side.
local function spot(add: Add, where: CFrame, size: number, color: Color3, material: Enum.Material?)
	add(Vector3.new(0.08, size, size), where * UP, color, material or PLASTIC, CYLINDER)
end

-- Two eyes on the front, looking ahead.
local function eyes(add: Add, x: number, y: number, z: number, size: number, white: Color3, pupil: Color3)
	for _, side in SIDES do
		add(Vector3.one * size, at(side * x, y, z), white, PLASTIC, BALL)
		add(Vector3.one * size * 0.56, at(side * x, y, z - size * 0.3), pupil, PLASTIC, BALL)
		add(Vector3.one * size * 0.18, at(side * x + size * 0.12, y + size * 0.14, z - size * 0.55), WHITE, NEON, BALL)
	end
end

function SKINS.DroneBee(add)
	local yellow = rgb(255, 200, 40)
	-- Glassy wings, feelers and a stinger.
	for _, side in SIDES do
		for i, z in { -0.15, 0.55 } do
			local wing = at(side * 0.95, S.Top + 0.45, z) * turn(0, side * (if i == 1 then 18 else -16), side * 24)
			local p = add(Vector3.new(1.9 - i * 0.25, 0.06, 0.72), wing, rgb(214, 240, 255), M.Glass)
			p.Transparency = 0.35
			add(Vector3.new(1.7 - i * 0.25, 0.09, 0.07), wing * at(0, 0, -0.32), BLACK, PLASTIC)
		end
		local feeler = at(side * 0.3, S.Top + 0.1, S.Front + 0.55) * turn(-32, 0, side * -14)
		add(Vector3.new(0.08, 0.75, 0.08), feeler * at(0, 0.35, 0), BLACK, PLASTIC)
		add(Vector3.one * 0.24, feeler * at(0, 0.78, 0), yellow, NEON, BALL)
	end
	eyes(add, 0.52, S.Eye.Y + 0.45, S.Front + 0.22, 0.42, BLACK, rgb(70, 60, 60))
	for i = 1, 4 do
		local size = 0.72 - i * 0.14
		local tail = at(0, S.Tail.Y - 0.1, S.Back + 0.02 + i * 0.2)
		add(Vector3.new(0.22, size, size), tail * ALONG, if i % 2 == 0 then BLACK else yellow, PLASTIC, CYLINDER)
	end
	add(Vector3.new(0.3, 0.1, 0.1), at(0, S.Tail.Y - 0.1, S.Back + 1.05) * ALONG, STEEL, METAL, CYLINDER)
end

function SKINS.DroneRescue(add)
	local red, blue = rgb(255, 60, 60), rgb(70, 150, 255)
	-- A light bar, a red cross, a searchlight and a stretcher underneath.
	local bar = at(0, S.Top + 0.16, S.Front + 0.95)
	add(Vector3.new(1.3, 0.12, 0.34), bar * at(0, -0.1, 0), DARK, METAL)
	add(Vector3.new(0.52, 0.24, 0.3), bar * at(-0.36, 0.08, 0), red, NEON)
	add(Vector3.new(0.52, 0.24, 0.3), bar * at(0.36, 0.08, 0), blue, NEON)
	add(Vector3.new(0.18, 0.28, 0.32), bar * at(0, 0.08, 0), WHITE, PLASTIC)
	local cross = at(0, S.Top + 0.06, 0.35)
	spot(add, cross, 1.2, WHITE)
	add(Vector3.new(0.9, 0.08, 0.3), cross * at(0, 0.05, 0), red, PLASTIC)
	add(Vector3.new(0.3, 0.09, 0.9), cross * at(0, 0.05, 0), red, PLASTIC)
	for _, side in SIDES do
		local flank = at(side * (S.Wide + 0.04), S.Side.Y + 0.05, 0.35)
		add(Vector3.new(0.08, 0.2, 0.62), flank, red, PLASTIC)
		add(Vector3.new(0.09, 0.62, 0.2), flank, red, PLASTIC)
		add(Vector3.new(0.08, 0.08, 2.5), at(side * 0.52, S.Belly - 0.42, 0.75), rgb(240, 150, 40), METAL)
		local lamp = at(side * 0.72, S.Eye.Y - 0.42, S.Front + 0.08)
		add(Vector3.new(0.34, 0.34, 0.34), lamp * ALONG, DARK, METAL, CYLINDER)
		add(Vector3.new(0.06, 0.26, 0.26), lamp * at(0, 0, -0.18) * ALONG, rgb(255, 244, 200), NEON, CYLINDER)
	end
	for i = 0, 3 do
		add(Vector3.new(1, 0.06, 0.42), at(0, S.Belly - 0.42, -0.1 + i * 0.52), rgb(250, 240, 220), M.Fabric)
	end
end

function SKINS.DroneLadybug(add)
	-- A shell of two wing cases with seven spots, and a little face.
	local back = S.Top
	for _, side in SIDES do
		local case = at(side * 0.5, back + 0.02, 0.45) * turn(4, side * -5, side * -12)
		add(Vector3.new(1.05, 0.5, 2.3), case, rgb(226, 40, 44), PLASTIC, BALL)
		add(Vector3.new(1.05, 0.5, 1.2), case * at(0, 0, 0.32), rgb(226, 40, 44), PLASTIC, BALL)
		for i, place in { { 0.02, -0.55, 0.36 }, { 0.12, 0.05, 0.44 }, { -0.02, 0.62, 0.36 } } do
			spot(
				add,
				case * at(side * place[1], 0.24 - math.abs(i - 2) * 0.04, place[2]) * turn((i - 2) * 14, 0, side * -4),
				place[3],
				BLACK
			)
		end
		local feeler = at(side * 0.26, back - 0.05, S.Front + 0.5) * turn(-40, 0, side * -22)
		add(Vector3.new(0.07, 0.62, 0.07), feeler * at(0, 0.3, 0), BLACK, PLASTIC)
		add(Vector3.one * 0.2, feeler * at(0, 0.64, 0), BLACK, PLASTIC, BALL)
	end
	add(Vector3.new(0.07, 0.1, 2.1), at(0, back + 0.24, 0.45), BLACK, PLASTIC)
	eyes(add, 0.56, S.Eye.Y + 0.42, S.Front + 0.24, 0.5, WHITE, BLACK)
end

function SKINS.DroneShark(add)
	local skin, pale = rgb(92, 124, 152), rgb(226, 234, 240)
	-- The big fin, side fins, a tail, rows of teeth and gills.
	spike(add, at(0, S.Top - 0.1, 0.35) * turn(18, 0, 0), 1.35, 1.3, 0.2, skin, PLASTIC)
	for _, side in SIDES do
		local fin = at(side * S.Wide, S.Side.Y - 0.25, 0.3) * turn(24, 0, side * -112)
		spike(add, fin, 1.05, 0.8, 0.14, skin, PLASTIC)
		for i = 0, 2 do
			add(
				Vector3.new(0.06, 0.42, 0.08),
				at(side * (S.Wide + 0.03), S.Side.Y + 0.12, -0.5 + i * 0.2) * turn(14, 0, 0),
				rgb(40, 54, 70),
				PLASTIC
			)
		end
	end
	local tail = at(0, S.Tail.Y, S.Back + 0.2)
	add(Vector3.new(0.3, 0.36, 0.9), tail, skin, PLASTIC)
	spike(add, tail * at(0, 0, 0.4) * turn(34, 0, 0), 1.25, 0.6, 0.16, skin, PLASTIC)
	spike(add, tail * at(0, 0, 0.4) * turn(146, 0, 0), 0.8, 0.5, 0.16, skin, PLASTIC)
	-- The mouth: a grin of teeth below the eye.
	for i = -3, 3 do
		local x = i * 0.2
		local tooth = at(x, S.Eye.Y - 0.56 + math.abs(i) * 0.045, S.Front + 0.02 + math.abs(i) * 0.05)
		spike(add, tooth * turn(180, 90, 0), 0.26, 0.2, 0.1, WHITE, PLASTIC)
	end
	add(Vector3.new(1.55, 0.1, 0.16), at(0, S.Eye.Y - 0.5, S.Front + 0.12), rgb(196, 60, 74), PLASTIC)
	add(Vector3.new(1.6, 0.16, 0.3), at(0, S.Eye.Y - 0.86, S.Front + 0.24), pale, PLASTIC)
end

function SKINS.DroneDragon(add)
	local green, gold, ember = rgb(46, 150, 84), rgb(240, 196, 70), rgb(255, 120, 40)
	-- Horns, bat wings, a ridge of spines and a barbed tail.
	for _, side in SIDES do
		local horn = at(side * 0.42, S.Top - 0.02, S.Front + 0.6) * turn(38, 0, side * -16)
		add(Vector3.new(0.5, 0.26, 0.26), horn * at(0, 0.2, 0) * UP, gold, METAL, CYLINDER)
		spike(add, horn * at(0, 0.42, 0) * turn(16, 0, 0), 0.62, 0.24, 0.2, gold, METAL)
		-- Three fingers with skin between them.
		local root = at(side * 0.5, S.Top + 0.05, 0.35) * turn(0, 0, side * 34)
		for i = 0, 2 do
			local finger = root * turn(0, side * (-24 + i * 30), 0)
			add(
				Vector3.new(2.1 - i * 0.35, 0.1, 0.1),
				finger * at(side * (1.05 - i * 0.17), 0.05, 0),
				rgb(28, 92, 56),
				PLASTIC
			)
			if i < 2 then
				local web = root * turn(0, side * (-9 + i * 30), 0) * at(side * (0.92 - i * 0.16), 0, 0)
				add(Vector3.new(1.65 - i * 0.3, 0.05, 0.66), web, ember:Lerp(green, 0.25), PLASTIC)
			end
		end
	end
	for i = 0, 4 do
		spike(
			add,
			at(0, S.Top - 0.04 - i * i * 0.02, -0.55 + i * 0.5) * turn(16, 0, 0),
			0.52 - math.abs(i - 1) * 0.05,
			0.42,
			0.12,
			gold,
			PLASTIC
		)
	end
	for i = 0, 3 do
		local size = 0.5 - i * 0.09
		add(
			Vector3.new(0.42, size, size),
			at(0, S.Tail.Y - 0.1 + i * i * 0.05, S.Back + 0.15 + i * 0.36) * turn(-i * 8, 0, 0) * ALONG,
			green,
			PLASTIC,
			CYLINDER
		)
	end
	spike(add, at(0, S.Tail.Y + 0.42, S.Back + 1.42) * turn(68, 0, 0), 0.6, 0.6, 0.14, ember, NEON)
end

function SKINS.DroneUfo(add)
	local silver, green = rgb(196, 204, 222), rgb(130, 255, 90)
	-- A saucer around the middle with running lights, and a pilot under glass.
	local y = S.Side.Y + 0.05
	add(Vector3.new(0.26, S.Saucer * 2, S.Saucer * 2), at(0, y, 0) * UP, silver, METAL, CYLINDER)
	add(Vector3.new(0.42, S.Saucer * 1.7, S.Saucer * 1.7), at(0, y, 0) * UP, rgb(120, 70, 200), METAL, CYLINDER)
	for i = 0, 11 do
		local lamp = at(0, y, 0) * turn(0, i * 30, 0) * at(0, 0, S.Saucer)
		add(Vector3.one * 0.24, lamp, if i % 2 == 0 then green else rgb(255, 120, 230), NEON, BALL)
	end
	local glass = add(Vector3.one * 1.5, at(0, S.Top + 0.12, 0.1), rgb(190, 255, 220), M.Glass, BALL)
	glass.Transparency = 0.6
	add(Vector3.new(0.16, 1.62, 1.62), at(0, S.Top + 0.06, 0.1) * UP, silver, METAL, CYLINDER)
	add(Vector3.new(0.58, 0.66, 0.54), at(0, S.Top + 0.42, 0.05), green:Lerp(rgb(60, 160, 60), 0.4), PLASTIC, BALL)
	for _, side in SIDES do
		add(
			Vector3.new(0.2, 0.28, 0.12),
			at(side * 0.14, S.Top + 0.46, -0.2) * turn(0, 0, side * 22),
			BLACK,
			PLASTIC,
			BALL
		)
	end
end

function SKINS.DroneComet(add)
	local ice, blue, night = rgb(214, 246, 255), rgb(96, 200, 255), rgb(44, 44, 112)
	-- Crystals sweeping back like a tail, a ring of stars and a star on the nose.
	for i, crystal in
		{
			{ 0, 0.35, 1.7, 0.42 },
			{ -0.42, 0.2, 1.3, 0.32 },
			{ 0.42, 0.2, 1.3, 0.32 },
			{ -0.75, 0.02, 0.9, 0.24 },
			{ 0.75, 0.02, 0.9, 0.24 },
		}
	do
		local foot = at(crystal[1], S.Top - 0.25 + crystal[2] * 0.4, S.Back - 0.5)
			* turn(64 - math.abs(crystal[1]) * 10, 0, crystal[1] * -22)
		add(
			Vector3.new(crystal[4], crystal[3], crystal[4]),
			foot * at(0, crystal[3] / 2, 0) * turn(0, 45, 0),
			if i % 2 == 1 then blue else ice,
			NEON
		)
		spike(add, foot * at(0, crystal[3], 0), crystal[4] * 1.3, crystal[4], crystal[4], ice, NEON)
	end
	hoop(add, at(0, S.Side.Y + 0.1, 0) * turn(14, 0, 9), S.Saucer, 22, 0.1, blue, NEON)
	for i = 0, 5 do
		local star = at(0, S.Side.Y + 0.1, 0) * turn(14, 0, 9) * turn(0, i * 60, 0) * at(0, 0, S.Saucer)
		add(Vector3.one * 0.26, star * turn(45, 0, 45), ice, NEON)
	end
	for i = 0, 1 do
		add(Vector3.new(0.9, 0.16, 0.16), at(0, S.Top + 0.12, S.Front + 0.85) * turn(0, 45 + i * 90, 0), ice, NEON)
		add(Vector3.new(0.62, 0.12, 0.12), at(0, S.Top + 0.12, S.Front + 0.85) * turn(0, i * 90, 0), blue, NEON)
	end
	spot(add, at(0, S.Top + 0.02, S.Front + 0.85), 1, night, METAL)
end

function SKINS.DronePhoenix(add)
	local gold, orange, red, white = rgb(255, 200, 70), rgb(255, 140, 40), rgb(226, 56, 36), rgb(255, 240, 180)
	-- Layered feather wings, a fan tail, a crest and a beak.
	for _, side in SIDES do
		local root = at(side * 0.55, S.Top + 0.02, 0.2) * turn(0, 0, side * 30)
		for i = 0, 5 do
			local long = 2.2 - i * 0.24
			local feather = root * turn(0, side * (-26 + i * 15), 0) * at(side * long / 2, i * -0.03, 0)
			add(Vector3.new(long, 0.09, 0.4), feather, if i % 2 == 0 then orange else red, PLASTIC)
			add(Vector3.new(0.42, 0.11, 0.3), feather * at(side * long / 2, 0, 0) * turn(0, 45, 0), gold, NEON)
		end
		add(Vector3.new(1.3, 0.14, 0.5), root * turn(0, side * -20, 0) * at(side * 0.6, 0.1, 0), gold, M.Foil)
	end
	for i = -2, 2 do
		local long = 1.7 - math.abs(i) * 0.25
		local plume = at(i * 0.16, S.Tail.Y + 0.1, S.Back - 0.1) * turn(16, i * 17, 0) * at(0, 0, long / 2)
		add(Vector3.new(0.3, 0.09, long), plume, if i % 2 == 0 then red else orange, PLASTIC)
		add(Vector3.new(0.4, 0.12, 0.4), plume * at(0, 0, long / 2) * turn(0, 45, 0), white, NEON)
	end
	for i = 0, 2 do
		spike(
			add,
			at(0, S.Top - 0.05, S.Front + 0.6 + i * 0.32) * turn(24 + i * 12, 0, 0),
			0.85 - i * 0.14,
			0.34,
			0.12,
			if i == 1 then white else orange,
			NEON
		)
	end
	spike(add, at(0, S.Eye.Y - 0.52, S.Front + 0.12) * turn(-112, 0, 0), 0.62, 0.42, 0.42, gold, M.Foil)
end

function DroneDecor.skin(add: Add, skinId: string)
	local build = SKINS[skinId]
	if build then
		build(add)
	end
end

return DroneDecor
