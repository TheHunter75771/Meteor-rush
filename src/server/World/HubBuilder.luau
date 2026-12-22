--!strict
--[[
	HubBuilder: lays out the village in the middle of the world.

	Shared/VillageLayout says where everything goes: the square with the meteor
	monument, four shops, the leaderboards and the market around it, a ring road,
	and twelve outer lots with homes, an inn, a farm, a pond and more. Roads join
	it all up and carry on into the trails outside.

	The buildings are in VillageBuildings and everything else in VillageGrounds.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Layout = require(ReplicatedStorage.Shared.VillageLayout)
local Shops = require(ReplicatedStorage.Shared.Shops)
local Buildings = require(script.Parent.VillageBuildings)
local SkinStall = require(script.Parent.SkinStall)
local Grounds = require(script.Parent.VillageGrounds)
local Kit = require(script.Parent.VillageKit)
local Meshes = require(script.Parent.VillageMeshes)
local PlotSigns = require(script.Parent.PlotSigns)
local WayBuilder = require(script.Parent.WayBuilder)
local Wear = require(script.Parent.VillageWear)
local WorldParts = require(script.Parent.WorldParts)

local HubBuilder = {}

local polar = WorldParts.polar
local block, deco, pillar = Kit.block, Kit.deco, Kit.pillar
local C = Kit.Colors
local M = Enum.Material
local BALL = Enum.PartType.Ball

local PAVING = Color3.fromRGB(168, 156, 138)
local KERB = Color3.fromRGB(122, 115, 106)
local JOINTS = Color3.fromRGB(104, 92, 74) -- packed earth between the paving stones
local GOLD = Color3.fromRGB(214, 172, 84)
local BRONZE = Color3.fromRGB(168, 118, 66)
local METEOR_SCALE = 1.2 -- the monument, against the size it was modeled
local SQUARE = Layout.SquareRadius
local RING = Layout.RingRadius
local EDGE = Layout.Edge

-- Height of the grass. Terrain draws its surface a little above the height it
-- was filled to, enough to bury a floor, so build() measures it.
local ground = WorldParts.GROUND_TOP
local FALLBACK_GRASS = 1.1 -- used if the grass can't be measured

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
		Tall = true,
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
		Tall = true,
	},
	Bakery = {
		Wall = Color3.fromRGB(246, 232, 214),
		Roof = Color3.fromRGB(150, 92, 60),
		Trim = Color3.fromRGB(196, 110, 60),
		Flowers = Color3.fromRGB(255, 215, 130),
		Sign = "BAKERY",
	},
}

-- Finds the top of the grass at a spot nothing is dug into.
local function grassHeight(): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { Workspace.Terrain }
	local hit = Workspace:Raycast(Vector3.new(70, 60, 40), Vector3.new(0, -120, 0), params)
	return if hit and math.abs(hit.Position.Y) < 3 then hit.Position.Y else FALLBACK_GRASS
end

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
	local spot = polar(math.rad(degrees), distance) + Vector3.new(0, ground, 0)
	return CFrame.lookAt(spot, Vector3.new(0, ground, 0))
end

local function disc(
	parent: Instance,
	name: string,
	radius: number,
	top: number,
	color: Color3,
	material: Enum.Material
): BasePart
	return pillar(parent, name, 2, radius * 2, CFrame.new(0, top - 1, 0), color, material, true)
end

-- Roads ---------------------------------------------------------------------------------

-- Bare earth in the terrain itself under a road, so no grass grows through it
-- and it has soft edges.
local function earth(at: CFrame, width: number, length: number)
	local top = WorldParts.GROUND_TOP
	local flat = CFrame.new(at.X, top - 2, at.Z) * at.Rotation
	Workspace.Terrain:FillBlock(flat, Vector3.new(width + 3, 4, length), M.Ground)
end

-- One straight piece of paving. `at` is the ground at its middle; it runs along Z.
local function slab(parent: Instance, at: CFrame, width: number, length: number, top: number, color: Color3)
	earth(at, width, length)
	if Meshes.has("RoadStones") then
		-- Set stones over a bed of packed earth. Players walk on the smooth bed.
		local bed =
			block(parent, "Road", Vector3.new(width, 2, length), at * CFrame.new(0, top - 1.14, 0), JOINTS, M.Ground)
		bed.CastShadow = false
		bed:SetAttribute("FloorSound", "Stone") -- players hear the stones, not the bed
		-- Shorter pieces on narrow paths, so the stones keep their shape.
		local pieces = math.max(1, math.round(length / (12 * math.clamp(width / 12, 0.45, 1))))
		for i = 1, pieces do
			local z = (i - (pieces + 1) / 2) * length / pieces
			local by = Vector3.new(width / 14, 1, length / pieces / 12)
			local spot = at * CFrame.new(0, top - 0.32, z) * CFrame.Angles(0, (i % 2) * math.pi, 0)
			local shade = color:Lerp(Color3.new(), ((i * 5) % 4) * 0.025)
			local stones =
				Meshes.place(parent, if i % 3 == 0 then "RoadStonesB" else "RoadStones", spot, shade, M.Slate, by)
			if stones then
				stones.CastShadow = false
			end
		end
		return
	end
	local p = block(parent, "Road", Vector3.new(width, 2, length), at * CFrame.new(0, top - 1, 0), color, M.Cobblestone)
	p.CastShadow = false
end

local function kerb(parent: Instance, at: CFrame, length: number)
	if Meshes.has("EdgeStones") then
		local pieces = math.max(1, math.round(length / 12))
		for i = 1, pieces do
			local z = (i - (pieces + 1) / 2) * length / pieces
			local spot = at * CFrame.new(0, 0.1, z) * CFrame.Angles(0, (i % 2) * math.pi, 0)
			Meshes.place(parent, "EdgeStones", spot, KERB, M.Slate, Vector3.new(1, 1, length / pieces / 12))
		end
		return
	end
	local p =
		block(parent, "Kerb", Vector3.new(1.1, 1.6, length), at * CFrame.new(0, Layout.RoadTop - 0.6, 0), KERB, M.Slate)
	p.CastShadow = false
