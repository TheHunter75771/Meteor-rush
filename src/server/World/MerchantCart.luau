--!strict
--[[
	MerchantCart: the covered wagon of the traveling merchant (see MerchantService).

	It is a shop on wheels: a counter along the front, a striped canvas roof,
	lanterns, and crates and barrels beside it. The client puts the merchant on
	the KeeperSpot and opens the shop from the prompt (see MerchantController).
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local KeepsakeBuilder = require(script.Parent.KeepsakeBuilder)
local Kit = require(script.Parent.VillageKit)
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

local function wheel(parent: Instance, at: CFrame)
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
			local flap = at * CFrame.new(x, EAVES - 0.35, side * reach) * CFrame.Angles(0, math.rad(90), 0)
			deco(
				model,
				"CanvasFlap",
				Vector3.new(0.14, each * 0.96, each * 0.96),
				flap,
				color,
				M.Fabric,
				Enum.PartType.Cylinder
			)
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
	Kit.barrel(model, at * CFrame.new(WIDTH / 2 + 2, 0, -1.4))
	Kit.crate(model, at * CFrame.new(WIDTH / 2 + 2.2, 0, 1.6) * CFrame.Angles(0, 0.3, 0), 2.4)
	Kit.crate(model, at * CFrame.new(WIDTH / 2 + 2.1, 2.4, 1.7) * CFrame.Angles(0, -0.2, 0), 1.6)
	Kit.basket(model, at * CFrame.new(-WIDTH / 2 - 1.7, 0, -2.2))
	deco(
		model,
		"Mat",
		Vector3.new(7, 0.1, 3.4),
		at * CFrame.new(0, 0.1, -DEPTH / 2 - 3),
		Kit.faded(PURPLE, 0.3),
		M.Fabric
	)
	deco(model, "MatEdge", Vector3.new(7.6, 0.06, 4), at * CFrame.new(0, 0.08, -DEPTH / 2 - 3), GOLD, M.Fabric)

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
