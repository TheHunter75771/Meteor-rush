--!strict
--[[
	HubBuilder: lays out the village in the middle of the world.

	From the middle outward:
	  - the square, with the meteor monument, market stalls, a well and the
	    leaderboards
	  - a ring of twelve lots facing the square: four shops, an inn, a windmill,
	    a bell tower and five cottages
	  - back gardens with trees, fences and vegetable beds
	Six streets run to the plots and six lanes run out between them to the wilds.
	The buildings themselves are in VillageBuildings.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Shops = require(ReplicatedStorage.Shared.Shops)
local Buildings = require(script.Parent.VillageBuildings)
local Kit = require(script.Parent.VillageKit)
local WorldParts = require(script.Parent.WorldParts)

local HubBuilder = {}

local GROUND_TOP = WorldParts.GROUND_TOP
local polar = WorldParts.polar
local block, deco, pillar = Kit.block, Kit.deco, Kit.pillar
local C = Kit.Colors
local M = Enum.Material
local BALL = Enum.PartType.Ball

local SQUARE_RADIUS = 60 -- the paved square
local LOT_RADIUS = 90 -- middle of each building
local VILLAGE_EDGE = Config.Map.PlotRingRadius - Config.Map.PlotSize / 2 -- where the plots start
local STREET_WIDTH = 10

local SHOP_ANGLES: { [string]: number } = {} -- filled in from LOTS, in degrees

-- What stands on each lot. Lots are 30 degrees apart, starting at 15.
local LOTS = {
	"PickaxeShop",
	"CottageBlue",
	"Inn",
	"BackpackShop",
	"CottageGreen",
	"Windmill",
	"UpgradeShop",
	"CottageRed",
	"BellTower",
	"PassShop",
	"CottageStone",
	"CottageGold",
}

local COTTAGES: { [string]: Buildings.CottageLook } = {
	CottageBlue = {
		Wall = Color3.fromRGB(232, 224, 206),
		Roof = Color3.fromRGB(76, 100, 134),
		Trim = Color3.fromRGB(70, 112, 160),
		Flowers = Color3.fromRGB(240, 120, 150),
	},
	CottageGreen = {
		Wall = Color3.fromRGB(240, 226, 190),
		Roof = Color3.fromRGB(138, 82, 58),
		Trim = Color3.fromRGB(72, 124, 82),
		Flowers = Color3.fromRGB(255, 200, 80),
		SideRidge = true,
	},
	CottageRed = {
		Wall = Color3.fromRGB(238, 214, 186),
		Roof = Color3.fromRGB(110, 76, 66),
		Trim = Color3.fromRGB(168, 66, 56),
		Flowers = Color3.fromRGB(230, 90, 90),
	},
	CottageStone = {
		Wall = Color3.fromRGB(152, 148, 142),
		Roof = Color3.fromRGB(82, 94, 88),
		Trim = Color3.fromRGB(100, 76, 130),
		Flowers = Color3.fromRGB(180, 140, 240),
		Stone = true,
		SideRidge = true,
	},
	CottageGold = {
		Wall = Color3.fromRGB(244, 218, 160),
		Roof = Color3.fromRGB(128, 72, 54),
		Trim = Color3.fromRGB(64, 100, 110),
		Flowers = Color3.fromRGB(255, 150, 90),
	},
}

local function shopById(id: string): Shops.Shop?
	for _, shop in Shops do
		if shop.Id == id then
			return shop
		end
	end
	return nil
end

-- The ground at (angle in degrees, distance), turned so -Z faces the middle.
local function facingIn(degrees: number, distance: number): CFrame
	local spot = polar(math.rad(degrees), distance) + Vector3.new(0, GROUND_TOP, 0)
	return CFrame.lookAt(spot, Vector3.new(0, GROUND_TOP, 0))
end

local function disc(parent: Instance, name: string, radius: number, top: number, color: Color3, material: Enum.Material)
	pillar(parent, name, 1, radius * 2, CFrame.new(0, top - 0.5, 0), color, material, true)
end

-- Streets -----------------------------------------------------------------------------

local function buildStreet(parent: Instance, degrees: number, random: Random)
	local from, to = SQUARE_RADIUS - 2, VILLAGE_EDGE
	local at = facingIn(degrees, (from + to) / 2)
	local street = block(
		parent,
		"Path",
		Vector3.new(STREET_WIDTH, 0.4, to - from),
		at * CFrame.new(0, 0.2, 0),
		Color3.fromRGB(158, 148, 134),
		M.Cobblestone
	)
	street.CastShadow = false
	for distance = from + 4, to - 2, 7 do
		for _, side in { -1, 1 } do
			deco(
				parent,
				"PathStone",
				Vector3.new(random:NextNumber(1, 1.7), random:NextNumber(0.6, 1), random:NextNumber(1.6, 2.8)),
				facingIn(degrees, distance)
					* CFrame.new(side * (STREET_WIDTH / 2 + 0.4), 0.3, 0)
					* CFrame.Angles(0, random:NextNumber(-0.3, 0.3), 0),
				C.Stone:Lerp(Color3.new(), random:NextNumber(0, 0.2)),
				M.Slate
			)
		end
	end
	for _, side in { -1, 1 } do
		Kit.lampPost(
			parent,
			facingIn(degrees, 108) * CFrame.new(side * 7, 0, 0) * CFrame.Angles(0, side * math.pi / 2, 0)
		)
	end
end

-- An arch over each lane that leads out to the wilds.
local function buildArch(parent: Instance, degrees: number)
	local at = facingIn(degrees, VILLAGE_EDGE - 6)
	for _, side in { -1, 1 } do
		local x = side * 7
		block(parent, "ArchFoot", Vector3.new(2.6, 3, 2.6), at * CFrame.new(x, 1.5, 0), C.Stone, M.Cobblestone)
		block(parent, "ArchPost", Vector3.new(1.2, 11, 1.2), at * CFrame.new(x, 8, 0), C.Timber, M.Wood)
		Kit.beam(
			parent,
			"ArchBrace",
			(at * CFrame.new(x, 9.5, 0)).Position,
			(at * CFrame.new(side * 3.4, 13, 0)).Position,
			0.7,
			C.Timber,
			M.Wood
		)
		Kit.lantern(parent, at * CFrame.new(side * 4.6, 13, 0))
	end
	block(parent, "ArchBeam", Vector3.new(18, 1.2, 1.4), at * CFrame.new(0, 13.6, 0), C.DarkTimber, M.Wood)
	-- One side greets people coming in; the other points out to the meteors.
	local outside = at * CFrame.Angles(0, math.pi, 0)
	Kit.sign(parent, outside * CFrame.new(0, 16, -0.4), 13, 2.8, "METEOR VILLAGE", Color3.fromRGB(150, 74, 52), 160)
	Kit.sign(parent, at * CFrame.new(0, 16, -0.4), 13, 2.8, "TO THE METEORS", Color3.fromRGB(66, 92, 128), 160)
end

-- The square ---------------------------------------------------------------------------

local function buildMonument(parent: Instance)
	for i, step in { { 17, 1.2 }, { 14, 2 }, { 11, 2.8 } } do
		disc(
			parent,
			"MonumentStep",
			step[1],
			GROUND_TOP + step[2],
			if i % 2 == 0 then C.DarkStone else C.Stone,
			M.Cobblestone
		)
	end
	local pedestal = block(
		parent,
		"Pedestal",
		Vector3.new(12, 6, 12),
		CFrame.new(0, GROUND_TOP + 5.6, 0),
		Color3.fromRGB(120, 114, 124),
		M.Marble
	)
	for _, y in { -2.7, 2.8 } do
		block(
			parent,
			"PedestalTrim",
			Vector3.new(13.4, 0.9, 13.4),
			pedestal.CFrame * CFrame.new(0, y, 0),
			Color3.fromRGB(86, 80, 94),
			M.Marble
		)
	end
	-- The game's name carved into all four sides.
	for i = 0, 3 do
		Kit.sign(
			parent,
			pedestal.CFrame * CFrame.Angles(0, i * math.pi / 2, 0) * CFrame.new(0, 0.1, -6.2),
			10,
			3,
			"METEOR RUSH",
			Color3.fromRGB(70, 60, 84),
			140
		)
	end
	-- The village's own meteor, held up by four iron claws.
	local rock = CFrame.new(0, GROUND_TOP + 15.5, 0)
	local stone = Color3.fromRGB(74, 60, 58)
	local core = block(parent, "MonumentMeteor", Vector3.one * 11, rock, stone, M.Basalt)
	core.Shape = BALL
	local random = Random.new(11)
	for i = 1, 14 do
		local direction = random:NextUnitVector()
		local size = random:NextNumber(3, 5.5)
		deco(
			parent,
			"MonumentLump",
			Vector3.new(size, size * 0.8, size),
			CFrame.lookAt(rock.Position + direction * 4.2, rock.Position) * CFrame.Angles(i, i * 2, 0),
			stone:Lerp(Color3.new(), random:NextNumber(0, 0.25)),
			M.Basalt
		)
		if i % 2 == 0 then
			deco(
				parent,
				"MonumentCrystal",
				Vector3.new(0.9, 0.9, random:NextNumber(2.4, 4)),
				CFrame.lookAt(rock.Position + direction * 6.4, rock.Position + direction * 20),
				Color3.fromRGB(255, 150, 60),
				M.Neon
			)
		end
	end
	for i = 0, 3 do
		local turn = CFrame.Angles(0, math.rad(45) + i * math.pi / 2, 0)
		Kit.beam(
			parent,
			"MonumentClaw",
			(CFrame.new(0, GROUND_TOP + 8.6, 0) * turn * CFrame.new(0, 0, -7)).Position,
			(CFrame.new(0, GROUND_TOP + 14, 0) * turn * CFrame.new(0, 0, -6.2)).Position,
			1,
			C.Iron,
			M.Metal
		)
	end
	local fire = Instance.new("Fire")
	fire.Size = 7
	fire.Heat = 5
	fire.Parent = core
	WorldParts.light(core, Color3.fromRGB(255, 140, 50), 40, 1.6)
	-- Flower beds around the steps.
	for i = 0, 11 do
		if i % 3 ~= 0 then
			local at = facingIn(i * 30, 19.5)
			deco(parent, "FlowerBed", Vector3.new(7, 1, 2.6), at * CFrame.new(0, 0.9, 0), C.Stone, M.Cobblestone)
			deco(parent, "FlowerBedLeaves", Vector3.new(6.4, 0.7, 2), at * CFrame.new(0, 1.6, 0), C.Leaf, M.Grass)
			for j = -2, 2 do
				deco(
					parent,
					"Flower",
					Vector3.one * 0.8,
					at * CFrame.new(j * 1.3, 2.2, (j % 2) * 0.8 - 0.4),
					Color3.fromHSV(((i + j) % 5) / 5 * 0.2 + (if j % 2 == 0 then 0.85 else 0), 0.55, 1),
					M.SmoothPlastic,
					BALL
				)
			end
		end
	end
end

-- A market stall with a cloth roof and goods for sale.
local function buildStall(parent: Instance, at: CFrame, cloth: Color3, goods: { Color3 })
	for _, x in { -4.2, 4.2 } do
		for _, z in { -2.4, 2.4 } do
			block(parent, "StallPost", Vector3.new(0.5, 8, 0.5), at * CFrame.new(x, 4, z), C.Timber, M.Wood)
		end
	end
	block(parent, "StallTable", Vector3.new(9, 0.5, 4), at * CFrame.new(0, 3, -0.6), C.Plank, M.WoodPlanks)
	deco(parent, "StallSkirt", Vector3.new(9, 2.6, 0.2), at * CFrame.new(0, 1.5, -2.5), cloth, M.Fabric)
	for i = 0, 3 do
		local x = -3.75 + i * 2.5
		for _, side in { -1, 1 } do
			deco(
				parent,
				"StallRoof",
				Vector3.new(2.5, 0.25, 3.9),
				at * CFrame.new(x, 8.9, side * 1.8) * CFrame.Angles(math.rad(side * 24), 0, 0),
				if i % 2 == 0 then cloth else Color3.fromRGB(250, 243, 228),
				M.Fabric
			)
		end
	end
	for i, color in goods do
		local tray = at * CFrame.new(-4.3 + i * 2.9 - 1.5, 3.4, -0.8)
		deco(parent, "Tray", Vector3.new(2.4, 0.5, 3), tray, C.Timber, M.WoodPlanks)
		for n = 0, 5 do
			deco(
				parent,
				"Goods",
				Vector3.one * 0.85,
				tray * CFrame.new(-0.6 + (n % 2) * 1.2, 0.5, -0.9 + (n // 2) * 0.9),
				color:Lerp(Color3.new(1, 1, 1), (n % 3) * 0.08),
				M.SmoothPlastic,
				BALL
			)
		end
	end
	Kit.crate(parent, at * CFrame.new(6.4, 0, 0.6) * CFrame.Angles(0, 0.4, 0), 2.2)
end

local function buildWell(parent: Instance, at: CFrame)
	pillar(parent, "WellWall", 3, 7, at * CFrame.new(0, 1.5, 0), C.Stone, M.Cobblestone, true)
	pillar(parent, "WellRim", 0.5, 7.6, at * CFrame.new(0, 3.1, 0), C.DarkStone, M.Slate, true)
	pillar(parent, "WellWater", 0.2, 5.4, at * CFrame.new(0, 3.35, 0), Color3.fromRGB(70, 140, 190), M.Glass)
	for _, x in { -3, 3 } do
		block(parent, "WellPost", Vector3.new(0.6, 7, 0.6), at * CFrame.new(x, 6, 0), C.Timber, M.Wood)
	end
	pillar(
		parent,
		"WellWinch",
		6.4,
		0.8,
		at * CFrame.new(0, 7.2, 0) * CFrame.Angles(0, 0, math.rad(90)),
		C.Plank,
		M.Wood
	)
	deco(parent, "WellRope", Vector3.new(0.15, 2.2, 0.15), at * CFrame.new(0, 6, 0), C.Plank, M.Fabric)
	pillar(parent, "WellBucket", 1.2, 1.2, at * CFrame.new(0, 4.5, 0), C.Timber, M.WoodPlanks)
	Kit.roof(
		parent,
		8,
		5,
		2.8,
		at * CFrame.new(0, 9.4, 0) * CFrame.Angles(0, math.pi / 2, 0),
		Color3.fromRGB(128, 72, 54),
		0.8
	)
end

local function buildBench(parent: Instance, at: CFrame)
	local seat = block(parent, "Bench", Vector3.new(6, 0.5, 2), at * CFrame.new(0, 2, 0), C.Plank, M.WoodPlanks)
	deco(
		parent,
		"BenchBack",
		Vector3.new(6, 1.6, 0.4),
		seat.CFrame * CFrame.new(0, 1.4, 1) * CFrame.Angles(math.rad(8), 0, 0),
		C.Plank,
		M.WoodPlanks
	)
	for _, side in { -1, 1 } do
		deco(
			parent,
			"BenchLeg",
			Vector3.new(0.5, 1.8, 1.8),
			seat.CFrame * CFrame.new(side * 2.4, -1, 0),
			C.Iron,
			M.Metal
		)
	end
end

-- A post with one painted arrow board for each shop, pointing the way there.
local function buildSignpost(parent: Instance, at: CFrame)
	local origin = at.Position
	block(parent, "SignpostFoot", Vector3.new(2, 1, 2), at * CFrame.new(0, 0.5, 0), C.DarkStone, M.Cobblestone)
	block(parent, "Signpost", Vector3.new(0.7, 13, 0.7), at * CFrame.new(0, 6.5, 0), C.DarkTimber, M.Wood)
	for i, shop in Shops do
		local target = polar(math.rad(SHOP_ANGLES[shop.Id]), LOT_RADIUS - 15)
		local y = GROUND_TOP + 12 - (i - 1) * 1.8
		local from = Vector3.new(origin.X, y, origin.Z)
		-- -Z points at the shop. Turned so the board's long side runs that way.
		local toward = CFrame.lookAt(from, Vector3.new(target.X, y, target.Z))
		local board = deco(
			parent,
			"SignpostBoard",
			Vector3.new(6.4, 1.4, 0.35),
			toward * CFrame.new(0, 0, -3.1) * CFrame.Angles(0, math.pi / 2, 0),
			shop.Color,
			M.WoodPlanks
		)
		for _, tilt in { -1, 1 } do
			deco(
				parent,
				"SignpostTip",
				Vector3.new(0.34, 0.99, 0.99),
				toward * CFrame.new(tilt * 0.004, 0, -6.3) * CFrame.Angles(math.rad(45), 0, 0),
				shop.Color,
				M.WoodPlanks
			)
		end
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			local gui = WorldParts.surfaceScreen(board, "Text" .. face.Name, face)
			gui.LightInfluence = 0.3
			gui.MaxDistance = 70
			WorldParts.screenText(
				gui,
				"Label",
				shop.DisplayName,
				UDim2.fromScale(0.05, 0.1),
				UDim2.fromScale(0.9, 0.8),
				Color3.fromRGB(255, 250, 235),
				Enum.Font.FredokaOne
			)
		end
	end
end

-- Little flags strung between two points.
local function buildBunting(parent: Instance, from: Vector3, to: Vector3, seed: number)
	local count = 8
	local last = from
	for i = 1, count do
		local t = i / count
		local sag = math.sin(t * math.pi) * 3
		local point = from:Lerp(to, t) - Vector3.new(0, sag, 0)
		Kit.beam(parent, "BuntingRope", last, point, 0.12, C.Plank, M.Fabric)
		if i < count then
			local along = CFrame.lookAt(point, to)
			deco(
				parent,
				"BuntingFlag",
				Vector3.new(0.12, 1.3, 1.3),
				CFrame.new(point - Vector3.new(0, 0.5, 0)) * along.Rotation * CFrame.Angles(math.rad(45), 0, 0),
				Shops[(i + seed) % #Shops + 1].Color:Lerp(Color3.new(1, 1, 1), 0.2),
				M.Fabric
			)
		end
		last = point
	end
end

local function buildSquare(parent: Instance)
	disc(parent, "SquareEdge", SQUARE_RADIUS + 1.6, GROUND_TOP + 0.35, C.DarkStone, M.Slate)
	disc(parent, "Square", SQUARE_RADIUS, GROUND_TOP + 0.5, Color3.fromRGB(172, 160, 144), M.Cobblestone)
	disc(parent, "SquareRing", 38, GROUND_TOP + 0.56, Color3.fromRGB(132, 124, 118), M.Slate)
	disc(parent, "SquareMiddle", 35, GROUND_TOP + 0.62, Color3.fromRGB(184, 172, 154), M.Cobblestone)
	buildMonument(parent)

	-- Market stalls and a well around the monument, between the streets.
	local cloths = {
		Color3.fromRGB(196, 72, 66),
		Color3.fromRGB(70, 130, 180),
		Color3.fromRGB(88, 150, 84),
	}
	local goods = {
		{ Color3.fromRGB(214, 60, 50), Color3.fromRGB(240, 160, 50), Color3.fromRGB(120, 180, 70) },
		{ Color3.fromRGB(110, 200, 255), Color3.fromRGB(255, 140, 60), Color3.fromRGB(190, 120, 255) },
		{ Color3.fromRGB(225, 180, 110), Color3.fromRGB(170, 110, 60), Color3.fromRGB(245, 225, 160) },
	}
	for i, degrees in { 45, 165, 315 } do
		buildStall(parent, facingIn(degrees, 45) * CFrame.new(0, 0.5, 0), cloths[i], goods[i])
	end
	buildWell(parent, facingIn(225, 46) * CFrame.new(0, 0.5, 0))
	for _, degrees in { 15, 75, 135, 195, 255, 315 } do
		buildBench(parent, facingIn(degrees, 31) * CFrame.new(0, 0.6, 0))
	end

	-- Leaderboards, readable from both sides.
	for i, board in Config.Leaderboards.Boards do
		local degrees = ({ 90, 255, 345 })[i]
		if degrees then
			Buildings.leaderboard(parent, facingIn(degrees, 44) * CFrame.new(0, 0.5, 0), board)
		end
	end

	-- Lamps around the edge, with flags strung between them.
	local tops: { Vector3 } = {}
	for i = 0, 11 do
		local degrees = i * 30 + 7
		Kit.lampPost(parent, facingIn(degrees, SQUARE_RADIUS - 2) * CFrame.new(0, 0.4, 0))
		table.insert(tops, polar(math.rad(degrees), SQUARE_RADIUS - 2) + Vector3.new(0, GROUND_TOP + 11.4, 0))
	end
	for i = 1, #tops do
		-- No flags in front of the shops, so nothing hides what they sell.
		if shopById(LOTS[i]) == nil then
			buildBunting(parent, tops[i], tops[i % #tops + 1], i)
		end
	end
	-- Signposts where each street from a plot reaches the square.
	for i = 0, 5 do
		buildSignpost(parent, facingIn(i * 60 - 8, SQUARE_RADIUS - 4) * CFrame.new(0, 0.5, 0))
	end
end

-- Back gardens ------------------------------------------------------------------------------

local function buildGarden(parent: Instance, degrees: number, index: number, random: Random)
	local at = facingIn(degrees, LOT_RADIUS + 21)
	local function spot(x: number, z: number): Vector3
		return (at * CFrame.new(x, 0, z)).Position
	end
	Kit.tree(
		parent,
		at * CFrame.new(-13, 0, 3),
		random:NextNumber(0.9, 1.25),
		if index % 3 == 0 then Color3.fromRGB(222, 140, 160) else nil
	)
	Kit.tree(
		parent,
		at * CFrame.new(14, 0, 5),
		random:NextNumber(0.8, 1.1),
		if index % 4 == 1 then Color3.fromRGB(206, 150, 60) else C.DarkLeaf
	)
	Kit.fence(parent, spot(-18, 9), spot(18, 9))
	if index % 2 == 0 then
		-- Rows of vegetables.
		for row = 0, 2 do
			local bed = at * CFrame.new(0, 0, -2 + row * 3)
			deco(
				parent,
				"VegetableBed",
				Vector3.new(14, 0.7, 1.8),
				bed * CFrame.new(0, 0.3, 0),
				Color3.fromRGB(94, 66, 46),
				M.Ground
			)
			for j = -3, 3 do
				deco(
					parent,
					"Vegetable",
					Vector3.one * random:NextNumber(0.9, 1.3),
					bed * CFrame.new(j * 1.9, 1, 0),
					if row == 1 then Color3.fromRGB(226, 128, 44) else C.Leaf,
					if row == 1 then M.SmoothPlastic else M.Grass,
					BALL
				)
			end
		end
	else
		-- Hay bales and a barrel.
		local hay = Color3.fromRGB(222, 190, 104)
		for _, bale in { { -3, 1.5, 0 }, { 1.6, 1.5, 0.6 }, { -0.7, 4.3, 0.2 } } do
			deco(
				parent,
				"Hay",
				Vector3.new(4.2, 3, 3),
				at * CFrame.new(bale[1], bale[2], bale[3]) * CFrame.Angles(0, bale[2] * 0.1, 0),
				hay,
				M.Grass
			)
		end
		Kit.barrel(parent, at * CFrame.new(6.4, 0, 1))
	end
end

-- ------------------------------------------------------------------------------------------

function HubBuilder.build(map: Folder)
	local folder = Instance.new("Folder")
	folder.Name = "Hub"
	folder.Parent = map
	local random = Random.new(Config.Decor.Seed + 5)

	for i, lot in LOTS do
		if shopById(lot) then
			SHOP_ANGLES[lot] = 15 + (i - 1) * 30
		end
	end

	buildSquare(folder)
	for i = 0, 11 do
		buildStreet(folder, i * 30, random)
		if i % 2 == 1 then
			buildArch(folder, i * 30) -- the lanes between plots
		end
	end
	for i, lot in LOTS do
		local degrees = 15 + (i - 1) * 30
		local at = facingIn(degrees, LOT_RADIUS)
		local shop = shopById(lot)
		if shop then
			Buildings.shop(folder, at, shop)
			-- A paved yard from the square up to the counter.
			block(
				folder,
				"ShopYard",
				Vector3.new(20, 0.4, LOT_RADIUS - 9 - SQUARE_RADIUS + 3),
				facingIn(degrees, (LOT_RADIUS - 9 + SQUARE_RADIUS - 3) / 2) * CFrame.new(0, 0.2, 0),
				Color3.fromRGB(164, 152, 138),
				M.Cobblestone
			).CastShadow =
				false
		elseif lot == "Inn" then
			Buildings.inn(folder, at)
		elseif lot == "Windmill" then
			Buildings.windmill(folder, at)
		elseif lot == "BellTower" then
			Buildings.bellTower(folder, at)
		else
			Buildings.cottage(folder, at, COTTAGES[lot])
		end
		buildGarden(folder, degrees, i, random)
	end

	-- Neutral spawn in the square, used only if a plot is missing.
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "CenterSpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(8, 1, 8)
	spawn.CFrame = CFrame.new(0, GROUND_TOP + 0.6, 26)
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.Neutral = true
	spawn.Parent = folder
end

return HubBuilder