end

-- A road straight out from the middle, between two distances.
local function radialRoad(parent: Instance, degrees: number, from: number, to: number, width: number)
	-- Broken where the ring road crosses.
	local gap = Layout.RingWidth / 2 + 1
	for _, piece in { { from, math.min(to, RING - gap + 1) }, { math.max(from, RING + gap - 1), to } } do
		if piece[2] - piece[1] > 1 then
			local at = facingIn(degrees, (piece[1] + piece[2]) / 2)
			slab(parent, at, width, piece[2] - piece[1], Layout.RoadTop, PAVING)
		end
	end
	for _, piece in { { from, math.min(to, RING - gap) }, { math.max(from, RING + gap), to } } do
		local length = piece[2] - piece[1]
		if length > 1 then
			for _, side in { -1, 1 } do
				kerb(
					parent,
					facingIn(degrees, (piece[1] + piece[2]) / 2) * CFrame.new(side * (width / 2 + 0.4), 0, 0),
					length
				)
			end
		end
	end
end

local function lamp(parent: Instance, degrees: number, distance: number, side: number, width: number)
	Kit.lampPost(
		parent,
		facingIn(degrees, distance) * CFrame.new(side * (width / 2 + 2), 0, 0) * CFrame.Angles(0, side * math.pi / 2, 0)
	)
end

local function buildRoads(parent: Instance)
	-- The ring road, from short straight pieces.
	local pieces = 48
	for i = 0, pieces - 1 do
		local degrees = (i + 0.5) * 360 / pieces
		local at = facingIn(degrees, RING) * CFrame.Angles(0, math.pi / 2, 0)
		local length = 2 * (RING + Layout.RingWidth / 2) * math.tan(math.pi / pieces)
		-- Neighbors overlap a little, so their tops must not be level.
		local top = Layout.RoadTop - 0.04 - (i % 2) * 0.03
		slab(parent, at, Layout.RingWidth, length, top, PAVING)
	end
	for spoke = 0, 11 do
		local degrees = spoke * 30
		local isStreet = spoke % 2 == 0
		if isStreet then
			radialRoad(parent, degrees, SQUARE - 1, EDGE, Layout.StreetWidth)
			lamp(parent, degrees, 74, -1, Layout.StreetWidth)
			lamp(parent, degrees, 100, 1, Layout.StreetWidth)
			lamp(parent, degrees, 146, -1, Layout.StreetWidth)
			lamp(parent, degrees, 176, 1, Layout.StreetWidth)
		else
			radialRoad(parent, degrees, RING, EDGE, Layout.LaneWidth)
			lamp(parent, degrees, 146, 1, Layout.LaneWidth)
			lamp(parent, degrees, 176, -1, Layout.LaneWidth)
		end
		-- A round of darker stones where the roads cross.
		if not Meshes.has("RoadStones") then
			pillar(
				parent,
				"Crossing",
				2,
				19,
				facingIn(degrees, RING) * CFrame.new(0, Layout.RoadTop - 0.94, 0),
				KERB:Lerp(PAVING, 0.35),
				M.Slate,
				true
			)
			pillar(
				parent,
				"Crossing",
				2,
				13,
				facingIn(degrees, RING) * CFrame.new(0, Layout.RoadTop - 0.9, 0),
				PAVING,
				M.Cobblestone,
				true
			)
		end

		-- Kerbs along the ring road, with gaps at crossings and garden paths.
		for _, side in { -1, 1 } do
			local distance = RING + side * (Layout.RingWidth / 2 + 0.4)
			for _, piece in { { 4.6, 13.6 }, { 16.4, 25.4 } } do
				local length = 2 * distance * math.tan(math.rad(piece[2] - piece[1]) / 2)
				kerb(
					parent,
					facingIn(degrees + (piece[1] + piece[2]) / 2, distance) * CFrame.Angles(0, math.pi / 2, 0),
					length
				)
			end
		end
		-- One lamp between crossings, on the inside of the ring road.
		Kit.lampPost(parent, facingIn(degrees + 15, RING - Layout.RingWidth / 2 - 2) * CFrame.Angles(0, math.pi, 0))
	end
end

-- The plot at the end of a road, if there is one.
local function plotOnRoad(degrees: number): number?
	for index, spot in Config.Map.PlotSpots do
		if math.round(spot.Angle / 30) * 30 % 360 == degrees % 360 then
			return index
		end
	end
	return nil
end

