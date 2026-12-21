--!strict
--[[
	KeepsakeBuilder: the goods of the traveling merchant (keepsakes and charms) as
	little models, and the stand in front of a plot that shows the keepsakes its
	owner has. Copies of all of them lie in ReplicatedStorage.MerchantGoods, for
	the pictures in the merchant's window (MerchantController).
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Layout = require(ReplicatedStorage.Shared.RefineryLayout)
local NatureKit = require(script.Parent.NatureKit)
local WorldParts = require(script.Parent.WorldParts)

local KeepsakeBuilder = {}

local add = WorldParts.detail
local M = Enum.Material
local CYLINDER: WorldParts.DetailOptions = { Shape = Enum.PartType.Cylinder }
local BALL: WorldParts.DetailOptions = { Shape = Enum.PartType.Ball }
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- stands a cylinder on its end

local BRASS = Color3.fromRGB(196, 150, 70)
local DARK_BRASS = Color3.fromRGB(134, 98, 48)
local WOOD = Color3.fromRGB(92, 62, 42)
local IRON = Color3.fromRGB(46, 46, 52)
local GOLD = Color3.fromRGB(238, 184, 62)
local FLAME = Color3.fromRGB(255, 190, 96)
local NIGHT = Color3.fromRGB(32, 44, 104)
local AMETHYST = Color3.fromRGB(168, 96, 232)
local ROCK = Color3.fromRGB(112, 104, 100)

-- A point on a ball, evenly spread for k = 1..n.
local function onBall(k: number, n: number): Vector3
	local y = 1 - (k - 0.5) / n * 2
	local ring = math.sqrt(1 - y * y)
	local angle = k * 2.39996
	return Vector3.new(math.cos(angle) * ring, y, math.sin(angle) * ring)
end

-- Each one stands on `at` and is about 2 studs high times `s`.
local MODELS: { [string]: (parent: Instance, at: CFrame, s: number) -> () } = {}

function MODELS.Lantern(parent, at, s)
	local function disc(y: number, width: number, height: number, color: Color3)
		add(
			parent,
			"LanternDisc",
			Vector3.new(height, width, width) * s,
			at * CFrame.new(0, y * s, 0) * UPRIGHT,
			color,
			M.Metal,
			CYLINDER
		)
	end
	disc(0.1, 1.2, 0.2, DARK_BRASS)
	disc(0.26, 0.95, 0.14, BRASS)
	disc(1.36, 1.05, 0.12, BRASS)
	disc(1.5, 0.7, 0.18, DARK_BRASS)
	disc(1.66, 0.3, 0.16, BRASS)
	local flame =
		add(parent, "Flame", Vector3.new(0.42, 0.62, 0.42) * s, at * CFrame.new(0, 0.74 * s, 0), FLAME, M.Neon, BALL)
	WorldParts.light(flame, FLAME, 9 * s, 1)
	add(
		parent,
		"LanternGlass",
		Vector3.new(1, 0.82, 0.82) * s,
		at * CFrame.new(0, 0.82 * s, 0) * UPRIGHT,
		Color3.fromRGB(255, 232, 190),
		M.Glass,
		{ Shape = Enum.PartType.Cylinder, Transparency = 0.6 }
	)
	for k = 0, 3 do
		local bar = at * CFrame.Angles(0, math.rad(45 + k * 90), 0) * CFrame.new(0.45 * s, 0.82 * s, 0)
		add(parent, "LanternBar", Vector3.new(0.08, 1.05, 0.08) * s, bar, DARK_BRASS, M.Metal)
	end
	for _, side in { -1, 1 } do
		local wire = at * CFrame.new(side * 0.2 * s, 1.92 * s, 0) * CFrame.Angles(0, 0, side * math.rad(38))
		add(parent, "LanternHandle", Vector3.new(0.08, 0.55, 0.08) * s, wire, IRON, M.Metal)
	end
end

function MODELS.Globe(parent, at, s)
	local foot = at * CFrame.new(0, 0.12 * s, 0) * UPRIGHT
	add(parent, "GlobeFoot", Vector3.new(0.24, 1.2, 1.2) * s, foot, WOOD, M.Wood, CYLINDER)
	add(
		parent,
		"GlobeStem",
		Vector3.new(0.5, 0.2, 0.2) * s,
		at * CFrame.new(0, 0.4 * s, 0) * UPRIGHT,
		BRASS,
		M.Metal,
		CYLINDER
	)
	local middle = at * CFrame.new(0, 1.3 * s, 0) * CFrame.Angles(0, 0, math.rad(23))
	local ball = add(parent, "Globe", Vector3.one * 1.35 * s, middle, NIGHT, M.Glass, BALL)
	ball.Reflectance = 0.08
	WorldParts.light(ball, Color3.fromRGB(120, 150, 255), 7 * s, 0.7)
	for k = 1, 16 do
		local size = (0.07 + k % 3 * 0.035) * s
		local place = middle * CFrame.new(onBall(k, 16) * 0.67 * s)
		add(parent, "GlobeStar", Vector3.one * size, place, Color3.fromRGB(255, 246, 214), M.Neon, BALL)
	end
	-- The brass ring that holds it.
	for k = 1, 14 do
		local turn = middle * CFrame.Angles(0, 0, k / 14 * math.pi * 2) * CFrame.new(0.82 * s, 0, 0)
		add(parent, "GlobeRing", Vector3.new(0.1, 0.4, 0.16) * s, turn, BRASS, M.Metal)
	end
end

function MODELS.Telescope(parent, at, s)
	local top = at * CFrame.new(0, 1.25 * s, 0)
	for k = 0, 2 do
		local leg = top
			* CFrame.Angles(0, math.rad(k * 120 + 30), 0)
			* CFrame.Angles(math.rad(24), 0, 0)
			* CFrame.new(0, -0.66 * s, 0)
		add(parent, "TelescopeLeg", Vector3.new(0.12, 1.36, 0.12) * s, leg, WOOD, M.Wood)
	end
	add(parent, "TelescopeJoint", Vector3.one * 0.34 * s, top, DARK_BRASS, M.Metal, BALL)
	-- The tube points up and to the front.
	local aim = top * CFrame.new(0, 0.16 * s, 0) * CFrame.Angles(math.rad(28), 0, 0)
	for _, piece in { { -0.62, 0.8, 0.44, BRASS }, { 0.06, 0.7, 0.34, WOOD }, { 0.6, 0.5, 0.24, BRASS } } do
		local along, length, width = piece[1] :: number, piece[2] :: number, piece[3] :: number
		add(
			parent,
			"TelescopeTube",
			Vector3.new(length, width, width) * s,
			aim * CFrame.new(0, 0, along * s) * CFrame.Angles(0, math.rad(90), 0),
			piece[4] :: Color3,
			if piece[4] == WOOD then M.Wood else M.Metal,
			CYLINDER
		)
	end
	for _, ring in { { -1, 0.52 }, { -0.28, 0.48 }, { 0.38, 0.38 }, { 0.84, 0.3 } } do
		add(
			parent,
			"TelescopeRing",
			Vector3.new(0.09, ring[2], ring[2]) * s,
			aim * CFrame.new(0, 0, ring[1] * s) * CFrame.Angles(0, math.rad(90), 0),
			DARK_BRASS,
			M.Metal,
			CYLINDER
		)
	end
	add(
		parent,
		"TelescopeLens",
		Vector3.new(0.05, 0.38, 0.38) * s,
		aim * CFrame.new(0, 0, -1.05 * s) * CFrame.Angles(0, math.rad(90), 0),
		Color3.fromRGB(150, 210, 255),
		M.Glass,
		CYLINDER
	)
end

function MODELS.Geode(parent, at, s)
	-- Half a rock, open to the front, full of crystals.
	for k = 1, 13 do
		local angle = (k - 0.5) / 13 * math.pi * 2
		local rim = at
			* CFrame.new(math.cos(angle) * 0.8 * s, (0.98 + math.sin(angle) * 0.8) * s, 0.12 * s)
			* CFrame.Angles(0, 0, angle)
			* CFrame.Angles(k * 0.23 % 0.4, k * 0.31 % 0.5, 0)
		local shade = ROCK:Lerp(Color3.new(), k % 3 * 0.08)
		add(parent, "GeodeRock", Vector3.new(0.4 + k % 2 * 0.1, 0.5, 0.85) * s, rim, shade, M.Slate)
	end
	local back = at * CFrame.new(0, 0.98 * s, 0.34 * s)
	add(
		parent,
		"GeodeBack",
		Vector3.new(0.5, 1.5, 1.5) * s,
		back * CFrame.Angles(0, math.rad(90), 0),
		ROCK,
		M.Slate,
		CYLINDER
	)
	local glow = add(
		parent,
		"GeodeGlow",
		Vector3.new(0.12, 1.2, 1.2) * s,
		back * CFrame.new(0, 0, -0.26 * s) * CFrame.Angles(0, math.rad(90), 0),
		AMETHYST,
		M.Neon,
		CYLINDER
	)
	WorldParts.light(glow, AMETHYST, 8 * s, 1)
	for k = 1, 16 do
		local angle = k * 2.39996
		local out = math.sqrt(k / 16) * 0.58
		local lean = CFrame.Angles(math.sin(angle) * -0.5, math.cos(angle) * -0.5, 0)
		local shard = back * CFrame.new(math.cos(angle) * out * s, math.sin(angle) * out * s, -0.5 * s) * lean
		add(
			parent,
			"GeodeCrystal",
			Vector3.new(0.2, 0.2, 0.5 + k % 3 * 0.18) * s,
			shard * CFrame.Angles(0, 0, k),
			AMETHYST:Lerp(Color3.new(1, 1, 1), k % 4 * 0.14),
			M.Glass,
			{ Transparency = 0.1 }
		)
	end
end

function MODELS.Idol(parent, at, s)
	add(
		parent,
		"IdolFoot",
		Vector3.new(0.3, 1.1, 1.1) * s,
		at * CFrame.new(0, 0.15 * s, 0) * UPRIGHT,
		IRON,
		M.Metal,
		CYLINDER
	)
	local middle = at * CFrame.new(0, 1.12 * s, 0) * CFrame.Angles(0.3, 0.6, 0.2)
	if
		not NatureKit.place(parent, "Rock2", middle * CFrame.new(0, -0.5 * s, 0), Vector3.one * 0.4 * s, GOLD, M.Metal)
	then
		add(parent, "Idol", Vector3.one * 1.3 * s, middle, GOLD, M.Metal, BALL)
	end
	for k = 1, 9 do
		local size = (0.4 + k % 3 * 0.12) * s
		local lump = middle * CFrame.new(onBall(k, 9) * 0.52 * s) * CFrame.Angles(k, k * 2, k * 3)
		local p = add(parent, "IdolLump", Vector3.new(size, size * 0.8, size), lump, GOLD, M.Metal)
		p.Reflectance = 0.15
	end
	local heart = add(parent, "IdolGlow", Vector3.one * 0.6 * s, middle, FLAME, M.Neon, BALL)
	WorldParts.light(heart, GOLD, 9 * s, 1.2)
	for k = 1, 5 do
		local ember = middle * CFrame.new(onBall(k, 5) * 0.74 * s)
		add(parent, "IdolEmber", Vector3.one * 0.13 * s, ember, FLAME, M.Neon, BALL)
	end
end

-- The charms.
function MODELS.Whetstone(parent, at, s)
	local slab = Color3.fromRGB(104, 124, 158)
	local shine = Color3.fromRGB(150, 220, 255)
	add(parent, "StoneTray", Vector3.new(1.9, 0.16, 0.95) * s, at * CFrame.new(0, 0.08 * s, 0), WOOD, M.Wood)
	for _, side in { -1, 1 } do
		local lip = at * CFrame.new(side * 0.88 * s, 0.24 * s, 0)
		add(parent, "StoneLip", Vector3.new(0.14, 0.28, 0.95) * s, lip, BRASS, M.Metal)
	end
	add(parent, "Whetstone", Vector3.new(1.6, 0.36, 0.7) * s, at * CFrame.new(0, 0.34 * s, 0), slab, M.Slate)
	add(
		parent,
		"StoneTop",
		Vector3.new(1.5, 0.08, 0.6) * s,
		at * CFrame.new(0, 0.54 * s, 0),
		slab:Lerp(Color3.new(1, 1, 1), 0.3),
		M.Slate
	)
	-- A star of light in the stone, and sparks over it.
	for k = 0, 2 do
		local ray = at * CFrame.new(0, 0.585 * s, 0) * CFrame.Angles(0, math.rad(k * 60 + 30), 0)
		add(parent, "StoneStar", Vector3.new(0.54, 0.03, 0.09) * s, ray, shine, M.Neon)
	end
	for k = 0, 3 do
		local spark = at
			* CFrame.new((k - 1.5) * 0.42 * s, (0.86 + k % 2 * 0.24) * s, (k % 3 - 1) * 0.16 * s)
			* CFrame.Angles(0.6, 0, math.rad(45))
		add(parent, "StoneSpark", Vector3.one * (0.09 + k % 2 * 0.04) * s, spark, shine, M.Neon)
	end
end

function MODELS.Boots(parent, at, s)
	local leather = Color3.fromRGB(150, 96, 56)
	local dark = leather:Lerp(Color3.new(), 0.35)
	local feather = Color3.fromRGB(244, 244, 250)
	for _, side in { -1, 1 } do
		local boot = at * CFrame.new(side * 0.42 * s, 0, 0) * CFrame.Angles(0, side * -0.12, 0)
		add(
			parent,
			"BootSole",
			Vector3.new(0.52, 0.12, 1.2) * s,
			boot * CFrame.new(0, 0.06 * s, -0.16 * s),
			dark,
			M.Leather
		)
		add(
			parent,
			"BootFoot",
			Vector3.new(0.48, 0.34, 0.8) * s,
			boot * CFrame.new(0, 0.29 * s, -0.08 * s),
			leather,
			M.Leather
		)
		local toe = boot * CFrame.new(0, 0.27 * s, -0.5 * s)
		add(parent, "BootToe", Vector3.one * 0.48 * s, toe, leather, M.Leather, BALL)
		local leg = boot * CFrame.new(0, 0.82 * s, 0.14 * s) * UPRIGHT
		add(parent, "BootLeg", Vector3.new(0.95, 0.52, 0.52) * s, leg, leather, M.Leather, CYLINDER)
		local cuff = boot * CFrame.new(0, 1.3 * s, 0.14 * s) * UPRIGHT
		add(parent, "BootCuff", Vector3.new(0.2, 0.62, 0.62) * s, cuff, dark, M.Leather, CYLINDER)
		local strap = boot * CFrame.new(0, 0.6 * s, 0.14 * s) * UPRIGHT
		add(parent, "BootStrap", Vector3.new(0.1, 0.57, 0.57) * s, strap, dark, M.Leather, CYLINDER)
		add(
			parent,
			"BootBuckle",
			Vector3.new(0.16, 0.16, 0.06) * s,
			boot * CFrame.new(0, 0.6 * s, -0.15 * s),
			GOLD,
			M.Metal
		)
		-- Three feathers on the outside.
		for k = 0, 2 do
			local wing = boot
				* CFrame.new(side * 0.3 * s, (0.86 + k * 0.13) * s, (0.3 + k * 0.06) * s)
				* CFrame.Angles(math.rad(28 + k * 16), 0, side * -0.18)
			add(parent, "BootFeather", Vector3.new(0.06, 0.17, 0.78 - k * 0.14) * s, wing, feather, M.Fabric)
		end
	end
end

-- Puts a copy of every model where the players' devices can find it.
function KeepsakeBuilder.shareModels()
	local goods = Instance.new("Folder")
	goods.Name = "MerchantGoods"
	for id, build in MODELS do
		local model = Instance.new("Model")
		model.Name = id
		build(model, CFrame.new(), 1)
		for _, item in model:GetDescendants() do
			if item:IsA("Light") then
				item:Destroy() -- they do nothing in a picture
			end
		end
		model.Parent = goods
	end
	goods.Parent = ReplicatedStorage
end

function KeepsakeBuilder.item(parent: Instance, id: string, at: CFrame, scale: number)
	local build = MODELS[id]
	if build then
		build(parent, at, scale)
	end
end

-- The steps the keepsakes stand on: X, Z and height, highest in the middle.
local STEPS = {
	{ 0, 0.9, 2.6 },
	{ -2.7, 0.5, 1.9 },
	{ 2.7, 0.5, 1.9 },
	{ -4.6, -1.1, 1.2 },
	{ 4.6, -1.1, 1.2 },
}
-- The dearest one gets the highest step.
local STEP_OF: { [string]: number } = {}
for i, keepsake in Config.WorldEvents.Merchant.Keepsakes do
	STEP_OF[keepsake.Id] = #Config.WorldEvents.Merchant.Keepsakes - i + 1
end

-- Shows these keepsakes on the plot's stand. Without any there is no stand.
function KeepsakeBuilder.show(plot: Model, owned: { [string]: boolean })
	local old = plot:FindFirstChild("KeepsakeStand")
	if old then
		old:Destroy()
	end
	local floor = plot.PrimaryPart
	if next(owned) == nil or floor == nil then
		return
	end
	local stand = Instance.new("Folder")
	stand.Name = "KeepsakeStand"
	local spot = Layout.KeepsakeStand
	-- Turned a little toward the way in from the village, like the rebirth gate.
	local at = Layout.base(floor) * CFrame.new(spot.X, 0, spot.Y) * CFrame.Angles(0, math.rad(-25), 0)
	local trim = plot:GetAttribute("TrimColor")
	local color = if typeof(trim) == "Color3" then trim else BRASS
	add(
		stand,
		"StandBase",
		Vector3.new(11.6, 0.4, 4.8),
		at * CFrame.new(0, 0.2, 0),
		Color3.fromRGB(62, 66, 74),
		M.Metal,
		{ Solid = true }
	)
	for id, step in STEP_OF do
		local place = STEPS[step]
		if place == nil then
			continue
		end
		local x, z, height = place[1], place[2], place[3]
		add(
			stand,
			"Step",
			Vector3.new(height, 1.9, 1.9),
			at * CFrame.new(x, 0.4 + height / 2, z) * UPRIGHT,
			Color3.fromRGB(88, 92, 102),
			M.Metal,
			{ Shape = Enum.PartType.Cylinder, Solid = true }
		)
		add(
			stand,
			"StepEdge",
			Vector3.new(0.12, 2, 2),
			at * CFrame.new(x, 0.3 + height, z) * UPRIGHT,
			color,
			if owned[id] then M.Neon else M.Metal,
			CYLINDER
		)
		if owned[id] then
			KeepsakeBuilder.item(stand, id, at * CFrame.new(x, 0.4 + height, z), 1.15)
		end
	end
	stand.Parent = plot
	CollectionService:AddTag(stand, "KeepsakeStand")
end

return KeepsakeBuilder
