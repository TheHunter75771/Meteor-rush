--!strict
--[[
	VillageGrounds: everything in the village that isn't a building.

	The market, benches, signposts, the pond, the farm, the orchard, the campfire
	and the gardens. Each function takes the folder to build in and `at`: the
	ground at the middle of the spot, with -Z facing the village square.

	Spots made with Kit.villagerSpot are where the client puts working villagers.
]]

local Kit = require(script.Parent.VillageKit)
local Meshes = require(script.Parent.VillageMeshes)
local WorldParts = require(script.Parent.WorldParts)

local VillageGrounds = {}

local C = Kit.Colors
local M = Enum.Material
local BALL = Enum.PartType.Ball
local block, deco, pillar, beam = Kit.block, Kit.deco, Kit.pillar, Kit.beam

local WHITE = Color3.fromRGB(250, 243, 228)
local SOIL = Color3.fromRGB(94, 66, 46)
local HAY = Color3.fromRGB(196, 166, 96)
local WATER = Color3.fromRGB(62, 112, 122)

-- Square and market ---------------------------------------------------------------------

-- A market stall with a cloth roof and goods for sale. Customers stand at -Z.
function VillageGrounds.stall(parent: Instance, at: CFrame, cloth: Color3, goods: { Color3 }, bread: boolean?)
	local modeled = Meshes.place(parent, "StallFrame", at, C.Timber, M.Wood) ~= nil
	local dyed = Kit.faded(cloth, 0.25)
	if modeled then
		Kit.stopper(parent, Vector3.new(9, 3.2, 4.4), at * CFrame.new(0, 1.6, -0.4))
	end
	for _, x in if modeled then {} else { -4.2, 4.2 } do
		for _, z in { -2.4, 2.4 } do
			block(parent, "StallPost", Vector3.new(0.5, 8, 0.5), at * CFrame.new(x, 4, z), C.Timber, M.Wood)
		end
	end
	if not modeled then
		block(parent, "StallTable", Vector3.new(9, 0.5, 4), at * CFrame.new(0, 3, -0.6), C.Plank, M.WoodPlanks)
		deco(parent, "StallSkirt", Vector3.new(9, 2.6, 0.2), at * CFrame.new(0, 1.5, -2.5), cloth, M.Fabric)
	end
	for i = 0, 3 do
		local x = -3.75 + i * 2.5
		for _, side in { -1, 1 } do
			local ridge = at * CFrame.new(x, 9.75, 0) * CFrame.Angles(0, if side > 0 then math.pi else 0, 0)
			local stripe = if i % 2 == 0 then dyed else Color3.fromRGB(228, 218, 196)
			if Meshes.place(parent, "StallStripe", ridge, stripe, M.Fabric) then
				continue
			end
			deco(
				parent,
				"StallRoof",
				Vector3.new(2.5, 0.25, 3.9),
				at * CFrame.new(x, 8.9, side * 1.8) * CFrame.Angles(math.rad(side * 24), 0, 0),
				if i % 2 == 0 then cloth else WHITE,
				M.Fabric
			)
		end
	end
	for i, color in goods do
		local tray = at * CFrame.new(-4.3 + i * 2.9 - 1.5, 3.4, -0.8) * CFrame.Angles(math.rad(-8), 0, 0)
		if Meshes.place(parent, "Tray", tray * CFrame.new(0, -0.1, 0), C.Plank, M.Wood) then
			local heap = if bread then "BreadHeap" else "FruitHeap"
			local shade = Kit.faded(color, 0.2)
			Meshes.place(parent, heap, tray * CFrame.new(0, -0.1, 0), shade, if bread then M.Sand else M.SmoothPlastic)
			continue
		end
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
	-- A price board, spare stock and a lantern.
	deco(
		parent,
		"PriceBoard",
		Vector3.new(1.8, 2.2, 0.2),
		at * CFrame.new(-5.8, 1.05, -2.2) * CFrame.Angles(math.rad(12), 0.3, 0),
		Color3.fromRGB(44, 48, 46),
		M.Slate
	)
	Kit.crate(parent, at * CFrame.new(6.4, 0, 0.6) * CFrame.Angles(0, 0.4, 0), 2.2)
	Kit.lantern(parent, at * CFrame.new(3.4, 8.55, -2.6))
	Kit.villagerSpot(parent, at * CFrame.new(0, 0, 3), "Seller")
end

function VillageGrounds.well(parent: Instance, at: CFrame)
	local small = Vector3.new(7 / 17, 0.6, 7 / 17)
	local modeled = Meshes.place(parent, "TowerStones", at, C.Stone, M.Slate, small) ~= nil
	pillar(
		parent,
		"WellWall",
		3,
		if modeled then 6.8 else 7,
		at * CFrame.new(0, 1.5, 0),
		if modeled then C.Mortar else C.Stone,
		if modeled then M.Concrete else M.Cobblestone,
		true
	)
	pillar(parent, "WellRim", 0.5, 7.6, at * CFrame.new(0, 3.1, 0), C.DarkStone, M.Slate, true)
	pillar(parent, "WellWater", 0.2, 5.4, at * CFrame.new(0, 3.35, 0), WATER, M.Glass)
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