-- An arch over each road out of the village.
local function buildArch(parent: Instance, degrees: number, plot: number?)
	local at = facingIn(degrees, EDGE - 5)
	local reach = if plot then 9.5 else 7.5
	for _, side in { -1, 1 } do
		local x = side * reach
		if Meshes.place(parent, "StonePier", at * CFrame.new(x, -1, 0), C.Stone, M.Slate) then
			Kit.stopper(parent, Vector3.new(2.6, 4, 2.6), at * CFrame.new(x, 2, 0))
		else
			block(parent, "ArchFoot", Vector3.new(2.6, 4, 2.6), at * CFrame.new(x, 1, 0), C.Stone, M.Cobblestone)
		end
		block(parent, "ArchPost", Vector3.new(1.2, 11, 1.2), at * CFrame.new(x, 8, 0), C.Timber, M.Wood)
		Kit.beam(
			parent,
			"ArchBrace",
			(at * CFrame.new(x, 9.5, 0)).Position,
			(at * CFrame.new(side * (reach - 3.6), 13, 0)).Position,
			0.7,
			C.Timber,
			M.Wood
		)
		Kit.lantern(parent, at * CFrame.new(side * (reach - 2.4), 13, 0))
		Kit.bush(parent, at * CFrame.new(side * (reach + 3.4), 0, 0.5), 3.6, Color3.fromRGB(250, 170, 190))
		-- A low wall runs a little way out from each side.
		local wall = at * CFrame.new(side * (reach + 7.5), -0.2, 0)
		if Meshes.place(parent, "StoneWall", wall, C.Stone, M.Slate) then
			Kit.stopper(parent, Vector3.new(12, 4, 1.8), wall * CFrame.new(0, 2, 0))
		else
			block(
				parent,
				"ArchWall",
				Vector3.new(12, 4.4, 1.8),
				at * CFrame.new(side * (reach + 7), 1.2, 0),
				C.Stone,
				M.Cobblestone
			)
			block(
				parent,
				"ArchWallTop",
				Vector3.new(12.4, 0.5, 2.3),
				at * CFrame.new(side * (reach + 7), 3.6, 0),
				C.DarkStone,
				M.Slate
			)
		end
	end
	local beam = block(
		parent,
		"ArchBeam",
		Vector3.new(reach * 2 + 4, 1.2, 1.4),
		at * CFrame.new(0, 13.6, 0),
		C.DarkTimber,
		M.Wood
	)
	-- The guide dots go through the opening instead of the walls beside it.
	beam:SetAttribute("Opening", reach - 3)
	beam:SetAttribute("Walls", reach + 15)
	CollectionService:AddTag(beam, "VillageGate")
	Kit.roof(
		parent,
		4,
		reach * 2 + 3,
		1.8,
		at * CFrame.new(0, 17.9, 0) * CFrame.Angles(0, math.pi / 2, 0),
		Color3.fromRGB(128, 72, 54),
		0.6
	)
	-- One side greets people coming in; the other points the way out.
	local outside = at * CFrame.Angles(0, math.pi, 0)
	Kit.sign(parent, outside * CFrame.new(0, 16, -0.4), 13, 2.8, "METEOR VILLAGE", Color3.fromRGB(150, 74, 52), 160)
	-- A board under it, so newcomers know what they can buy here. It hangs clear of heads.
	local board = outside * CFrame.new(0, 11.4, 0)
	deco(parent, "ArchBoard", Vector3.new(7.6, 2.8, 0.3), board, Color3.fromRGB(126, 92, 62), M.Wood)
	for _, x in { -3, 3 } do
		deco(parent, "ArchChain", Vector3.new(0.12, 0.6, 0.12), board * CFrame.new(x, 1.6, 0), C.DarkTimber, M.Metal)
	end
	Kit.sign(parent, board * CFrame.new(1.2, 0, -0.3), 4.8, 1.6, "PICKAXES", Color3.fromRGB(66, 92, 128), 160)
	WayBuilder.pickaxe(parent, board * CFrame.new(-2.5, -0.1, -0.35), 0.55)
	local way = Kit.sign(
		parent,
		at * CFrame.new(0, if plot then 16.4 else 16, -0.4),
		13,
		if plot then 3.8 else 2.8,
		"TO THE METEORS",
		if plot then Color3.fromRGB(150, 96, 40) else Color3.fromRGB(66, 92, 128),
		160
	)
	if plot then
		PlotSigns.mark(way, plot, Color3.fromRGB(255, 250, 235), Enum.Font.FredokaOne, 220)
	end
end

-- The square ---------------------------------------------------------------------------

-- The simpler meteor, used until the pieces of the big one are uploaded.
local function plainMeteor(parent: Instance, modeled: boolean): Part
	local rock = CFrame.new(0, ground + 15.5, 0)
	local stone = Color3.fromRGB(74, 60, 58)
	local core = block(parent, "MonumentMeteor", Vector3.one * 11, rock, stone, M.Basalt)
	core.Shape = BALL
	if Meshes.place(parent, "Meteor", rock, stone, M.Basalt) then
		core.Transparency = 1
		core.CastShadow = false
	end
	local random = Random.new(11)
	for i = 1, 14 do
		local direction = random:NextUnitVector()
		local size = random:NextNumber(3, 5.5)
		if modeled then
			if i % 2 == 0 then
				-- Ember crystals growing out of the rock.
				local spot = CFrame.lookAt(rock.Position + direction * 4.7, rock.Position + direction * 20)
				local by = Vector3.new(1, 1, size / 4)
				Meshes.place(parent, "MeteorShard", spot, Color3.fromRGB(255, 132, 50), M.Neon, by)
			end
			continue
		end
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
			(CFrame.new(0, ground + 8.6, 0) * turn * CFrame.new(0, 0, -7)).Position,
			(CFrame.new(0, ground + 14, 0) * turn * CFrame.new(0, 0, -6.2)).Position,
			1,
			C.Iron,
			M.Metal
		)
	end
	return core
end

-- The village's own meteor: cracked and glowing, grown over with crystals, held
-- by four iron claws. A bronze ring and broken rock float around it (the client
-- turns whatever is tagged "MonumentSpin").
local function grandMeteor(parent: Instance): Part
	local rock = CFrame.new(0, ground + 18, 0)
	local size = Vector3.one * METEOR_SCALE
	local stone = Color3.fromRGB(70, 60, 60)
	local core = block(parent, "MonumentMeteor", Vector3.one * 11 * METEOR_SCALE, rock, stone, M.Basalt)
	core.Shape = BALL
	core.Transparency = 1
	core.CastShadow = false
	Meshes.place(parent, "MeteorTop", rock, stone, M.Basalt, size)
	Meshes.place(parent, "MeteorBottom", rock, stone, M.Basalt, size)
	local cracks = Meshes.place(parent, "MeteorCracks", rock, Color3.fromRGB(255, 118, 36), M.Neon, size)
	if cracks then
		cracks.CastShadow = false
	end
	Meshes.place(parent, "MeteorCrystals", rock, Color3.fromRGB(96, 190, 236), M.Glass, size)

	for i = 0, 3 do
		local turn = CFrame.new(0, ground + 8.6, 0) * CFrame.Angles(0, math.rad(45) + i * math.pi / 2, 0)
		Meshes.place(parent, "MonumentClaw", turn * CFrame.new(0, 0, 7.4), C.Iron, M.Metal, Vector3.new(1, 1.2, 1.1))
		local star = facingIn(i * 90 + 45, 10) * CFrame.new(0, 2.72, 0)
		Meshes.place(parent, "StarPlaque", star, GOLD, M.Metal, Vector3.new(0.45, 1, 0.45))
	end

	for i, spin in
		{
			{ Piece = "MeteorRing", Tilt = CFrame.Angles(math.rad(14), 0, math.rad(9)), Speed = 7, Color = BRONZE },
			{ Piece = "MeteorDebris", Tilt = CFrame.Angles(math.rad(-10), 0, math.rad(6)), Speed = -4, Color = stone },
		}
	do
		local hub = rock * spin.Tilt
		local wide = if i == 1 then Vector3.one * 1.3 else Vector3.one * 1.1
		local part = Meshes.place(parent, spin.Piece, hub, spin.Color, if i == 1 then M.Metal else M.Basalt, wide)
		if part then
			part:SetAttribute("Hub", hub)
			part:SetAttribute("Offset", hub:ToObjectSpace(part.CFrame))
			part:SetAttribute("Speed", spin.Speed)
			CollectionService:AddTag(part, "MonumentSpin")
		end
	end

	-- Embers drift up from the rock.
	local embers = Instance.new("ParticleEmitter")
	embers.Name = "Embers"
	embers.Texture = "rbxasset://textures/particles/fire_sparks_main.dds"
	embers.Color = ColorSequence.new(Color3.fromRGB(255, 170, 80), Color3.fromRGB(255, 80, 30))
	embers.LightEmission = 1
	embers.Size = NumberSequence.new(0.45, 0)
	embers.Lifetime = NumberRange.new(2, 4)
	embers.Rate = 14
	embers.Speed = NumberRange.new(1, 3)
	embers.SpreadAngle = Vector2.new(180, 180)
	embers.Acceleration = Vector3.new(0, 2.5, 0)
	embers.Parent = core
	return core
