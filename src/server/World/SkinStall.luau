--!strict
--[[
	SkinStall: turns a market stall into the Skin Stall, where players get pickaxe
	skins, trails, paint and Star Crates (see CosmeticService).

	`at` is the stall's own spot, on the ground with customers at -Z. The frame, roof
	and shopkeeper come from VillageGrounds.stall; the counter top is 3.2 studs up.
	VillageService hangs real pickaxes on the DisplaySpots.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local Kit = require(script.Parent.VillageKit)
local WorldParts = require(script.Parent.WorldParts)

local SkinStall = {}

local C = Kit.Colors
local M = Enum.Material
local BALL, CYLINDER, WEDGE = Enum.PartType.Ball, Enum.PartType.Cylinder, Enum.PartType.Wedge
local block, deco, pillar = Kit.block, Kit.deco, Kit.pillar

local COUNTER = 3.2 -- height of the counter top
local GOLD = Color3.fromRGB(240, 190, 70)
local CREAM = Color3.fromRGB(236, 224, 200)
local VELVET = Color3.fromRGB(112, 48, 136)
local NIGHT = Color3.fromRGB(58, 34, 98)
local SHARD = Color3.fromRGB(120, 232, 255)

local function marker(parent: Instance, name: string, tag: string, cframe: CFrame): BasePart
	local p = deco(parent, name, Vector3.one, cframe, CREAM, M.SmoothPlastic)
	p.Transparency = 1
	p.CastShadow = false
	CollectionService:AddTag(p, tag)
	return p
end

-- A pickaxe with a skin on it. It stands along Y with the head along Z.
local function display(parent: Instance, cframe: CFrame, skin: string, pickaxe: string, size: number)
	local spot = marker(parent, "SkinDisplay", "DisplaySpot", cframe)
	spot:SetAttribute("Kind", "Skin")
	spot:SetAttribute("Id", skin)
	spot:SetAttribute("Pickaxe", pickaxe)
	spot:SetAttribute("Size", size)
end

-- A flat triangle hanging point down, `wide` along X.
local function pennant(parent: Instance, at: CFrame, wide: number, long: number, color: Color3)
	for _, turn in { 0, math.pi } do
		deco(
			parent,
			"Pennant",
			Vector3.new(0.08, long, wide / 2),
			at
				* CFrame.Angles(0, math.pi / 2, 0)
				* CFrame.Angles(math.pi, 0, 0)
				* CFrame.Angles(0, turn, 0)
				* CFrame.new(0, long / 2, -wide / 4),
			color,
			M.Plaster,
			WEDGE
		)
	end
end

-- A pointed star shard standing on `foot`.
local function shard(parent: Instance, foot: CFrame, tall: number, wide: number, color: Color3?)
	for i = 0, 3 do
		local turn = CFrame.Angles(0, i * math.pi / 2, 0)
		for _, half in { { 0.7, 0 }, { 0.3, math.pi } } do
			local long = tall * half[1]
			local piece = deco(
				parent,
				"StarShard",
				Vector3.new(wide * 0.3, long, wide / 2),
				foot
					* CFrame.new(0, tall * 0.3, 0)
					* CFrame.Angles(half[2], 0, 0)
					* turn
					* CFrame.new(0, long / 2, -wide / 4),
				(color or SHARD):Lerp(Color3.new(1, 1, 1), (i % 2) * 0.3),
				M.Neon,
				WEDGE
			)
			piece.CastShadow = false
		end
	end
end

-- A four-pointed gold star on a flat front (-Z).
local function starBadge(parent: Instance, at: CFrame, size: number, color: Color3)
	for i = 0, 1 do
		local turned = at * CFrame.Angles(0, 0, i * math.pi / 4) * CFrame.new(0, 0, i * 0.02)
		deco(parent, "Star", Vector3.new(size, size, 0.1), turned, color, M.Metal)
	end
	local gem = at * CFrame.new(0, 0, -0.06) * CFrame.Angles(0, 0, math.pi / 4)
	deco(parent, "StarGem", Vector3.new(size * 0.46, size * 0.46, 0.12), gem, SHARD, M.Neon)
end

local function glow(part: BasePart, color: Color3, range: number, brightness: number)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Parent = part
end

-- A Star Crate with its lid open. `at` is the middle of its underside. Returns where the
-- lid is hinged and how far it is open.
local function starCrate(parent: Instance, at: CFrame): (CFrame, number)
	local body, dark = Color3.fromRGB(104, 58, 168), Color3.fromRGB(66, 36, 116)
	local W, H, D = 2.6, 1.4, 1.8
	-- Boards with gaps, so it reads as built and not as one box.
	deco(
		parent,
		"StarCrateInside",
		Vector3.new(W - 0.2, H - 0.1, D - 0.2),
		at * CFrame.new(0, H / 2, 0),
		dark,
		M.Wood,
		Enum.PartType.Block
	)
	for i = 0, 2 do
		local y = 0.24 + i * 0.46
		for _, side in { -1, 1 } do
			local shade = body:Lerp(dark, (i % 2) * 0.25)
			deco(
				parent,
				"StarCrateBoard",
				Vector3.new(W, 0.42, 0.12),
				at * CFrame.new(0, y, side * (D / 2 - 0.06)),
				shade,
				M.WoodPlanks
			)
			deco(
				parent,
				"StarCrateBoard",
				Vector3.new(0.12, 0.42, D),
				at * CFrame.new(side * (W / 2 - 0.06), y, 0),
				shade,
				M.WoodPlanks
			)
		end
	end
	-- The lid is hinged at the back edge and has a rounded top made of three planks.
	local hinge, open = at * CFrame.new(0, H, D / 2), math.rad(52)
	local lid = hinge * CFrame.Angles(open, 0, 0) * CFrame.new(0, 0.1, -D / 2)
	local function lidPart(
		name: string,
		size: Vector3,
		place: CFrame,
		color: Color3,
		material: Enum.Material,
		shape: any?
	)
		deco(parent, name, size, lid * place, color, material, shape):SetAttribute("OnLid", true)
	end
	lidPart("StarCrateLid", Vector3.new(W + 0.1, 0.24, D + 0.1), CFrame.new(0, 0.12, 0), dark, M.WoodPlanks)
	lidPart("StarCrateLid", Vector3.new(W + 0.06, 0.2, D * 0.72), CFrame.new(0, 0.32, 0), body, M.WoodPlanks)
	lidPart("StarCrateLid", Vector3.new(W, 0.16, D * 0.4), CFrame.new(0, 0.48, 0), body, M.WoodPlanks)
	lidPart("StarCrateLining", Vector3.new(W - 0.3, 0.06, D - 0.3), CFrame.new(0, -0.02, 0), VELVET, M.Plaster)
	-- Gold corners, bands and studs.
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			local corner = at * CFrame.new(x * (W / 2 - 0.04), 0, z * (D / 2 - 0.04))
			deco(
				parent,
				"StarCrateCorner",
				Vector3.new(0.26, H + 0.04, 0.26),
				corner * CFrame.new(0, H / 2, 0),
				GOLD,
				M.Metal,
				Enum.PartType.Block
			)
			deco(parent, "StarCrateFoot", Vector3.one * 0.36, corner, GOLD, M.Metal, BALL)
			for _, y in { 0.35, 1.05 } do
				deco(
					parent,
					"StarCrateStud",
					Vector3.one * 0.14,
					corner * CFrame.new(0, y, z * 0.13),
					CREAM,
					M.Metal,
					BALL
				)
			end
		end
		local band = at * CFrame.new(x * 0.72, H / 2, -D / 2 - 0.02)
		deco(parent, "StarCrateBand", Vector3.new(0.2, H, 0.1), band, GOLD, M.Metal, Enum.PartType.Block)
		lidPart(
			"StarCrateBand",
			Vector3.new(0.2, 0.62, D + 0.16),
			CFrame.new(x * 0.72, 0.28, 0),
			GOLD,
			M.Metal,
			Enum.PartType.Block
		)
		-- A ring handle on each end.
		local ring = at * CFrame.new(x * (W / 2 + 0.08), 0.8, 0)
		deco(parent, "StarCrateHandle", Vector3.new(0.1, 0.5, 0.5), ring, GOLD, M.Metal, CYLINDER)
		deco(parent, "StarCrateHandle", Vector3.new(0.14, 0.3, 0.3), ring, dark, M.SmoothPlastic, CYLINDER)
	end
	deco(
		parent,
		"StarCrateRim",
		Vector3.new(W + 0.08, 0.12, 0.14),
		at * CFrame.new(0, H, -D / 2 + 0.04),
		GOLD,
		M.Metal,
		Enum.PartType.Block
	)
	starBadge(parent, at * CFrame.new(0, 0.74, -D / 2 - 0.1), 0.72, GOLD)
	-- Shards heaped up inside, on a bed of light.
	local light = deco(
		parent,
		"StarCrateGlow",
		Vector3.new(W - 0.34, 0.1, D - 0.34),
		at * CFrame.new(0, H - 0.04, 0),
		SHARD,
		M.Neon
	)
	light.CastShadow = false
	glow(light, SHARD, 9, 1.4)
	for i, spot in
		{
			{ -0.85, 0.15, 0.7 },
			{ -0.5, -0.3, 0.85 },
			{ -0.2, 0.25, 1.05 },
			{ 0.1, -0.2, 1.2 },
			{ 0.35, 0.3, 0.9 },
			{ 0.6, -0.3, 0.75 },
			{ 0.9, 0.1, 0.9 },
		}
	do
		local lean = CFrame.Angles((i % 3 - 1) * 0.3, i, spot[1] * -0.4)
		local tint = if i % 2 == 0 then Color3.fromRGB(196, 130, 255) else SHARD
		shard(parent, at * CFrame.new(spot[1], H - 0.25, spot[2]) * lean, spot[3], 0.46, tint)
	end
	return hinge, open
end

-- Three skins standing on the counter, each on its own stand with a name plate.
local SHOWN = {
	{ Skin = "SkinRose", Pickaxe = "Crystal", Up = 0 },
	{ Skin = "SkinGalaxy", Pickaxe = "Starforged", Up = 0.4 },
	{ Skin = "SkinEmber", Pickaxe = "Iron", Up = 0 },
}

local function counterGoods(parent: Instance, at: CFrame)
	-- A velvet runner that hangs over the front, with a gold hem.
	local top = at * CFrame.new(0, COUNTER, -0.6)
	deco(parent, "Runner", Vector3.new(8.2, 0.06, 2.5), top * CFrame.new(0, 0.03, -0.5), VELVET, M.Plaster)
	deco(parent, "RunnerHem", Vector3.new(8.2, 0.05, 0.12), top * CFrame.new(0, 0.05, 0.78), GOLD, M.Plaster)
	local front = at * CFrame.new(0, COUNTER, -2.66)
	deco(parent, "RunnerFront", Vector3.new(8.2, 0.9, 0.08), front * CFrame.new(0, -0.4, 0), VELVET, M.Plaster)
	deco(parent, "RunnerHem", Vector3.new(8.2, 0.1, 0.12), front * CFrame.new(0, -0.82, 0), GOLD, M.Plaster)
	for i = 0, 7 do
		pennant(
			parent,
			front * CFrame.new(-3.59 + i * 1.025, -0.85, 0),
			1.02,
			0.6,
			if i % 2 == 0 then VELVET else NIGHT
		)
		deco(parent, "Tassel", Vector3.one * 0.15, front * CFrame.new(-3.59 + i * 1.025, -1.48, 0), GOLD, M.Metal, BALL)
	end
	starBadge(parent, front * CFrame.new(0, -0.4, -0.1), 0.5, GOLD)

	for i, show in SHOWN do
		local skin = Cosmetics.skin(show.Skin)
		if skin == nil then
			continue
		end
		local rarity = Config.Cosmetics.Rarities[skin.Rarity]
		local foot = top * CFrame.new((i - 2) * 2.75, 0, 0.1)
		if show.Up > 0 then
			pillar(parent, "StandStep", show.Up, 2.2, foot * CFrame.new(0, show.Up / 2, 0), NIGHT, M.Wood)
			pillar(parent, "StandRim", 0.08, 2.28, foot * CFrame.new(0, show.Up, 0), GOLD, M.Metal)
		end
		local stand = foot * CFrame.new(0, show.Up, 0)
		pillar(parent, "SkinStand", 0.16, 1.9, stand * CFrame.new(0, 0.08, 0), GOLD, M.Metal)
		pillar(parent, "SkinStand", 0.3, 1.6, stand * CFrame.new(0, 0.3, 0), C.DarkTimber, M.Wood)
		pillar(parent, "SkinStandRim", 0.1, 1.76, stand * CFrame.new(0, 0.48, 0), GOLD, M.Metal)
		pillar(parent, "SkinCushion", 0.12, 1.5, stand * CFrame.new(0, 0.56, 0), VELVET, M.Plaster)
		local ring = pillar(parent, "SkinStandGlow", 0.05, 1.2, stand * CFrame.new(0, 0.62, 0), skin.Glow, M.Neon)
		ring.CastShadow = false
		glow(ring, skin.Glow, 5, 0.8)
		for n = 0, 5 do
			local bead = stand * CFrame.Angles(0, n * math.pi / 3, 0) * CFrame.new(0, 0.3, 0.8)
			deco(parent, "StandBead", Vector3.one * 0.14, bead, rarity.Color, M.Neon, BALL)
		end
		display(
			parent,
			stand * CFrame.new(0, 1.6, 0) * CFrame.Angles(0, math.rad(68), 0),
			show.Skin,
			show.Pickaxe,
			1.05
		)
		-- The name plate, in the color of its rarity.
		local plate = top * CFrame.new((i - 2) * 2.75, 0.24, -1.42) * CFrame.Angles(math.rad(18), 0, 0)
		deco(parent, "PlateBack", Vector3.new(1.9, 0.6, 0.08), plate * CFrame.new(0, 0, 0.06), GOLD, M.Metal)
		local board = deco(parent, "Plate", Vector3.new(1.78, 0.48, 0.1), plate, NIGHT, M.SmoothPlastic)
		local gui = WorldParts.surfaceScreen(board, "PlateText", Enum.NormalId.Front)
		gui.PixelsPerStud = 100
		gui.MaxDistance = 45
		local white, font = Color3.new(1, 1, 1), Enum.Font.FredokaOne
		WorldParts.screenText(
			gui,
			"Name",
			skin.DisplayName,
			UDim2.fromScale(0.04, 0.04),
			UDim2.fromScale(0.92, 0.52),
			white,
			font
		)
		WorldParts.screenText(
			gui,
			"Rarity",
			skin.Rarity,
			UDim2.fromScale(0.04, 0.58),
			UDim2.fromScale(0.92, 0.38),
			rarity.Color,
			font
		)
	end

	-- Between the stands: a jar of shards, a catalog, a bell and brushes in a cup.
	local jar = top * CFrame.new(-3.95, 0, 1)
	local glass =
		pillar(parent, "ShardJar", 1.1, 0.95, jar * CFrame.new(0, 0.55, 0), Color3.fromRGB(214, 240, 255), M.Glass)
	glass.Transparency = 0.6
	pillar(parent, "JarLid", 0.16, 0.86, jar * CFrame.new(0, 1.18, 0), GOLD, M.Metal)
	for i = 0, 4 do
		local lean = CFrame.Angles(0, i * 1.3, 0) * CFrame.new(0, 0.1 + i * 0.13, 0.16) * CFrame.Angles(0.4, 0, 0)
		shard(parent, jar * lean, 0.44, 0.2)
	end
	local book = top * CFrame.new(1.38, 0.12, 1) * CFrame.Angles(0, 0.2 + math.pi, 0)
	for _, side in { -1, 1 } do
		local page = book * CFrame.Angles(0, 0, side * 0.1) * CFrame.new(side * 0.45, 0.05, 0)
		deco(parent, "CatalogCover", Vector3.new(0.94, 0.06, 1.2), page, NIGHT, M.Leather)
		deco(
			parent,
			"CatalogPage",
			Vector3.new(0.84, 0.08, 1.08),
			page * CFrame.new(0, 0.05, 0),
			CREAM,
			M.SmoothPlastic
		)
		for n = 0, 2 do
			local skin = Cosmetics.Skins[n + 5 + side]
			local swatch = page * CFrame.new(0, 0.1, -0.34 + n * 0.32)
			deco(parent, "CatalogSwatch", Vector3.new(0.56, 0.03, 0.2), swatch, skin.Body, M.SmoothPlastic)
		end
	end
	local bell = top * CFrame.new(-1.4, 0, 1.05)
	pillar(parent, "BellFoot", 0.08, 0.6, bell * CFrame.new(0, 0.05, 0), C.DarkTimber, M.Wood)
	deco(parent, "Bell", Vector3.one * 0.46, bell * CFrame.new(0, 0.18, 0), GOLD, M.Metal, BALL)
	deco(parent, "BellKnob", Vector3.one * 0.12, bell * CFrame.new(0, 0.44, 0), CREAM, M.Metal, BALL)
	local cup = top * CFrame.new(3.95, 0, 1)
	pillar(parent, "BrushCup", 0.6, 0.56, cup * CFrame.new(0, 0.3, 0), NIGHT, M.SmoothPlastic)
	pillar(parent, "BrushCupRim", 0.08, 0.62, cup * CFrame.new(0, 0.58, 0), GOLD, M.Metal)
	for i, paint in Cosmetics.Paints do
		if i <= 4 then
			local brush = cup * CFrame.Angles(0, i * 1.6, 0) * CFrame.new(0, 0.55, 0.08) * CFrame.Angles(0.24, 0, 0)
			deco(parent, "Brush", Vector3.new(0.07, 0.8, 0.07), brush * CFrame.new(0, 0.3, 0), C.Plank, M.SmoothPlastic)
			deco(
				parent,
				"BrushTip",
				Vector3.new(0.15, 0.26, 0.09),
				brush * CFrame.new(0, 0.82, 0),
				paint.Wall,
				M.Plaster
			)
		end
	end
end

-- The wall behind the shopkeeper: hanging pickaxes, trail ribbons and paint cans.
local function backWall(parent: Instance, at: CFrame)
	local wall = at * CFrame.new(0, 0, 3.8)
	-- The boards have gaps, so something solid stands behind them.
	local lining = Vector3.new(8.8, 7.4, 0.1)
	deco(parent, "StallLining", lining, wall * CFrame.new(0, 3.75, 0.16), C.DarkTimber, M.SmoothPlastic)
	block(
		parent,
		"StallBack",
		Vector3.new(8.9, 7.5, 0.24),
		wall * CFrame.new(0, 3.75, 0),
		NIGHT:Lerp(C.DarkTimber, 0.35),
		M.WoodPlanks
	)
	for _, x in { -4.4, -1.55, 1.55, 4.4 } do
		deco(
			parent,
			"StallBackPost",
			Vector3.new(0.34, 7.6, 0.34),
			wall * CFrame.new(x, 3.8, -0.1),
			C.DarkTimber,
			M.Wood
		)
	end
	for _, y in { 0.2, 7.4 } do
		deco(parent, "StallBackBeam", Vector3.new(9.1, 0.34, 0.36), wall * CFrame.new(0, y, -0.1), C.DarkTimber, M.Wood)
	end
	-- A round window with a star in the middle, over the shopkeeper's head.
	local round = wall * CFrame.new(0, 6.55, -0.2) * CFrame.Angles(0, math.pi / 2, 0)
	deco(parent, "StallMedal", Vector3.new(0.12, 1.5, 1.5), round, GOLD, M.Metal, CYLINDER)
	deco(parent, "StallMedal", Vector3.new(0.16, 1.26, 1.26), round, NIGHT, M.SmoothPlastic, CYLINDER)
	starBadge(parent, wall * CFrame.new(0, 6.55, -0.34), 0.66, GOLD)

	local hung = {
		{ -3.55, "SkinGlacier", "Frost" },
		{ -2.4, "SkinToxic", "Obsidian" },
		{ 2.4, "SkinThunder", "Void" },
		{ 3.55, "SkinSupernova", "Magma" },
	}
	for i, show in hung do
		local x, skinId, pickaxe = show[1] :: number, show[2] :: string, show[3] :: string
		local skin = Cosmetics.skin(skinId)
		if skin then
			local panel = wall * CFrame.new(x, 5.75, -0.18)
			deco(parent, "ShowPanel", Vector3.new(1.12, 2.9, 0.1), panel, skin.Body:Lerp(NIGHT, 0.72), M.Plaster)
			deco(
				parent,
				"ShowPanelTop",
				Vector3.new(1.2, 0.12, 0.16),
				panel * CFrame.new(0, 1.46, 0),
				GOLD,
				M.Metal,
				Enum.PartType.Block
			)
			deco(
				parent,
				"ShowPanelEnd",
				Vector3.new(1.2, 0.12, 0.16),
				panel * CFrame.new(0, -1.46, 0),
				GOLD,
				M.Metal,
				Enum.PartType.Block
			)
			for _, side in { -1, 1 } do
				deco(
					parent,
					"ShowPeg",
					Vector3.new(0.09, 0.09, 0.4),
					panel * CFrame.new(side * 0.16, 0.5, -0.2),
					GOLD,
					M.Metal
				)
			end
			-- Hung a little askew, turned so the head is seen from the side.
			local lean = CFrame.Angles(0, 0, (i % 2 - 0.5) * 0.14)
			display(
				parent,
				panel * CFrame.new(0, -0.12, -0.36) * lean * CFrame.Angles(0, math.pi / 2, 0),
				skinId,
				pickaxe,
				0.62
			)
		end
	end

	-- Two shelves: cans of paint on one side, spools of trail ribbon on the other.
	for _, side in { -1, 1 } do
		local shelf = wall * CFrame.new(side * 2.97, 3.5, -0.55)
		deco(parent, "Shelf", Vector3.new(2.7, 0.14, 0.9), shelf, C.Plank, M.WoodPlanks)
		deco(
			parent,
			"ShelfEdge",
			Vector3.new(2.7, 0.18, 0.08),
			shelf * CFrame.new(0, 0, -0.46),
			GOLD,
			M.Metal,
			Enum.PartType.Block
		)
		for _, x in { -1.1, 1.1 } do
			deco(
				parent,
				"ShelfBracket",
				Vector3.new(0.12, 0.5, 0.6),
				shelf * CFrame.new(x, -0.32, 0.1),
				C.Iron,
				M.Metal
			)
		end
	end
	for i, paint in Cosmetics.Paints do
		local can = wall
			* CFrame.new(
				-4.1 + (i - 1) % 3 * 0.8 + (if i > 3 then 0.36 else 0),
				3.57 + (if i > 3 then 0.56 else 0),
				-0.5
			)
		if i > 5 then
			break -- a third can on top would fall off
		end
		pillar(parent, "PaintCan", 0.54, 0.6, can * CFrame.new(0, 0.27, 0), Color3.fromRGB(190, 196, 206), M.Metal)
		pillar(parent, "PaintLabel", 0.32, 0.63, can * CFrame.new(0, 0.27, 0), paint.Wall, M.SmoothPlastic)
		pillar(parent, "PaintLid", 0.05, 0.54, can * CFrame.new(0, 0.55, 0), paint.Trim, M.SmoothPlastic)
	end
	for i, trail in Cosmetics.Trails do
		local spool = wall * CFrame.new(1.86 + (i - 1) * 0.44, 3.92, -0.55)
		deco(parent, "Spool", Vector3.new(0.36, 0.3, 0.3), spool, C.Plank, M.Wood, CYLINDER)
		for n = 1, 3 do
			local color = trail.Colors[math.ceil(n * #trail.Colors / 3)]
			deco(
				parent,
				"SpoolRibbon",
				Vector3.new(0.11, 0.62, 0.62),
				spool * CFrame.new(-0.24 + n * 0.12, 0, 0),
				color,
				M.Plaster,
				CYLINDER
			)
			-- The loose end hangs over the edge of the shelf.
			local tail = spool * CFrame.new(-0.24 + n * 0.12, -0.62, -0.5)
			deco(parent, "SpoolTail", Vector3.new(0.11, 0.9 + (i % 3) * 0.16, 0.04), tail, color, M.Plaster)
		end
	end
end

-- The sign on the roof, flags along the front, lights, and cloth around the posts.
local function dressFront(parent: Instance, at: CFrame, color: Color3)
	local sign = at * CFrame.new(0, 11.7, -1.2)
	for _, x in { -3.2, 3.2 } do
		deco(parent, "SkinSignPost", Vector3.new(0.4, 3.2, 0.4), at * CFrame.new(x, 10.3, -0.9), C.DarkTimber, M.Wood)
	end
	Kit.sign(parent, sign, 8, 2.2, "SKIN STALL", color)
	for _, y in { -1.34, 1.34 } do
		deco(
			parent,
			"SignTrim",
			Vector3.new(8.9, 0.14, 0.4),
			sign * CFrame.new(0, y, -0.06),
			GOLD,
			M.Metal,
			Enum.PartType.Block
		)
	end
	for _, side in { -1, 1 } do
		local x = side * 4.5
		deco(
			parent,
			"SignTrim",
			Vector3.new(0.14, 2.8, 0.4),
			sign * CFrame.new(x, 0, -0.06),
			GOLD,
			M.Metal,
			Enum.PartType.Block
		)
		for i, crystal in { { 0, 1.7, 0.6 }, { 0.42, 1.15, 0.45 }, { -0.4, 0.95, 0.4 } } do
			local foot = sign * CFrame.new(x + crystal[1], 1.2, 0) * CFrame.Angles(0, i, -crystal[1] * 0.9)
			shard(parent, foot, crystal[2], crystal[3], if i == 2 then Color3.fromRGB(196, 130, 255) else SHARD)
		end
	end
	starBadge(parent, sign * CFrame.new(0, 1.75, -0.1), 1.1, GOLD)

	-- Little lights along the edge of the roof, with flags between them.
	for i = 0, 10 do
		local x = -4.7 + i * 0.94
		local y = 7.3 - math.sin(i / 10 * math.pi) * 0.12
		local bulb = deco(
			parent,
			"StringLight",
			Vector3.one * 0.2,
			at * CFrame.new(x, y, -3.86),
			if i % 2 == 0 then Color3.fromRGB(255, 226, 150) else SHARD,
			M.Neon,
			BALL
		)
		bulb.CastShadow = false
		if i == 5 then
			glow(bulb, C.Glow, 12, 0.7)
		end
	end
	for _, x in { -4.2, 4.2 } do
		for i = 0, 6 do
			local wrap = at * CFrame.new(x, 3.7 + i * 0.5, -2.4) * CFrame.Angles(0, 0, 0.1)
			deco(parent, "PostWrap", Vector3.new(0.6, 0.18, 0.6), wrap, if i % 2 == 0 then VELVET else GOLD, M.Plaster)
		end
		-- A curtain tied back at each rear corner.
		for i = 0, 2 do
			local fold = at * CFrame.new(x - math.sign(x) * i * 0.2, 5.6, 2.45 + (i % 2) * 0.12)
			deco(
				parent,
				"Curtain",
				Vector3.new(0.24, 4.4, 0.24),
				fold,
				if i % 2 == 0 then VELVET else color:Lerp(VELVET, 0.4),
				M.Plaster,
				Enum.PartType.Block
			)
		end
		deco(
			parent,
			"CurtainTie",
			Vector3.new(0.8, 0.2, 0.44),
			at * CFrame.new(x - math.sign(x) * 0.2, 5.1, 2.5),
			GOLD,
			M.Plaster
		)
	end
end

-- A chalk board with what a crate costs and its odds.
local function priceBoard(parent: Instance, at: CFrame)
	deco(parent, "OddsFrame", Vector3.new(2.7, 3.7, 0.2), at * CFrame.new(0, 1.95, 0.08), C.DarkTimber, M.Wood)
	local board = deco(
		parent,
		"OddsBoard",
		Vector3.new(2.4, 3.4, 0.16),
		at * CFrame.new(0, 1.95, -0.02),
		Color3.fromRGB(38, 40, 52),
		M.SmoothPlastic
	)
	for _, x in { -1.1, 1.1 } do
		local leg = at * CFrame.new(x, 1.7, 0.75) * CFrame.Angles(math.rad(-22), 0, 0)
		deco(parent, "OddsLeg", Vector3.new(0.18, 3.7, 0.18), leg, C.DarkTimber, M.Wood)
	end
	local gui = WorldParts.surfaceScreen(board, "OddsText", Enum.NormalId.Front)
	gui.PixelsPerStud = 80
	gui.MaxDistance = 70
	local font = Enum.Font.FredokaOne
	local function line(name: string, text: string, y: number, height: number, color: Color3)
		WorldParts.screenText(gui, name, text, UDim2.fromScale(0.06, y), UDim2.fromScale(0.88, height), color, font)
	end
	line("Title", "STAR CRATE", 0.04, 0.17, GOLD)
	line("Price", `{Config.Cosmetics.CrateShards} Star Shards`, 0.22, 0.11, SHARD)
	for i, name in Cosmetics.Rarities do
		local rarity = Config.Cosmetics.Rarities[name]
		line(name, `{name} {rarity.CrateOdds}%`, 0.25 + i * 0.14, 0.12, rarity.Color)
	end
	starBadge(parent, at * CFrame.new(0, 3.95, -0.02), 0.5, GOLD)
end

function SkinStall.build(parent: Instance, at: CFrame, color: Color3)
	local counter = marker(parent, "SkinCounter", "ShopStation", at * CFrame.new(0, 1.6, -0.6))
	counter.Size = Vector3.new(9, 3.2, 4)
	counter:SetAttribute("Station", "SkinStall")
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ShopPrompt"
	prompt.ActionText = "Skins"
	prompt.ObjectText = "Skin Stall"
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.MaxActivationDistance = Config.Village.PromptDistance
	prompt.RequiresLineOfSight = false
	prompt.Parent = counter

	counterGoods(parent, at)
	backWall(parent, at)
	dressFront(parent, at, color)

	-- The Star Crate on its own stage, where customers can see into it.
	local stage = at * CFrame.new(6.9, 0, 0.4) * CFrame.Angles(0, -0.2, 0)
	block(parent, "CrateStage", Vector3.new(3.5, 1.1, 2.7), stage * CFrame.new(0, 0.55, 0), NIGHT, M.WoodPlanks)
	for _, y in { 0.08, 1.12 } do
		deco(
			parent,
			"CrateStageTrim",
			Vector3.new(3.7, 0.14, 2.9),
			stage * CFrame.new(0, y, 0),
			GOLD,
			M.Metal,
			Enum.PartType.Block
		)
	end
	deco(parent, "CrateStageCloth", Vector3.new(3.3, 0.06, 2.5), stage * CFrame.new(0, 1.2, 0), VELVET, M.Plaster)
	starCrate(parent, stage * CFrame.new(0, 1.36, 0.1))
	-- And one for the picture on the Skin Stall screen (CosmeticPicture).
	local copy = Instance.new("Model")
	copy.Name = "StarCrate"
	local hinge, open = starCrate(copy, CFrame.identity)
	copy:SetAttribute("Hinge", hinge) -- so that screen can shut it
	copy:SetAttribute("LidOpen", open)
	copy.Parent = ReplicatedStorage

	priceBoard(parent, at * CFrame.new(-6.5, 0, -2) * CFrame.Angles(math.rad(8), 0.25, 0))
	-- A rug where customers stand.
	local rug = at * CFrame.new(0, 0, -5)
	deco(parent, "RugEdge", Vector3.new(7.6, 0.08, 3.6), rug * CFrame.new(0, 0.05, 0), GOLD, M.Plaster)
	deco(parent, "Rug", Vector3.new(7.2, 0.08, 3.2), rug * CFrame.new(0, 0.08, 0), VELVET, M.Plaster)
	deco(parent, "RugMiddle", Vector3.new(6.2, 0.08, 2.2), rug * CFrame.new(0, 0.1, 0), NIGHT, M.Plaster)
	for i = -2, 2 do
		local diamond = rug * CFrame.new(i * 1.2, 0.12, 0) * CFrame.Angles(0, math.pi / 4, 0)
		deco(parent, "RugDiamond", Vector3.new(0.6, 0.08, 0.6), diamond, if i % 2 == 0 then GOLD else color, M.Plaster)
	end
end

return SkinStall
