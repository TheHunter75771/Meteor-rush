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
	-- Up from here runs back along the drill, from its tip.
	local tip = CFrame.new(S.Drill) * turn(S.DrillTilt, 0, 0)
	local wide = S.DrillRadius
	if level >= 1 then
		hoop(add, tip * at(0, 1.14, 0), wide + 0.06, 10, 0.13, DRILL, NEON)
	end
	if level >= 2 then
		for _, side in SIDES do
			local gun = tip * at(side * (wide + 0.42), 1.2, 0)
			add(Vector3.new(1.15, 0.36, 0.36), gun * UP, DARK, METAL, CYLINDER)
			add(Vector3.new(0.2, 0.27, 0.27), gun * at(0, -0.62, 0) * UP, DRILL, NEON, CYLINDER)
			add(Vector3.new(0.5, 0.18, 0.22), gun * at(-side * 0.25, 0.3, 0), STEEL, METAL)
		end
	end
	if level >= 3 then
		for i = 0, 3 do
			local fin = tip * turn(0, 45 + i * 90, 0) * at(0, 1.5, -(wide + 0.22))
			add(Vector3.new(0.12, 0.72, 0.42), fin, rgb(255, 196, 70), METAL)
		end
	end
	if level >= 4 then
		hoop(add, tip * at(0, 1.62, 0), wide + 0.16, 10, 0.13, rgb(255, 214, 90), NEON)
	end
	if level >= 5 then
		for i = 0, 5 do
			local claw = tip * turn(0, i * 60, 0) * at(0, 0.72, -(wide - 0.06)) * turn(-24, 0, 0)
			add(Vector3.new(0.14, 0.62, 0.14), claw, rgb(255, 230, 150), NEON)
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
	local rack = CFrame.new(S.Battery)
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
-- The pattern of a skin is painted on the model (scripts/paint-drones.py). These pieces
-- change its outline, so skins can be told apart from far away.

local SKINS: { [string]: (add: Add) -> () } = {}

-- A place on the round body. 0 around is the front and 180 the back; 90 up is the top.
-- Up points away from the body there, and ahead points over the top to the other side.
local function skinAt(around: number, up: number): CFrame
	local out = (turn(0, -around, 0) * turn(up, 0, 0)).LookVector
	local middle = Vector3.new(0, (S.Top + S.Belly) / 2, S.Middle)
	local spot = middle + out * Vector3.new(S.Wide, (S.Top - S.Belly) / 2, S.Back - S.Middle)
	return CFrame.new(spot) * turn(0, -around, 0) * turn(up - 90, 0, 0)
end

-- A round spot lying on the body.
local function dot(add: Add, where: CFrame, size: number, color: Color3, material: Enum.Material?)
	add(Vector3.new(0.12, size, size), where * UP, color, material or PLASTIC, CYLINDER)
end

local function feelers(add: Add, color: Color3, tip: Color3, material: Enum.Material)
	for _, side in SIDES do
		local foot = at(side * 0.42, S.Top - 0.3, S.Front + 0.75) * turn(-28, 0, side * -20)
		add(Vector3.new(0.11, 0.8, 0.11), foot * at(0, 0.4, 0), color, PLASTIC)
		local bend = foot * at(0, 0.78, 0) * turn(-34, 0, side * -10)
		add(Vector3.new(0.1, 0.5, 0.1), bend * at(0, 0.22, 0), color, PLASTIC)
		add(Vector3.one * 0.34, bend * at(0, 0.52, 0), tip, material, BALL)
	end
end