end

local function buildMonument(parent: Instance)
	-- A fountain pool, with the pedestal standing in the middle of it.
	local water = Color3.fromRGB(44, 80, 84)
	disc(parent, "PoolFloor", 18.4, ground + 1.1, C.DarkStone, M.Slate)
	local pool = pillar(parent, "PoolWater", 0.8, 35.6, CFrame.new(0, ground + 1.5, 0), water, M.Glass)
	pool.Transparency = 0.35
	pool.Reflectance = 0.2
	local modeled = Meshes.place(parent, "FountainRim", CFrame.new(0, ground, 0), C.Stone, M.Slate) ~= nil
	for i = 0, if modeled then 23 else -1 do
		Kit.stopper(parent, Vector3.new(4.95, 2.4, 1.6), facingIn(i * 15, 18.4) * CFrame.new(0, 1.2, 0))
	end
	for i = 0, if modeled then -1 else 23 do
		local at = facingIn(i * 15, 18.4)
		block(parent, "PoolRim", Vector3.new(4.95, 2.4, 1.6), at * CFrame.new(0, 1.2, 0), C.Stone, M.Cobblestone)
		if i % 2 == 0 then
			block(
				parent,
				"PoolRimTop",
				Vector3.new(10, 0.5, 2.3),
				facingIn(i * 15 + 7.5, 18.3) * CFrame.new(0, 2.5, 0),
				PAVING,
				M.Limestone
			)
		end
	end
	for i = 0, 3 do
		-- Stone bowls between the claws send up little jets.
		local at = facingIn(i * 90, 12.6)
		if not Meshes.place(parent, "FountainBowl", at, C.Stone, M.Slate, Vector3.new(0.92, 0.96, 0.92)) then
			pillar(parent, "JetStem", 2, 1.4, at * CFrame.new(0, 1.9, 0), C.Stone, M.Slate)
			pillar(parent, "JetBowl", 0.7, 3.6, at * CFrame.new(0, 3.1, 0), C.Stone, M.Slate)
		end
		local jet = pillar(parent, "JetWater", 0.2, 3, at * CFrame.new(0, 3.42, 0), water, M.Glass)
		local spray = Instance.new("ParticleEmitter")
		spray.Name = "Spray"
		spray.Texture = "rbxasset://textures/particles/smoke_main.dds"
		spray.Color = ColorSequence.new(Color3.fromRGB(205, 236, 250))
		spray.Size = NumberSequence.new(0.35, 0.8)
		spray.Transparency = NumberSequence.new(0.35, 1)
		spray.Lifetime = NumberRange.new(0.9, 1.2)
		spray.Rate = 22
		spray.Speed = NumberRange.new(9, 11)
		spray.SpreadAngle = Vector2.new(9, 9)
		spray.Acceleration = Vector3.new(0, -20, 0)
		-- The water is a cylinder on its end, so its +X side is the top.
		spray.EmissionDirection = Enum.NormalId.Right
		spray.Parent = jet
		-- Rings spread where the drops land back in the pool.
		local landing = deco(parent, "PoolRings", Vector3.new(6, 0.05, 6), at * CFrame.new(0, 1.95, 0), water, M.Glass)
		landing.Transparency = 1
		landing.CanQuery = false
		local rings = Instance.new("ParticleEmitter")
		rings.Texture = "rbxasset://textures/particles/explosion01_shockwave_main.dds"
		rings.Color = ColorSequence.new(Color3.fromRGB(206, 222, 226))
		rings.LightInfluence = 1
		-- Faces the way it moves (up, too slowly to notice), so it lies flat.
		rings.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
		rings.EmissionDirection = Enum.NormalId.Top
		rings.Speed = NumberRange.new(0.01)
		rings.SpreadAngle = Vector2.zero
		rings.Size = NumberSequence.new(0.2, 2)
		rings.Transparency = NumberSequence.new(0.5, 1)
		rings.Lifetime = NumberRange.new(0.6, 1.1)
		rings.Rate = 7
		rings.Parent = landing
	end
	for i, step in { { 10.6, 2 }, { 9.4, 2.7 } } do
		disc(parent, "MonumentStep", step[1], ground + step[2], if i == 1 then C.DarkStone else C.Stone, M.Cobblestone)
	end
	local pedestal = block(
		parent,
		"Pedestal",
		Vector3.new(12, 6, 12),
		CFrame.new(0, ground + 5.6, 0),
		Color3.fromRGB(120, 114, 124),
		M.Marble
	)
	local carved = Color3.fromRGB(128, 122, 118)
	if Meshes.place(parent, "Pedestal", CFrame.new(0, ground + 2.6, 0), carved, M.Slate) then
		pedestal.Transparency = 1
		pedestal.CastShadow = false
	end
	for _, y in if modeled then {} else { -2.7, 2.8 } do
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
	local core = if Meshes.has("MeteorTop") then grandMeteor(parent) else plainMeteor(parent, modeled)
	local fire = Instance.new("Fire")
	fire.Size = 7
	fire.Heat = 5
	fire.Parent = core
	WorldParts.light(core, Color3.fromRGB(255, 140, 50), 40, 1.6)