-- A bench. Whoever sits on it faces -Z.
function VillageGrounds.bench(parent: Instance, at: CFrame, sitter: boolean?)
	if Meshes.place(parent, "Bench", at, C.Plank, M.Wood) then
		Meshes.place(parent, "BenchIron", at, C.Iron, M.Metal)
		Kit.stopper(parent, Vector3.new(6, 0.4, 2), at * CFrame.new(0, 1.45, 0))
		if sitter then
			Kit.villagerSpot(parent, at * CFrame.new(1.3, 0, 0), "Sit")
		end
		return
	end
	local seat = block(parent, "Bench", Vector3.new(6, 0.4, 2), at * CFrame.new(0, 1.45, 0), C.Plank, M.WoodPlanks)
	for _, y in { 0.9, 1.8 } do
		deco(
			parent,
			"BenchBack",
			Vector3.new(6, 0.65, 0.3),
			seat.CFrame * CFrame.new(0, y, 1 + y * 0.12) * CFrame.Angles(math.rad(8), 0, 0),
			C.Plank,
			M.WoodPlanks
		)
	end
	for _, side in { -1, 1 } do
		deco(
			parent,
			"BenchLeg",
			Vector3.new(0.4, 1.4, 1.8),
			seat.CFrame * CFrame.new(side * 2.4, -0.8, 0),
			C.Iron,
			M.Metal
		)
		deco(
			parent,
			"BenchArm",
			Vector3.new(0.4, 0.3, 2),
			seat.CFrame * CFrame.new(side * 2.8, 1.1, 0),
			C.Iron,
			M.Metal
		)
		for _, z in { -0.8, 0.95 } do
			deco(
				parent,
				"BenchPost",
				Vector3.new(0.3, if z > 0 then 2.4 else 1.1, 0.3),
				seat.CFrame * CFrame.new(side * 2.8, if z > 0 then 1.1 else 0.5, z),
				C.Iron,
				M.Metal
			)
		end
	end
	if sitter then
		Kit.villagerSpot(parent, at * CFrame.new(1.3, 0, 0), "Sit")
	end
end

export type Arrow = { Text: string, Color: Color3, Target: Vector3 }

-- A post with one painted arrow board for each place, pointing the way there.
function VillageGrounds.signpost(parent: Instance, at: CFrame, arrows: { Arrow })
	local origin = at.Position
	Kit.masonry(parent, "SignpostFoot", Vector3.new(2, 1, 2), at, C.DarkStone)
	block(parent, "Signpost", Vector3.new(0.7, 13, 0.7), at * CFrame.new(0, 6.5, 0), C.DarkTimber, M.Wood)
	for i, arrow in arrows do
		local y = origin.Y + 12 - (i - 1) * 1.8
		local from = Vector3.new(origin.X, y, origin.Z)
		-- -Z points at the place. Turned so the board's long side runs that way.
		local toward = CFrame.lookAt(from, Vector3.new(arrow.Target.X, y, arrow.Target.Z))
		local board = deco(
			parent,
			"SignpostBoard",
			Vector3.new(6.4, 1.4, 0.35),
			toward * CFrame.new(0, 0, -3.1) * CFrame.Angles(0, math.pi / 2, 0),
			Kit.faded(arrow.Color),
			M.Wood,
			Enum.PartType.Block
		)
		for _, tilt in { -1, 1 } do
			deco(
				parent,
				"SignpostTip",
				Vector3.new(0.34, 0.99, 0.99),
				toward * CFrame.new(tilt * 0.004, 0, -6.3) * CFrame.Angles(math.rad(45), 0, 0),
				Kit.faded(arrow.Color),
				M.Wood
			)
		end
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			local gui = WorldParts.surfaceScreen(board, "Text" .. face.Name, face)
			gui.LightInfluence = 0.3
			gui.MaxDistance = 70
			WorldParts.screenText(
				gui,
				"Label",
				arrow.Text,
				UDim2.fromScale(0.05, 0.1),
				UDim2.fromScale(0.9, 0.8),
				Color3.fromRGB(255, 250, 235),
				Enum.Font.FredokaOne
			)
		end
	end
end

