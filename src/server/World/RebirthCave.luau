--!strict
--[[
	RebirthCave: the hidden cave behind the waterfall, with the rebirth gate in it.

	A tunnel goes into the cliff right behind the falling water. Players swim
	through the water and walk up into a round cave with crystals. The way in is
	never marked: Elder Maren's last quests lead here, and a purple glow behind the
	water is the only hint.

	It is dug out of the finished mountain, so build it after the ground and the
	water. Its place is in EarthShape (Waterfall and Cave).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local EarthShape = require(script.Parent.EarthShape)
local NatureKit = require(script.Parent.NatureKit)
local PlanetKit = require(script.Parent.PlanetKit)
local RebirthBuilder = require(script.Parent.RebirthBuilder)
local WorldParts = require(script.Parent.WorldParts)

local RebirthCave = {
	Width = 14, -- of the way in, in studs
	Height = 13, -- its top, above the ground of the village
}

local terrain = Workspace.Terrain
local AIR = Enum.Material.Air
local ROCK = Enum.Material.Rock
local NEON = Enum.Material.Neon
local PURPLE = Color3.fromRGB(176, 96, 255)
local PINK = Color3.fromRGB(255, 120, 214)
local BLUE = Color3.fromRGB(110, 160, 255)
local STONE = Color3.fromRGB(92, 88, 102)

local FLOOR = EarthShape.Cave.Floor
local GROUND = FLOOR - 0.3 -- terrain settles a little lower than it is filled
local DEPTH = EarthShape.Cave.Depth
local BED = EarthShape.WATER_LEVEL - 6 -- as deep as the pool outside
local ROOM = 19 -- from the middle of the cave to its walls

-- The foot of the waterfall. +Z goes into the mountain, -Z looks at the village.
local function frame(): CFrame
	local fall = EarthShape.Waterfall
	return CFrame.lookAt(Vector3.new(fall.x, 0, fall.z), Vector3.zero)
end

-- Where the way in starts, and the middle of the cave.
function RebirthCave.mouth(): Vector3
	return frame().Position
end

function RebirthCave.middle(): Vector3
	return (frame() * CFrame.new(0, FLOOR, DEPTH)).Position
end

-- Fills a box from x0 to x1, y0 to y1 and z0 to z1, measured from the waterfall.
local function fill(at: CFrame, from: Vector3, to: Vector3, material: Enum.Material)
	terrain:FillBlock(at * CFrame.new((from + to) / 2), to - from, material)
end

local function dig(at: CFrame)
	local half = RebirthCave.Width / 2
	fill(at, Vector3.new(-half, BED, 1), Vector3.new(half, RebirthCave.Height, DEPTH - ROOM + 8), AIR)
	-- The room is a few balls of air, so its walls are uneven.
	terrain:FillBall((at * CFrame.new(0, FLOOR + 9, DEPTH)).Position, ROOM + 1, AIR)
	for _, ball in { { -7, 13, -4, 14 }, { 8, 11, 3, 15 }, { 0, 16, 6, 14 } } do
		terrain:FillBall((at * CFrame.new(ball[1], FLOOR + ball[2], DEPTH + ball[3])).Position, ball[4], AIR)
	end
	-- Level ground inside, up to where the slope from the water ends.
	local slope = DEPTH - ROOM -- how far in the slope ends
	terrain:FillCylinder(at * CFrame.new(0, (FLOOR + BED - 6) / 2, DEPTH), FLOOR - BED + 6, ROOM + 3, ROCK)

	-- The pool reaches a little way in, then the ground climbs out of it.
	fill(at, Vector3.new(-half, BED, 1), Vector3.new(half, EarthShape.WATER_LEVEL, slope), Enum.Material.Water)
	local steps = 9
	for i = 1, steps do
		local z0, z1 = 3 + (slope - 3) * (i - 1) / steps, 3 + (slope - 3) * i / steps
		local top = BED + (FLOOR - BED) * i / steps
		fill(at, Vector3.new(-half - 2, BED - 6, z0), Vector3.new(half + 2, top, z1), ROCK)
	end
	fill(at, Vector3.new(-half - 2, BED - 6, slope), Vector3.new(half + 2, FLOOR, slope + 8), ROCK)
end

local function glow(parent: Instance, at: CFrame, color: Color3, range: number, brightness: number)
	local lamp = WorldParts.detail(parent, "Glow", Vector3.one, at, color, Enum.Material.SmoothPlastic, {
		Transparency = 1,
		Shadow = false,
	})
	lamp.CanQuery = false
	WorldParts.light(lamp, color, range, brightness)
end

-- Crystals grow along the walls, with glowing moss between them.
local function furnish(folder: Instance, at: CFrame, random: Random)
	local middle = at * CFrame.new(0, GROUND, DEPTH)
	-- Degrees around the room (0 = the back wall), kind, size and color.
	for _, crystal in
		{
			{ -52, 3, 0.62, PURPLE },
			{ 48, 3, 0.5, PINK },
			{ -95, 1, 0.6, PINK },
			{ 92, 1, 0.75, PURPLE },
			{ 128, 2, 0.8, BLUE },
			{ -132, 2, 0.7, PURPLE },
			{ 12, 2, 0.9, BLUE },
		} :: { { any } }
	do
		local spot = middle * CFrame.Angles(0, math.rad(crystal[1]), 0) * CFrame.new(0, -0.3, ROOM - 3)
		-- Leaning in, away from the wall.
		local lean = spot * CFrame.Angles(random:NextNumber(-0.3, -0.12), random:NextNumber(-0.4, 0.4), 0)
		local scale = Vector3.one * crystal[3]
		PlanetKit.place(folder, "Crystals" .. crystal[2], lean, scale, crystal[4], NEON)
		PlanetKit.place(folder, `Crystals{crystal[2]}Base`, lean, scale, STONE, Enum.Material.Slate)
		PlanetKit.solid(folder, Vector3.new(6, 9, 6) * crystal[3], spot * CFrame.new(0, 3, 0), true)
	end
	-- Two old stones with writing stand guard on the way to the ring.
	for _, side in { -1, 1 } do
		local spot = middle * CFrame.new(side * 9.5, -0.4, 1) * CFrame.Angles(0, math.rad(side * -28), 0)
		PlanetKit.place(folder, "Monolith2", spot, Vector3.one * 0.8, STONE, Enum.Material.Slate)
		PlanetKit.place(folder, "Monolith2Runes", spot, Vector3.one * 0.8, PURPLE, NEON)
		PlanetKit.solid(folder, Vector3.new(4, 9, 2.4), spot * CFrame.new(0, 4.5, 0))
	end
	for i, degrees in { -28, 70, -114 } do
		local spot = middle * CFrame.Angles(0, math.rad(degrees), 0) * CFrame.new(0, 0, ROOM - 1)
		NatureKit.rock(folder, spot.Position, 2 + i * 0.8, STONE, ROCK, random)
	end
	for i, degrees in { 30, -72, 110, -150, 150, -12 } do
		local turn = CFrame.Angles(0, math.rad(degrees), 0)
		local spot = middle * turn * CFrame.new(0, 0, random:NextNumber(10, ROOM - 2))
		PlanetKit.place(folder, `Moss{i % 2 + 1}`, spot, Vector3.one * 0.8, Color3.fromRGB(76, 58, 120), ROCK)
	end
	-- Enough light to see by, and a glow behind the falling water.
	glow(folder, middle * CFrame.new(-10, 6, -4), BLUE, 26, 0.7)
	glow(folder, middle * CFrame.new(11, 6, 2), PURPLE, 26, 0.7)
	glow(folder, at * CFrame.new(0, FLOOR + 5, 15), PURPLE, 22, 1.4)
end

function RebirthCave.build(parent: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "RebirthCave"
	folder.Parent = parent
	local at = frame()
	dig(at)
	furnish(folder, at, Random.new(Config.Decor.Seed + 77)) -- its own dice, so nothing else moves
	RebirthBuilder.build(folder, at * CFrame.new(0, GROUND, DEPTH + 8))
end

return RebirthCave