function SKINS.DroneBee(add)
	local yellow = rgb(255, 200, 40)
	feelers(add, BLACK, yellow, NEON)
	-- Two pairs of glassy wings.
	for _, side in SIDES do
		local root = at(side * 0.55, S.Top - 0.1, 0.1) * turn(0, 0, side * 30)
		for i = 0, 1 do
			local long = 2.5 - i * 0.7
			local wing = root * turn(0, side * (14 - i * 40), 0) * at(side * long / 2, 0, 0)
			local glass = add(Vector3.new(long, 0.09, 1.15 - i * 0.25), wing, rgb(206, 238, 255), M.Glass, BALL)
			glass.Transparency = 0.35
			add(Vector3.new(long * 0.8, 0.1, 0.08), wing * at(side * -0.2, 0.02, -0.12), BLACK, PLASTIC)
			local vein = wing * at(0, 0.02, 0.1) * turn(0, side * -16, 0)
			add(Vector3.new(long * 0.5, 0.09, 0.05), vein, BLACK, PLASTIC)
		end
	end
	-- A striped tail with a stinger.
	for i = 1, 4 do
		local size = 1.15 - i * 0.2
		local tail = at(0, S.Tail.Y - i * 0.05, S.Back - 0.1 + i * 0.26)
		add(Vector3.new(0.28, size, size), tail * ALONG, if i % 2 == 1 then BLACK else yellow, PLASTIC, CYLINDER)
	end
	spike(add, at(0, S.Tail.Y - 0.2, S.Back + 1.04) * turn(90, 0, 0), 0.55, 0.2, 0.2, STEEL, METAL)
end

function SKINS.DroneRescue(add)
	local red, blue = rgb(255, 60, 60), rgb(70, 150, 255)
	-- A light bar.
	local bar = at(0, S.Top + 0.12, S.Front + 1.05)
	add(Vector3.new(2, 0.16, 0.5), bar * at(0, -0.12, 0), DARK, METAL)
	add(Vector3.new(0.8, 0.34, 0.42), bar * at(-0.55, 0.13, 0), red, NEON)
	add(Vector3.new(0.8, 0.34, 0.42), bar * at(0.55, 0.13, 0), blue, NEON)
	add(Vector3.new(0.28, 0.4, 0.46), bar * at(0, 0.13, 0), WHITE, PLASTIC)
	-- A white cross on blue, on the back and each flank. Don't make it red on white: that
	-- sign belongs to the Red Cross, and games may not use it.
	for _, place in { { 180, 40, 1.25 }, { 90, 34, 1.15 }, { -90, 34, 1.15 } } do
		local spot = skinAt(place[1], place[2]) * at(0, if place[1] == 180 then 0.14 else 0.05, 0)
		local size = place[3]
		dot(add, spot, size, rgb(32, 96, 210))
		add(Vector3.new(size * 0.74, 0.16, size * 0.25), spot * at(0, 0.03, 0), WHITE, PLASTIC)
		add(Vector3.new(size * 0.25, 0.17, size * 0.74), spot * at(0, 0.03, 0), WHITE, PLASTIC)
	end
	-- Searchlights beside the eye.
	for _, side in SIDES do
		local lamp = at(side * 1.02, S.Eye.Y + 0.62, S.Front + 0.3)
		add(Vector3.new(0.5, 0.46, 0.46), lamp * ALONG, DARK, METAL, CYLINDER)
		add(Vector3.new(0.06, 0.36, 0.36), lamp * at(0, 0, -0.26) * ALONG, rgb(255, 244, 200), NEON, CYLINDER)
	end
	-- A winch with its hook, for pulling people out.
	local winch = at(0, S.Belly + 0.2, 0.45)
	add(Vector3.new(0.7, 0.42, 0.42), winch, rgb(240, 150, 40), METAL, CYLINDER)
	add(Vector3.new(0.06, 0.6, 0.06), winch * at(0, -0.4, 0), STEEL, METAL)
	add(Vector3.new(0.14, 0.3, 0.3), winch * at(0, -0.78, 0), red, METAL, CYLINDER)
end

function SKINS.DroneLadybug(add)
	feelers(add, BLACK, BLACK, PLASTIC)
	-- Its spotted wing cases stand open, with thin wings under them.
	for _, side in SIDES do
		local root = at(side * 0.3, S.Top - 0.15, -0.45) * turn(0, side * 22, side * 26)
		local case = root * at(side * 0.75, 0.12, 1.1)
		add(Vector3.new(1.5, 0.34, 2.7), case, rgb(228, 30, 36), PLASTIC, BALL)
		for _, place in { { -0.2, -0.65, 0.4 }, { 0.22, 0, 0.46 }, { -0.18, 0.65, 0.36 } } do
			local rise = 0.17 * math.sqrt(1 - (place[1] / 0.75) ^ 2 - (place[2] / 1.35) ^ 2)
			add(
				Vector3.new(0.05, place[3], place[3]),
				case * at(side * place[1], rise, place[2]) * UP,
				BLACK,
				PLASTIC,
				CYLINDER
			)
		end
		local wing = root * turn(0, side * 26, side * -14) * at(side * 0.95, 0, 1.25)
		local glass = add(Vector3.new(1, 0.07, 2.5), wing, rgb(255, 236, 214), M.Glass, BALL)
		glass.Transparency = 0.4
	end