-- Little flags strung between two points.
function VillageGrounds.bunting(parent: Instance, from: Vector3, to: Vector3, colors: { Color3 })
	local count = math.max(6, math.floor((to - from).Magnitude / 3))
	local last = from
	for i = 1, count do
		local t = i / count
		local point = from:Lerp(to, t) - Vector3.new(0, math.sin(t * math.pi) * 2.5, 0)
		beam(parent, "BuntingRope", last, point, 0.12, C.Plank, M.Fabric)
		if i < count then
			local along = CFrame.lookAt(point, to)
			deco(
				parent,
				"BuntingFlag",
				Vector3.new(0.12, 1.3, 1.3),
				CFrame.new(point - Vector3.new(0, 0.5, 0)) * along.Rotation * CFrame.Angles(math.rad(45), 0, 0),
				colors[i % #colors + 1]:Lerp(Color3.new(1, 1, 1), 0.2),
				M.Fabric
			)
		end
		last = point
	end
end

function VillageGrounds.plainCart(parent: Instance, at: CFrame)
	block(parent, "CartBed", Vector3.new(4.4, 0.4, 6), at * CFrame.new(0, 2, 0), C.Plank, M.WoodPlanks)
	for _, side in { -1, 1 } do
		deco(parent, "CartSide", Vector3.new(0.3, 1.5, 6), at * CFrame.new(side * 2.1, 2.9, 0), C.Timber, M.WoodPlanks)
		deco(parent, "CartEnd", Vector3.new(4.4, 1.5, 0.3), at * CFrame.new(0, 2.9, side * 2.9), C.Timber, M.WoodPlanks)
		deco(
			parent,
			"CartHandle",
			Vector3.new(0.3, 0.3, 4),
			at * CFrame.new(side * 1.6, 1.6, -4.6) * CFrame.Angles(math.rad(-14), 0, 0),
			C.Timber,
			M.Wood
		)
		local wheel = at * CFrame.new(side * 2.6, 1.7, 0.6)
		pillar(parent, "CartWheel", 0.4, 3.4, wheel * CFrame.Angles(0, 0, math.rad(90)), C.DarkTimber, M.Wood)
		pillar(parent, "CartHub", 0.6, 0.9, wheel * CFrame.Angles(0, 0, math.rad(90)), C.Iron, M.Metal)
	end
end

-- A two-wheeled hand cart with something in it.
function VillageGrounds.cart(parent: Instance, at: CFrame, load: Color3, material: Enum.Material)
	local modeled = Meshes.place(parent, "CartBody", at, C.Timber:Lerp(C.Plank, 0.5), M.Wood) ~= nil
	if modeled then
		Kit.stopper(parent, Vector3.new(5, 4, 6.4), at * CFrame.new(0, 2, 0))
		for _, side in { -1, 1 } do
			Meshes.place(parent, "Wheel", at * CFrame.new(side * 2.85, 1.7, 0.6), C.DarkTimber, M.Wood)
		end
	else
		VillageGrounds.plainCart(parent, at)
	end
	for i, lump in { { -0.9, 3, -1.5, 2 }, { 0.8, 3.1, -0.6, 2.2 }, { -0.6, 3.2, 0.8, 2.3 }, { 0.9, 3, 1.7, 1.9 } } do
		local spot = at * CFrame.new(lump[1], lump[2], lump[3])
		local shade = Kit.faded(load, 0.15):Lerp(Color3.new(), (i % 2) * 0.12)
		local piece = if material == M.SmoothPlastic then "Pumpkin" elseif material == M.Grass then "HayBale" else "Sack"
		local by = if piece == "HayBale"
			then Vector3.new(0.5, 0.55, 0.65)
			else Vector3.one * lump[4] * (if piece == "Sack" then 0.45 else 0.7)
		if piece == "Sack" then
			spot *= CFrame.new(0, -0.9, 0)
		end
		if Meshes.place(parent, piece, spot * CFrame.Angles(0, i * 2, 0), shade, material, by) then
			continue
		end
		deco(
			parent,
			"CartLoad",
			Vector3.one * lump[4],
			at * CFrame.new(lump[1], lump[2], lump[3]) * CFrame.Angles(i, i * 2, 0),
			load:Lerp(Color3.new(), (i % 2) * 0.12),
			material
		)
	end
end

-- Washing hung out to dry between two poles.
function VillageGrounds.laundry(parent: Instance, at: CFrame)
	for _, x in { -6, 6 } do
		block(parent, "LaundryPole", Vector3.new(0.5, 7, 0.5), at * CFrame.new(x, 3.5, 0), C.Timber, M.Wood)
		deco(parent, "LaundryArm", Vector3.new(0.4, 0.4, 2.4), at * CFrame.new(x, 6.8, 0), C.Timber, M.Wood)
	end
	deco(parent, "LaundryLine", Vector3.new(12, 0.1, 0.1), at * CFrame.new(0, 6.7, 0), WHITE, M.Fabric)
	local colors = {
		WHITE,
		Color3.fromRGB(120, 160, 210),
		Color3.fromRGB(210, 110, 100),
		WHITE,
		Color3.fromRGB(230, 190, 100),
	}
	for i, color in colors do
		local size = Vector3.new(1.7, if i % 2 == 0 then 2.4 else 3.2, 0.12)
		deco(
			parent,
			"Laundry",
			size,
			at * CFrame.new(-6.4 + i * 2.15, 6.7 - size.Y / 2, 0) * CFrame.Angles(math.rad(i % 3 * 4 - 4), 0, 0),
			color,
			M.Fabric
		)
	end
end

-- Outer lots ------------------------------------------------------------------------------

local function duck(parent: Instance, at: CFrame, color: Color3)
	local paint = Kit.faded(color, 0.1)
	if Meshes.place(parent, "Duck", at, paint, M.Fabric) then
		Meshes.place(parent, "DuckBill", at, Color3.fromRGB(206, 140, 50), M.SmoothPlastic)
		return
	end
	deco(parent, "Duck", Vector3.new(1, 0.8, 1.7), at * CFrame.new(0, 0.3, 0), color, M.SmoothPlastic)
	deco(parent, "DuckTail", Vector3.new(0.7, 0.4, 0.6), at * CFrame.new(0, 0.75, 0.9), color, M.SmoothPlastic)
	deco(parent, "DuckHead", Vector3.one * 0.75, at * CFrame.new(0, 1.15, -0.8), color, M.SmoothPlastic, BALL)
	deco(
		parent,
		"DuckBill",
		Vector3.new(0.4, 0.15, 0.4),
		at * CFrame.new(0, 1.05, -1.3),
		Color3.fromRGB(240, 160, 40),
		M.SmoothPlastic
	)
end

-- A duck pond with a jetty, reeds and somebody fishing.
function VillageGrounds.pond(parent: Instance, at: CFrame, random: Random)
	pillar(parent, "PondBank", 1.4, 41, at * CFrame.new(0, -0.45, 0), Color3.fromRGB(196, 172, 126), M.Sand, true)
	local water = pillar(parent, "PondWater", 1.4, 36, at * CFrame.new(0, -0.35, 0), WATER, M.Glass, true)
	water.Reflectance = 0.12
	pillar(parent, "PondDeep", 1.4, 24, at * CFrame.new(1.5, -0.32, 1), Color3.fromRGB(40, 84, 98), M.Glass)
	for i = 0, 25 do
		-- Leave a gap for the jetty.
		if i ~= 19 and i ~= 20 then
			local a = i / 26 * math.pi * 2
			local size = random:NextNumber(1.8, 3.2)
			deco(
				parent,
				"PondStone",
				Vector3.new(size, size * 0.6, size * 0.8),
				at * CFrame.new(math.cos(a) * 18.8, 0.4, math.sin(a) * 18.8) * CFrame.Angles(0.1, a * 3, 0.1),
				C.Stone:Lerp(C.DarkStone, random:NextNumber()),
				M.Slate
			)
		end
	end
	for i = 0, 6 do
		local a = 0.4 + i * 0.36
		for j = -1, 1 do
			local height = random:NextNumber(2.6, 4.2)
			local reed = at * CFrame.new(math.cos(a) * 16.5 + j * 0.6, height / 2, math.sin(a) * 16.5 + j * 0.3)
			deco(parent, "Reed", Vector3.new(0.18, height, 0.18), reed, C.Leaf, M.Grass)
			if j == 0 then
				deco(
					parent,
					"ReedTop",
					Vector3.new(0.45, 1.1, 0.45),
					reed * CFrame.new(0, height / 2, 0),
					C.Timber,
					M.Fabric
				)
			end
		end
	end
	for i, pad in { { -8, 3 }, { -10, -1 }, { 6, 9 }, { 9, 6 }, { -4, 11 } } do
		pillar(parent, "LilyPad", 0.1, 2.4, at * CFrame.new(pad[1], 0.45, pad[2]), C.Leaf, M.Grass)
		if i % 2 == 1 then
			deco(
				parent,
				"Lily",
				Vector3.one * 0.8,
				at * CFrame.new(pad[1], 0.75, pad[2]),
				Color3.fromRGB(250, 170, 200),
				M.SmoothPlastic,
				BALL
			)
		end
	end
	duck(parent, at * CFrame.new(5, 0.4, -4) * CFrame.Angles(0, 0.8, 0), WHITE)
	duck(parent, at * CFrame.new(8, 0.4, -1.5) * CFrame.Angles(0, 1.1, 0), Color3.fromRGB(150, 112, 78))
	duck(parent, at * CFrame.new(-6, 0.4, 7) * CFrame.Angles(0, -2, 0), WHITE)
	-- The jetty reaches in from the road side.
	for i = 0, 8 do
		block(
			parent,
			"JettyPlank",
			Vector3.new(5, 0.35, 1.45),
			at * CFrame.new(0, 1.2, -21 + i * 1.6),
			if i % 2 == 0 then C.Plank else C.Plank:Lerp(Color3.new(), 0.1),
			M.WoodPlanks
		)
	end
	for _, side in { -1, 1 } do
		for _, z in { -20, -14, -8.6 } do
			pillar(parent, "JettyPost", 3.4, 0.8, at * CFrame.new(side * 2.5, 1.2, z), C.Timber, M.Wood)
		end
	end
	Kit.villagerSpot(parent, at * CFrame.new(0.6, 1.4, -8.7) * CFrame.Angles(0, math.pi, 0), "Fish")
	pillar(parent, "FishBucket", 1.4, 1.4, at * CFrame.new(-1.5, 2, -9.4), C.Iron, M.Metal)
	VillageGrounds.bench(parent, at * CFrame.new(-13, 0, -19) * CFrame.Angles(0, math.pi - 0.5, 0), true)
	Kit.tree(parent, at * CFrame.new(20, 0, 13), 1.5, Color3.fromRGB(126, 168, 84))
	Kit.tree(parent, at * CFrame.new(-19, 0, 15), 1.25)
end

local function sheep(parent: Instance, at: CFrame)
	if Meshes.place(parent, "SheepWool", at, Color3.fromRGB(222, 214, 198), M.Fabric) then
		Meshes.place(parent, "SheepSkin", at, Color3.fromRGB(58, 50, 48), M.Fabric)
		return
	end
	local wool = Color3.fromRGB(240, 236, 226)
	local dark = Color3.fromRGB(58, 50, 48)
	deco(parent, "Sheep", Vector3.new(2.2, 2, 3.2), at * CFrame.new(0, 2.3, 0), wool, M.Fabric)
	deco(parent, "Sheep", Vector3.new(1.8, 0.6, 2.6), at * CFrame.new(0, 3.5, 0), wool, M.Fabric)
	deco(parent, "SheepHead", Vector3.new(1, 1.2, 1.3), at * CFrame.new(0, 2.9, -2), dark, M.Fabric)
	deco(parent, "SheepHead", Vector3.new(1.9, 0.3, 0.5), at * CFrame.new(0, 3.2, -1.8), dark, M.Fabric)
	for _, x in { -0.7, 0.7 } do
		for _, z in { -1, 1 } do
			deco(parent, "SheepLeg", Vector3.new(0.4, 1.4, 0.4), at * CFrame.new(x, 0.7, z), dark, M.Fabric)
		end
	end
end

-- A red barn with a silo, a sheep pen and a vegetable field with a scarecrow.
function VillageGrounds.farm(parent: Instance, at: CFrame, random: Random)
	local red = Color3.fromRGB(128, 58, 48)
	local barn = at * CFrame.new(-8, 0, 6)
	local W, D, H, RISE = 22, 24, 11, 9
	Kit.masonry(parent, "BarnBase", Vector3.new(W + 1, 0.8, D + 1), barn, C.Stone)
	block(parent, "Barn", Vector3.new(W, H, D), barn * CFrame.new(0, 0.8 + H / 2, 0), red, M.WoodPlanks)
	-- Upright boards over the walls.
	for i = 0, 3 do
		local wide, deep = if i % 2 == 0 then W else D, if i % 2 == 0 then D else W
		local wall = barn * CFrame.Angles(0, i * math.pi / 2, 0) * CFrame.new(0, 0.8 + H / 2, -deep / 2)
		for j = -1, 1 do
			local spot = wall * CFrame.new(j * wide / 3, 0, 0)
			Meshes.place(parent, "Boards", spot, red, M.Wood, Vector3.new(wide / 24, H / 8, 0.3))
		end
	end
	local top = barn * CFrame.new(0, 0.8 + H, 0)
	Kit.roof(parent, W, D, RISE, top, Color3.fromRGB(92, 78, 74))
	for _, z in { -D / 2 + 0.4, D / 2 - 0.4 } do
		Kit.gable(parent, W, RISE, 0.8, top * CFrame.new(0, 0, z), red, M.WoodPlanks)
	end
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			deco(
				parent,
				"BarnTrim",
				Vector3.new(0.9, H, 0.9),
				barn * CFrame.new(x * W / 2, 0.8 + H / 2, z * D / 2),
				WHITE,
				M.Wood
			)
		end
		-- Big double doors with a white cross on each.
		local door = barn * CFrame.new(x * 3.1, 4.9, -D / 2 - 0.2)
		deco(parent, "BarnDoor", Vector3.new(6, 8.2, 0.4), door, red:Lerp(Color3.new(), 0.2), M.WoodPlanks)
		for _, side in { -1, 1 } do
			deco(
				parent,
				"BarnDoorTrim",
				Vector3.new(0.5, 9.6, 0.2),
				door * CFrame.new(0, 0, -0.3) * CFrame.Angles(0, 0, side * math.atan(5.4 / 7.8)),
				WHITE,
				M.Wood
			)
			deco(
				parent,
				"BarnDoorTrim",
				Vector3.new(6, 0.5, 0.25),
				door * CFrame.new(0, side * 3.9, -0.3),
				WHITE,
				M.Wood
			)
			deco(
				parent,
				"BarnDoorTrim",
				Vector3.new(0.5, 8.2, 0.25),
				door * CFrame.new(side * 2.8, 0, -0.3),
				WHITE,
				M.Wood
			)
		end
		Kit.window(parent, barn * CFrame.new(x * W / 2, 6, 0) * CFrame.Angles(0, -x * math.pi / 2, 0), 3, 3, WHITE)
	end
	deco(parent, "Hayloft", Vector3.new(4, 4, 0.3), top * CFrame.new(0, 2.6, -D / 2 - 0.1), C.DarkTimber, M.WoodPlanks)
	deco(parent, "HayloftHay", Vector3.new(3.4, 1.8, 0.8), top * CFrame.new(0, 1.7, -D / 2 - 0.2), HAY, M.Grass)
	beam(
		parent,
		"HoistBeam",
		(top * CFrame.new(0, 6.6, -D / 2 + 1)).Position,
		(top * CFrame.new(0, 6.6, -D / 2 - 4)).Position,
		0.6,
		C.Timber,
		M.Wood
	)
	Kit.weathervane(parent, top * CFrame.new(0, RISE + 0.8, 0), 0.7)
	-- Silo.
	local silo = barn * CFrame.new(-15.6, 0, 5)
	pillar(parent, "Silo", 20, 9, silo * CFrame.new(0, 10, 0), Color3.fromRGB(196, 190, 178), M.Concrete, true)
	for y = 3, 18, 5 do
		pillar(parent, "SiloHoop", 0.4, 9.3, silo * CFrame.new(0, y, 0), C.Iron, M.Metal)
	end
	deco(parent, "SiloDome", Vector3.one * 9, silo * CFrame.new(0, 20, 0), Color3.fromRGB(92, 78, 74), M.Metal, BALL)

	-- Vegetable field.
	local field = at * CFrame.new(16, 0, 4)
	for row = 0, 4 do
		local bed = field * CFrame.new(0, 0, -10 + row * 5)
		deco(parent, "FieldRow", Vector3.new(19, 0.9, 2.4), bed * CFrame.new(0, 0.2, 0), SOIL, M.Ground)
		for j = -4, 4 do
			local plant = bed * CFrame.new(j * 2.1, 0.9, 0)
			local size = Vector3.one * random:NextNumber(0.85, 1.15)
			local spun = plant * CFrame.Angles(0, j * 2.3, 0)
			if row % 2 == 0 and Meshes.place(parent, "Cabbage", spun, Color3.fromRGB(112, 142, 84), M.Grass, size) then
				continue
			elseif
				row % 2 == 1
				and Meshes.place(parent, "Pumpkin", spun, Color3.fromRGB(196, 112, 42), M.SmoothPlastic, size)
			then
				continue
			end
			if row % 2 == 0 then
				deco(parent, "Cabbage", Vector3.one * random:NextNumber(1.2, 1.6), plant, C.Leaf, M.Grass, BALL)
			else
				deco(
					parent,
					"Pumpkin",
					Vector3.one * random:NextNumber(1.2, 1.7),
					plant,
					Color3.fromRGB(226, 128, 44),
					M.SmoothPlastic,
					BALL
				)
				deco(parent, "Stalk", Vector3.new(0.25, 0.7, 0.25), plant * CFrame.new(0, 0.8, 0), C.DarkLeaf, M.Wood)
			end
		end
	end
	local crow = field * CFrame.new(3, 0, 2.5)
	deco(parent, "ScarecrowPole", Vector3.new(0.4, 7, 0.4), crow * CFrame.new(0, 3.5, 0), C.Timber, M.Wood)
	deco(parent, "ScarecrowArms", Vector3.new(5.4, 0.35, 0.35), crow * CFrame.new(0, 4.9, 0), C.Timber, M.Wood)
	deco(
		parent,
		"ScarecrowShirt",
		Vector3.new(4.2, 1.1, 0.9),
		crow * CFrame.new(0, 4.9, 0),
		Color3.fromRGB(170, 66, 58),
		M.Fabric
	)
	deco(
		parent,
		"ScarecrowShirt",
		Vector3.new(1.9, 2.2, 1),
		crow * CFrame.new(0, 4.2, 0),
		Color3.fromRGB(170, 66, 58),
		M.Fabric
	)
	deco(parent, "ScarecrowHead", Vector3.one * 1.4, crow * CFrame.new(0, 6.5, 0), HAY, M.Fabric, BALL)
	pillar(parent, "ScarecrowHat", 0.2, 2.8, crow * CFrame.new(0, 7, 0), C.Timber, M.Fabric)
	pillar(parent, "ScarecrowHat", 1, 1.4, crow * CFrame.new(0, 7.5, 0), C.Timber, M.Fabric)
	Kit.villagerSpot(parent, field * CFrame.new(-4, 0.3, -7.5), "Hoe")
	Kit.villagerSpot(parent, field * CFrame.new(5, 0.3, 7.5) * CFrame.Angles(0, 1.2, 0), "Hoe")

	-- Sheep pen in front, beside the road.
	local pen = at * CFrame.new(12, 0, -16)
	local corners = { Vector3.new(-9, 0, -5), Vector3.new(9, 0, -5), Vector3.new(9, 0, 5), Vector3.new(-9, 0, 5) }
	for i, corner in corners do
		Kit.fence(parent, pen * corner, pen * corners[i % 4 + 1])
	end
	sheep(parent, pen * CFrame.new(-5, 0, 0) * CFrame.Angles(0, 0.7, 0))
	sheep(parent, pen * CFrame.new(1, 0, 1.6) * CFrame.Angles(0, -1.2, 0))
	sheep(parent, pen * CFrame.new(5.6, 0, -1.4) * CFrame.Angles(0, 2.6, 0))
	VillageGrounds.cart(parent, at * CFrame.new(-17, 0, -17) * CFrame.Angles(0, 0.5, 0), HAY, M.Grass)
	for i, bale in { { 0, 1.5 }, { 4.6, 1.5 }, { 2.2, 4.4 } } do
		local spot = at * CFrame.new(-24 + bale[1], bale[2], -10) * CFrame.Angles(0, i * 0.15, 0)
		if Meshes.place(parent, "HayBale", spot, HAY, M.Grass) then
			continue
		end
		deco(
			parent,
			"Hay",
			Vector3.new(4.2, 3, 3),
			at * CFrame.new(-24 + bale[1], bale[2], -10) * CFrame.Angles(0, i * 0.15, 0),
			HAY,
			M.Grass
		)
	end
end

-- Rows of fruit trees with ladders, baskets and beehives.
function VillageGrounds.orchard(parent: Instance, at: CFrame, random: Random)
	local fruit = Color3.fromRGB(214, 54, 46)
	for row = 0, 2 do
		for i = -1, 1 do
			local spot = at * CFrame.new(i * 13 + (row % 2) * 3, 0, -9 + row * 13)
			local scale = random:NextNumber(0.85, 1.05)
			Kit.tree(parent, spot, scale, Color3.fromRGB(98, 152, 66))
			for j = 0, 5 do
				local a = j * 1.05
				deco(
					parent,
					"Apple",
					Vector3.one * 0.8,
					spot * CFrame.new(math.cos(a) * 5.6 * scale, (8 + j % 3) * scale, math.sin(a) * 5.6 * scale),
					fruit,
					M.SmoothPlastic,
					BALL
				)
			end
		end
	end
	local ladder = at * CFrame.new(-10.5, 0, -10) * CFrame.Angles(math.rad(14), 0.4, 0)
	for _, x in { -0.8, 0.8 } do
		deco(parent, "Ladder", Vector3.new(0.3, 9, 0.3), ladder * CFrame.new(x, 4.4, 0), C.Plank, M.Wood)
	end
	for y = 1, 8, 1.4 do
		deco(parent, "LadderRung", Vector3.new(1.6, 0.25, 0.25), ladder * CFrame.new(0, y, 0), C.Plank, M.Wood)
	end
	for _, spot in { { -5, -13 }, { 7, -14 }, { 3, 2 } } do
		local basket = at * CFrame.new(spot[1], 0, spot[2])
		Kit.basket(parent, basket)
		for j = 0, 3 do
			deco(
				parent,
				"Apple",
				Vector3.one * 0.8,
				basket * CFrame.new(math.cos(j * 1.57) * 0.5, 1.6, math.sin(j * 1.57) * 0.5),
				fruit,
				M.SmoothPlastic,
				BALL
			)
		end
	end
	for i = 0, 2 do
		local hive = at * CFrame.new(-20 + i * 4.5, 0, 25)
		block(parent, "HiveStand", Vector3.new(2.6, 1.4, 2.6), hive * CFrame.new(0, 0.7, 0), C.Timber, M.Wood)
		for j = 0, 3 do
			pillar(parent, "Hive", 0.8, 2.6 - j * 0.45, hive * CFrame.new(0, 1.8 + j * 0.75, 0), HAY, M.Fabric)
		end
	end
	Kit.villagerSpot(parent, at * CFrame.new(-7.5, 0, -12) * CFrame.Angles(0, 2.4, 0), "Pick")
	local left, right = (at * CFrame.new(-21, 0, -18)).Position, (at * CFrame.new(21, 0, -18)).Position
	Kit.fence(parent, left, (at * CFrame.new(-4, 0, -18)).Position)
	Kit.fence(parent, (at * CFrame.new(4, 0, -18)).Position, right)
end

-- A campfire with log seats and a storyteller, for sitting around at night.
function VillageGrounds.campfire(parent: Instance, at: CFrame)
	pillar(parent, "CampGround", 1, 28, at * CFrame.new(0, -0.3, 0), Color3.fromRGB(172, 142, 104), M.Ground, true)
	for i = 0, 9 do
		local a = i / 10 * math.pi * 2
		deco(
			parent,
			"FireStone",
			Vector3.new(1.5, 1.2, 1.2),
			at * CFrame.new(math.cos(a) * 3, 0.6, math.sin(a) * 3) * CFrame.Angles(0, -a, 0),
			C.DarkStone,
			M.Slate
		)
	end
	for i = 0, 3 do
		beam(
			parent,
			"FireLog",
			(at * CFrame.Angles(0, i * math.pi / 2 + 0.4, 0) * CFrame.new(0, 0.5, -2.2)).Position,
			(at * CFrame.new(0, 2.6, 0)).Position,
			0.7,
			C.DarkTimber,
			M.Wood
		)
	end
	local ember = deco(
		parent,
		"Embers",
		Vector3.new(2.4, 0.5, 2.4),
		at * CFrame.new(0, 0.6, 0),
		Color3.fromRGB(255, 120, 40),
		M.Neon
	)
	local fire = Instance.new("Fire")
	fire.Size = 6
	fire.Heat = 8
	fire.Parent = ember
	WorldParts.light(ember, Color3.fromRGB(255, 150, 70), 34, 1.5)
	for i = 0, 4 do
		local seat = at * CFrame.Angles(0, math.rad(20 + i * 72), 0) * CFrame.new(0, 0, 9.5)
		if Meshes.place(parent, "LogSeat", seat, C.Timber, M.Wood) then
			Kit.stopper(parent, Vector3.new(6, 1.7, 1.5), seat * CFrame.new(0, 0.85, 0))
		else
			pillar(
				parent,
				"LogSeat",
				6,
				1.7,
				seat * CFrame.new(0, 0.95, 0) * CFrame.Angles(0, 0, math.rad(90)),
				C.Timber,
				M.Wood,
				true
			)
		end
		if i % 2 == 0 then
			Kit.villagerSpot(parent, seat * CFrame.new(0.8, 0.2, 0), "Sit")
		end
	end
	Kit.villagerSpot(parent, at * CFrame.new(0, 0.2, 9), "Talk")
	Kit.villagerSpot(parent, at * CFrame.new(16, 0, 14), "Play")
	Kit.tree(parent, at * CFrame.new(-19, 0, 10), 1.2, C.DarkLeaf)
	Kit.tree(parent, at * CFrame.new(-14, 0, 20), 1.4)
	Kit.tree(parent, at * CFrame.new(3, 0, 23), 1.1, Color3.fromRGB(206, 150, 60))
end

-- Behind the houses -------------------------------------------------------------------------

function VillageGrounds.backGarden(parent: Instance, at: CFrame, index: number, random: Random)
	local function spot(x: number, z: number): Vector3
		return (at * CFrame.new(x, 0, z)).Position
	end
	Kit.fence(parent, spot(-15, -8), spot(-15, 11))
	Kit.fence(parent, spot(15, -8), spot(15, 11))
	Kit.fence(parent, spot(-15, 11), spot(15, 11))
	Kit.tree(
		parent,
		at * CFrame.new(10.5, 0, 6.5),
		random:NextNumber(0.8, 1),
		if index % 4 == 1 then Color3.fromRGB(222, 140, 160) else nil
	)
	if index % 4 == 1 then
		VillageGrounds.laundry(parent, at * CFrame.new(-5, 0, 3))
	else
		for row = 0, 2 do
			local bed = at * CFrame.new(-5, 0, -2 + row * 4)
			deco(parent, "VegetableBed", Vector3.new(14, 0.9, 1.8), bed * CFrame.new(0, 0.2, 0), SOIL, M.Ground)
			for j = -3, 3 do
				local plant = bed * CFrame.new(j * 1.9, 0.9, 0) * CFrame.Angles(0, j * 2.3, 0)
				local size = Vector3.one * random:NextNumber(0.6, 0.85)
				local orange = row == 1
				if
					Meshes.place(
						parent,
						if orange then "Pumpkin" else "Cabbage",
						plant,
						if orange then Color3.fromRGB(196, 112, 42) else Color3.fromRGB(112, 142, 84),
						if orange then M.SmoothPlastic else M.Grass,
						size
					)
				then
					continue
				end
				deco(
					parent,
					"Vegetable",
					Vector3.one * random:NextNumber(0.9, 1.3),
					bed * CFrame.new(j * 1.9, 0.9, 0),
					if row == 1 then Color3.fromRGB(226, 128, 44) else C.Leaf,
					if row == 1 then M.SmoothPlastic else M.Grass,
					BALL
				)
			end
		end
	end
	Kit.barrel(parent, at * CFrame.new(5, 0, -5))
end

return VillageGrounds