end

local SKIN_STALL = Color3.fromRGB(190, 78, 200)

local function shopArrows(): { Grounds.Arrow }
	local arrows: { Grounds.Arrow } = {}
	for i, lot in Layout.InnerLots do
		local shop = shopById(lot)
		if lot == "Market" then
			table.insert(arrows, {
				Text = "Skin Stall",
				Color = SKIN_STALL,
				Target = polar(math.rad(Layout.innerAngle(i)), Layout.InnerLotRadius - 12),
			})
		elseif shop then
			table.insert(arrows, {
				Text = shop.DisplayName,
				Color = shop.Color,
				Target = polar(math.rad(Layout.innerAngle(i)), Layout.InnerLotRadius - 12),
			})
		end
	end
	return arrows
end

-- Bulbs strung between two points. They light up at night.
local function lightString(parent: Instance, from: Vector3, to: Vector3)
	-- One cable and one row of bulbs, when the models are there.
	local long = (to - from).Magnitude
	local at = CFrame.lookAt((from + to) / 2, to) * CFrame.Angles(0, math.pi / 2, 0)
	local by = Vector3.new(long / 22, 1, 1)
	local cable = Meshes.place(parent, "LightCable", at, C.Iron, M.Metal, by)
	local bulbs = Meshes.place(parent, "LightBulbs", at, C.Glow, M.Glass, by)
	if cable and bulbs then
		cable.CastShadow = false
		bulbs.CastShadow = false
		CollectionService:AddTag(bulbs, "NightLight")
		return
	end
	local count = math.floor(long / 3.4)
	local last = from
	for i = 1, count do
		local t = i / count
		local point = from:Lerp(to, t) - Vector3.new(0, math.sin(t * math.pi) * 2.6, 0)
		Kit.beam(parent, "LightWire", last, point, 0.12, C.Iron, M.Plaster)
		if i < count then
			local bulb = deco(
				parent,
				"Bulb",
				Vector3.one * 0.7,
				CFrame.new(point - Vector3.new(0, 0.4, 0)),
				C.Glow,
				M.Glass,
				BALL
			)
			CollectionService:AddTag(bulb, "NightLight")
		end
		last = point
	end
end

local function buildSquare(parent: Instance)
	Workspace.Terrain:FillCylinder(CFrame.new(0, WorldParts.GROUND_TOP - 2, 0), 4, SQUARE + 3, M.Ground)
	local top = ground + Layout.SquareTop
	local modeled = Meshes.has("PavingRing")
	if modeled then
		local bed = disc(parent, "Square", SQUARE + 0.6, top - 0.14, JOINTS, M.Ground)
		bed:SetAttribute("FloorSound", "Stone")
		for i = 0, 23 do
			local shade = PAVING:Lerp(if i % 2 == 0 then Color3.new() else Color3.new(1, 1, 1), 0.03 + (i % 3) * 0.015)
			local slice = CFrame.new(0, top - 0.32, 0) * CFrame.Angles(0, i * math.pi / 12, 0)
			local stones = Meshes.place(parent, "PavingRing", slice, shade, M.Slate)
			if stones then
				stones.CastShadow = false
			end
		end
	else
		disc(parent, "SquareEdge", SQUARE + 1.6, top - 0.06, KERB, M.Slate)
		disc(parent, "Square", SQUARE, top, PAVING, M.Cobblestone)
		disc(parent, "SquareRing", 37, top + 0.05, Color3.fromRGB(150, 134, 118), M.Slate)
		disc(parent, "SquareMiddle", 34, top + 0.1, PAVING:Lerp(Color3.new(1, 1, 1), 0.12), M.Cobblestone)
		-- Rays from the monument out to the ring.
		for i = 0, 11 do
			deco(
				parent,
				"SquareRay",
				Vector3.new(if i % 2 == 0 then 2.4 else 1.2, 0.4, 16),
				facingIn(i * 30, 26) * CFrame.new(0, Layout.SquareTop - 0.05, 0),
				Color3.fromRGB(150, 134, 118),
				M.Slate
			)
		end
	end
	buildMonument(parent)

	-- Benches and flowers face the monument from between the streets.
	for i = 0, 5 do
		local degrees = 30 + i * 60
		local y = CFrame.new(0, Layout.SquareTop, 0)
		Grounds.bench(parent, facingIn(degrees, 32.5) * y, i % 2 == 0)
		for _, side in { -1, 1 } do
			Kit.planter(
				parent,
				facingIn(degrees + side * 11, 32.5) * y,
				5,
				if i % 2 == 0 then Color3.fromRGB(240, 110, 120) else Color3.fromRGB(150, 130, 240)
			)
		end
	end
	for _, degrees in { 14, 134, 254 } do
		Grounds.signpost(parent, facingIn(degrees, SQUARE - 4) * CFrame.new(0, Layout.SquareTop, 0), shopArrows())
	end
	-- Beside the way into the market, across from the leaderboards.
	Buildings.communityBoard(parent, facingIn(285, SQUARE - 4) * CFrame.new(0, Layout.SquareTop, 0))

	-- Lamps on both sides of each street, with lights strung between them.
	local tops: { Vector3 } = {}
	for i = 0, 5 do
		for _, side in { -1, 1 } do
			local degrees = i * 60 + side * 11
			Kit.lampPost(parent, facingIn(degrees, SQUARE - 1) * CFrame.new(0, Layout.SquareTop - 0.1, 0))
			table.insert(tops, polar(math.rad(degrees), SQUARE - 1) + Vector3.new(0, ground + 12.4, 0))
		end
	end
	for i = 1, #tops do
		-- Over the streets, and high over the monument's flower beds; never in
		-- front of a shop.
		if i % 2 == 1 then
			lightString(parent, tops[i], tops[i + 1])
		end
	end
	-- People chatting.
	for _, spot in { { 47, 24 }, { 170, 25 }, { 282, 24 } } do
		local at = facingIn(spot[1], spot[2]) * CFrame.new(0, Layout.SquareTop + 0.1, 0)
		Kit.villagerSpot(parent, at * CFrame.new(-1.7, 0, 0) * CFrame.Angles(0, -math.pi / 2, 0), "Talk")
		Kit.villagerSpot(parent, at * CFrame.new(1.7, 0, 0) * CFrame.Angles(0, math.pi / 2, 0), "Listen")
	end
	-- The elder stands by the monument, looking out along a street.
	local elder = facingIn(0, 25) * CFrame.new(0, Layout.SquareTop + 0.1, 0) * CFrame.Angles(0, math.pi, 0)
	Kit.villagerSpot(parent, elder, "Elder", "Elder")
	Kit.villagerSpot(parent, facingIn(345, 46) * CFrame.new(0, Layout.SquareTop, 0), "Sweep")
