--!strict
--[[
	MerchantCart: the covered wagon of the traveling merchant (see MerchantService).

	It is a shop on wheels: a counter along the front, a striped canvas roof,
	lanterns, a shelf of books and bottles, and spices, rugs and a chest beside it. The client puts the merchant on
	the KeeperSpot and opens the shop from the prompt (see MerchantController).
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local KeepsakeBuilder = require(script.Parent.KeepsakeBuilder)
local NatureKit = require(script.Parent.NatureKit)
local Kit = require(script.Parent.VillageKit)
local Meshes = require(script.Parent.VillageMeshes)
local WorldParts = require(script.Parent.WorldParts)

local MerchantCart = {}

local C = Kit.Colors
local M = Enum.Material
local block, deco, pillar = Kit.block, Kit.deco, Kit.pillar

local PURPLE = Color3.fromRGB(104, 66, 142)
local CREAM = Color3.fromRGB(230, 218, 194)
local GOLD = Color3.fromRGB(214, 168, 74)

local WIDTH, DEPTH = 10.4, 5 -- studs, the wagon bed
local BED = 2.3 -- height of its floor
local COUNTER = 4.7 -- height of the counter
local EAVES = 10.2 -- height of the roof's edge
local PALLET = 0.6 -- height of the boards the goods stand on

local function wheel(parent: Instance, at: CFrame)
	local hub = at * CFrame.Angles(0, math.rad(90), 0)
	if Meshes.place(parent, "Wheel", hub, C.Timber, M.Wood, Vector3.new(0.8, 1.15, 1.15)) then
		deco(parent, "WheelHub", Vector3.new(0.86, 0.8, 0.8), hub, GOLD, M.Metal, Enum.PartType.Cylinder)
		return
	end
	local flat = at * CFrame.Angles(0, math.rad(90), 0)
	local round = Enum.PartType.Cylinder
	deco(parent, "WheelRim", Vector3.new(0.4, 3.9, 3.9), flat, C.DarkTimber, M.Wood, round)
	deco(parent, "WheelInside", Vector3.new(0.46, 3.1, 3.1), flat, C.Plank, M.WoodPlanks, round)
	deco(parent, "WheelHub", Vector3.new(0.8, 0.9, 0.9), flat, GOLD, M.Metal, round)
	for k = 0, 3 do
		local spoke = at * CFrame.Angles(0, 0, math.rad(k * 45))
		deco(parent, "WheelSpoke", Vector3.new(0.24, 3.4, 0.6), spoke, C.Timber, M.SmoothPlastic)
	end
end

local POTIONS = {
	Color3.fromRGB(110, 226, 255),
	Color3.fromRGB(255, 120, 170),
	Color3.fromRGB(140, 255, 150),
	Color3.fromRGB(255, 190, 80),
	Color3.fromRGB(190, 120, 255),
}
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- stands a cylinder on its end

-- A round bottle with something glowing in it. `at` is its foot.
local function bottle(parent: Instance, at: CFrame, color: Color3, size: number)
	local ball, tube = Enum.PartType.Ball, Enum.PartType.Cylinder
	local middle = at * CFrame.new(0, 0.32 * size, 0)
	local glass = deco(parent, "Bottle", Vector3.one * 0.64 * size, middle, color, M.Glass, ball)
	glass.Transparency = 0.45
	deco(parent, "Potion", Vector3.one * 0.44 * size, middle, color, M.Neon, ball)
	local neck = at * CFrame.new(0, 0.7 * size, 0) * UPRIGHT
	deco(parent, "BottleNeck", Vector3.new(0.3, 0.2, 0.2) * size, neck, color:Lerp(CREAM, 0.6), M.Glass, tube)
	local cork = at * CFrame.new(0, 0.9 * size, 0) * UPRIGHT
	deco(parent, "Cork", Vector3.new(0.16, 0.23, 0.23) * size, cork, C.Plank, M.Wood, tube)
end

-- An open chest full of coins. It faces -Z.
local function chest(parent: Instance, at: CFrame)
	block(parent, "Chest", Vector3.new(2.6, 1.3, 1.7), at * CFrame.new(0, 0.65, 0), C.Timber, M.WoodPlanks)
	local lid = at * CFrame.new(0, 1.3, 0.85) * CFrame.Angles(math.rad(-68), 0, 0) * CFrame.new(0, 0.2, -0.85)
	deco(parent, "ChestLid", Vector3.new(2.6, 0.4, 1.7), lid, C.Timber, M.WoodPlanks)
	for _, x in { -1.05, 0, 1.05 } do
		deco(parent, "ChestBand", Vector3.new(0.22, 1.34, 1.76), at * CFrame.new(x, 0.65, 0), GOLD, M.Metal)
		deco(parent, "ChestBand", Vector3.new(0.22, 0.46, 1.76), lid * CFrame.new(x, 0, 0), GOLD, M.Metal)
	end
	for k = 1, 11 do
		local angle, away = k * 2.4, math.sqrt(k / 11) * 0.6
		local spot = at * CFrame.new(math.cos(angle) * away * 1.6, 1.5 - away * 0.3, math.sin(angle) * away)
		local coin = spot * CFrame.Angles(k, k * 2, 1.3)
		deco(
			parent,
			"Coin",
			Vector3.new(0.09, 0.52, 0.52),
			coin,
			Color3.fromRGB(255, 206, 84),
			M.Metal,
			Enum.PartType.Cylinder
		)
	end
end

-- Three candles on a stump of wood.
local function candle(parent: Instance, at: CFrame)
	local tube = Enum.PartType.Cylinder
	deco(parent, "CandleLog", Vector3.new(0.7, 1.1, 1.1), at * CFrame.new(0, 0.35, 0) * UPRIGHT, C.Timber, M.Wood, tube)
	for k = 0, 2 do
		local tall = 0.35 + k * 0.16
		local spot = at * CFrame.Angles(0, k * 2.1, 0) * CFrame.new(0.27, 0.7 + tall / 2, 0)
		deco(parent, "Candle", Vector3.new(tall, 0.24, 0.24), spot * UPRIGHT, CREAM, M.SmoothPlastic, tube)
		local flame = spot * CFrame.new(0, tall / 2 + 0.12, 0)
		deco(parent, "CandleFlame", Vector3.new(0.14, 0.24, 0.14), flame, C.Glow, M.Neon)
	end
end

-- Everything that makes the cart look packed: a shelf, bottles, spices, rugs, a
-- chest, lights and a bird on the roof. `reach` is how far the roof sticks out.
local function dress(model: Instance, at: CFrame, reach: number, rise: number)
	-- Books and bottles on a shelf along the back.
	local shelf = at * CFrame.new(0, EAVES - 1.5, DEPTH / 2 - 0.75)
	deco(model, "Shelf", Vector3.new(WIDTH - 0.9, 0.18, 0.95), shelf, C.Plank, M.WoodPlanks)
	local books = { PURPLE, GOLD, Color3.fromRGB(58, 118, 122), Color3.fromRGB(156, 62, 58), CREAM }
	for k = 0, 10 do
		local tall = 0.8 + k * 7 % 3 * 0.12
		local lean = if k % 4 == 3 then 0.16 else 0
		local spot = shelf * CFrame.new(-4.2 + k * 0.32, 0.1 + tall / 2, 0) * CFrame.Angles(0, 0, lean)
		deco(model, "Book", Vector3.new(0.27, tall, 0.62), spot, Kit.faded(books[k % 5 + 1], 0.2), M.Fabric)
	end
	for k = 0, 5 do
		bottle(model, shelf * CFrame.new(0.2 + k * 0.78, 0.09, 0), POTIONS[k % 5 + 1], 0.8 + k % 2 * 0.25)
	end

	-- Charms on strings under the edge of the roof, and little lights between them.
	for k = 0, 9 do
		local x = -4.95 + k * 1.1
		local from = at * CFrame.new(x, EAVES - 0.9, -reach + 0.35)
		if k % 2 == 0 then
			local bulb = from * CFrame.new(0, -0.3, 0)
			local light = deco(model, "Bulb", Vector3.one * 0.34, bulb, C.Glow, M.Neon, Enum.PartType.Ball)
			light.CastShadow = false
			continue
		end
		local drop = 0.7 + k % 4 * 0.25
		deco(model, "String", Vector3.new(0.05, drop, 0.05), from * CFrame.new(0, -drop / 2, 0), CREAM, M.Fabric)
		local color = POTIONS[k % 5 + 1]
		local charm = from * CFrame.new(0, -drop - 0.24, 0) * CFrame.Angles(0, 0, math.rad(45))
		deco(model, "HangingCharm", Vector3.new(0.4, 0.4, 0.1), charm, GOLD, M.Metal)
		deco(
			model,
			"CharmStone",
			Vector3.one * 0.26,
			charm * CFrame.new(0, 0, -0.05),
			color,
			M.Neon,
			Enum.PartType.Ball
		)
	end

	-- Open sacks of spice, a chest and rolled rugs in front and beside.
	for k, spice in { Color3.fromRGB(214, 116, 44), Color3.fromRGB(190, 52, 44), Color3.fromRGB(226, 186, 70) } do
		local spot = at * CFrame.new(-WIDTH / 2 - 0.4 - k * 1.55, PALLET, -1.1 + k % 2 * 0.9)
		local size = Vector3.one * 0.72
		if not Meshes.place(model, "Sack", spot, Color3.fromRGB(196, 172, 130), M.Fabric, size) then
			pillar(model, "Sack", 1.6, 1.4, spot * CFrame.new(0, 0.8, 0), Color3.fromRGB(196, 172, 130), M.Fabric)
		end
		local heap = spot * CFrame.new(0, 1.62, 0)
		deco(model, "Spice", Vector3.one * 0.95, heap, spice, M.Sand, Enum.PartType.Ball)
	end
	chest(model, at * CFrame.new(-WIDTH / 2 - 2.9, PALLET, -3.7) * CFrame.Angles(0, math.rad(14), 0))
	-- Boards under it all, so nothing is lost in the grass.
	local boards = {
		at * CFrame.new(-WIDTH / 2 - 2.6, PALLET / 2, -2.4),
		at * CFrame.new(WIDTH / 2 + 2.2, PALLET / 2, -0.2),
	}
	for _, middle in boards do
		block(model, "Pallet", Vector3.new(5.8, PALLET, 5.6), middle, C.Plank, M.WoodPlanks)
	end
	for k = 0, 2 do
		local rug = at
			* CFrame.new(WIDTH / 2 + 2 + (k - 1) * 0.5, PALLET + 2.7 + k % 2 * 0.4, -1.4 + (k % 2) * 0.4)
			* CFrame.Angles(0.06 * (k - 1), 0, -0.1 * (k - 1))
			* UPRIGHT
		local color = Kit.faded(books[k + 2], 0.15)
		deco(model, "RolledRug", Vector3.new(3.6, 0.72, 0.72), rug, color, M.Fabric, Enum.PartType.Cylinder)
		for _, side in { -1, 1 } do
			local band = rug * CFrame.new(side * 1.45, 0, 0)
			deco(model, "RugBand", Vector3.new(0.3, 0.76, 0.76), band, CREAM, M.Fabric, Enum.PartType.Cylinder)
		end
	end

	-- A pattern on the mat, and pennants from the roof to a pole beside the cart.
	local mat = at * CFrame.new(0, PALLET + 0.17, -DEPTH / 2 - 3)
	for k = -2, 2 do
		local turned = mat * CFrame.new(k * 1.3, 0, 0) * CFrame.Angles(0, math.rad(45), 0)
		deco(model, "MatPattern", Vector3.new(0.72, 0.05, 0.72), turned, GOLD, M.Fabric)
		deco(model, "MatPattern", Vector3.new(0.38, 0.07, 0.38), turned, Kit.faded(PURPLE, 0.3), M.Fabric)
	end
	for _, side in { -1, 1 } do
		local from = (at * CFrame.new(side * (WIDTH / 2 + 1), EAVES + rise, 0)).Position
		local foot = at * CFrame.new(side * (WIDTH / 2 + 5.6), 0, -3.4)
		deco(model, "PennantPole", Vector3.new(0.26, 8.4, 0.26), foot * CFrame.new(0, 4.2, 0), C.DarkTimber, M.Wood)
		local to = (foot * CFrame.new(0, 8.2, 0)).Position
		local last = from
		for k = 1, 7 do
			local t = k / 7
			local point = from:Lerp(to, t) - Vector3.new(0, math.sin(t * math.pi) * 0.8, 0)
			Kit.beam(model, "PennantString", last, point, 0.07, CREAM, M.Fabric)
			if k < 7 then
				local along = CFrame.lookAt(point, Vector3.new(to.X, point.Y, to.Z))
				local flag = along * CFrame.new(0, -0.42, 0) * CFrame.Angles(math.rad(45), 0, 0)
				deco(model, "Pennant", Vector3.new(0.06, 0.62, 0.62), flag, Kit.faded(books[k % 5 + 1], 0.1), M.Fabric)
			end
			last = point
		end
		candle(model, foot * CFrame.new(0.7 * side, 0, -0.4))
	end

	-- The merchant's bird keeps watch on the ridge.
	local perch = at * CFrame.new(-2.4, EAVES + rise + 0.22, 0) * CFrame.Angles(0, 0.5, 0)
	local feathers: { { Piece: string, Color: Color3 } } = {
		{ Piece = "SongbirdSitBack", Color = Color3.fromRGB(38, 122, 176) },
		{ Piece = "SongbirdSitWings", Color = Color3.fromRGB(236, 176, 52) },
		{ Piece = "SongbirdSitBelly", Color = Color3.fromRGB(232, 96, 52) },
		{ Piece = "SongbirdSitBeak", Color = Color3.fromRGB(52, 46, 44) },
	}
	for _, part in feathers do
		NatureKit.place(model, part.Piece, perch, Vector3.one * 0.85, part.Color, M.Fabric)
	end
end

-- `at` is the ground in the middle; the counter faces -Z. Returns the cart and
-- the part you stand near to buy.
function MerchantCart.build(at: CFrame): (Model, BasePart)
	local model = Instance.new("Model")
	model.Name = "MerchantCart"

	-- The bed, the wheels and the pole for the horse that is off grazing somewhere.
	block(model, "Bed", Vector3.new(WIDTH, 0.4, DEPTH), at * CFrame.new(0, BED - 0.2, 0), C.Plank, M.WoodPlanks)
	for _, side in { -1, 1 } do
		local beam = at * CFrame.new(0, BED - 0.6, side * (DEPTH / 2 - 0.4))
		deco(model, "BedBeam", Vector3.new(WIDTH + 0.6, 0.45, 0.45), beam, C.DarkTimber, M.Wood)
		for _, x in { -3.5, 3.5 } do
			wheel(model, at * CFrame.new(x, 1.95, side * (DEPTH / 2 + 0.35)))
		end
	end
	local pole = at * CFrame.new(-WIDTH / 2 - 2.6, 1.3, 0) * CFrame.Angles(0, 0, math.rad(13))
	deco(model, "Pole", Vector3.new(6, 0.35, 0.35), pole, C.Timber, M.Wood)

	-- Walls: open at the front above the counter.
	local wall = EAVES - BED
	block(
		model,
		"BackWall",
		Vector3.new(WIDTH, wall, 0.3),
		at * CFrame.new(0, BED + wall / 2, DEPTH / 2 - 0.15),
		Kit.faded(PURPLE),
		M.WoodPlanks
	)
	for _, side in { -1, 1 } do
		local x = side * (WIDTH / 2 - 0.15)
		block(
			model,
			"SideWall",
			Vector3.new(0.3, 3.4, DEPTH),
			at * CFrame.new(x, BED + 1.7, 0),
			Kit.faded(PURPLE),
			M.WoodPlanks
		)
		for _, z in { -DEPTH / 2 + 0.2, DEPTH / 2 - 0.2 } do
			local post = at * CFrame.new(x, BED + wall / 2, z)
			deco(model, "Post", Vector3.new(0.45, wall, 0.45), post, C.DarkTimber, M.Wood)
		end
		Kit.lantern(model, at * CFrame.new(side * (WIDTH / 2 + 0.5), EAVES - 0.4, -DEPTH / 2 - 0.4))
	end
	block(
		model,
		"FrontBoard",
		Vector3.new(WIDTH, COUNTER - BED, 0.3),
		at * CFrame.new(0, (COUNTER + BED) / 2, -DEPTH / 2 + 0.1),
		Kit.faded(PURPLE),
		M.WoodPlanks
	)
	for k = -2, 2 do
		local diamond = at
			* CFrame.new(k * 2, (COUNTER + BED) / 2, -DEPTH / 2 - 0.08)
			* CFrame.Angles(0, 0, math.rad(45))
		deco(model, "Diamond", Vector3.new(0.8, 0.8, 0.12), diamond, GOLD, M.SmoothPlastic)
	end
	local counter = block(
		model,
		"CounterTop",
		Vector3.new(WIDTH + 0.6, 0.3, 2),
		at * CFrame.new(0, COUNTER + 0.15, -DEPTH / 2 - 0.3),
		C.Plank,
		M.WoodPlanks
	)

	-- A pointed canvas roof in stripes, with a scalloped edge.
	local stripes = 8
	local each = (WIDTH + 1.6) / stripes
	local reach, rise = DEPTH / 2 + 1.1, 2.1
	local slope = math.atan2(rise, reach)
	local length = math.sqrt(reach * reach + rise * rise) + 0.1
	for i = 1, stripes do
		local x = -(WIDTH + 1.6) / 2 + (i - 0.5) * each
		local color = if i % 2 == 0 then CREAM else Kit.faded(PURPLE, 0.2)
		for _, side in { -1, 1 } do
			local sheet = at * CFrame.new(x, EAVES + rise / 2, side * reach / 2) * CFrame.Angles(side * slope, 0, 0)
			deco(model, "Canvas", Vector3.new(each, 0.16, length), sheet, color, M.Fabric)
			local flap = at * CFrame.new(x, EAVES - 0.45, side * reach)
			deco(model, "CanvasFlap", Vector3.new(each * 0.94, 0.8, 0.12), flap, color, M.Fabric)
		end
	end
	deco(
		model,
		"Ridge",
		Vector3.new(WIDTH + 2.2, 0.3, 0.3),
		at * CFrame.new(0, EAVES + rise + 0.08, 0),
		C.DarkTimber,
		M.Wood
	)
	local flagpole = at * CFrame.new(WIDTH / 2, EAVES + rise + 1.4, 0)
	deco(model, "FlagPole", Vector3.new(0.16, 2.8, 0.16), flagpole, C.DarkTimber, M.Wood)
	deco(model, "Flag", Vector3.new(1.9, 1, 0.08), flagpole * CFrame.new(-0.95, 0.8, 0), GOLD, M.Fabric)
	Kit.sign(model, at * CFrame.new(0, EAVES - 0.7, -reach - 0.35), 7.4, 1.3, "Rare goods", PURPLE)

	-- Goods hanging inside and standing around.
	for i, color in { PURPLE, GOLD, Color3.fromRGB(58, 118, 122), Color3.fromRGB(156, 62, 58) } do
		local rug = at * CFrame.new(-3.9 + (i - 1) * 2.6, EAVES - 2.4, DEPTH / 2 - 0.42)
		deco(model, "HangingCloth", Vector3.new(1.7, 3.6, 0.1), rug, Kit.faded(color, 0.2), M.Fabric)
		deco(model, "ClothBand", Vector3.new(1.72, 0.3, 0.12), rug * CFrame.new(0, -1.3, 0), CREAM, M.Fabric)
	end
	Kit.barrel(model, at * CFrame.new(WIDTH / 2 + 2, PALLET, -1.4))
	Kit.crate(model, at * CFrame.new(WIDTH / 2 + 2.2, PALLET, 1.3) * CFrame.Angles(0, 0.3, 0), 2.4)
	Kit.crate(model, at * CFrame.new(WIDTH / 2 + 2.1, PALLET + 2.4, 1.4) * CFrame.Angles(0, -0.2, 0), 1.6)
	deco(
		model,
		"Mat",
		Vector3.new(7, 0.1, 3.4),
		at * CFrame.new(0, PALLET + 0.1, -DEPTH / 2 - 3),
		Kit.faded(PURPLE, 0.3),
		M.Fabric
	)
	deco(model, "MatEdge", Vector3.new(7.6, 0.06, 4), at * CFrame.new(0, PALLET + 0.08, -DEPTH / 2 - 3), GOLD, M.Fabric)

	dress(model, at, reach, rise)

	local deck = at * CFrame.new(0, PALLET / 2, -DEPTH / 2 - 3)
	block(model, "Deck", Vector3.new(8.4, PALLET, 4.8), deck, C.Plank, M.WoodPlanks)

	-- The charms are always on the counter: a whetstone and a pair of boots.
	local top = at * CFrame.new(0, COUNTER + 0.3, -DEPTH / 2 - 0.4)
	local stone = top * CFrame.new(-0.95, 0.2, 0) * CFrame.Angles(0, 0.4, 0)
	deco(model, "Whetstone", Vector3.new(1.1, 0.35, 0.5), stone, Color3.fromRGB(120, 140, 170), M.Slate)
	deco(
		model,
		"WhetstoneGlow",
		Vector3.new(0.8, 0.06, 0.12),
		stone * CFrame.new(0, 0.2, 0),
		Color3.fromRGB(150, 220, 255),
		M.Neon
	)
	for _, side in { -1, 1 } do
		local boot = top * CFrame.new(0.95 + side * 0.28, 0, 0)
		local leather = Color3.fromRGB(150, 96, 56)
		pillar(model, "BootLeg", 0.8, 0.42, boot * CFrame.new(0, 0.5, 0.15), leather, M.Leather)
		deco(model, "BootFoot", Vector3.new(0.4, 0.28, 0.8), boot * CFrame.new(0, 0.14, -0.05), leather, M.Leather)
		local wing = boot * CFrame.new(side * 0.26, 0.55, 0.2) * CFrame.Angles(0.5, 0, 0)
		deco(model, "BootWing", Vector3.new(0.08, 0.5, 0.36), wing, Color3.fromRGB(244, 244, 250), M.Fabric)
	end

	local keeper = WorldParts.detail(
		model,
		"Keeper",
		Vector3.one,
		at * CFrame.new(0, BED, 0.5),
		C.Plank,
		M.SmoothPlastic,
		{ Transparency = 1, Shadow = false }
	)
	keeper:SetAttribute("Merchant", true)
	CollectionService:AddTag(keeper, "KeeperSpot")

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "MerchantPrompt"
	prompt.ObjectText = "Traveling merchant"
	prompt.ActionText = "See the goods"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = Config.Village.PromptDistance
	prompt.RequiresLineOfSight = false
	prompt.Parent = counter
	model.WorldPivot = at
	return model, counter
end

-- Puts today's keepsakes on both ends of the counter.
function MerchantCart.stock(model: Model, ids: { string })
	local old = model:FindFirstChild("Stock")
	if old then
		old:Destroy()
	end
	local stock = Instance.new("Folder")
	stock.Name = "Stock"
	local top = model:GetPivot() * CFrame.new(0, COUNTER + 0.3, -DEPTH / 2 - 0.3)
	for i, id in ids do
		local x = if #ids == 1 then -3.3 else -3.3 + (i - 1) * 6.6 / (#ids - 1)
		KeepsakeBuilder.item(stock, id, top * CFrame.new(x, 0, 0), 0.85)
	end
	stock.Parent = model
end

return MerchantCart