end

function SKINS.DroneShark(add)
	local skin, deep = rgb(78, 112, 144), rgb(44, 60, 82)
	-- The big fin on its back, leaning backward.
	local fin = at(0, S.Top - 0.35, -0.05) * turn(24, 0, 0)
	spike(add, fin, 2, 1.7, 0.26, skin, PLASTIC)
	spike(add, fin * at(0, 0, 0.32), 1.45, 1.3, 0.3, deep, PLASTIC)
	for _, side in SIDES do
		-- Fins at its sides, then the gills.
		local flank = at(side * (S.Wide - 0.2), S.Side.Y - 0.45, 0) * turn(30, 0, side * -118)
		spike(add, flank, 1.5, 1, 0.18, skin, PLASTIC)
		for i = 0, 2 do
			local gill = skinAt(side * (56 + i * 9), 8)
			add(Vector3.new(0.07, 0.12, 0.62), gill * turn(0, side * 12, 0), rgb(26, 36, 50), PLASTIC)
		end
	end
	local tail = at(0, S.Tail.Y + 0.1, S.Back)
	add(Vector3.new(0.5, 0.75, 0.7), tail * at(0, 0, 0.05), skin, PLASTIC, BALL)
	add(Vector3.new(0.34, 0.46, 1.3), tail * at(0, 0, 0.55), skin, PLASTIC, BALL)
	spike(add, tail * at(0, 0, 0.85) * turn(40, 0, 0), 1.7, 0.8, 0.2, skin, PLASTIC)
	spike(add, tail * at(0, 0, 0.85) * turn(142, 0, 0), 1.1, 0.7, 0.2, deep, PLASTIC)
end

function SKINS.DroneDragon(add)
	local green, deep, gold, ember = rgb(40, 160, 84), rgb(18, 74, 50), rgb(246, 196, 62), rgb(255, 120, 40)
	for _, side in SIDES do
		-- Horns that bend back.
		local horn = at(side * 0.7, S.Top - 0.35, S.Front + 0.85) * turn(26, 0, side * -26)
		add(Vector3.new(0.6, 0.4, 0.4), horn * at(0, 0.2, 0) * UP, gold, METAL, CYLINDER)
		local bend = horn * at(0, 0.46, 0) * turn(24, 0, side * 8)
		add(Vector3.new(0.5, 0.3, 0.3), bend * at(0, 0.18, 0) * UP, gold, METAL, CYLINDER)
		spike(add, bend * at(0, 0.38, 0) * turn(16, 0, 0), 0.75, 0.28, 0.24, rgb(255, 236, 170), METAL)
		-- Bat wings: fingers with skin between them.
		local root = at(side * 0.75, S.Top - 0.25, 0.25) * turn(0, 0, side * 36)
		for i = 0, 3 do
			local long = 2.9 - i * 0.42
			local finger = root * turn(0, side * (22 - i * 24), 0)
			add(Vector3.new(long, 0.15, 0.15), finger * at(side * long / 2, 0.05, 0), deep, PLASTIC)
			spike(add, finger * at(side * long, 0, 0) * turn(0, 0, side * -90), 0.34, 0.16, 0.14, gold, METAL)
			if i < 3 then
				for step = 1, 3 do
					local web = root * turn(0, side * (10 - i * 24), 0) * at(side * long * (step * 0.3 - 0.12), 0, 0)
					local wide = long * (step * 0.3 - 0.12) * 0.46
					add(Vector3.new(long * 0.31, 0.06, wide), web, ember:Lerp(gold, step * 0.18), PLASTIC)
				end
			end
		end
	end
	-- A ridge of spines and a tail with a flame at its end.
	for i = 0, 5 do
		local spine = skinAt(180, 100 - i * 21)
		spike(add, spine * at(0, -0.05, 0) * turn(-14, 0, 0), 0.72 - math.abs(i - 1.5) * 0.08, 0.5, 0.17, gold, PLASTIC)
	end
	for i = 0, 5 do
		local size = 0.92 - i * 0.13
		local bone = at(0, S.Tail.Y - 0.25 + i * i * 0.045, S.Back - 0.15 + i * 0.36) * turn(-i * 9, 0, 0)
		add(Vector3.new(0.48, size, size), bone * ALONG, if i % 2 == 0 then green else deep, PLASTIC, CYLINDER)
	end
	local tip = at(0, S.Tail.Y + 1.05, S.Back + 1.95) * turn(32, 0, 0)
	for i = 0, 1 do
		spike(add, tip * turn(0, i * 90, 0), 1.15, 0.8, 0.12, ember, NEON)
		spike(add, tip * turn(0, i * 90, 0), 0.7, 0.5, 0.2, rgb(255, 214, 90), NEON)
	end