end

-- Lots around the square -------------------------------------------------------------------

-- Paving from the square up to a lot, `width` wide and ending `to` studs out.
local function yard(parent: Instance, degrees: number, to: number, width: number)
	local from = SQUARE - 2
	local at = facingIn(degrees, (from + to) / 2)
	local top = Layout.RoadTop - 0.06
	slab(parent, at, width, to - from, top, PAVING:Lerp(Color3.new(1, 1, 1), 0.08))
	local length = to - SQUARE - 1
	for _, side in { -1, 1 } do
		kerb(parent, facingIn(degrees, SQUARE + 1 + length / 2) * CFrame.new(side * (width / 2 + 0.4), 0, 0), length)
	end
end

local function buildShopLot(parent: Instance, degrees: number, shop: Shops.Shop, random: Random)
	local at = facingIn(degrees, Layout.InnerLotRadius)
	yard(parent, degrees, Layout.InnerLotRadius - 9.5, 20)
	Buildings.shop(parent, at, shop, random)
	-- Flowers and hedges line the way in.
	for _, side in { -1, 1 } do
		for i = 0, 1 do
			Kit.planter(
				parent,
				at * CFrame.new(side * 12.8, 0, -18 - i * 11) * CFrame.Angles(0, math.pi / 2, 0),
				7,
				shop.Color:Lerp(Color3.new(1, 1, 1), 0.35)
			)
			Kit.bush(parent, at * CFrame.new(side * 12.8, 0, -23.5 - i * 10), 2.6)
		end
		local beside = (shop.Width or 26) / 2 + 8
		Kit.tree(parent, at * CFrame.new(side * beside, 0, 12), 1.05 + side * 0.1, if side > 0 then "Birch" else "Oak")
	end
end

-- The three leaderboards on a little terrace of their own.
local function buildLeaderboards(parent: Instance, degrees: number)
	yard(parent, degrees, 66, 20)
	local at = facingIn(degrees, 76)
	earth(at, 58, 26)
	block(parent, "Terrace", Vector3.new(58, 2.6, 26), at * CFrame.new(0, -0.5, 1), PAVING, M.Cobblestone)
	block(parent, "TerraceEdge", Vector3.new(59.6, 2.4, 27.6), at * CFrame.new(0, -0.5, 1), KERB, M.Slate)
	for i, board in Config.Leaderboards.Boards do
		local x = (i - 2) * 19.4
		-- The outer two turn in toward whoever stands in the middle.
		Buildings.leaderboard(
			parent,
			at * CFrame.new(x, 0.8, if i == 2 then 6 else 3) * CFrame.Angles(0, math.rad(x * 0.95), 0),
			board
		)
	end
	for _, side in { -1, 1 } do
		Kit.planter(parent, at * CFrame.new(side * 19, 0.8, -10), 12, Color3.fromRGB(255, 200, 90))
	end
	Grounds.well(parent, at * CFrame.new(0, 0, 27))
	for i = -2, 2 do
		Kit.bush(
			parent,
			at * CFrame.new(i * 11, 0, 17.5),
			4.2,
			if i % 2 == 0 then Color3.fromRGB(240, 120, 150) else nil
		)
	end
end

local function buildMarket(parent: Instance, degrees: number)
	yard(parent, degrees, 64, 20)
	local middle = facingIn(degrees, 86)
	earth(middle, 40, 40)
	if Meshes.has("RoadStones") then
		-- Rows of stones cut to a circle.
		for i = -2, 2 do
			local row = middle * CFrame.new(i * 10, 0, 0)
			slab(parent, row, 10, 2 * math.sqrt(26 ^ 2 - (i * 10) ^ 2), Layout.RoadTop - 0.05 - (i % 2) * 0.02, PAVING)
		end
	else
		pillar(
			parent,
			"MarketGround",
			2,
			50,
			middle * CFrame.new(0, Layout.RoadTop - 1.03, 0),
			PAVING:Lerp(Color3.new(1, 1, 1), 0.05),
			M.Cobblestone,
			true
		)
	end
	Buildings.bellTower(parent, facingIn(degrees, 100))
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
	for i, spot in { { -17, 3, -60 }, { -14.5, -12, -115 }, { 14.5, -12, 115 }, { 17, 3, 60 } } do
		-- Each stall's counter (-Z) faces the middle of the market.
		local at = middle * CFrame.new(spot[1], Layout.RoadTop, spot[2])
		local facing = CFrame.lookAt(at.Position, (middle * CFrame.new(0, Layout.RoadTop, -4)).Position)
		if i == 4 then
			Grounds.stall(parent, facing, SKIN_STALL, {}, false, nil, true)
			SkinStall.build(parent, facing, SKIN_STALL)
			continue
		end
		Grounds.stall(parent, facing, cloths[i], goods[i], i == 3, if i == 1 then "Seller" else nil)
	end
	Grounds.cart(
		parent,
		middle * CFrame.new(11, Layout.RoadTop, 13) * CFrame.Angles(0, 2.2, 0),
		Color3.fromRGB(226, 128, 44),
		M.SmoothPlastic
	)
