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
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Pickaxes = require(ReplicatedStorage.Shared.Pickaxes)
local Shops = require(ReplicatedStorage.Shared.Shops)
local Kit = require(script.Parent.VillageKit)
local WorldParts = require(script.Parent.WorldParts)

local VillageBuildings = {}

local C = Kit.Colors
local M = Enum.Material
local BALL = Enum.PartType.Ball
local block, deco, pillar, beam = Kit.block, Kit.deco, Kit.pillar, Kit.beam

local WHITE = Color3.fromRGB(250, 246, 236)
local GOLD = Color3.fromRGB(240, 190, 70)

-- An invisible marker part.
local function marker(parent: Instance, name: string, tag: string, cframe: CFrame): Part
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
		deco(parent, "IconBag", Vector3.new(4, 4.4, 0.9), at * CFrame.new(0, -0.4, 0), cloth, M.Fabric)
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

-- What is on show inside each shop. `back` is the middle of the back wall at
-- floor height, with -Z facing the customer.
local FITTINGS: { [string]: (parent: Instance, back: CFrame) -> () } = {
	PickaxeShop = function(parent, back)
		for i, pickaxe in Pickaxes.sorted() do
			local x = 8.4 - (i - 1) * 5.6 -- +X is the customer's left
			local panel = back * CFrame.new(x, 6.2, -0.5)
			deco(parent, "RackPanel", Vector3.new(4.6, 6.4, 0.3), panel, C.Plank, M.WoodPlanks)
			deco(parent, "RackTrim", Vector3.new(5, 0.4, 0.5), panel * CFrame.new(0, 3.3, 0), pickaxe.Color, M.Metal)
			for _, side in { -1, 1 } do
				deco(
					parent,
					"RackPeg",
					Vector3.new(0.3, 0.3, 1),
					panel * CFrame.new(side * 0.6, 1.1, -0.5),
					C.Iron,
					M.Metal
				)
			end
			local spot = marker(parent, "PickaxeDisplay", "DisplaySpot", panel * CFrame.new(0, 0, -0.9))
			spot:SetAttribute("Kind", "Pickaxe")
			spot:SetAttribute("Id", pickaxe.Id)
		end
		-- An anvil and a glowing forge behind the counter.
		local anvil = back * CFrame.new(-7, 0.8, -6)
		pillar(parent, "AnvilStump", 2.4, 2.2, anvil * CFrame.new(0, 1.2, 0), C.Timber, M.Wood)
		deco(parent, "Anvil", Vector3.new(3.2, 0.9, 1.3), anvil * CFrame.new(0, 3.2, 0), C.Iron, M.Metal)
		deco(parent, "AnvilNeck", Vector3.new(1.4, 0.6, 1), anvil * CFrame.new(0, 2.6, 0), C.Iron, M.Metal)
		local forge = back * CFrame.new(9.5, 0.8, -5)
		deco(parent, "Forge", Vector3.new(4, 3, 4), forge * CFrame.new(0, 1.5, 0), C.DarkStone, M.Cobblestone)
		local coals = deco(
			parent,
			"Coals",
			Vector3.new(2.8, 0.4, 2.8),
			forge * CFrame.new(0, 3.1, 0),
			Color3.fromRGB(255, 120, 40),
			M.Neon
		)
		WorldParts.light(coals, Color3.fromRGB(255, 140, 60), 12, 1.2)
	end,
	BackpackShop = function(parent, back)
		local maxLevel = #Config.Upgrades.Backpack.Levels
		deco(parent, "Shelf", Vector3.new(23, 0.5, 3.4), back * CFrame.new(0, 4.4, -2), C.Plank, M.WoodPlanks)
		deco(parent, "ShelfFront", Vector3.new(23, 3.4, 0.4), back * CFrame.new(0, 2.6, -3.4), C.Timber, M.WoodPlanks)
		for i, level in { 1, math.ceil(maxLevel * 0.4), math.ceil(maxLevel * 0.7), maxLevel } do
			local x = 8.4 - (i - 1) * 5.6 -- +X is the customer's left
			local stand = back * CFrame.new(x, 4.65, -2)
			pillar(parent, "StandBase", 0.4, 2.4, stand * CFrame.new(0, 0.2, 0), C.DarkTimber, M.Wood)
			local spot = marker(parent, "BackpackDisplay", "DisplaySpot", stand * CFrame.new(0, 2.4, 0))
			spot:SetAttribute("Kind", "Backpack")
			spot:SetAttribute("Level", level)
		end
		-- Rolls of cloth stacked at the side.
		for i, color in { Color3.fromRGB(196, 90, 90), Color3.fromRGB(90, 140, 200), Color3.fromRGB(220, 180, 90) } do
			deco(
				parent,
				"ClothRoll",
				Vector3.new(5, 1.3, 1.3),
				back * CFrame.new(-9, 1.4 + (i // 3) * 1.2, -5.4 - (i % 2) * 1.35) * CFrame.new((i // 3) * 0.6, 0, 0),
				color,
				M.Fabric,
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
			pillar(parent, "MiniPadRing", 0.2, 2.4, stand * CFrame.new(0, 0.42, 0), glow, M.Neon)
			local height = 2 + i * 0.5
			pillar(parent, "MiniTower", height, 0.6, stand * CFrame.new(0, 0.4 + height / 2, 0), C.Iron, M.Metal)
			local crystal = deco(
				parent,
				"MiniCrystal",
				Vector3.new(0.9, 0.9, 0.9),
				stand * CFrame.new(0, height + 1, 0) * CFrame.Angles(math.rad(45), 0, math.rad(35)),
				glow,
				M.Neon
			)
			if i % 2 == 0 then
				WorldParts.light(crystal, glow, 9, 1)
			end
		end
		-- Cogs on the wall.
		for i, cog in { { -9.5, 9, 2.4 }, { -7.6, 7.9, 1.6 }, { 9, 8.8, 2.2 } } do
			local middle = back * CFrame.new(cog[1], cog[2], -0.6)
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
			for i = 0, 3 do
				deco(
					parent,
					"Curtain",
					Vector3.new(1.3, 9.4, 0.7 + (i % 2) * 0.4),
					back * CFrame.new(side * (11.4 - i * 1.25), 5.3, -0.9),
					Color3.fromRGB(150, 36, 52):Lerp(Color3.new(), (i % 2) * 0.18),
					M.Fabric
				)
			end
			pillar(parent, "Pedestal", 3.6, 2.2, back * CFrame.new(side * 5.4, 2.6, -4), WHITE, M.Marble)
			local gem = deco(
				parent,
				"PedestalGem",
				Vector3.one * 1.3,
				back * CFrame.new(side * 5.4, 5.6, -4) * CFrame.Angles(math.rad(45), 0, math.rad(35)),
				if side < 0 then Color3.fromRGB(110, 200, 255) else Color3.fromRGB(255, 215, 90),
				M.Neon
			)
			WorldParts.light(gem, gem.Color, 9, 1)
		end
		Kit.sign(parent, back * CFrame.new(0, 7.6, -0.9), 11, 3.2, "OPENING SOON", Color3.fromRGB(96, 40, 60), 90)
	end,
}

function VillageBuildings.shop(folder: Instance, at: CFrame, shop: Shops.Shop)
	local model = Instance.new("Model")
	model.Name = shop.Id
	local W, D = 26, 18
	local FLOOR, OPEN = 0.8, 12 -- floor height, and height of the open front
	local base = at * CFrame.new(0, FLOOR, 0)
	local front = -D / 2

	-- Floor and the open ground floor.
	block(
		model,
		"Foundation",
		Vector3.new(W + 2, FLOOR, D + 2),
		at * CFrame.new(0, FLOOR / 2, 0),
		C.Stone,
		M.Cobblestone
	)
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
	end
	Kit.sign(model, upper * CFrame.new(0, 3.9, -UD / 2 - 0.7), 19, 4, shop.SignText, shop.Color)
	for _, side in { -1, 1 } do
		Kit.lantern(model, upper * CFrame.new(side * (UW / 2 - 1.4), 0, -UD / 2 - 0.8))
	end

	-- Roof with the shop's icon in the gable.
	local eaves = upper * CFrame.new(0, 0.9 + UH, 0)
	local RISE = 10
	Kit.roof(model, UW, UD, RISE, eaves, shop.RoofColor)
	for _, z in { -UD / 2 + 0.4, UD / 2 - 0.4 } do
		Kit.gable(model, UW, RISE, 0.8, eaves * CFrame.new(0, 0, z), C.Plaster, M.Plaster)
	end
	local plaque = eaves * CFrame.new(0, 3.9, -UD / 2 - 0.3)
	pillar(model, "IconPlaque", 0.5, 7.6, plaque * CFrame.Angles(math.rad(90), 0, 0), shop.Color, M.WoodPlanks)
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
	deco(model, "CounterCloth", Vector3.new(6, 2.4, 0.2), base * CFrame.new(0, 2.1, front - 0.45), shop.Color, M.Fabric)
	deco(model, "CounterClothTrim", Vector3.new(6, 0.35, 0.25), base * CFrame.new(0, 1, front - 0.45), GOLD, M.Fabric)
	-- A coin box and an open ledger on the counter.
	deco(model, "CoinBox", Vector3.new(1.6, 0.9, 1.1), base * CFrame.new(5.6, 3.85, front + 0.5), C.DarkTimber, M.Wood)
	deco(model, "Coins", Vector3.new(1.3, 0.2, 0.8), base * CFrame.new(5.6, 4.35, front + 0.5), GOLD, M.Metal)
	deco(
		model,
		"Ledger",
		Vector3.new(1.8, 0.15, 1.3),
		base * CFrame.new(-5.6, 3.5, front + 0.4) * CFrame.Angles(0, math.rad(12), 0),
		WHITE,
		M.SmoothPlastic
	)
	for _, x in { -7, 7 } do
		Kit.lantern(model, base * CFrame.new(x, OPEN, -2), true)
	end

	counter:SetAttribute("Station", shop.Id)
	CollectionService:AddTag(counter, "ShopStation")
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
}

function VillageBuildings.cottage(folder: Instance, at: CFrame, look: CottageLook)
	local model = Instance.new("Model")
	model.Name = "Cottage"
	local W, D, H, RISE = 20, 16, 10, 9
	local base = at * CFrame.new(0, 0.8, 0)
	block(
		model,
		"Foundation",
		Vector3.new(W + 1.4, 0.8, D + 1.4),
		at * CFrame.new(0, 0.4, 0),
		C.DarkStone,
		M.Cobblestone
	)
	block(
		model,
		"Walls",
		Vector3.new(W, H, D),
		base * CFrame.new(0, H / 2, 0),
		look.Wall,
		if look.Stone then M.Cobblestone else M.Plaster
	)
	local sides = faces(base, W, D)
	for _, face in sides do
		timberFace(model, face.cframe, face.width, H, not look.Stone)
	end

	local front = sides[1].cframe
	Kit.door(model, front * CFrame.new(-4.5, -0.8, -0.2), look.Trim)
	Kit.window(model, front * CFrame.new(4.4, 5.2, -0.2), 4, 3.8, look.Trim, look.Flowers)
	Kit.window(model, sides[2].cframe * CFrame.new(0, 5.2, -0.2), 3.6, 3.6, look.Trim)
	for i = 3, 4 do
		Kit.window(model, sides[i].cframe * CFrame.new(0, 5.2, -0.2), 3.4, 3.4, look.Trim, look.Flowers)
	end
	-- A small roof and lantern over the door.
	deco(
		model,
		"PorchRoof",
		Vector3.new(6.6, 0.4, 3.4),
		front * CFrame.new(-4.5, 8.6, -1.7) * CFrame.Angles(math.rad(-18), 0, 0),
		look.Roof,
		M.Slate
	)
	Kit.lantern(model, front * CFrame.new(-0.9, 8.3, -0.7))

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
	Kit.chimney(model, top * CFrame.new(W * 0.28, 1, D * 0.24), 9)

	-- Front garden: hedges, a woodpile and a barrel.
	for _, x in { 2.6, 7.4 } do
		deco(model, "Bush", Vector3.one * 3, front * CFrame.new(x, 0.2, -2), C.DarkLeaf, M.Grass, BALL)
	end
	for i = 0, 5 do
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
function VillageBuildings.inn(folder: Instance, at: CFrame)
	local model = Instance.new("Model")
	model.Name = "Inn"
	local W, D, H = 27, 18, 9.5
	local trim = Color3.fromRGB(150, 56, 50)
	local flowers = Color3.fromRGB(255, 205, 90)
	local base = at * CFrame.new(0, 0.8, 0)
	block(
		model,
		"Foundation",
		Vector3.new(W + 1.4, 0.8, D + 1.4),
		at * CFrame.new(0, 0.4, 0),
		C.DarkStone,
		M.Cobblestone
	)
	block(model, "GroundFloor", Vector3.new(W, H, D), base * CFrame.new(0, H / 2, 0), C.Stone, M.Cobblestone)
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
	end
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
	for i = 1, levels do
		pillar(
			model,
			"Tower",
			5.1,
			18 - i * 1.3,
			at * CFrame.new(0, (i - 0.5) * 5, 0) * CFrame.Angles(0, i * 0.4, 0),
			if i <= 2 then C.Stone else C.Plaster,
			if i <= 2 then M.Cobblestone else M.Plaster,
			true
		)
		if i > 1 then
			pillar(model, "TowerBand", 0.6, 18.6 - i * 1.3 + 0.9, at * CFrame.new(0, (i - 1) * 5, 0), C.Timber, M.Wood)
		end
	end
	local roofColor = Color3.fromRGB(150, 74, 52)
	for i = 0, 5 do
		pillar(
			model,
			"Cap",
			1.3,
			12.6 - i * 2.1,
			at * CFrame.new(0, 30.5 + i * 1.25, 0),
			roofColor:Lerp(WHITE, (i % 2) * 0.08),
			M.Slate
		)
	end
	deco(model, "CapBall", Vector3.one * 1.6, at * CFrame.new(0, 38.4, 0), GOLD, M.Metal, BALL)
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
		deco(blades, "Arm", Vector3.new(0.6, 14, 0.5), arm * CFrame.new(0, 7.4, -0.3), C.Timber, M.Wood)
		deco(
			blades,
			"Sail",
			Vector3.new(3.4, 10.4, 0.15),
			arm * CFrame.new(1.8, 8.8, -0.2) * CFrame.Angles(0, math.rad(12), 0),
			WHITE,
			M.Fabric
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
	-- Pivot on the hub itself, so the client can turn the blades with PivotTo.
	middle.PivotOffset = middle.CFrame:ToObjectSpace(hub)
	blades.PrimaryPart = middle
	blades:SetAttribute("Hub", hub)
	CollectionService:AddTag(blades, "WindmillBlades")
	blades.Parent = model

	-- Sacks of grain by the door.
	for i, spot in { { 6.4, -7.6, 2.4 }, { 8.4, -5.8, 2.1 }, { 6.6, -9.8, 1.9 } } do
		deco(
			model,
			"Sack",
			Vector3.new(spot[3], spot[3] * 1.2, spot[3]),
			at * CFrame.new(spot[1], spot[3] * 0.55, spot[2]) * CFrame.Angles(0, i, math.rad(6)),
			Color3.fromRGB(205, 180, 135),
			M.Fabric
		)
	end
	model.Parent = folder
end

-- A tall stone bell tower with clock faces, so the village is easy to find.
function VillageBuildings.bellTower(folder: Instance, at: CFrame)
	local model = Instance.new("Model")
	model.Name = "BellTower"
	block(model, "Foundation", Vector3.new(17, 1.6, 17), at * CFrame.new(0, 0.8, 0), C.DarkStone, M.Cobblestone)
	block(model, "Tower", Vector3.new(13, 30, 13), at * CFrame.new(0, 16.6, 0), C.Stone, M.Cobblestone)
	for _, y in { 11, 21 } do
		block(model, "Ledge", Vector3.new(14, 0.9, 14), at * CFrame.new(0, y, 0), C.DarkStone, M.Slate)
	end
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			block(
				model,
				"CornerStone",
				Vector3.new(1.8, 30, 1.8),
				at * CFrame.new(x * 6.2, 16.6, z * 6.2),
				C.DarkStone,
				M.Slate
			)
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
		pillar(model, "ClockRim", 0.5, 7.4, clock * CFrame.Angles(math.rad(90), 0, 0), C.DarkTimber, M.Wood)
		pillar(model, "ClockFace", 0.6, 6.4, clock * CFrame.Angles(math.rad(90), 0, 0), WHITE, M.SmoothPlastic)
		for h = 0, 3 do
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
	pillar(model, "BellTop", 1.6, 2.4, bell * CFrame.new(0, 2.4, 0), GOLD, M.Metal)
	pillar(model, "BellBody", 2, 3.4, bell * CFrame.new(0, 0.8, 0), GOLD, M.Metal)
	pillar(model, "BellLip", 0.5, 4.2, bell * CFrame.new(0, -0.4, 0), GOLD, M.Metal)
	deco(model, "BellClapper", Vector3.one, bell * CFrame.new(0, -1, 0), C.Iron, M.Metal, BALL)
	-- Stepped pointed roof.
	local roofColor = Color3.fromRGB(66, 92, 128)
	for i = 0, 7 do
		local size = 16.5 - i * 2.05
		deco(
			model,
			"Spire",
			Vector3.new(size, 1.7, size),
			at * CFrame.new(0, 41.9 + i * 1.65, 0),
			roofColor:Lerp(WHITE, (i % 2) * 0.08),
			M.Slate
		)
	end
	deco(model, "SpireBall", Vector3.one * 1.5, at * CFrame.new(0, 55.6, 0), GOLD, M.Metal, BALL)
	for _, side in { -1, 1 } do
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
		block(model, "BoardFoot", Vector3.new(2.6, 1.6, 3), at * CFrame.new(x, 0.8, 0), C.DarkStone, M.Cobblestone)
		block(model, "BoardPost", Vector3.new(1.1, H + 4, 1.1), at * CFrame.new(x, (H + 4) / 2, 0), C.Timber, M.Wood)
		Kit.lantern(model, at * CFrame.new(side * (W / 2 + 2), H + 2.4, 0))
	end
	local middle = at * CFrame.new(0, 2.2 + H / 2, 0)
	block(model, "BoardFrame", Vector3.new(W + 1, H + 1, 0.7), middle, C.DarkTimber, M.Wood)
	local panel = block(model, "Board", Vector3.new(W, H, 1), middle, Color3.fromRGB(44, 34, 32), M.WoodPlanks)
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
	-- A gold cup on top.
	local cup = at * CFrame.new(0, H + 7, 0)
	pillar(model, "CupBase", 0.5, 2, cup, C.DarkTimber, M.Wood)
	pillar(model, "CupStem", 1, 0.6, cup * CFrame.new(0, 0.7, 0), GOLD, M.Metal)
	pillar(model, "CupBowl", 1.5, 1.9, cup * CFrame.new(0, 1.9, 0), GOLD, M.Metal)
	pillar(model, "CupRim", 0.3, 2.3, cup * CFrame.new(0, 2.7, 0), GOLD, M.Metal)
	for _, side in { -1, 1 } do
		deco(model, "CupHandle", Vector3.new(0.8, 1, 0.3), cup * CFrame.new(side * 1.2, 2, 0), GOLD, M.Metal)
	end
	model.Parent = folder
end

return VillageBuildings
