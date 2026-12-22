--!strict
--[[
	VillageBuildings: the shops, cottages, inn, windmill and bell tower.

	Every function takes the folder to build in and `at`: the ground at the
	middle of the building, with -Z facing the village square.

	Tagged parts other scripts look for:
	  - ShopStation: a shop counter (attribute Station = shop id)
	  - KeeperSpot: where a shopkeeper stands (attribute Color)
	  - DisplaySpot: where a pickaxe or backpack goes on show (attributes Kind, Id, Level)
	  - WindmillBlades: a model the client spins
	  - LeaderboardPanel: a leaderboard's board (attribute Stat)
	  - CommunityPanel: the board with the likes and the boost they give
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Pickaxes = require(ReplicatedStorage.Shared.Pickaxes)
local Shops = require(ReplicatedStorage.Shared.Shops)
local CommunityScreen = require(script.Parent.CommunityScreen)
local Kit = require(script.Parent.VillageKit)
local Age = require(script.Parent.VillageAge)
local Meshes = require(script.Parent.VillageMeshes)
local WorldParts = require(script.Parent.WorldParts)

local VillageBuildings = {}

local C = Kit.Colors
local M = Enum.Material
local BALL = Enum.PartType.Ball
local block, deco, pillar, beam = Kit.block, Kit.deco, Kit.pillar, Kit.beam

local WHITE = Color3.fromRGB(250, 246, 236)
local GOLD = Color3.fromRGB(240, 190, 70)

-- An invisible marker part.
local function marker(parent: Instance, name: string, tag: string, cframe: CFrame): BasePart
	local p = deco(parent, name, Vector3.one, cframe, WHITE, M.SmoothPlastic)
	p.Transparency = 1
	p.CastShadow = false
	CollectionService:AddTag(p, tag)
	return p
end

-- Timber framing on one face of a wall. `cframe` is the middle of the wall's
-- bottom edge on the outside, with -Z pointing away from the wall.
local function timberFace(parent: Instance, cframe: CFrame, width: number, height: number, braces: boolean)
	for _, y in { 0.3, height - 0.3 } do
		deco(parent, "Timber", Vector3.new(width + 0.6, 0.7, 0.4), cframe * CFrame.new(0, y, -0.1), C.Timber, M.Wood)
	end
	for _, side in { -1, 1 } do
		deco(
			parent,
			"Timber",
			Vector3.new(0.9, height, 0.5),
			cframe * CFrame.new(side * (width / 2 - 0.15), height / 2, -0.12),
			C.Timber,
			M.Wood
		)
		if braces then
			beam(
				parent,
				"Timber",
				(cframe * CFrame.new(side * (width / 2 - 0.5), height * 0.45, -0.1)).Position,
				(cframe * CFrame.new(side * (width / 2 - height * 0.4), height - 0.4, -0.1)).Position,
				0.45,
				C.Timber,
				M.Wood
			)
		end
	end
end

-- The four faces of a box, as CFrames at the middle of each bottom edge.
local function faces(at: CFrame, width: number, depth: number): { { cframe: CFrame, width: number } }
	return {
		{ cframe = at * CFrame.new(0, 0, -depth / 2), width = width },
		{ cframe = at * CFrame.new(0, 0, depth / 2) * CFrame.Angles(0, math.pi, 0), width = width },
		{ cframe = at * CFrame.new(width / 2, 0, 0) * CFrame.Angles(0, -math.pi / 2, 0), width = depth },
		{ cframe = at * CFrame.new(-width / 2, 0, 0) * CFrame.Angles(0, math.pi / 2, 0), width = depth },
	}
end

-- Shops ------------------------------------------------------------------------------

-- Big carved icons on the front of each shop, so you can tell them apart from
-- across the square. `at` is the middle of the icon, -Z facing out.
local ICONS: { [string]: (parent: Instance, at: CFrame) -> () } = {
	PickaxeShop = function(parent, at)
		local tilted = at * CFrame.Angles(0, 0, math.rad(-35))
		deco(parent, "IconHandle", Vector3.new(0.7, 6.4, 0.6), tilted, C.Plank, M.Wood)
		for _, side in { -1, 1 } do
			local steel = Color3.fromRGB(150, 205, 245)
			deco(
				parent,
				"IconHead",
				Vector3.new(2, 0.95, 0.7),
				tilted * CFrame.new(side * 0.9, 2.7, -0.1) * CFrame.Angles(0, 0, math.rad(-side * 12)),
				steel,
				M.Metal
			)
			deco(
				parent,
				"IconTip",
				Vector3.new(1.7, 0.6, 0.6),
				tilted * CFrame.new(side * 2.4, 2.1, -0.1) * CFrame.Angles(0, 0, math.rad(-side * 34)),
				steel,
				M.Metal
			)
		end
	end,
	BackpackShop = function(parent, at)
		local cloth = Color3.fromRGB(158, 104, 222)
		deco(parent, "IconBag", Vector3.new(4, 4.4, 0.9), at * CFrame.new(0, -0.4, 0), cloth, M.Plaster)
		deco(parent, "IconFlap", Vector3.new(4.4, 1.6, 1.1), at * CFrame.new(0, 1.4, -0.05), C.DarkTimber, M.Leather)
		deco(parent, "IconPocket", Vector3.new(2.8, 1.6, 0.5), at * CFrame.new(0, -1.5, -0.5), C.Timber, M.Leather)
		deco(parent, "IconBuckle", Vector3.new(0.8, 0.8, 0.3), at * CFrame.new(0, 0.6, -0.7), GOLD, M.Metal)
		deco(parent, "IconStrap", Vector3.new(1.8, 0.4, 0.5), at * CFrame.new(0, 2.8, 0), C.DarkTimber, M.Leather)
	end,
	UpgradeShop = function(parent, at)
		local green = Color3.fromRGB(110, 235, 150)
		for i, y in { -1.2, 1 } do
			for _, side in { -1, 1 } do
				deco(
					parent,
					"IconArrow",
					Vector3.new(3.6, 1.1, 0.7),
					at * CFrame.new(side * 1.2, y + 0.4, -0.05 * i) * CFrame.Angles(0, 0, math.rad(-side * 42)),
					green,
					M.SmoothPlastic
				)
			end
		end
	end,
	PassShop = function(parent, at)
		for i = 0, 4 do
			local angle = math.rad(i * 72)
			local arm = at * CFrame.Angles(0, 0, angle)
			-- Two slim bars that meet at a point make each arm of the star.
			for _, side in { -1, 1 } do
				deco(
					parent,
					"IconStar",
					Vector3.new(0.95, 2.5, 0.7),
					arm * CFrame.new(side * 0.42, 1.6, 0) * CFrame.Angles(0, 0, math.rad(side * 17)),
					GOLD,
					M.Metal
				)
			end
		end
		pillar(parent, "IconStarMiddle", 0.75, 2.2, at * CFrame.Angles(math.rad(90), 0, 0), GOLD, M.Metal)
	end,
}

-- A cut crystal standing on `at`, or a plain glowing block until the model is uploaded.
local function shard(parent: Instance, at: CFrame, color: Color3, size: number, name: string): BasePart
	local piece = Meshes.place(parent, "Shard", at, color, M.Glass, Vector3.one * size)
	if piece then
		return piece
	end
	return deco(
		parent,
		name,
		Vector3.one * size * 1.3,
		at * CFrame.new(0, size, 0) * CFrame.Angles(math.rad(45), 0, math.rad(35)),
		color,
		M.Neon
	)
end

-- What is on show inside each shop. `back` is the middle of the back wall at
-- floor height, with -Z facing the customer.
local FITTINGS: { [string]: (parent: Instance, back: CFrame) -> () } = {
	PickaxeShop = function(parent, back)
		-- Two rows. The best ones hang on top; the lower row leaves room for the
		-- shopkeeper in the middle and the forge and anvil at the ends.
		local list = Pickaxes.sorted()
		local low = math.max(0, #list - 6)
		for i, pickaxe in list do
			local top = i > low
			local place = if top then i - low else i
			local x, y
			if top then
				x, y = 17.5 - (place - 1) * 7, 11.6 -- +X is the customer's left
			else
				x, y = ({ 12.6, 5.6, -5.6, -12.6 })[place] or 0, 5.7
			end
			local panel = back * CFrame.new(x, y, -0.5)
			deco(parent, "RackPanel", Vector3.new(5.4, 5.3, 0.3), panel, C.Plank, M.WoodPlanks)
			deco(parent, "RackTrim", Vector3.new(5.8, 0.4, 0.5), panel * CFrame.new(0, 2.8, 0), pickaxe.Color, M.Metal)
			for _, side in { -1, 1 } do
				deco(
					parent,
					"RackPeg",
					Vector3.new(0.18, 0.18, 0.9),
					panel * CFrame.new(side * 0.6, 0.9, -0.5),
					C.DarkTimber,
					M.SmoothPlastic
				)
			end
			local spot = marker(parent, "PickaxeDisplay", "DisplaySpot", panel * CFrame.new(0, 0, -0.9))
			spot:SetAttribute("Kind", "Pickaxe")
			spot:SetAttribute("Id", pickaxe.Id)
		end
		-- The smith's tools hang low between the racks and the forge.
		for _, side in { -1, 1 } do
			local rail = back * CFrame.new(side * 19.7, 9.4, -9) * CFrame.Angles(0, -side * math.pi / 2, 0)
			if Meshes.place(parent, "ToolRail", rail, C.Plank, M.Wood) then
				Meshes.place(parent, "ToolHeads", rail, Color3.fromRGB(96, 98, 104), M.Metal)
			end
		end
		-- An anvil and a glowing forge behind the counter.
		local anvil = back * CFrame.new(-16.5, 0.8, -6)
		if not Kit.item(parent, "Anvil", anvil) then
			pillar(parent, "AnvilStump", 2.4, 2.2, anvil * CFrame.new(0, 1.2, 0), C.Timber, M.Wood)
			deco(parent, "Anvil", Vector3.new(3.2, 0.9, 1.3), anvil * CFrame.new(0, 3.2, 0), C.Iron, M.Metal)
			deco(parent, "AnvilNeck", Vector3.new(1.4, 0.6, 1), anvil * CFrame.new(0, 2.6, 0), C.Iron, M.Metal)
		end
		local forge = back * CFrame.new(16.8, 0.8, -3.6)
		local modeled = Kit.item(parent, "Forge", forge)
		if not modeled then
			deco(parent, "Forge", Vector3.new(4, 3, 4), forge * CFrame.new(0, 1.5, 0), C.DarkStone, M.Cobblestone)
		end
		-- The model has painted coals, so there it's only the glow above them.
		local coals = deco(
			parent,
			"Coals",
			if modeled then Vector3.new(2, 0.2, 1) else Vector3.new(2.8, 0.4, 2.8),
			forge * CFrame.new(0, if modeled then 3.4 else 3.1, if modeled then -0.6 else 0),
			Color3.fromRGB(255, 120, 40),
			M.Neon
		)
		coals.Transparency = if modeled then 1 else 0
		WorldParts.light(coals, Color3.fromRGB(255, 140, 60), 12, 1.2)
	end,
	BackpackShop = function(parent, back)
		-- Every backpack level, on two shelves: small ones below, big ones on top.
		local levels = #Config.Upgrades.Backpack.Levels
		local below = levels // 2
		deco(parent, "Shelf", Vector3.new(38, 0.5, 3.4), back * CFrame.new(0, 4.4, -2), C.Plank, M.WoodPlanks)
		deco(parent, "ShelfFront", Vector3.new(38, 3.4, 0.4), back * CFrame.new(0, 2.6, -3.4), C.Timber, M.WoodPlanks)
		deco(parent, "Shelf", Vector3.new(38, 0.5, 3), back * CFrame.new(0, 9.2, -1.6), C.Plank, M.WoodPlanks)
		for x = -18, 18, 9 do
			-- Posts at the wall, from the lower shelf up to the higher one.
			deco(parent, "ShelfPost", Vector3.new(0.5, 4.3, 0.5), back * CFrame.new(x, 6.8, -0.4), C.Timber, M.Wood)
		end
		for level = 1, levels do
			local top = level > below
			local count = if top then levels - below else below
			local place = if top then level - below else level
			local x = (0.5 - (place - 0.5) / count) * 36 -- +X is the customer's left
			local stand = back * CFrame.new(x, if top then 9.45 else 4.65, if top then -1.6 else -2)
			pillar(parent, "StandBase", 0.4, 2.2, stand * CFrame.new(0, 0.2, 0), C.DarkTimber, M.Wood)
			local spot = marker(parent, "BackpackDisplay", "DisplaySpot", stand * CFrame.new(0, 1.9, 0))
			spot:SetAttribute("Kind", "Backpack")
			spot:SetAttribute("Level", level)
		end
		-- Rolls of cloth stacked at the side.
		local rolls = back * CFrame.new(-15.4, 0.15, -6)
		if Meshes.place(parent, "ClothBolts", rolls, Color3.fromRGB(168, 84, 78), M.Plaster, Vector3.one * 1.5) then
			local more = back * CFrame.new(15.6, 0.15, -6)
			Meshes.place(parent, "ClothBolts", more, Color3.fromRGB(84, 118, 158), M.Plaster, Vector3.one * 1.5)
			return
		end
		for i, color in { Color3.fromRGB(196, 90, 90), Color3.fromRGB(90, 140, 200), Color3.fromRGB(220, 180, 90) } do
			deco(
				parent,
				"ClothRoll",
				Vector3.new(5, 1.3, 1.3),
				back * CFrame.new(-16, 1.4 + (i // 3) * 1.2, -5.4 - (i % 2) * 1.35) * CFrame.new((i // 3) * 0.6, 0, 0),
				color,
				M.Plaster,
				Enum.PartType.Cylinder
			)
		end
	end,
	UpgradeShop = function(parent, back)
		local glow = Config.Upgrades.Beacons.Color
		-- Small working models of the ore beacons.
		deco(parent, "Bench", Vector3.new(23, 0.5, 3.6), back * CFrame.new(0, 3.9, -2.2), C.Plank, M.WoodPlanks)
		deco(parent, "BenchFront", Vector3.new(23, 3, 0.4), back * CFrame.new(0, 2.3, -3.7), C.Timber, M.WoodPlanks)
		for i = 1, 4 do
			local stand = back * CFrame.new(8.4 - (i - 1) * 5.6, 4.15, -2.2)
			pillar(parent, "MiniPad", 0.4, 3, stand * CFrame.new(0, 0.2, 0), C.DarkStone, M.Slate)
			pillar(parent, "MiniPadRing", 0.2, 2.4, stand * CFrame.new(0, 0.42, 0), GOLD, M.Metal)
			local height = 2 + i * 0.5
			pillar(parent, "MiniTower", height, 0.6, stand * CFrame.new(0, 0.4 + height / 2, 0), C.Iron, M.Metal)
			local crystal = shard(parent, stand * CFrame.new(0, height + 0.35, 0), glow, 0.75, "MiniCrystal")
			if i % 2 == 0 then
				WorldParts.light(crystal, glow, 9, 0.6)
			end
		end
		-- Cogs on the wall.
		for i, cog in { { -9.5, 9, 2.4 }, { -7.6, 7.9, 1.6 }, { 9, 8.8, 2.2 } } do
			local middle = back * CFrame.new(cog[1], cog[2], -0.6)
			local shade = if i == 2 then Color3.fromRGB(176, 138, 72) else Color3.fromRGB(92, 90, 92)
			local spin = middle * CFrame.new(0, 0, 0.35) * CFrame.Angles(0, 0, i * 0.4)
			local wide = cog[3] / 2 + 0.3
			if Meshes.place(parent, "Cog", spin, shade, M.Metal, Vector3.new(wide, wide, 1.4)) then
				continue
			end
			pillar(
				parent,
				"Cog",
				0.4,
				cog[3],
				middle * CFrame.Angles(math.rad(90), 0, 0),
				if i == 2 then GOLD else C.Iron,
				M.Metal
			)
			for t = 0, 2 do
				deco(
					parent,
					"CogTooth",
					Vector3.new(cog[3] + 0.6, 0.45, 0.38),
					middle * CFrame.Angles(0, 0, math.rad(t * 60)),
					if i == 2 then GOLD else C.Iron,
					M.Metal
				)
			end
		end
	end,
	PassShop = function(parent, back)
		-- Velvet curtains around a big "opening soon" board.
		for _, side in { -1, 1 } do
			-- Drawn to each side. The left one is the same curtain turned around.
			local rail = back * CFrame.new(side * 11.6, 10.4, if side < 0 then 0 else -0.9)
			local hung = Meshes.place(
				parent,
				"Curtain",
				if side < 0 then rail else rail * CFrame.Angles(0, math.pi, 0),
				Color3.fromRGB(128, 34, 46),
				M.Plaster,
				Vector3.new(0.9, 1.05, 1)
			)
			for i = 0, if hung then -1 else 3 do
				deco(
					parent,
					"Curtain",
					Vector3.new(1.3, 9.4, 0.7 + (i % 2) * 0.4),
					back * CFrame.new(side * (11.4 - i * 1.25), 5.3, -0.9),
					Color3.fromRGB(150, 36, 52):Lerp(Color3.new(), (i % 2) * 0.18),
					M.Plaster
				)
			end
			pillar(parent, "Pedestal", 3.6, 2.2, back * CFrame.new(side * 5.4, 2.6, -4), WHITE, M.Marble)
			local tint = if side < 0 then Color3.fromRGB(110, 190, 240) else Color3.fromRGB(240, 186, 74)
			local gem = shard(parent, back * CFrame.new(side * 5.4, 4.4, -4), tint, 1, "PedestalGem")
			WorldParts.light(gem, gem.Color, 9, 0.6)
		end
		Kit.sign(parent, back * CFrame.new(0, 7.6, -0.9), 11, 3.2, "OPENING SOON", Color3.fromRGB(96, 40, 60), 90)
	end,
}

-- A small shop sign hanging from an iron arm on a wall. `cframe` is where the
-- arm meets the wall, with -Z pointing away from it.
local function hangingSign(parent: Instance, cframe: CFrame, text: string, color: Color3)
	if not Meshes.place(parent, "SignBracket", cframe, C.Iron, M.Metal) then
		deco(parent, "SignArm", Vector3.new(0.3, 0.3, 5), cframe * CFrame.new(0, 0, -2.5), C.Iron, M.Metal)
		beam(
			parent,
			"SignBrace",
			(cframe * CFrame.new(0, -1.6, 0)).Position,
			(cframe * CFrame.new(0, 0, -2)).Position,
			0.22,
			C.Iron,
			M.Metal
		)
	end
	local board = cframe * CFrame.new(0, -1.9, -3)
	for _, z in { -1.4, 1.4 } do
		deco(parent, "SignChain", Vector3.new(0.1, 0.8, 0.1), board * CFrame.new(0, 1.4, z), C.Iron, M.Metal)
	end
	for _, side in { -1, 1 } do
		local face = board * CFrame.new(side * 0.26, 0, 0) * CFrame.Angles(0, -side * math.pi / 2, 0)
		Kit.sign(parent, face, 4, 1.6, text, color, 90)
	end
end

-- Small goods laid out along each shop's counter. `top` is the middle of the
-- counter top, with -Z facing the customer.
local COUNTER_GOODS: { [string]: (parent: Instance, top: CFrame) -> () } = {
	PickaxeShop = function(parent, top)
		-- Stacked ingots and a dish of crystals.
		local iron = top * CFrame.new(-9.4, 0, 0) * CFrame.Angles(0, 0.2, 0)
		if Meshes.place(parent, "Ingots", iron, Color3.fromRGB(150, 156, 166), M.Metal) then
			local gold = top * CFrame.new(-12.2, 0, 0) * CFrame.Angles(0, -0.25, 0)
			Meshes.place(parent, "Ingots", gold, Color3.fromRGB(206, 160, 70), M.Metal, Vector3.one * 0.8)
			local gems = top * CFrame.new(9, 0, 0)
			Meshes.place(parent, "GemHeap", gems, Color3.fromRGB(104, 168, 200), M.Glass)
			pillar(parent, "Dish", 0.3, 2.4, gems * CFrame.new(0, 0.12, 0), C.DarkTimber, M.Wood)
			return
		end
		for i, spot in { { -9.6, 0 }, { -8.4, 0 }, { -9, 0.45 } } do
			deco(
				parent,
				"Ingot",
				Vector3.new(1, 0.45, 2),
				top * CFrame.new(spot[1], 0.22 + spot[2], 0),
				if i == 3 then GOLD else Color3.fromRGB(176, 186, 200),
				M.Metal
			)
		end
		pillar(parent, "Dish", 0.3, 2.2, top * CFrame.new(9, 0.15, 0), C.DarkTimber, M.Wood)
		for i, color in { Color3.fromRGB(110, 200, 255), Color3.fromRGB(255, 140, 60), Color3.fromRGB(230, 100, 210) } do
			deco(
				parent,
				"Crystal",
				Vector3.new(0.5, 1.5, 0.5),
				top * CFrame.new(8.4 + i * 0.32, 0.8, (i % 2) * 0.6 - 0.3) * CFrame.Angles(i * 0.3 - 0.6, i, 0.3),
				color,
				M.Neon
			)
		end
	end,
	BackpackShop = function(parent, top)
		-- Folded cloth and spools of thread.
		local folded = false
		for i, color in { Color3.fromRGB(168, 84, 78), Color3.fromRGB(204, 180, 120), Color3.fromRGB(84, 118, 158) } do
			local pile = top * CFrame.new(-6.6 - i * 2.5, 0, 0) * CFrame.Angles(0, i * 0.3 - 0.6, 0)
			local by = Vector3.new(0.9, 0.75 + (i % 2) * 0.35, 0.9)
			folded = Meshes.place(parent, "FoldedCloth", pile, color, M.Plaster, by) ~= nil
		end
		for i, color in { Color3.fromRGB(196, 90, 90), Color3.fromRGB(230, 200, 110), Color3.fromRGB(90, 140, 200) } do
			if not folded then
				deco(
					parent,
					"FoldedCloth",
					Vector3.new(2.4, 0.42, 1.7),
					top * CFrame.new(-9, i * 0.42 - 0.2, 0) * CFrame.Angles(0, i * 0.12 - 0.2, 0),
					color,
					M.Plaster
				)
			end
			local spool = top * CFrame.new(7.6 + i * 0.9, 0.5, (i % 2) * 0.6 - 0.3)
			pillar(parent, "Spool", 1, 0.7, spool, C.Plank, M.Wood)
			pillar(parent, "Thread", 0.7, 0.82, spool, color, M.Plaster)
		end
	end,
	UpgradeShop = function(parent, top)
		-- Glass jars that glow, and a rolled-up plan.
		for i = 0, 2 do
			local jar = top * CFrame.new(-9.8 + i * 1.3, 0.75, (i % 2) * 0.5 - 0.2)
			local glow = if i == 1 then Color3.fromRGB(120, 240, 160) else Config.Upgrades.Beacons.Color
			local inside = jar * CFrame.new(0, -0.7, 0)
			if Meshes.place(parent, "Shard", inside, glow, M.Glass, Vector3.one * 0.5) then
				pillar(parent, "Jar", 1.5, 1.05, jar, WHITE, M.Glass).Transparency = 0.7
			else
				pillar(parent, "Jar", 1.5, 0.95, jar, glow, M.Neon)
			end
			pillar(parent, "JarLid", 0.3, 1.05, jar * CFrame.new(0, 0.85, 0), C.Iron, M.Metal)
		end
		deco(
			parent,
			"Blueprint",
			Vector3.new(3.4, 0.08, 2),
			top * CFrame.new(8.8, 0.05, 0) * CFrame.Angles(0, 0.15, 0),
			Color3.fromRGB(60, 104, 170),
			M.SmoothPlastic
		)
		deco(
			parent,
			"BlueprintRoll",
			Vector3.new(2.1, 0.45, 0.45),
			top * CFrame.new(10.4, 0.24, -0.2) * CFrame.Angles(0, 0.15 + math.pi / 2, 0),
			WHITE,
			M.SmoothPlastic,
			Enum.PartType.Cylinder
		)
	end,
	PassShop = function(parent, top)
		-- A fan of golden tickets and a trophy.
		for i = -2, 2 do
			deco(
				parent,
				"Ticket",
				Vector3.new(0.9, 0.06, 1.9),
				top
					* CFrame.new(-9 + i * 0.5, 0.05 + (i + 2) * 0.05, math.abs(i) * 0.12)
					* CFrame.Angles(0, -i * 0.22, 0),
				if i % 2 == 0 then GOLD else Color3.fromRGB(255, 226, 140),
				M.SmoothPlastic
			)
		end
		local cup = top * CFrame.new(9, 0, 0)
		if Meshes.place(parent, "Trophy", cup, Color3.fromRGB(214, 168, 72), M.Metal, Vector3.one * 0.9) then
			return
		end
		pillar(parent, "TrophyBase", 0.4, 1.3, cup * CFrame.new(0, 0.2, 0), C.DarkTimber, M.Wood)
		pillar(parent, "TrophyStem", 0.8, 0.4, cup * CFrame.new(0, 0.8, 0), GOLD, M.Metal)
		pillar(parent, "TrophyBowl", 1, 1.3, cup * CFrame.new(0, 1.6, 0), GOLD, M.Metal)
	end,
}

-- What stands on the side shelves, by shop: which piece, its color, and its material.
type Ware = { Piece: string, Color: Color3, Material: Enum.Material }
local CLAY, OCHRE = Color3.fromRGB(160, 96, 66), Color3.fromRGB(186, 146, 88)
local LEATHER, INK = Color3.fromRGB(112, 62, 46), Color3.fromRGB(58, 76, 92)
local WARES: { [string]: { Ware } } = {
	PickaxeShop = {
		{ Piece = "Ingots", Color = Color3.fromRGB(150, 156, 166), Material = M.Metal },
		{ Piece = "WallJars", Color = CLAY, Material = M.Slate },
		{ Piece = "GemHeap", Color = Color3.fromRGB(104, 168, 200), Material = M.Glass },
		{ Piece = "Ingots", Color = Color3.fromRGB(176, 108, 72), Material = M.Metal },
	},
	BackpackShop = {
		{ Piece = "FoldedCloth", Color = Color3.fromRGB(168, 84, 78), Material = M.Plaster },
		{ Piece = "ClothBolts", Color = Color3.fromRGB(120, 100, 140), Material = M.Plaster },
		{ Piece = "FoldedCloth", Color = Color3.fromRGB(204, 180, 120), Material = M.Plaster },
		{ Piece = "WallJars", Color = OCHRE, Material = M.Slate },
	},
	UpgradeShop = {
		{ Piece = "Books", Color = INK, Material = M.Plaster },
		{ Piece = "WallJars", Color = OCHRE, Material = M.Slate },
		{ Piece = "Ingots", Color = Color3.fromRGB(176, 108, 72), Material = M.Metal },
		{ Piece = "Books", Color = LEATHER, Material = M.Plaster },
	},
	PassShop = {
		{ Piece = "Books", Color = LEATHER, Material = M.Plaster },
		{ Piece = "Trophy", Color = Color3.fromRGB(214, 168, 72), Material = M.Metal },
		{ Piece = "WallJars", Color = INK, Material = M.Slate },
		{ Piece = "CoinHeap", Color = Color3.fromRGB(214, 168, 72), Material = M.Metal },
	},
}

-- Shelves on both side walls inside a shop, with goods on them. `floor` is the
-- middle of the shop floor; `reach` is how far out the walls are.
local function sideShelves(parent: Instance, floor: CFrame, reach: number, shop: Shops.Shop, random: Random)
	local color = shop.Color
	local wares = WARES[shop.Id]
	for sideIndex, side in { -1, 1 } do
		for row, y in { 5, 7.8 } do
			local shelf = floor * CFrame.new(side * (reach - 0.8), y, 1)
			deco(parent, "WallShelf", Vector3.new(1.6, 0.3, 8), shelf, C.Plank, M.WoodPlanks)
			for i = -1, 1 do
				local spot = shelf * CFrame.new(0, 0.15, i * 2.6)
				-- Every shelf starts at a different ware, so no two look alike.
				local ware = wares[(i + 1 + row * 2 + sideIndex) % #wares + 1]
				local turned = spot * CFrame.Angles(0, -side * math.pi / 2 + random:NextNumber(-0.15, 0.15), 0)
				local fit = if ware.Piece == "Trophy" then 0.7 else random:NextNumber(0.75, 0.88)
				local shade = ware.Color:Lerp(Color3.new(), random:NextNumber(0, 0.18))
				if Meshes.place(parent, ware.Piece, turned, shade, ware.Material, Vector3.one * fit) then
					continue
				end
				local plain = color:Lerp(WHITE, random:NextNumber(0, 0.6))
				if (i + y) % 2 < 1 then
					pillar(parent, "ShelfJar", 1.3, 1, spot * CFrame.new(0, 0.65, 0), plain, M.SmoothPlastic)
				else
					deco(
						parent,
						"ShelfBox",
						Vector3.new(1.1, random:NextNumber(0.9, 1.5), 1.6),
						spot * CFrame.new(0, 0.55, 0),
						if i == 0 then C.Timber else plain,
						M.WoodPlanks
					)
				end
			end
		end
	end
	-- A round rug behind the counter.
	pillar(parent, "Rug", 0.12, 10, floor * CFrame.new(0, 0.2, 1.5), color, M.Plaster)
	pillar(parent, "Rug", 0.14, 7.6, floor * CFrame.new(0, 0.22, 1.5), color:Lerp(WHITE, 0.55), M.Plaster)
end

-- Turns the bare inside of a shop into a room: boards up to shoulder height with a
-- rail on top, posts up the back wall and beams under the ceiling.
local function paneling(parent: Instance, base: CFrame, width: number, depth: number, open: number)
	local high = 4.6
	local shade = C.Timber:Lerp(C.Plank, 0.35)
	local walls: { { At: CFrame, Long: number } } = {
		{ At = base * CFrame.new(0, 0, depth / 2 - 0.8), Long = width - 1.6 },
		{ At = base * CFrame.new(width / 2 - 0.8, 0, 0) * CFrame.Angles(0, math.pi / 2, 0), Long = depth - 1.6 },
		{ At = base * CFrame.new(-width / 2 + 0.8, 0, 0) * CFrame.Angles(0, -math.pi / 2, 0), Long = depth - 1.6 },
	}
	for _, wall in walls do
		local at, long = wall.At, wall.Long
		local count = math.max(1, math.round(long / 8))
		for i = 1, count do
			local x = (i - (count + 1) / 2) * long / count
			local size = Vector3.new(long / count, high, 0.25)
			deco(parent, "Paneling", size, at * CFrame.new(x, high / 2, -0.1), shade, M.WoodPlanks).CastShadow = false
		end
		-- Dark behind the boards, so no plaster shines through the gaps.
		deco(parent, "PanelBack", Vector3.new(long, high, 0.1), at * CFrame.new(0, high / 2, 0), C.DarkTimber, M.Slate)
		local rail = Vector3.new(long, 0.35, 0.45)
		deco(parent, "PanelRail", rail, at * CFrame.new(0, high, -0.2), C.DarkTimber, M.Wood)
	end
	local bays = math.round(width / 9)
	for i = 0, bays do
		local x = (i / bays - 0.5) * (width - 2.4)
		local beamSize = Vector3.new(0.7, 0.8, depth - 1)
		deco(parent, "CeilingBeam", beamSize, base * CFrame.new(x, open - 0.4, 0), C.DarkTimber, M.Wood)
		local post = Vector3.new(0.6, open - high, 0.3)
		local spot = base * CFrame.new(x, (open + high) / 2, depth / 2 - 0.9)
		deco(parent, "WallPost", post, spot, C.Timber, M.Wood).CastShadow = false
	end
end

-- What each shop keeps outside, beside the way in. `at` is the ground at the
-- front corner of the shop, with -Z facing the square.
local OUTSIDE: { [string]: (parent: Instance, at: CFrame) -> () } = {
	PickaxeShop = function(parent, at)
		-- A grindstone and a pile of ore, with a smith at work.
		if not Kit.item(parent, "Grindstone", at * CFrame.new(1, 0, 2)) then
			pillar(
				parent,
				"Grindstone",
				0.9,
				3,
				at * CFrame.new(1, 2.4, 2) * CFrame.Angles(0, 0, math.rad(90)),
				C.Stone,
				M.Slate
			)
			for _, x in { 0.1, 1.9 } do
				deco(parent, "GrindstoneLeg", Vector3.new(0.4, 2.6, 1.8), at * CFrame.new(x, 1.3, 2), C.Timber, M.Wood)
			end
		end
		-- The smith's hammer comes down on the hot iron (see Smith in VillagerPoses).
		local anvil = at * CFrame.new(1, 0, -5)
		if Kit.item(parent, "Anvil", anvil) then
			Kit.stopper(parent, Vector3.new(2, 2.9, 2), anvil * CFrame.new(0, 1.45, 0))
		else
			pillar(parent, "AnvilStump", 1.6, 2.2, anvil * CFrame.new(0, 0.8, 0), C.Timber, M.Wood, true)
			deco(parent, "Anvil", Vector3.new(1.2, 0.6, 1.2), anvil * CFrame.new(0, 1.85, 0), C.Iron, M.Metal)
			deco(parent, "Anvil", Vector3.new(3, 0.8, 1.3), anvil * CFrame.new(0, 2.5, 0), C.Iron, M.Metal)
		end
		deco(
			parent,
			"HotIron",
			Vector3.new(1.4, 0.14, 0.26),
			anvil * CFrame.new(0.35, 2.97, 0) * CFrame.Angles(0, 0.12, 0),
			Color3.fromRGB(255, 130, 50),
			M.Neon
		)
		Kit.villagerSpot(parent, at * CFrame.new(1, 0, -2.4), "Smith", "Smith")
		for i, lump in { { 4.6, 0.8, 0.4, 2 }, { 6, 0.7, 1.8, 1.7 }, { 4.8, 0.7, 2.6, 1.8 }, { 5.2, 2, 1.5, 1.5 } } do
			Kit.rock(
				parent,
				at * CFrame.new(lump[1], if i == 4 then 1 else 0, lump[3]),
				lump[4],
				if i % 2 == 0 then Color3.fromRGB(104, 136, 168) else nil
			)
		end
	end,
	BackpackShop = function(parent, at)
		-- Baskets of wool and leather stretched on a frame.
		for i, color in { Color3.fromRGB(196, 90, 90), Color3.fromRGB(90, 140, 200), Color3.fromRGB(230, 200, 110) } do
			local basket = at * CFrame.new(1 + (i % 2) * 2.8, 0, -5 + i * 2.2)
			if Kit.item(parent, "WoolBasket", basket * CFrame.Angles(0, i * 2, 0)) then
				continue
			end
			Kit.basket(parent, basket)
			for j = 0, 2 do
				deco(
					parent,
					"Wool",
					Vector3.one * 1.1,
					basket * CFrame.new(math.cos(j * 2.1) * 0.5, 1.8, math.sin(j * 2.1) * 0.5),
					color,
					M.Plaster,
					BALL
				)
			end
		end
		local frame = at * CFrame.new(5.6, 0, 2.6)
		if Kit.item(parent, "HideFrame", frame) then
			return
		end
		for _, x in { -1.8, 1.8 } do
			deco(parent, "HideFrame", Vector3.new(0.35, 5, 0.35), frame * CFrame.new(x, 2.5, 0), C.Timber, M.Wood)
		end
		for _, y in { 0.8, 4.8 } do
			deco(parent, "HideFrame", Vector3.new(4, 0.35, 0.35), frame * CFrame.new(0, y, 0), C.Timber, M.Wood)
		end
		deco(
			parent,
			"Hide",
			Vector3.new(2.9, 3.3, 0.15),
			frame * CFrame.new(0, 2.8, 0),
			Color3.fromRGB(176, 124, 78),
			M.Leather
		)
	end,
	UpgradeShop = function(parent, at)
		-- A workbench with half-built machines.
		local bench = at * CFrame.new(3, 0, 1.4)
		if Kit.item(parent, "Workbench", bench) then
			Kit.stopper(parent, Vector3.new(6, 3.4, 2.8), bench * CFrame.new(0, 1.7, 0))
		else
			block(parent, "Workbench", Vector3.new(6, 0.5, 2.8), at * CFrame.new(3, 3, 1.4), C.Plank, M.WoodPlanks)
			for _, x in { 0.5, 5.5 } do
				deco(parent, "WorkbenchLeg", Vector3.new(0.6, 2.8, 2.4), at * CFrame.new(x, 1.4, 1.4), C.Timber, M.Wood)
			end
			for i = 0, 2 do
				pillar(
					parent,
					"Gear",
					0.35,
					1.6 - i * 0.3,
					at * CFrame.new(1.2 + i * 1.5, 3.45, 1.2),
					if i == 1 then GOLD else C.Iron,
					M.Metal
				)
			end
		end
		local coil = at * CFrame.new(5.2, 3.2, 1.6)
		pillar(parent, "Coil", 1.8, 0.8, coil * CFrame.new(0, 0.9, 0), C.Iron, M.Metal)
		deco(
			parent,
			"CoilCrystal",
			Vector3.one * 0.8,
			coil * CFrame.new(0, 2.3, 0) * CFrame.Angles(math.rad(45), 0, math.rad(35)),
			Config.Upgrades.Beacons.Color,
			M.Neon
		)
		Kit.barrel(parent, at * CFrame.new(2, 0, -3.4))
	end,
	PassShop = function(parent, at)
		-- Tall banners and golden rope posts.
		for i, x in { 1, 5 } do
			local pole = at * CFrame.new(x, 0, -2 + i * 1.5)
			pillar(parent, "BannerPole", 12, 0.5, pole * CFrame.new(0, 6, 0), C.DarkTimber, M.Wood)
			deco(parent, "BannerBall", Vector3.one * 1, pole * CFrame.new(0, 12.3, 0), GOLD, M.Metal, BALL)
			deco(
				parent,
				"Banner",
				Vector3.new(2.4, 6.6, 0.15),
				pole * CFrame.new(1.3, 8.2, 0),
				if i == 1 then Color3.fromRGB(158, 62, 62) else Color3.fromRGB(214, 146, 40),
				M.Plaster
			)
			deco(
				parent,
				"BannerGem",
				Vector3.new(1, 1, 0.2),
				pole * CFrame.new(1.3, 9, -0.05) * CFrame.Angles(0, 0, math.rad(45)),
				WHITE,
				M.Plaster
			)
		end
	end,
}

function VillageBuildings.shop(folder: Instance, at: CFrame, shop: Shops.Shop, random: Random)
	local model = Instance.new("Model")
	model.Name = shop.Id
	local W, D = shop.Width or 26, 18
	local FLOOR, OPEN = 0.8, shop.Open or 12 -- floor height, and height of the open front
	local base = at * CFrame.new(0, FLOOR, 0)
	local front = -D / 2

	-- Floor and the open ground floor.
	Kit.masonry(model, "Foundation", Vector3.new(W + 2, FLOOR, D + 2), at, C.Stone)
	block(model, "Floor", Vector3.new(W, 0.2, D), base * CFrame.new(0, 0.05, 0), C.Plank, M.WoodPlanks)
	block(
		model,
		"BackWall",
		Vector3.new(W, OPEN, 0.8),
		base * CFrame.new(0, OPEN / 2, D / 2 - 0.4),
		C.Plaster,
		M.Plaster
	)
	for _, side in { -1, 1 } do
		block(
			model,
			"SideWall",
			Vector3.new(0.8, OPEN, D),
			base * CFrame.new(side * (W / 2 - 0.4), OPEN / 2, 0),
			C.Plaster,
			M.Plaster
		)
		block(
			model,
			"FrontPost",
			Vector3.new(1.5, OPEN, 1.5),
			base * CFrame.new(side * (W / 2 - 0.5), OPEN / 2, front),
			C.Timber,
			M.Wood
		)
		beam(
			model,
			"FrontBrace",
			(base * CFrame.new(side * (W / 2 - 0.8), OPEN - 3.4, front)).Position,
			(base * CFrame.new(side * (W / 2 - 4), OPEN - 0.3, front)).Position,
			0.7,
			C.Timber,
			M.Wood
		)
	end
	for i, face in faces(base, W, D) do
		if i > 1 then
			timberFace(model, face.cframe, face.width, OPEN, true)
			Age.plaster(model, face.cframe, face.width, OPEN, C.Plaster, true)
			Age.damp(model, face.cframe * CFrame.new(0, 0.6, 0), face.width, random)
			if face.width > 24 then
				-- A long wall gets a rail and posts, like a real timber frame.
				local rail = Vector3.new(face.width, 0.6, 0.4)
				deco(model, "Timber", rail, face.cframe * CFrame.new(0, OPEN * 0.52, -0.08), C.Timber, M.Wood)
				local posts = math.round(face.width / 9) - 1
				for p = 1, posts do
					local x = (p / (posts + 1) - 0.5) * face.width
					local post = Vector3.new(0.7, OPEN - 1, 0.45)
					deco(model, "Timber", post, face.cframe * CFrame.new(x, OPEN / 2, -0.1), C.Timber, M.Wood)
				end
			end
			-- One wall in the back lost some plaster, and one on a side.
			if i ~= 3 then
				local x = (if i == 2 then 0.24 else -0.28) * face.width
				local spot = face.cframe * CFrame.new(x, random:NextNumber(2.7, 3.3), 0)
				Age.patch(model, spot, random:NextNumber(0.75, 0.95), C.Plaster, random)
			end
		end
		if i > 2 then
			Kit.window(model, face.cframe * CFrame.new(0, 5, -0.15), 3.4, 3.6, shop.Color, shop.Color)
		end
	end

	-- Upper floor: juts out a little, with the shop's sign across the front.
	local upper = base * CFrame.new(0, OPEN, 0)
	local UW, UD, UH = W + 1.6, D + 1.6, 6
	block(
		model,
		"UpperBeam",
		Vector3.new(UW + 0.6, 0.9, UD + 0.6),
		upper * CFrame.new(0, 0.45, 0),
		C.DarkTimber,
		M.Wood
	)
	block(model, "UpperWall", Vector3.new(UW, UH, UD), upper * CFrame.new(0, 0.9 + UH / 2, 0), C.Plaster, M.Plaster)
	for _, face in faces(upper * CFrame.new(0, 0.9, 0), UW, UD) do
		timberFace(model, face.cframe, face.width, UH, true)
		Age.plaster(model, face.cframe, face.width, UH, C.Plaster, false)
	end
	Kit.sign(model, upper * CFrame.new(0, 3.9, -UD / 2 - 0.7), W * 0.73, 4, shop.SignText, shop.Color)
	for _, side in { -1, 1 } do
		Kit.lantern(model, upper * CFrame.new(side * (UW / 2 - 1.4), 0, -UD / 2 - 0.8))
	end

	-- Roof with the shop's icon in the gable.
	local eaves = upper * CFrame.new(0, 0.9 + UH, 0)
	local RISE = if W > 30 then 13 else 10
	Kit.roof(model, UW, UD, RISE, eaves, shop.RoofColor)
	for _, z in { -UD / 2 + 0.4, UD / 2 - 0.4 } do
		Kit.gable(model, UW, RISE, 0.8, eaves * CFrame.new(0, 0, z), C.Plaster, M.Plaster)
	end
	local plaque = eaves * CFrame.new(0, 3.9, -UD / 2 - 0.3)
	pillar(
		model,
		"IconPlaque",
		0.5,
		7.6,
		plaque * CFrame.Angles(math.rad(90), 0, 0),
		Kit.faded(shop.Color, 0.45),
		M.WoodPlanks
	)
	pillar(
		model,
		"IconPlaqueRim",
		0.4,
		8.3,
		plaque * CFrame.new(0, 0, 0.1) * CFrame.Angles(math.rad(90), 0, 0),
		C.DarkTimber,
		M.Wood
	)
	ICONS[shop.Id](model, plaque * CFrame.new(0, 0, -0.6))
	Kit.chimney(model, eaves * CFrame.new(UW * 0.3, 1, UD * 0.22), 9.5)

	-- Counter, awning and lights.
	Kit.awning(model, base * CFrame.new(0, OPEN - 0.2, front - 0.7), W - 1, shop.Color)
	local counter = block(
		model,
		"Counter",
		Vector3.new(W - 3, 3, 2),
		base * CFrame.new(0, 1.5, front + 0.6),
		C.Timber,
		M.WoodPlanks
	)
	block(model, "CounterTop", Vector3.new(W - 2.6, 0.4, 3), base * CFrame.new(0, 3.2, front + 0.4), C.Plank, M.Wood)
	deco(
		model,
		"CounterCloth",
		Vector3.new(6, 2.4, 0.2),
		base * CFrame.new(0, 2.1, front - 0.45),
		Kit.faded(shop.Color, 0.25),
		M.Plaster
	)
	deco(model, "CounterClothTrim", Vector3.new(6, 0.35, 0.25), base * CFrame.new(0, 1, front - 0.45), GOLD, M.Plaster)
	-- Coins, scales and an open ledger on the counter.
	local till = base * CFrame.new(5.6, 3.4, front + 0.5)
	if Meshes.place(model, "CoinHeap", till, Color3.fromRGB(214, 168, 72), M.Metal) then
		local scales = till * CFrame.new(-2.2, 0, 0) * CFrame.Angles(0, 0.4, 0)
		Meshes.place(model, "Scales", scales, Color3.fromRGB(168, 130, 70), M.Metal, Vector3.one * 0.95)
		-- The shopkeeper reads it, so it faces in.
		local book = base * CFrame.new(-5.4, 3.4, front + 0.6) * CFrame.Angles(0, math.rad(12), 0)
		Meshes.place(model, "Ledger", book, Color3.fromRGB(226, 214, 184), M.Plaster)
	else
		deco(
			model,
			"CoinBox",
			Vector3.new(1.6, 0.9, 1.1),
			base * CFrame.new(5.6, 3.85, front + 0.5),
			C.DarkTimber,
			M.Wood
		)
		deco(model, "Coins", Vector3.new(1.3, 0.2, 0.8), base * CFrame.new(5.6, 4.35, front + 0.5), GOLD, M.Metal)
		deco(
			model,
			"Ledger",
			Vector3.new(1.8, 0.15, 1.3),
			base * CFrame.new(-5.6, 3.5, front + 0.4) * CFrame.Angles(0, math.rad(12), 0),
			WHITE,
			M.SmoothPlastic
		)
	end
	for _, x in { -0.27, 0.27 } do
		Kit.lantern(model, base * CFrame.new(x * W, OPEN, -2), true)
	end

	counter:SetAttribute("Station", shop.Id)
	CollectionService:AddTag(counter, "ShopStation")
	CollectionService:AddTag(counter, "Sandbags") -- piled along its front before a storm
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ShopPrompt"
	prompt.ActionText = "Shop"
	prompt.ObjectText = shop.DisplayName
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.MaxActivationDistance = Config.Village.PromptDistance
	prompt.RequiresLineOfSight = false
	prompt.Parent = counter

	-- The shopkeeper stands on a low step, to be seen over the counter.
	block(model, "KeeperStep", Vector3.new(5, 1.2, 3), base * CFrame.new(0, 0.6, front + 4), C.Plank, M.WoodPlanks)
	local keeper = marker(model, "Keeper", "KeeperSpot", base * CFrame.new(0, 1.2, front + 4))
	keeper:SetAttribute("Color", shop.Color)
	FITTINGS[shop.Id](model, base * CFrame.new(0, 0, D / 2 - 0.8))

	-- Stone corners, ivy, a weathervane and upstairs windows.
	Kit.cornerStones(model, base, W + 0.5, D + 0.5, 4.5)
	local walls = faces(base, W, D)
	local upstairs = faces(upper * CFrame.new(0, 0.9, 0), UW, UD)
	Kit.ivy(model, walls[2].cframe * CFrame.new(-W / 2 + 1, 0, -0.2), 9, 11, random)
	Kit.ivy(model, walls[3].cframe * CFrame.new(-D / 2 + 1, 0, -0.2), 5, 8, random)
	for i = 2, 4 do
		Kit.window(model, upstairs[i].cframe * CFrame.new(0, 3, -0.2), 3, 2.8, shop.Color)
	end
	Kit.window(model, eaves * CFrame.new(0, 3.4, UD / 2 + 0.2) * CFrame.Angles(0, math.pi, 0), 2.6, 2.8, shop.Color)
	Kit.weathervane(model, eaves * CFrame.new(0, RISE + 0.8, UD / 2 - 1), 0.6)
	for i = 3, 4 do
		-- Signs you can read while walking along the street beside the shop.
		hangingSign(model, walls[i].cframe * CFrame.new(0, 10.6, -0.3), shop.SignText, shop.Color)
	end
	COUNTER_GOODS[shop.Id](model, base * CFrame.new(0, 3.4, front + 0.4))
	sideShelves(model, base, W / 2 - 0.8, shop, random)
	paneling(model, base, W, D, OPEN)
	OUTSIDE[shop.Id](model, at * CFrame.new(W / 2 + 4, 0, front + 1))
	-- A welcome mat in front of the counter shows where to stand.
	deco(model, "Mat", Vector3.new(9, 0.2, 4), at * CFrame.new(0, 0.45, front - 3.4), Kit.faded(shop.Color), M.Plaster)
	deco(model, "MatTrim", Vector3.new(9.8, 0.16, 4.8), at * CFrame.new(0, 0.42, front - 3.4), GOLD, M.Plaster)

	-- Goods stacked outside.
	Kit.barrel(model, at * CFrame.new(-W / 2 - 1.6, 0, front - 1.6), shop.Color)
	Kit.crate(model, at * CFrame.new(W / 2 + 1.7, 0, front - 1) * CFrame.Angles(0, 0.3, 0), 2.8)
	Kit.crate(model, at * CFrame.new(W / 2 + 1.6, 2.8, front - 1) * CFrame.Angles(0, -0.2, 0), 1.9)

	model.Parent = folder
end

-- Homes ----------------------------------------------------------------------------------

export type CottageLook = {
	Wall: Color3,
	Roof: Color3,
	Trim: Color3, -- shutters and door
	Flowers: Color3,
	Stone: boolean?, -- stone walls instead of plaster and timber
	SideRidge: boolean?, -- roof slopes to the street instead of showing its gable
	Tall: boolean?, -- two floors
	Sign: string?, -- a sign over the front, for a home that is also a business
}

function VillageBuildings.cottage(folder: Instance, at: CFrame, look: CottageLook, random: Random)
	local model = Instance.new("Model")
	model.Name = "Cottage"
	local W, D, RISE = 20, 16, 9
	local H = if look.Tall then 17 else 10
	local base = at * CFrame.new(0, 0.8, 0)
	Kit.masonry(model, "Foundation", Vector3.new(W + 1.4, 0.8, D + 1.4), at, C.DarkStone)
	if look.Stone then
		Kit.masonry(model, "Walls", Vector3.new(W, H, D), base, look.Wall)
	else
		block(model, "Walls", Vector3.new(W, H, D), base * CFrame.new(0, H / 2, 0), look.Wall, M.Plaster)
	end
	local sides = faces(base, W, D)
	for _, face in sides do
		-- One frame per floor, so the slanted braces stay clear of the windows.
		timberFace(model, face.cframe, face.width, 10, false)
		if not look.Stone then
			Age.plaster(model, face.cframe, face.width, 10, look.Wall, true)
			Age.damp(model, face.cframe * CFrame.new(0, 0.6, 0), face.width, random)
			if look.Tall then
				Age.plaster(model, face.cframe * CFrame.new(0, 10, 0), face.width, H - 10, look.Wall, false)
			end
		end
		if look.Tall then
			timberFace(model, face.cframe * CFrame.new(0, 10, 0), face.width, H - 10, false)
		end
		if not look.Stone then
			-- Short braces in the top corners.
			for _, side in { -1, 1 } do
				beam(
					model,
					"Timber",
					(face.cframe * CFrame.new(side * (face.width / 2 - 0.5), H - 2.6, -0.1)).Position,
					(face.cframe * CFrame.new(side * (face.width / 2 - 2.4), H - 0.4, -0.1)).Position,
					0.45,
					C.Timber,
					M.Wood
				)
			end
		end
	end

	if not look.Stone then
		-- Bare bricks low on the back wall.
		local low = sides[2].cframe * CFrame.new(random:NextNumber(5.4, 6.4), 2.8, 0)
		Age.patch(model, low, 0.7, look.Wall, random)
	end

	local front = sides[1].cframe
	Kit.door(model, front * CFrame.new(-4.5, -0.8, -0.2), look.Trim)
	Kit.window(model, front * CFrame.new(4.4, 5.2, -0.2), 4, 3.8, look.Trim, look.Flowers)
	Kit.window(model, sides[2].cframe * CFrame.new(0, 5.2, -0.2), 3.6, 3.6, look.Trim)
	for i = 3, 4 do
		Kit.window(model, sides[i].cframe * CFrame.new(0, 5.2, -0.2), 3.4, 3.4, look.Trim, look.Flowers)
	end
	if look.Tall then
		-- Upstairs: a beam between the floors, then more windows.
		for i, face in sides do
			deco(
				model,
				"FloorBeam",
				Vector3.new(face.width + 1, 0.9, 0.7),
				face.cframe * CFrame.new(0, 9.3, -0.2),
				C.DarkTimber,
				M.Wood
			)
			for _, x in if i <= 2 then { -4.8, 4.8 } else { 0 } do
				Kit.window(
					model,
					face.cframe * CFrame.new(x, 13, -0.2),
					3.2,
					3.4,
					look.Trim,
					if i == 1 then look.Flowers else nil
				)
			end
		end
	end

	-- A porch over the door: two posts, a little roof, a rail and a lantern.
	local porch = front * CFrame.new(-4.5, -0.8, -2.4)
	block(model, "PorchFloor", Vector3.new(8, 0.8, 4.4), porch * CFrame.new(0, 0.4, 0), C.Plank, M.WoodPlanks)
	block(model, "PorchStep", Vector3.new(5, 0.5, 1.4), porch * CFrame.new(0, 0.25, -2.8), C.Stone, M.Cobblestone)
	for _, side in { -1, 1 } do
		block(model, "PorchPost", Vector3.new(0.6, 8, 0.6), porch * CFrame.new(side * 3.6, 4.4, -1.8), C.Timber, M.Wood)
		deco(model, "PorchRail", Vector3.new(0.3, 0.3, 3.8), porch * CFrame.new(side * 3.6, 3.4, 0), C.Timber, M.Wood)
		for z = -1, 1 do
			deco(
				model,
				"PorchBar",
				Vector3.new(0.25, 2.4, 0.25),
				porch * CFrame.new(side * 3.6, 2.1, z * 1.1),
				C.Timber,
				M.Wood
			)
		end
	end
	Kit.roof(model, 8, 4.6, 2.4, porch * CFrame.new(0, 8.2, 0), look.Roof, 0.8)
	Kit.gable(model, 8, 2.4, 0.4, porch * CFrame.new(0, 8.2, -2.1), look.Wall, M.WoodPlanks)
	Kit.lantern(model, porch * CFrame.new(1.8, 8, -1))
	if look.Sign then
		Kit.sign(model, front * CFrame.new(5, 8.7, -0.7), 8, 2, look.Sign, look.Trim, 140)
		-- Fresh bread cooling on a table by the path.
		local table_ = front * CFrame.new(6, -0.8, -8)
		block(model, "BreadTable", Vector3.new(7, 0.4, 3), table_ * CFrame.new(0, 2.8, 0), C.Plank, M.WoodPlanks)
		for _, x in { -3, 3 } do
			deco(model, "BreadTableLeg", Vector3.new(0.5, 2.7, 2.4), table_ * CFrame.new(x, 1.3, 0), C.Timber, M.Wood)
		end
		local crust = Color3.fromRGB(186, 126, 68)
		if Meshes.has("BreadHeap") then
			for x = -2.2, 2.2, 2.2 do
				Meshes.place(model, "BreadHeap", table_ * CFrame.new(x, 2.7, 0), crust, M.Sand)
			end
		end
		for i = -3, if Meshes.has("BreadHeap") then -4 else 3 do
			deco(
				model,
				"Bread",
				Vector3.new(0.75, 0.6, 1.7),
				table_ * CFrame.new(i * 0.95, 3.3, (i % 2) * 0.5 - 0.2) * CFrame.Angles(0, i * 0.2, 0),
				crust,
				M.Sand
			)
		end
		Kit.villagerSpot(model, table_ * CFrame.new(0, 0, 3), "Seller")
	end
	Kit.cornerStones(model, base, W + 0.4, D + 0.4, if look.Stone then H else 3.5)
	Kit.ivy(model, sides[4].cframe * CFrame.new(-D / 2 + 1, 0, -0.2), 5, H - 1, random)
	Kit.ivy(model, front * CFrame.new(W / 2 - 2.4, 0, -0.2), 1.6, H - 2, random)

	-- Front garden behind a picket fence, with a gate where the path comes in.
	local function corner(x: number, z: number): Vector3
		return (at * CFrame.new(x, 0, z)).Position
	end
	Kit.fence(model, corner(-15, -9), corner(-15, -24))
	Kit.fence(model, corner(-15, -24), corner(-8, -24))
	Kit.fence(model, corner(-1, -24), corner(15, -24))
	Kit.fence(model, corner(15, -24), corner(15, -9))
	for _, x in { -7.8, -1.2 } do
		block(model, "GatePost", Vector3.new(0.9, 4.6, 0.9), at * CFrame.new(x, 2.3, -24), C.DarkTimber, M.Wood)
		deco(model, "GateCap", Vector3.new(1.3, 0.35, 1.3), at * CFrame.new(x, 4.75, -24), C.Timber, M.Wood)
	end
	for i = 0, 2 do
		for _, x in { -8.6, -0.4 } do
			Kit.flowers(
				model,
				at * CFrame.new(x + (if x < -4 then -1.6 else 1.6), 0, -14 - i * 3.6),
				look.Flowers,
				random
			)
		end
	end
	Kit.bush(model, at * CFrame.new(11.5, 0, -20.5), 3.2, look.Flowers)
	Kit.bush(model, at * CFrame.new(-12.6, 0, -21), 2.8)
	-- A letter box by the gate.
	deco(model, "LetterPost", Vector3.new(0.4, 3, 0.4), at * CFrame.new(1, 1.5, -25), C.Timber, M.Wood)
	deco(
		model,
		"LetterBox",
		Vector3.new(0.9, 0.9, 1.5),
		at * CFrame.new(1, 3.4, -25),
		Kit.faded(look.Trim, 0.3),
		M.Metal
	)

	local top = base * CFrame.new(0, H, 0)
	local material = if look.Stone then M.Cobblestone else M.Plaster
	if look.SideRidge then
		local turned = top * CFrame.Angles(0, math.pi / 2, 0)
		Kit.roof(model, D, W, RISE, turned, look.Roof)
		for _, z in { -W / 2 + 0.4, W / 2 - 0.4 } do
			Kit.gable(model, D, RISE, 0.8, turned * CFrame.new(0, 0, z), look.Wall, material)
		end
		-- A dormer window poking out of the roof.
		local dormer = top * CFrame.new(0, 2, -D / 2 + 2.2)
		block(model, "Dormer", Vector3.new(5, 4, 5), dormer * CFrame.new(0, 1, 0.8), look.Wall, material)
		Kit.window(model, dormer * CFrame.new(0, 1.2, -1.8), 2.2, 2.2, look.Trim)
		Kit.roof(model, 5, 5, 2.6, dormer * CFrame.new(0, 3, 0.8), look.Roof, 0.7)
		Kit.gable(model, 5, 2.6, 0.6, dormer * CFrame.new(0, 3, -1.4), look.Wall, material)
	else
		Kit.roof(model, W, D, RISE, top, look.Roof)
		for _, z in { -D / 2 + 0.4, D / 2 - 0.4 } do
			Kit.gable(model, W, RISE, 0.8, top * CFrame.new(0, 0, z), look.Wall, material)
		end
		Kit.window(model, top * CFrame.new(0, 3, -D / 2 - 0.2), 2.6, 2.8, look.Trim)
	end
	-- A stone chimney stack that climbs the side wall and out of the roof.
	Kit.stoneStack(model, at * CFrame.new(W / 2 + 0.9, 0, D * 0.24), Vector3.new(2.4, H + 1, 4))
	Kit.chimney(model, top * CFrame.new(W / 2 + 0.9, 0, D * 0.24), RISE + 1)

	-- Hedges under the window, a woodpile and a barrel.
	for _, x in { 2.6, 7.4 } do
		Kit.bush(model, front * CFrame.new(x, -0.8, -2), 2.8)
	end
	local woodpile = sides[3].cframe * CFrame.new(-3, -0.8, -0.3)
	local stacked = Meshes.place(model, "Firewood", woodpile, C.Plank, M.Wood, Vector3.new(0.8, 1, 1))
	for i = 0, if stacked then -1 else 5 do
		deco(
			model,
			"Log",
			Vector3.new(4, 1.1, 1.1),
			sides[3].cframe
				* CFrame.new(-3 + (i // 3) * 0.55 + (i % 3) * 1.15, -0.2 + (i // 3) * 1, -1.6)
				* CFrame.Angles(0, math.pi / 2, 0),
			if i % 2 == 0 then C.Timber else C.Plank,
			M.Wood,
			Enum.PartType.Cylinder
		)
	end
	Kit.barrel(model, at * CFrame.new(-W / 2 - 1.8, 0, -D / 2 + 2), Color3.fromRGB(70, 140, 190))
	model.Parent = folder
end

-- The inn: the biggest house in the village, two floors with a balcony.
function VillageBuildings.inn(folder: Instance, at: CFrame, random: Random)
	local model = Instance.new("Model")
	model.Name = "Inn"
	local W, D, H = 27, 18, 9.5
	local trim = Color3.fromRGB(150, 56, 50)
	local flowers = Color3.fromRGB(255, 205, 90)
	local base = at * CFrame.new(0, 0.8, 0)
	Kit.masonry(model, "Foundation", Vector3.new(W + 1.4, 0.8, D + 1.4), at, C.DarkStone)
	Kit.masonry(model, "GroundFloor", Vector3.new(W, H, D), base, C.Stone)
	local upper = base * CFrame.new(0, H, 0)
	block(model, "FloorBeam", Vector3.new(W + 2.2, 0.9, D + 2.2), upper * CFrame.new(0, 0.45, 0), C.DarkTimber, M.Wood)
	block(
		model,
		"UpperFloor",
		Vector3.new(W + 1.4, H, D + 1.4),
		upper * CFrame.new(0, 0.9 + H / 2, 0),
		C.Plaster,
		M.Plaster
	)
	local low = faces(base, W, D)
	local high = faces(upper * CFrame.new(0, 0.9, 0), W + 1.4, D + 1.4)
	for _, face in low do
		timberFace(model, face.cframe, face.width, H, false)
	end
	for _, face in high do
		timberFace(model, face.cframe, face.width, H, true)
		Age.plaster(model, face.cframe, face.width, H, C.Plaster, false)
	end
	Age.patch(model, high[1].cframe * CFrame.new(-11.4, 2.4, 0), 0.5, C.Plaster, random)
	Age.patch(model, high[2].cframe * CFrame.new(4, 3.4, 0), 0.9, C.Plaster, random)
	Age.patch(model, high[4].cframe * CFrame.new(-5.6, 3, 0), 0.6, C.Plaster, random)
	Kit.door(model, low[1].cframe * CFrame.new(0, -0.8, -0.2), trim)
	for _, x in { -8.4, 8.4 } do
		Kit.window(model, low[1].cframe * CFrame.new(x, 5, -0.2), 4.2, 3.8, trim, flowers)
		Kit.window(model, high[1].cframe * CFrame.new(x, 4.8, -0.2), 3.6, 4, trim)
		Kit.lantern(model, low[1].cframe * CFrame.new(x * 0.42, 9, -0.9))
	end
	for i = 3, 4 do
		Kit.window(model, low[i].cframe * CFrame.new(0, 5, -0.2), 3.6, 3.6, trim, flowers)
		Kit.window(model, high[i].cframe * CFrame.new(0, 4.8, -0.2), 3.6, 3.8, trim)
	end
	-- Balcony over the door.
	local balcony = high[1].cframe * CFrame.new(0, 0, -2.2)
	block(model, "Balcony", Vector3.new(9, 0.5, 4.4), balcony, C.Plank, M.WoodPlanks)
	deco(model, "BalconyRail", Vector3.new(9, 0.4, 0.4), balcony * CFrame.new(0, 3, -2), C.Timber, M.Wood)
	for i = -4, 4 do
		deco(
			model,
			"BalconyPost",
			Vector3.new(0.3, 2.8, 0.3),
			balcony * CFrame.new(i * 1.08, 1.6, -2),
			C.Timber,
			M.Wood
		)
	end
	for _, side in { -1, 1 } do
		deco(model, "BalconySide", Vector3.new(0.4, 0.4, 4), balcony * CFrame.new(side * 4.3, 3, 0), C.Timber, M.Wood)
		beam(
			model,
			"BalconyBrace",
			(balcony * CFrame.new(side * 3.8, -3.2, 2)).Position,
			(balcony * CFrame.new(side * 3.8, -0.2, -1.6)).Position,
			0.5,
			C.Timber,
			M.Wood
		)
	end
	deco(model, "BalconyDoor", Vector3.new(4, 6.4, 0.3), high[1].cframe * CFrame.new(0, 3.7, -0.15), trim, M.WoodPlanks)
	-- Side-to-side roof with a front gable in the middle.
	local top = upper * CFrame.new(0, 0.9 + H, 0)
	local turned = top * CFrame.Angles(0, math.pi / 2, 0)
	local roofColor = Color3.fromRGB(128, 72, 54)
	Kit.roof(model, D + 1.4, W + 1.4, 9, turned, roofColor)
	for _, z in { -W / 2 - 0.3, W / 2 + 0.3 } do
		Kit.gable(model, D + 1.4, 9, 0.8, turned * CFrame.new(0, 0, z), C.Plaster, M.Plaster)
	end
	local gableAt = top * CFrame.new(0, 0, -D / 2 + 3)
	Kit.roof(model, 12, 9, 6.5, gableAt, roofColor, 1)
	Kit.gable(model, 12, 6.5, 0.8, gableAt * CFrame.new(0, 0, -4.1), C.Plaster, M.Plaster)
	Kit.sign(model, gableAt * CFrame.new(0, 1.8, -4.9), 7.4, 2.2, "The Fallen Star Inn", trim, 120)
	Kit.chimney(model, top * CFrame.new(-W * 0.34, 1, D * 0.2), 10.5)
	Kit.chimney(model, top * CFrame.new(W * 0.34, 1, D * 0.2), 10.5)
	Kit.cornerStones(model, base, W + 0.4, D + 0.4, H)
	Kit.ivy(model, low[4].cframe * CFrame.new(-D / 2 + 1, 0, -0.2), 8, H * 1.7, random)
	hangingSign(model, high[1].cframe * CFrame.new(W / 2 - 1.5, 1.4, 0), "INN", trim)
	for _, x in { -12.5, 12.5 } do
		Kit.planter(model, at * CFrame.new(x, 0, -21) * CFrame.Angles(0, math.pi / 2, 0), 9, flowers)
	end
	-- Barrels of cider down one side.
	for i = 0, 2 do
		Kit.barrel(model, at * CFrame.new(W / 2 + 2.4, 0, -3 + i * 3))
	end
	-- Someone enjoying the evening at a table, and the innkeeper at the door.
	Kit.villagerSpot(model, at * CFrame.new(3.4, 0.6, -D / 2 - 3) * CFrame.Angles(0, 0.3, 0), "Serve", "Innkeeper")
	Kit.villagerSpot(model, low[1].cframe * CFrame.new(-5.6, -0.75, -5.5) * CFrame.Angles(0, math.pi / 2, 0), "Sit")
	-- Tables and stools outside.
	for _, x in { -9, 9 } do
		local table_ = low[1].cframe * CFrame.new(x, -0.8, -5.5)
		pillar(model, "TableTop", 0.4, 4.4, table_ * CFrame.new(0, 3, 0), C.Plank, M.WoodPlanks, true)
		pillar(model, "TableLeg", 2.8, 0.8, table_ * CFrame.new(0, 1.4, 0), C.Timber, M.Wood)
		for i = 0, 2 do
			local a = i * math.pi * 2 / 3
			pillar(
				model,
				"Stool",
				1.7,
				1.5,
				table_ * CFrame.new(math.cos(a) * 3.4, 0.85, math.sin(a) * 3.4),
				C.Timber,
				M.Wood,
				true
			)
		end
		pillar(model, "Mug", 0.8, 0.6, table_ * CFrame.new(0.8, 3.6, 0.4), GOLD, M.Wood)
	end
	model.Parent = folder
end

-- A round stone windmill. The client spins the blades.
function VillageBuildings.windmill(folder: Instance, at: CFrame)
	local model = Instance.new("Model")
	model.Name = "Windmill"
	local levels = 6
	local modeled = Meshes.has("TowerStones")
	for i = 1, if modeled then 2 else 0 do
		local wide = (18 - i * 1.3) / 17
		local ring = at * CFrame.new(0, (i - 1) * 5, 0) * CFrame.Angles(0, i, 0)
		Meshes.place(model, "TowerStones", ring, C.Stone, M.Slate, Vector3.new(wide, 1.01, wide))
	end
	for i = 1, levels do
		pillar(
			model,
			"Tower",
			5.1,
			18 - i * 1.3,
			at * CFrame.new(0, (i - 0.5) * 5, 0) * CFrame.Angles(0, i * 0.4, 0),
			if i > 2 then C.Plaster elseif modeled then C.Mortar else C.Stone,
			if i > 2 then M.Plaster elseif modeled then M.Concrete else M.Cobblestone,
			true
		)
		if i > 1 then
			pillar(model, "TowerBand", 0.6, 18.6 - i * 1.3 + 0.9, at * CFrame.new(0, (i - 1) * 5, 0), C.Timber, M.Wood)
		end
	end
	local roofColor = Color3.fromRGB(150, 74, 52)
	local cap = at * CFrame.new(0, 30, 0)
	Meshes.place(model, "ConeTiles", cap, Kit.faded(roofColor, 0.4), M.Slate, Vector3.new(0.9, 0.9, 0.9))
	for i = 0, if modeled then -1 else 9 do
		pillar(
			model,
			"Cap",
			0.8,
			13 * (1 - (i / 10) ^ 1.25) + 0.6,
			at * CFrame.new(0, 30.3 + i * 0.75, 0),
			roofColor:Lerp(WHITE, (i % 2) * 0.05),
			M.RoofShingles
		)
	end
	deco(model, "CapBall", Vector3.one * 1.6, at * CFrame.new(0, 38, 0), GOLD, M.Metal, BALL)
	Kit.door(model, at * CFrame.new(0, 0, -8.5), Color3.fromRGB(70, 110, 150))
	for _, y in { 13.4, 21 } do
		Kit.window(model, at * CFrame.new(0, y, if y < 20 then -7.3 else -6.1), 2.6, 3, Color3.fromRGB(70, 110, 150))
	end

	-- Blades: four arms with cloth sails around a hub in front of the cap.
	local hub = at * CFrame.new(0, 27.6, -8.8)
	pillar(model, "Axle", 5, 1.2, hub * CFrame.new(0, 0, 2.2) * CFrame.Angles(math.rad(90), 0, 0), C.DarkTimber, M.Wood)
	local blades = Instance.new("Model")
	blades.Name = "Blades"
	local middle = pillar(blades, "Hub", 1.4, 2.4, hub * CFrame.Angles(math.rad(90), 0, 0), C.DarkTimber, M.Wood)
	for i = 0, 3 do
		local arm = hub * CFrame.Angles(0, 0, i * math.pi / 2)
		if Meshes.place(blades, "MillSail", arm * CFrame.new(0, 0, -0.3), C.Timber, M.Wood) then
			Meshes.place(blades, "MillCloth", arm * CFrame.new(0, 0, -0.3), Color3.fromRGB(226, 216, 194), M.Plaster)
			continue
		end
		deco(blades, "Arm", Vector3.new(0.6, 14, 0.5), arm * CFrame.new(0, 7.4, -0.3), C.Timber, M.Wood)
		deco(
			blades,
			"Sail",
			Vector3.new(3.4, 10.4, 0.15),
			arm * CFrame.new(1.8, 8.8, -0.2) * CFrame.Angles(0, math.rad(12), 0),
			WHITE,
			M.Plaster
		)
		for j = 0, 3 do
			deco(
				blades,
				"Slat",
				Vector3.new(3.8, 0.25, 0.3),
				arm * CFrame.new(1.8, 4 + j * 3.2, -0.35) * CFrame.Angles(0, math.rad(12), 0),
				C.Timber,
				M.Wood
			)
		end
	end
	-- Pivot on the hub itself, so the client can turn the blades with PivotTo (see NatureController).
	middle.PivotOffset = middle.CFrame:ToObjectSpace(hub)
	blades.PrimaryPart = middle
	-- One piece, so a far-away client never sees half a sail.
	blades.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	CollectionService:AddTag(blades, "WindmillBlades")
	blades.Parent = model

	-- Sacks of grain by the door.
	for i, spot in { { 6.4, -7.6, 2.4 }, { 8.4, -5.8, 2.1 }, { 6.6, -9.8, 1.9 } } do
		local sack = at * CFrame.new(spot[1], 0, spot[2]) * CFrame.Angles(0, i * 2, 0)
		local canvas = Color3.fromRGB(186, 164, 124)
		if Meshes.place(model, "Sack", sack, canvas, M.Plaster, Vector3.one * spot[3] / 2) then
			continue
		end
		deco(
			model,
			"Sack",
			Vector3.new(spot[3], spot[3] * 1.2, spot[3]),
			at * CFrame.new(spot[1], spot[3] * 0.55, spot[2]) * CFrame.Angles(0, i, math.rad(6)),
			Color3.fromRGB(205, 180, 135),
			M.Plaster
		)
	end
	model.Parent = folder
end

-- A tall stone bell tower with clock faces, so the village is easy to find.
function VillageBuildings.bellTower(folder: Instance, at: CFrame)
	local model = Instance.new("Model")
	model.Name = "BellTower"
	Kit.masonry(model, "Foundation", Vector3.new(17, 1.6, 17), at, C.DarkStone)
	Kit.masonry(model, "Tower", Vector3.new(13, 30, 13), at * CFrame.new(0, 1.6, 0), C.Stone)
	local modeled = Meshes.has("Quoins")
	if modeled then
		Kit.cornerStones(model, at * CFrame.new(0, 1.6, 0), 13.4, 13.4, 30)
	end
	for _, y in { 11, 21 } do
		block(model, "Ledge", Vector3.new(14, 0.9, 14), at * CFrame.new(0, y, 0), C.DarkStone, M.Slate)
	end
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			if not modeled then
				block(
					model,
					"CornerStone",
					Vector3.new(1.8, 30, 1.8),
					at * CFrame.new(x * 6.2, 16.6, z * 6.2),
					C.DarkStone,
					M.Slate
				)
			end
			-- Posts holding up the roof over the bell.
			block(
				model,
				"BellPost",
				Vector3.new(1.4, 9, 1.4),
				at * CFrame.new(x * 5.4, 36.7, z * 5.4),
				C.Timber,
				M.Wood
			)
		end
	end
	block(model, "BellFloor", Vector3.new(15, 1, 15), at * CFrame.new(0, 31.9, 0), C.DarkTimber, M.WoodPlanks)
	Kit.door(model, at * CFrame.new(0, 1, -6.6), Color3.fromRGB(80, 90, 110))
	for i, face in faces(at, 13, 13) do
		if i ~= 1 then
			Kit.window(model, face.cframe * CFrame.new(0, 7, -0.2), 2.4, 3.6, Color3.fromRGB(80, 90, 110))
		end
		Kit.window(model, face.cframe * CFrame.new(0, 16, -0.2), 2.4, 3.6, Color3.fromRGB(80, 90, 110))
		-- Clock face with hands at ten past ten.
		local clock = face.cframe * CFrame.new(0, 26.4, -0.3)
		if not Meshes.place(model, "ClockRim", clock * CFrame.new(0, 0, -0.1), C.Iron, M.Metal) then
			pillar(model, "ClockRim", 0.5, 7.4, clock * CFrame.Angles(math.rad(90), 0, 0), C.DarkTimber, M.Wood)
		end
		pillar(model, "ClockFace", 0.6, 6.4, clock * CFrame.Angles(math.rad(90), 0, 0), WHITE, M.SmoothPlastic)
		for h = 0, if modeled then -1 else 3 do
			deco(
				model,
				"ClockMark",
				Vector3.new(0.35, 0.8, 0.2),
				clock * CFrame.Angles(0, 0, h * math.pi / 2) * CFrame.new(0, 2.5, -0.35),
				C.Iron,
				M.Metal
			)
		end
		for _, hand in { { 55, 2 }, { -60, 2.5 } } do
			deco(
				model,
				"ClockHand",
				Vector3.new(0.35, hand[2], 0.2),
				clock * CFrame.Angles(0, 0, math.rad(hand[1])) * CFrame.new(0, hand[2] / 2, -0.4),
				C.Iron,
				M.Metal
			)
		end
	end
	-- The bell.
	local bell = at * CFrame.new(0, 37, 0)
	deco(model, "BellBeam", Vector3.new(11, 0.8, 0.8), bell * CFrame.new(0, 3.6, 0), C.Timber, M.Wood)
	local bronze = Color3.fromRGB(150, 112, 58)
	if not Meshes.place(model, "Bell", bell * CFrame.new(0, 3.2, 0), bronze, M.Metal) then
		pillar(model, "BellTop", 1.6, 2.4, bell * CFrame.new(0, 2.4, 0), GOLD, M.Metal)
		pillar(model, "BellBody", 2, 3.4, bell * CFrame.new(0, 0.8, 0), GOLD, M.Metal)
		pillar(model, "BellLip", 0.5, 4.2, bell * CFrame.new(0, -0.4, 0), GOLD, M.Metal)
		deco(model, "BellClapper", Vector3.one, bell * CFrame.new(0, -1, 0), C.Iron, M.Metal, BALL)
	end
	-- Stepped pointed roof.
	local roofColor = Color3.fromRGB(66, 92, 128)
	local steps = 13
	for i = 0, 3 do
		local side = at * CFrame.Angles(0, i * math.pi / 2, 0) * CFrame.new(0, 41, -8.7)
		local shade = Kit.faded(roofColor, 0.4)
		Meshes.place(model, "SpireTiles", side, shade, M.Slate, Vector3.new(0.97, 0.96, 0.97))
	end
	if modeled then
		block(model, "BellCeiling", Vector3.new(16.6, 0.5, 16.6), at * CFrame.new(0, 41, 0), C.DarkTimber, M.WoodPlanks)
	end
	for i = 0, if modeled then -1 else steps - 1 do
		local size = 17 * (1 - i / steps) + 0.6
		deco(
			model,
			"Spire",
			Vector3.new(size, 1.06, size),
			at * CFrame.new(0, 41.5 + i, 0),
			roofColor:Lerp(WHITE, (i % 2) * 0.05),
			M.RoofShingles
		)
	end
	-- Ridges down the four corners, which hide the steps.
	for i = 0, 3 do
		local corner = at * CFrame.Angles(0, math.rad(45 + i * 90), 0)
		beam(
			model,
			"SpireRidge",
			(corner * CFrame.new(0, 40.9, -12.6)).Position,
			(corner * CFrame.new(0, 54.4, -0.3)).Position,
			0.9,
			C.DarkTimber,
			M.Wood
		)
	end
	deco(model, "SpireBall", Vector3.one * 1.5, at * CFrame.new(0, 54.9, 0), GOLD, M.Metal, BALL)
	for _, side in { -1, 1 } do
		deco(model, "LanternArm", Vector3.new(0.3, 0.3, 1.4), at * CFrame.new(side * 3.6, 9.9, -7), C.Iron, M.Metal)
		Kit.lantern(model, at * CFrame.new(side * 3.6, 9.8, -7.2))
	end
	model.Parent = folder
end

-- A big two-sided leaderboard under a little roof. LeaderboardService writes
-- the names on it.
function VillageBuildings.leaderboard(folder: Instance, at: CFrame, board: Config.LeaderboardConfig)
	local model = Instance.new("Model")
	model.Name = "Leaderboard" .. board.Stat
	local W, H = 13, 12
	for _, side in { -1, 1 } do
		local x = side * (W / 2 + 0.8)
		Kit.masonry(model, "BoardFoot", Vector3.new(2.6, 1.6, 3), at * CFrame.new(x, 0, 0), C.DarkStone)
		block(model, "BoardPost", Vector3.new(1.1, H + 4, 1.1), at * CFrame.new(x, (H + 4) / 2, 0), C.Timber, M.Wood)
		Kit.lantern(model, at * CFrame.new(side * (W / 2 + 2), H + 2.4, 0))
	end
	local middle = at * CFrame.new(0, 2.2 + H / 2, 0)
	block(model, "BoardFrame", Vector3.new(W + 1, H + 1, 0.7), middle, C.DarkTimber, M.Wood)
	local panel = block(model, "Board", Vector3.new(W, H, 1), middle, Color3.fromRGB(44, 34, 32), M.Wood)
	panel:SetAttribute("Stat", board.Stat)
	CollectionService:AddTag(panel, "LeaderboardPanel")
	Kit.roof(
		model,
		5,
		W + 2,
		2.4,
		at * CFrame.new(0, H + 3.6, 0) * CFrame.Angles(0, math.pi / 2, 0),
		board.Color:Lerp(Color3.new(), 0.2),
		0.8
	)
	-- Notices pinned to the back, so it isn't a bare black wall from behind.
	local behind = middle * CFrame.new(0, 0, 0.5) * CFrame.Angles(0, math.pi, 0)
	deco(model, "NoticeBoard", Vector3.new(W - 0.6, H - 0.6, 0.15), behind, C.Plank, M.WoodPlanks)
	local notices, larger = behind * CFrame.new(0, 0, -0.2), Vector3.new(1.2, 1.35, 1)
	Meshes.place(model, "Papers", notices, Color3.fromRGB(222, 208, 172), M.Plaster, larger)
	local ink = Meshes.place(model, "PaperInk", notices, Color3.fromRGB(58, 48, 44), M.Plaster, larger)
	if ink then
		ink.CastShadow = false
	end
	-- A gold cup on top.
	local cup = at * CFrame.new(0, H + 7, 0)
	pillar(model, "CupBase", 0.5, 2, cup, C.DarkTimber, M.Wood)
	local trophy = cup * CFrame.new(0, 0.2, 0)
	if Meshes.place(model, "Trophy", trophy, Color3.fromRGB(214, 168, 72), M.Metal, Vector3.one * 1.3) then
		model.Parent = folder
		return
	end
	pillar(model, "CupStem", 1, 0.6, cup * CFrame.new(0, 0.7, 0), GOLD, M.Metal)
	pillar(model, "CupBowl", 1.5, 1.9, cup * CFrame.new(0, 1.9, 0), GOLD, M.Metal)
	pillar(model, "CupRim", 0.3, 2.3, cup * CFrame.new(0, 2.7, 0), GOLD, M.Metal)
	for _, side in { -1, 1 } do
		deco(model, "CupHandle", Vector3.new(0.8, 1, 0.3), cup * CFrame.new(side * 1.2, 2, 0), GOLD, M.Metal)
	end
	model.Parent = folder
end

-- The community board: a two-sided screen in a gold and timber frame, with a gold
-- star on its roof. World/CommunityScreen paints it.
function VillageBuildings.communityBoard(folder: Instance, at: CFrame)
	local model = Instance.new("Model")
	model.Name = "CommunityBoard"
	local W, H = CommunityScreen.WIDTH, CommunityScreen.HEIGHT
	local paint = Color3.fromRGB(96, 82, 200)
	local middle = at * CFrame.new(0, 2 + H / 2, 0)
	Kit.masonry(model, "BoardBase", Vector3.new(W + 0.4, 1.1, 1.8), at, C.DarkStone)
	for _, side in { -1, 1 } do
		local x = side * (W / 2 + 0.65)
		Kit.masonry(model, "BoardFoot", Vector3.new(1.7, 1.6, 2.2), at * CFrame.new(x, 0, 0), C.DarkStone)
		block(model, "BoardPost", Vector3.new(0.9, H + 2.6, 0.9), at * CFrame.new(x, H / 2 + 1.3, 0), C.Timber, M.Wood)
		for _, y in { 2.3, H + 1.6 } do
			deco(model, "PostBand", Vector3.new(1.05, 0.35, 1.05), at * CFrame.new(x, y, 0), GOLD, M.Metal)
		end
	end
	block(model, "BoardFrame", Vector3.new(W + 0.4, H + 0.4, 0.6), middle, C.DarkTimber, M.Wood)
	-- A thin gold edge around the screen, on both sides.
	for _, side in { -1, 1 } do
		local across, along = Vector3.new(W + 0.3, 0.15, 1), Vector3.new(0.15, H + 0.3, 1)
		deco(model, "BoardTrim", across, middle * CFrame.new(0, side * (H / 2 + 0.075), 0), GOLD, M.Metal)
		deco(model, "BoardTrim", along, middle * CFrame.new(side * (W / 2 + 0.075), 0, 0), GOLD, M.Metal)
	end
	local panel = block(model, "CommunityPanel", Vector3.new(W, H, 0.9), middle, paint, M.SmoothPlastic)
	CollectionService:AddTag(panel, "CommunityPanel")
	Kit.roof(model, 3.4, W + 2.4, 1.6, at * CFrame.new(0, H + 2.6, 0) * CFrame.Angles(0, math.pi / 2, 0), paint, 0.5)

	-- The star: five points around a ball.
	local star = at * CFrame.new(0, H + 6.4, 0)
	pillar(model, "StarStem", 1.9, 0.35, star * CFrame.new(0, -1.5, 0), C.Iron, M.Metal)
	for i = 0, 4 do
		local point = star * CFrame.Angles(0, 0, math.rad(i * 72))
		for _, side in { -1, 1 } do
			local wedge = Instance.new("WedgePart")
			wedge.Name = "StarPoint"
			wedge.Anchored = true
			wedge.CanCollide = false
			wedge.CanTouch = false
			wedge.CastShadow = false
			wedge.Size = Vector3.new(0.4, 1, 0.42)
			-- A wedge is tallest at its +Z end, so turn that end to the middle.
			wedge.CFrame = point * CFrame.new(side * 0.21, 0.98, 0) * CFrame.Angles(0, -side * math.pi / 2, 0)
			wedge.Color = GOLD
			wedge.Material = M.Metal
			wedge.Parent = model
		end
	end
	local ball = deco(model, "StarMiddle", Vector3.new(0.4, 1.2, 1.2), star, GOLD, M.Metal, Enum.PartType.Cylinder)
	ball.CFrame = star * CFrame.Angles(0, math.pi / 2, 0)
	model.Parent = folder
end

return VillageBuildings