end

-- Outer lots --------------------------------------------------------------------------------

-- Trees, bushes, flowers and rocks in the gaps, away from roads and buildings.
local function buildGreenery(parent: Instance, random: Random)
	local flowerColors = {
		Color3.fromRGB(250, 210, 90),
		Color3.fromRGB(240, 120, 150),
		Color3.fromRGB(150, 140, 250),
		Color3.fromRGB(255, 160, 90),
	}
	local placed: { Vector3 } = {}

	local function isClear(degrees: number, distance: number, margin: number): boolean
		local toStreet = math.abs((degrees + 30) % 60 - 30)
		if distance * math.sin(math.rad(toStreet)) < Layout.StreetWidth / 2 + 3 + margin then
			return false
		end
		local toLane = math.abs(degrees % 60 - 30)
		if distance > RING - 10 and distance * math.sin(math.rad(toLane)) < Layout.LaneWidth / 2 + 3 + margin then
			return false
		end
		if math.abs(distance - RING) < Layout.RingWidth / 2 + 3 + margin then
			return false
		end
		if distance < RING then
			local across = distance * math.sin(math.rad(toLane))
			return across > 31 + margin or (distance > 111 + margin and across > 12)
		end
		local across = distance * math.sin(math.rad(math.abs(degrees % 30 - 15)))
		return across > 26 + margin or distance > 186 + margin
	end

	-- Nothing grows where the traveling merchant puts up the cart.
	local cart = Config.WorldEvents.Merchant.Spot
	local cartSpot = facingIn(cart.Angle, cart.Distance).Position
	local function scatter(count: number, margin: number, spacing: number, place: (CFrame) -> ())
		local tries = 0
		while count > 0 and tries < 1500 do
			tries += 1
			local degrees = random:NextNumber(0, 360)
			local distance = math.sqrt(random:NextNumber((SQUARE + 6) ^ 2, (EDGE + 4) ^ 2))
			if not isClear(degrees, distance, margin) then
				continue
			end
			local at = facingIn(degrees, distance)
			local free = (cartSpot - at.Position).Magnitude > 13 + margin
			for _, other in placed do
				if (other - at.Position).Magnitude < spacing then
					free = false
					break
				end
			end
			if free then
				table.insert(placed, at.Position)
				place(at * CFrame.Angles(0, random:NextNumber(0, 6), 0))
				count -= 1
			end
		end
	end

	scatter(26, 3, 13, function(at)
		local roll = random:NextNumber()
		Wear.spot(at.Position, 1.5, 6, 0.75) -- little grass grows in the shade
		Kit.tree(
			parent,
			at,
			random:NextNumber(0.85, 1.35),
			if roll < 0.2 then "Blossom" elseif roll < 0.35 then "Autumn" elseif roll < 0.5 then "Birch" else "Oak"
		)
	end)
	Wear.apply()
	scatter(44, 0.5, 6, function(at)
		Kit.bush(
			parent,
			at,
			random:NextNumber(2.2, 3.8),
			if random:NextNumber() < 0.5 then flowerColors[random:NextInteger(1, #flowerColors)] else nil
		)
	end)
	scatter(60, 0, 4.5, function(at)
		Kit.flowers(parent, at, flowerColors[random:NextInteger(1, #flowerColors)], random)
	end)
	scatter(18, 0, 6, function(at)
		Kit.rock(parent, at, random:NextNumber(1.6, 3.2))
	end)
end

-- Where the grass is worn away. Runs before the roads go in, so their own earth
-- ends up on top.
local function buildWear()
	-- Short turf along every road.
	for spoke = 0, 11 do
		local street = spoke % 2 == 0
		local from = if street then SQUARE else RING
		local width = if street then Layout.StreetWidth else Layout.LaneWidth
		Wear.around(facingIn(spoke * 30, (from + EDGE) / 2), width, EDGE - from, 7, 0.62)
	end
	for i = 0, 47 do
		local at = facingIn(i * 7.5, RING) * CFrame.Angles(0, math.pi / 2, 0)
		Wear.around(at, Layout.RingWidth, 17, 7, 0.62)
	end
	Wear.spot(Vector3.zero, SQUARE, 8, 0.7)

	for i, lot in Layout.InnerLots do
		local degrees = Layout.innerAngle(i)
		local shop = shopById(lot)
		local half = 13 -- degrees from the middle of the lot to the side of what stands there
		if shop then
			local at = facingIn(degrees, Layout.InnerLotRadius)
			local width = shop.Width or 26
			half = math.deg((width / 2 + 3) / Layout.InnerLotRadius)
			Wear.around(at, width, 18, 7)
			-- Customers stand along the whole counter.
			Wear.around(at * CFrame.new(0, 0, -13), width - 4, 6, 8, 1.1)
		elseif lot == "Leaderboards" then
			local at = facingIn(degrees, 76)
			Wear.around(at, 60, 28, 7)
			local well = (at * CFrame.new(0, 0, 27)).Position
			Wear.spot(well, 4, 7, 1.1)
			Wear.path(well, polar(math.rad(degrees), RING), 4, 2)
			half = 24
		elseif lot == "Market" then
			Wear.spot(facingIn(degrees, 86).Position, 26, 9)
			half = 18
		end
		-- Short cuts from the streets past the side of the lot to the ring road.
		for _, side in { -1, 1 } do
			local corner = polar(math.rad(degrees + side * half), 86)
			Wear.path(polar(math.rad(degrees + side * 26), 74), corner, 4, side * 2)
			Wear.path(corner, polar(math.rad(degrees + side * 9), RING), 3, -side * 4, 0.9)
		end
	end

	for i, lot in Layout.OuterLots do
		local at = facingIn(Layout.outerAngle(i), Layout.OuterLotRadius)
		local function spot(x: number, z: number): Vector3
			return (at * CFrame.new(x, 0, z)).Position
		end
		if COTTAGES[lot] then
			Wear.around(at, 22, 18, 5)
			-- From the door around to the back garden.
			Wear.path(spot(-5, -11), spot(-13, -6), 3, 0)
			Wear.path(spot(-13, -6), spot(-9, 14), 3, -2)
			if COTTAGES[lot].Sign then
				Wear.around(at * CFrame.new(5, 0, -17), 10, 5, 6, 1.1)
			end
		elseif lot == "Inn" then
			Wear.around(at, 28, 19, 6)
			Wear.around(at * CFrame.new(0, 0, -15), 28, 8, 7, 1.1)
		elseif lot == "Windmill" then
			Wear.spot(at.Position, 9, 8)
			-- Two ruts where the grain cart comes and goes.
			for _, x in { 10.4, 13.6 } do
				Wear.path(spot(x, -6), spot(x - 5, -30), 2, 2)
			end
		elseif lot == "Farm" then
			Wear.around(at * CFrame.new(-8, 0, 6), 24, 26, 7)
			Wear.around(at * CFrame.new(-9, 0, -14), 26, 12, 8, 1.1)
			Wear.around(at * CFrame.new(12, 0, -16), 16, 8, 3, 1.1)
			Wear.around(at * CFrame.new(16, 0, 4), 20, 24, 4)
			Wear.spot(spot(-23.6, 11), 5, 6)
		elseif lot == "Orchard" then
			for row = 0, 2 do
				local z = -9 + row * 13
				Wear.path(spot(-19, z + 5), spot(19, z + 5), 3, 1.5, 0.8)
			end
			Wear.spot(spot(-7, -12), 3, 6)
		elseif lot == "Campfire" then
			Wear.spot(at.Position, 14, 9, 1.1)
			Wear.path(spot(10, 8), spot(18, 16), 4, 0, 0.9)
		end
	end
	Wear.apply()
end

local function buildOuterLot(parent: Instance, lot: string, index: number, random: Random)
	local degrees = Layout.outerAngle(index)
	local at = facingIn(degrees, Layout.OuterLotRadius)
	-- How far the lot's own path runs in from the ring road, in local Z.
	local roadside = -(Layout.OuterLotRadius - RING - Layout.RingWidth / 2 + 0.5)
	local function path(x: number, to: number, width: number)
		local length = to - roadside
		local piece = at * CFrame.new(x, 0, roadside + length / 2)
		slab(parent, piece, width, length, Layout.RoadTop - 0.1, PAVING:Lerp(KERB, 0.12))
	end
	local look = COTTAGES[lot]
	if look then
		path(-4.5, -9, 5)
		Buildings.cottage(parent, at, look, random)
		Grounds.backGarden(parent, at * CFrame.new(0, 0, 17), index, random)
	elseif lot == "Inn" then
		path(0, -9, 9)
		Buildings.inn(parent, at, random)
	elseif lot == "Windmill" then
		path(0, -8, 6)
		Buildings.windmill(parent, at)
		Grounds.cart(
			parent,
			at * CFrame.new(12, 0, -8) * CFrame.Angles(0, 0.7, 0),
			Color3.fromRGB(205, 180, 135),
			M.Plaster
		)
		-- A wheat field behind the mill.
		for row = 0, 4 do
			for i = -4, 4 do
				local spot = at * CFrame.new(i * 4 + (row % 2) * 1.5, 0, 14 + row * 3.4)
				local height = random:NextNumber(2.6, 3.5)
				local color = Color3.fromRGB(206, 172, 96):Lerp(Color3.fromRGB(178, 142, 74), random:NextNumber())
				local turned = spot * CFrame.Angles(0, (i % 2) * math.pi, 0)
				if Meshes.place(parent, "Wheat", turned, color, M.Plaster, Vector3.new(1, height / 3, 1.3)) then
					continue
				end
				deco(
					parent,
					"Wheat",
					Vector3.new(3.6, height, 1.6),
					spot * CFrame.new(0, height / 2 - 0.3, 0),
					color,
					M.Grass
				)
			end
		end
		Kit.villagerSpot(parent, at * CFrame.new(5, 0, -12) * CFrame.Angles(0, 0.8, 0), "Sweep")
	elseif lot == "Pond" then
		path(0, -20.5, 5)
		Grounds.pond(parent, at * CFrame.new(0, 0, 2), random)
	elseif lot == "Farm" then
		path(-8, -7, 7)
		Grounds.farm(parent, at, random)
	elseif lot == "Orchard" then
		path(0, -14, 5)
		Grounds.orchard(parent, at, random)
	elseif lot == "Campfire" then
		path(0, -12, 6)
		Grounds.campfire(parent, at)
	end
end

-- ------------------------------------------------------------------------------------------

function HubBuilder.build(map: Folder)
	local folder = Instance.new("Folder")
	folder.Name = "Hub"
	folder.Parent = map
	local random = Random.new(Config.Decor.Seed + 5)

	ground = grassHeight()
	folder:SetAttribute("GroundY", ground) -- the client stands villagers on it
	CollectionService:AddTag(folder, "Village")

	buildWear()
	buildSquare(folder)
	buildRoads(folder)
	for spoke = 0, 11 do
		buildArch(folder, spoke * 30, plotOnRoad(spoke * 30))
	end
	for i, lot in Layout.InnerLots do
		local degrees = Layout.innerAngle(i)
		local shop = shopById(lot)
		if shop then
			buildShopLot(folder, degrees, shop, random)
		elseif lot == "Leaderboards" then
			buildLeaderboards(folder, degrees)
		elseif lot == "Market" then
			buildMarket(folder, degrees)
		end
	end
	for i, lot in Layout.OuterLots do
		buildOuterLot(folder, lot, i, random)
	end
	buildGreenery(folder, random)

	-- Neutral spawn in the square, used only if a plot is missing.
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "CenterSpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(8, 1, 8)
	spawn.CFrame = CFrame.new(0, ground + 0.6, -26)
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.Neutral = true
	spawn.Parent = folder
end

return HubBuilder