end

function SKINS.DroneUfo(add)
	local silver, purple, green = rgb(206, 214, 232), rgb(120, 62, 214), rgb(130, 255, 90)
	-- A saucer around the body with running lights.
	local plate = CFrame.new(S.SaucerMiddle)
	local wide = S.Saucer * 2
	add(Vector3.new(0.16, wide, wide), plate * UP, silver, METAL, CYLINDER)
	add(Vector3.new(0.34, wide - 0.45, wide - 0.45), plate * UP, purple, METAL, CYLINDER)
	add(Vector3.new(0.48, wide - 0.8, wide - 0.8), plate * UP, silver, METAL, CYLINDER)
	for i = 0, 15 do
		local lamp = plate * turn(0, i * 22.5, 0) * at(0, 0.02, S.Saucer - 0.04)
		add(Vector3.one * 0.27, lamp, if i % 2 == 0 then green else rgb(255, 120, 230), NEON, BALL)
	end
	-- Its pilot sits under glass.
	local seat = at(0, S.Top - 0.1, S.Middle + 0.1)
	add(Vector3.new(0.2, 2.1, 2.1), seat * UP, purple, METAL, CYLINDER)
	hoop(add, seat * at(0, 0.12, 0), 1, 14, 0.12, green, NEON)
	local glass = add(Vector3.one * 1.95, seat * at(0, 0.18, 0), rgb(200, 255, 226), M.Glass, BALL)
	glass.Transparency = 0.65
	local face = green:Lerp(rgb(60, 160, 60), 0.4)
	add(Vector3.new(0.5, 0.5, 0.4), seat * at(0, 0.2, 0.05), rgb(90, 60, 160), PLASTIC, BALL)
	local head = seat * at(0, 0.68, 0)
	add(Vector3.new(0.86, 0.72, 0.7), head, face, PLASTIC, BALL)
	for _, side in SIDES do
		add(
			Vector3.new(0.27, 0.36, 0.16),
			head * at(side * 0.2, 0.02, -0.3) * turn(0, side * -16, side * 24),
			BLACK,
			PLASTIC,
			BALL
		)
		add(Vector3.one * 0.07, head * at(side * 0.2 + 0.05, 0.12, -0.38), WHITE, NEON, BALL)
	end
end

function SKINS.DroneComet(add)
	local ice, blue = rgb(214, 246, 255), rgb(96, 200, 255)
	-- Ice crystals that grow from its back and sweep behind it like a tail.
	for i, crystal in
		{
			{ 0, 34, 2.3, 0.5 },
			{ 26, 26, 1.9, 0.42 },
			{ -26, 26, 1.9, 0.42 },
			{ 13, 62, 1.6, 0.38 },
			{ -13, 62, 1.6, 0.38 },
			{ 48, 44, 1.2, 0.32 },
			{ -48, 44, 1.2, 0.32 },
			{ 0, 6, 1.5, 0.38 },
		}
	do
		local spot = skinAt(180 + crystal[1], crystal[2])
		-- Halfway between straight out and straight back.
		local foot = CFrame.new(spot.Position) * turn(66 - crystal[2] * 0.35, 0, 0) * turn(0, 0, crystal[1] * 0.45)
		local long, thick = crystal[3], crystal[4]
		local color = if i % 2 == 1 then blue else ice
		local glass =
			add(Vector3.new(thick, long, thick), foot * at(0, long / 2 - 0.2, 0) * turn(0, 45, 0), color, M.Glass)
		glass.Transparency = 0.25
		add(Vector3.new(thick * 0.5, long, thick * 0.5), foot * at(0, long / 2 - 0.2, 0) * turn(0, 45, 0), ice, NEON)
		add(Vector3.one * thick * 0.82, foot * at(0, long - 0.22, 0) * turn(45, 0, 35), ice, NEON)
	end
	-- A ring of stars circles it.
	local ring = CFrame.new(S.SaucerMiddle) * turn(0, 0, 5)
	hoop(add, ring, S.Saucer + 0.05, 28, 0.09, blue, NEON)
	for i = 0, 7 do
		local star = ring * turn(0, i * 45, 0) * at(0, 0, S.Saucer + 0.05)
		local size = if i % 2 == 0 then 0.32 else 0.2
		add(Vector3.one * size, star * turn(45, 0, 45), if i % 2 == 0 then ice else rgb(255, 170, 240), NEON)
	end
	-- And a bright star stands on its head.
	local star = at(0, S.Top + 0.42, S.Front + 1.15)
	for i = 0, 1 do
		spike(add, star * turn(0, 90, i * 180), 0.62, 0.3, 0.14, ice, NEON)
		spike(add, star * turn(0, 90, 0) * turn(90 + i * 180, 0, 0), 0.62, 0.3, 0.14, ice, NEON)
	end
	add(Vector3.new(0.3, 0.3, 0.16), star * turn(0, 0, 45), blue, NEON)
end

function SKINS.DronePhoenix(add)
	local gold, orange, red, pale = rgb(255, 200, 70), rgb(255, 140, 40), rgb(214, 40, 28), rgb(255, 240, 180)
	for _, side in SIDES do
		-- Wings of long feathers with glowing tips, under a row of short ones.
		local root = at(side * 0.75, S.Top - 0.3, 0) * turn(0, 0, side * 32)
		for i = 0, 6 do
			local long = 3 - i * 0.26
			local feather = root * turn(0, side * (20 - i * 14), 0) * at(side * long / 2, i * -0.035, 0)
			add(Vector3.new(long, 0.1, 0.52), feather, if i % 2 == 0 then orange else red, PLASTIC, BALL)
			add(Vector3.new(long * 0.8, 0.12, 0.07), feather, gold, PLASTIC)
			add(Vector3.new(0.6, 0.13, 0.34), feather * at(side * (long / 2 - 0.12), 0, 0), pale, NEON, BALL)
			if i < 5 then
				local short = root * turn(0, side * (14 - i * 15), 0) * at(side * 0.75, 0.1, 0)
				add(Vector3.new(1.5, 0.12, 0.42), short, gold, M.Foil, BALL)
			end
		end
	end
	-- A fan tail.
	for i = -3, 3 do
		local long = 2.4 - math.abs(i) * 0.26
		local plume = at(i * 0.16, S.Tail.Y + 0.15, S.Back - 0.25) * turn(-24, i * 15, 0) * at(0, 0, long / 2)
		add(Vector3.new(0.44, 0.11, long), plume, if i % 2 == 0 then red else orange, PLASTIC, BALL)
		add(Vector3.new(0.07, 0.13, long * 0.8), plume, gold, PLASTIC)
		add(Vector3.new(0.44, 0.15, 0.5), plume * at(0, 0, long / 2 - 0.08), pale, NEON, BALL)
	end
	-- A crest of flames and a beak below the eye.
	for i = 0, 3 do
		local flame = at(0, S.Top - 0.35 + i * 0.05, S.Front + 0.75 + i * 0.36) * turn(20 + i * 10, 0, 0)
		spike(add, flame, 1.25 - i * 0.16, 0.5, 0.18, if i % 2 == 0 then orange else pale, NEON)
	end
	local beak = at(0, S.Eye.Y - 0.66, S.Front + 0.05) * turn(-24, 0, 0)
	add(Vector3.new(0.62, 0.42, 1.2), beak, gold, M.Foil, BALL)
	add(Vector3.new(0.46, 0.26, 0.8), beak * at(0, -0.2, 0.1), orange, PLASTIC, BALL)
end

function DroneDecor.skin(add: Add, skinId: string)
	local build = SKINS[skinId]
	if build then
		build(add)
	end
end

return DroneDecor
