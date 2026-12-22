--!strict
--[[
	CosmeticsController: the Skin Stall screen.

	Up to five tabs. The crate tab shows the odds of a Star Crate and opens one. The others
	(skins, trails, paint, drone skins) have cards on the left and a big preview of the picked one on
	the right, with one button that buys it, puts it on or takes it off. Only asks the
	server (CosmeticService); what you own and wear comes back as Attributes. What a
	crate has is decided on the server: the spinning here is just for show.
]]

local Debris = game:GetService("Debris")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local Drones = require(ReplicatedStorage.Shared.Drones)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SkinFinish = require(ReplicatedStorage.Shared.SkinFinish)
local DroneModel = require(script.Parent.Parent.DroneModel)
local Ui = require(script.Parent.Parent.Ui)
local HudController = require(script.Parent.HudController)

local player = Players.LocalPlayer

local CosmeticsController = {}

local WIDTH, HEIGHT = 860, 520
local COLUMNS = 3
local CARD = Vector2.new(154, 118)
local GAP = 10
local SHARD = Color3.fromRGB(120, 232, 255)
local STALL = Color3.fromRGB(190, 78, 200)
local PLAIN = Color3.fromRGB(150, 160, 235) -- trails and paint have no rarity
local GRAY = Color3.fromRGB(120, 122, 168)

type Tab = Cosmetics.Kind | "Crate"

local TABS: { { Kind: Tab, Text: string } } = {
	{ Kind = "Crate", Text = "Crate" },
	{ Kind = "Skin", Text = "Skins" },
	{ Kind = "Trail", Text = "Trails" },
	{ Kind = "Paint", Text = "Paint" },
}
if Config.Cosmetics.DroneSkins then
	table.insert(TABS, { Kind = "Drone" :: Tab, Text = "Drones" })
end

local panel: Frame? = nil
local onOpen: () -> () = function() end

function CosmeticsController.open()
	if panel then
		panel.Visible = true
		onOpen()
	end
end

function CosmeticsController.close()
	if panel then
		panel.Visible = false
	end
end

-- What the player has -------------------------------------------------------------

local function shards(): number
	local value = player:GetAttribute("Shards")
	return if typeof(value) == "number" then value else 0
end

local function owns(id: string): boolean
	local list = player:GetAttribute("OwnedCosmetics")
	return typeof(list) == "string" and table.find(list:split(","), id) ~= nil
end

local function isWorn(item: Cosmetics.Item): boolean
	return player:GetAttribute("Worn" .. item.Kind) == item.Id
end

local function colorOf(item: Cosmetics.Item): Color3
	local rarity = Cosmetics.rarityOf(item)
	return if rarity then Config.Cosmetics.Rarities[rarity].Color else PLAIN
end

local function describe(item: Cosmetics.Item): string
	local skin = Cosmetics.skin(item.Id)
	if skin then
		local bonus = Cosmetics.coinBonus(skin.Id)
		return if bonus > 0 then `{skin.Rarity}: +{bonus}% Coins` else `{skin.Rarity}: no bonus`
	end
	if item.Kind == "Drone" then
		if player:GetAttribute("Drones") == 0 then
			return `First drone at rebirth {Config.Drones.FirstRebirth}`
		end
		return `{Cosmetics.rarityOf(item) or ""}: for all your drones`
	end
	return if item.Kind == "Trail" then "Follows your swings" else "For your warehouse"
end

-- Robux prices, as set on Roblox -----------------------------------------------------

local robux: { [string]: string } = {} -- skin id -> what the button says

-- The Robux button of a skin, or nil if it isn't for sale.
local function robuxText(skinId: string): string?
	local product = Cosmetics.product(skinId)
	if product == nil then
		return nil
	end
	if product.Id == 0 then
		return if RunService:IsStudio() then "ROBUX TEST" else nil
	end
	return robux[skinId] or "ROBUX"
end

local function loadPrices(done: () -> ())
	for _, skin in Cosmetics.Skins do
		local product = Cosmetics.product(skin.Id)
		if product and product.Id ~= 0 then
			task.spawn(function()
				local ok, info = pcall(function()
					return MarketplaceService:GetProductInfoAsync(product.Id, Enum.InfoType.Product)
				end)
				if ok and info and typeof(info.PriceInRobux) == "number" then
					robux[skin.Id] = `{info.PriceInRobux} ROBUX`
					done()
				end
			end)
		end
	end
end

-- Small pictures ------------------------------------------------------------------

local function box(parent: Instance, position: UDim2, size: UDim2, color: Color3, turn: number?): Frame
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = position
	f.Size = size
	f.Rotation = turn or 0
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.Parent = parent
	return f
end

-- A four-sided shard, like a gem on its corner.
local function shardIcon(parent: Instance, size: number, position: UDim2, anchor: Vector2)
	local holder = Instance.new("Frame")
	holder.Name = "Shard"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromOffset(size, size)
	holder.Position = position
	holder.AnchorPoint = anchor
	holder.Parent = parent
	local gem = box(holder, UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.66, 0.66), SHARD, 45)
	Ui.corner(gem, 4)
	Ui.stroke(gem, Ui.Colors.Outline, 2)
	Ui.shade(gem, 0.6)
end

-- What each skin has on the side of its head, like the ornaments in SkinDecor. `spot`
-- is a square over the middle of the head: `dot` puts a round piece in it, `bar` a
-- straight one. Shares are of that square.
type Draw = (x: number, y: number, w: number, h: number, color: Color3, turn: number?) -> ()
local rgb = Color3.fromRGB
local WHITE = Color3.new(1, 1, 1)
local EMBLEMS: { [string]: (dot: Draw, bar: Draw) -> () } = {
	SkinMoss = function(dot)
		for i = 0, 5 do
			local turn = i * math.pi / 3
			dot(0.5 + math.cos(turn) * 0.3, 0.5 + math.sin(turn) * 0.3, 0.36, 0.36, WHITE)
		end
		dot(0.5, 0.5, 0.36, 0.36, rgb(255, 206, 70))
	end,
	SkinCopper = function(dot, bar)
		for i = 0, 3 do
			bar(0.5, 0.5, 0.24, 1.1, rgb(226, 140, 88), i * 45)
		end
		dot(0.5, 0.5, 0.78, 0.78, rgb(226, 140, 88))
		dot(0.5, 0.5, 0.4, 0.4, rgb(66, 44, 36))
	end,
	SkinCandy = function(dot, bar)
		dot(0.5, 0.5, 1, 1, WHITE)
		for i = 0, 2 do
			bar(0.5, 0.5, 0.16, 0.86, rgb(244, 70, 110), i * 60 + 15)
		end
		dot(0.5, 0.5, 0.3, 0.3, WHITE)
	end,
	SkinMidnight = function(dot)
		dot(0.5, 0.5, 1, 1, rgb(52, 66, 130))
		dot(0.46, 0.5, 0.66, 0.66, rgb(224, 232, 250))
		dot(0.62, 0.44, 0.54, 0.54, rgb(52, 66, 130))
	end,
	SkinEmber = function(dot)
		dot(0.5, 0.5, 1, 1, rgb(46, 38, 38))
		dot(0.5, 0.5, 0.7, 0.7, rgb(255, 120, 36))
		dot(0.5, 0.56, 0.4, 0.4, rgb(255, 226, 110))
	end,
	SkinGlacier = function(dot, bar)
		dot(0.5, 0.5, 1, 1, rgb(60, 124, 196))
		for i = 0, 2 do
			bar(0.5, 0.5, 0.11, 0.8, WHITE, i * 60)
		end
	end,
	SkinGilded = function(dot, bar)
		dot(0.5, 0.5, 1, 1, rgb(255, 206, 84))
		bar(0.5, 0.5, 0.52, 0.52, rgb(228, 40, 66), 45)
		bar(0.5, 0.5, 0.24, 0.24, rgb(255, 150, 164), 45)
	end,
	SkinToxic = function(dot, bar)
		dot(0.5, 0.5, 1, 1, rgb(255, 214, 40))
		dot(0.5, 0.5, 0.8, 0.8, rgb(30, 32, 30))
		for i = 0, 2 do
			local turn = math.rad(i * 120 - 90)
			bar(0.5 + math.cos(turn) * 0.2, 0.5 + math.sin(turn) * 0.2, 0.3, 0.22, rgb(170, 255, 80), i * 120)
		end
	end,
	SkinThunder = function(dot, bar)
		dot(0.5, 0.5, 1, 1, rgb(40, 46, 78))
		bar(0.56, 0.32, 0.16, 0.48, rgb(255, 226, 60), 28)
		bar(0.5, 0.5, 0.44, 0.13, rgb(255, 226, 60), 8)
		bar(0.44, 0.68, 0.16, 0.48, rgb(255, 226, 60), 28)
	end,
	SkinRose = function(dot)
		for i = 0, 5 do
			local turn = i * math.pi / 3
			dot(0.5 + math.cos(turn) * 0.27, 0.5 + math.sin(turn) * 0.27, 0.46, 0.46, rgb(255, 200, 224))
		end
		dot(0.5, 0.5, 0.56, 0.56, rgb(255, 120, 180))
		dot(0.5, 0.5, 0.28, 0.28, rgb(206, 44, 112))
	end,
	SkinSupernova = function(dot, bar)
		for i = 0, 3 do
			bar(0.5, 0.5, 0.15, 1.5, if i % 2 == 0 then rgb(255, 220, 120) else rgb(255, 110, 50), i * 45)
		end
		dot(0.5, 0.5, 0.86, 0.86, rgb(255, 150, 50))
		dot(0.5, 0.5, 0.5, 0.5, rgb(255, 250, 220))
	end,
	SkinGalaxy = function(dot)
		dot(0.5, 0.5, 1, 1, rgb(26, 20, 66))
		for i = 1, 5 do
			for side = -1, 1, 2 do
				local turn = i * 0.62
				local out = side * (0.06 + i * 0.065)
				local color = if i < 3 then WHITE elseif i < 5 then rgb(96, 226, 255) else rgb(255, 120, 220)
				dot(0.5 + math.cos(turn) * out, 0.5 + math.sin(turn) * out, 0.2, 0.2, color)
			end
		end
	end,
}

local function drawSkin(parent: Instance, skin: Cosmetics.Skin)
	local art = box(parent, UDim2.fromScale(0.5, 0.5), UDim2.fromScale(1, 1), Color3.new())
	art.BackgroundTransparency = 1
	art.Rotation = 40
	local function piece(x: number, y: number, w: number, h: number, color: Color3, turn: number?)
		local f = box(art, UDim2.fromScale(x, y), UDim2.fromScale(w, h), color, turn)
		Ui.corner(f, 4)
		Ui.stroke(f, Ui.Colors.Outline, 2)
	end
	local function shine(x: number, y: number, w: number, h: number, turn: number?)
		local f = box(art, UDim2.fromScale(x, y), UDim2.fromScale(w, h), WHITE, turn)
		f.BackgroundTransparency = 0.6
		Ui.corner(f, 4)
	end

	-- Behind the head: floating gems, then crystals.
	if skin.Halo then
		for i = -1, 1 do
			piece(
				0.5 + i * 0.2,
				if skin.Halo == "Crown" then -0.1 + math.abs(i) * 0.05 else 0.46,
				0.08,
				0.08,
				skin.Glow,
				45
			)
		end
	end
	local spikes = skin.Spikes or 0
	for i = 1, spikes do
		local side = i - (spikes + 1) / 2
		piece(0.5 + side * 0.1, 0.06 + math.abs(side) * 0.04, 0.07, 0.26 - math.abs(side) * 0.04, skin.Glow, side * 14)
	end

	-- The handle, with bands wound around it and a gem at the end.
	piece(0.5, 0.58, 0.12, 0.84, skin.Grip)
	shine(0.47, 0.6, 0.025, 0.7)
	for i = 0, 3 do
		piece(0.5, 0.46 + i * 0.12, 0.14, 0.045, skin.Glow, -18)
	end
	piece(0.5, 0.96, 0.18, 0.12, skin.Glow)
	piece(0.5, 0.36, 0.2, 0.07, skin.Glow)

	-- Each arm of the head: two parts that get thinner and a bright tip.
	for _, side in { -1, 1 } do
		piece(0.5 + side * 0.44, 0.37, 0.2, 0.09, skin.Glow, side * 52)
		piece(0.5 + side * 0.32, 0.25, 0.26, 0.15, skin.Body, side * 32)
		piece(0.5 + side * 0.15, 0.185, 0.26, 0.19, skin.Body, side * 12)
		shine(0.5 + side * 0.17, 0.135, 0.2, 0.03, side * 12)
		shine(0.5 + side * 0.34, 0.21, 0.17, 0.025, side * 32)
	end
	piece(0.5, 0.18, 0.24, 0.26, skin.Body:Lerp(Color3.new(), 0.25))

	local size = 0.3
	local holder = box(art, UDim2.fromScale(0.5, 0.18), UDim2.fromScale(size, size), Color3.new())
	holder.BackgroundTransparency = 1
	local emblem = EMBLEMS[skin.Id]
	if emblem then
		emblem(function(x, y, w, h, color)
			local f = box(holder, UDim2.fromScale(x, y), UDim2.fromScale(w, h), color)
			Ui.corner(f, 100)
			if w >= 1 then
				Ui.stroke(f, Ui.Colors.Outline, 2)
			end
		end, function(x, y, w, h, color, turn)
			box(holder, UDim2.fromScale(x, y), UDim2.fromScale(w, h), color, turn)
		end)
	end
end

local function drawTrail(parent: Instance, trail: Cosmetics.Trail)
	-- A swoosh: bars that thin out toward the old end of the trail.
	local count = 9
	for i = 1, count do
		local t = (i - 1) / (count - 1)
		local bar = box(
			parent,
			UDim2.fromScale(0.86 - t * 0.72, 0.32 + t * t * 0.36),
			UDim2.fromScale(0.13, 0.56 - t * 0.42),
			Color3.new(1, 1, 1),
			-18 - t * 26
		)
		bar.BackgroundTransparency = t * 0.55
		local at = t * (#trail.Colors - 1) + 1
		local from = trail.Colors[math.floor(at)]
		bar.BackgroundColor3 = from:Lerp(trail.Colors[math.min(#trail.Colors, math.floor(at) + 1)], at % 1)
		Ui.corner(bar, 6)
	end
	for i, spot in
		{ { 0.72, 0.12, 0.09 }, { 0.5, 0.72, 0.07 }, { 0.3, 0.3, 0.08 }, { 0.16, 0.86, 0.05 }, { 0.93, 0.8, 0.07 } }
	do
		local color = trail.Colors[(i - 1) % #trail.Colors + 1]:Lerp(WHITE, 0.4)
		local spark = box(parent, UDim2.fromScale(spot[1], spot[2]), UDim2.fromScale(spot[3], spot[3]), color, 45)
		local square = Instance.new("UIAspectRatioConstraint")
		square.Parent = spark
	end
end

local function drawPaint(parent: Instance, paint: Cosmetics.Paint)
	-- A little warehouse.
	local function piece(x: number, y: number, w: number, h: number, color: Color3, turn: number?): Frame
		local f = box(parent, UDim2.fromScale(x, y), UDim2.fromScale(w, h), color, turn)
		Ui.stroke(f, Ui.Colors.Outline, 2)
		return f
	end
	piece(0.5, 0.62, 0.84, 0.56, paint.Wall)
	for i = -3, 3 do
		local seam = box(parent, UDim2.fromScale(0.5 + i * 0.115, 0.62), UDim2.new(0, 2, 0.54, 0), paint.Wall)
		seam.BackgroundColor3 = paint.Wall:Lerp(Color3.new(), 0.18)
	end
	piece(0.5, 0.28, 0.94, 0.2, paint.Roof)
	piece(0.5, 0.39, 0.94, 0.05, paint.Trim)
	piece(0.5, 0.7, 0.3, 0.4, Color3.fromRGB(44, 46, 56))
	for i = 1, 3 do -- the slats of the door
		box(parent, UDim2.fromScale(0.5, 0.52 + i * 0.09), UDim2.new(0.28, 0, 0, 2), rgb(84, 88, 104))
	end
	piece(0.5, 0.5, 0.34, 0.05, paint.Trim)
	piece(0.5, 0.9, 0.88, 0.05, paint.Trim)
	for _, x in { 0.2, 0.8 } do
		piece(x, 0.58, 0.16, 0.17, paint.Trim)
		local pane = box(parent, UDim2.fromScale(x, 0.58), UDim2.fromScale(0.11, 0.1), rgb(255, 226, 150))
		pane.Name = "Pane"
	end
	for i = -3, 3 do -- ribs of the roof, and a vent
		local rib = box(parent, UDim2.fromScale(0.5 + i * 0.13, 0.28), UDim2.new(0, 2, 0.17, 0), paint.Roof)
		rib.BackgroundColor3 = paint.Roof:Lerp(WHITE, 0.18)
	end
	piece(0.68, 0.15, 0.12, 0.1, paint.Trim)
end

-- A drone seen from the front: rotors, arms, body, camera eye and drill.
local function drawDrone(parent: Instance, skin: Cosmetics.DroneSkin)
	local function piece(x: number, y: number, w: number, h: number, color: Color3, round: number, turn: number?): Frame
		local f = box(parent, UDim2.fromScale(x, y), UDim2.fromScale(w, h), color, turn)
		Ui.corner(f, round)
		Ui.stroke(f, Ui.Colors.Outline, 2)
		return f
	end
	for _, side in { -1, 1 } do
		piece(0.5 + side * 0.25, 0.4, 0.26, 0.1, skin.Frame, 4, side * -12)
		piece(0.5 + side * 0.36, 0.34, 0.1, 0.26, skin.Frame, 4)
		piece(0.5 + side * 0.36, 0.22, 0.28, 0.08, skin.Trim, 8)
		piece(0.5 + side * 0.14, 0.86, 0.05, 0.2, skin.Frame, 3, side * -14)
	end
	piece(0.5, 0.82, 0.09, 0.26, skin.Glow, 4)
	piece(0.5, 0.7, 0.18, 0.2, skin.Frame, 5)
	Ui.shade(piece(0.5, 0.46, 0.36, 0.5, skin.Body, 16), 0.75)
	piece(0.5, 0.27, 0.2, 0.12, skin.Trim, 6)
	local eye = piece(0.5, 0.48, 0.2, 0.31, skin.Frame, 40)
	local shine = box(eye, UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.68, 0.68), skin.Glow)
	Ui.corner(shine, 40)
	local spark = box(eye, UDim2.fromScale(0.38, 0.36), UDim2.fromScale(0.22, 0.22), WHITE)
	Ui.corner(spark, 20)
end

local function draw(parent: Instance, item: Cosmetics.Item)
	local skin, trail, paint = Cosmetics.skin(item.Id), Cosmetics.trail(item.Id), Cosmetics.paint(item.Id)
	local drone = Cosmetics.droneSkin(item.Id)
	if drone then
		drawDrone(parent, drone)
	elseif skin then
		drawSkin(parent, skin)
	elseif trail then
		drawTrail(parent, trail)
	elseif paint then
		drawPaint(parent, paint)
	end
end

local function drawCrate(parent: Instance)
	local function piece(x: number, y: number, w: number, h: number, color: Color3, turn: number?): Frame
		local f = box(parent, UDim2.fromScale(x, y), UDim2.fromScale(w, h), color, turn)
		Ui.corner(f, 5)
		Ui.stroke(f, Ui.Colors.Outline, 3)
		return f
	end
	local body, lid, gold = Color3.fromRGB(116, 66, 188), Color3.fromRGB(144, 88, 220), Color3.fromRGB(255, 200, 70)
	Ui.shade(piece(0.5, 0.66, 0.66, 0.5, body), 0.7)
	for _, y in { 0.6, 0.76 } do
		local seam = box(parent, UDim2.fromScale(0.5, y), UDim2.new(0.64, 0, 0, 3), body:Lerp(Color3.new(), 0.3))
		seam.Name = "Seam"
	end
	for i, gem in { { 0.3, 0.42, -20 }, { 0.42, 0.38, -8 }, { 0.6, 0.38, 10 }, { 0.71, 0.42, 22 } } do
		-- Shards sticking out of the gap.
		piece(gem[1], gem[2], 0.07, 0.2, if i % 2 == 0 then rgb(206, 140, 255) else SHARD, gem[3])
	end
	piece(0.5, 0.42, 0.7, 0.08, SHARD) -- light coming out of the gap
	piece(0.5, 0.28, 0.74, 0.24, lid)
	for _, x in { 0.24, 0.76 } do
		piece(x, 0.67, 0.08, 0.52, gold)
		piece(x, 0.28, 0.08, 0.28, gold)
	end
	for _, x in { 0.24, 0.76 } do
		for _, y in { 0.22, 0.34, 0.5, 0.84 } do
			local stud = box(parent, UDim2.fromScale(x, y), UDim2.fromScale(0.03, 0.043), rgb(255, 240, 200))
			Ui.corner(stud, 20)
		end
	end
	local gleam = box(parent, UDim2.fromScale(0.5, 0.2), UDim2.fromScale(0.36, 0.03), WHITE)
	gleam.BackgroundTransparency = 0.6
	piece(0.5, 0.52, 0.2, 0.29, gold)
	piece(0.5, 0.52, 0.2, 0.29, gold, 45)
	piece(0.5, 0.52, 0.12, 0.17, SHARD, 45)
end

-- "9.33%", without zeros at the end.
local function percent(value: number): string
	return `{math.floor(value * 100 + 0.5) / 100}%`
end

-- The screen ----------------------------------------------------------------------

type Card = { button: TextButton, state: TextLabel, price: Frame, item: Cosmetics.Item }

function CosmeticsController.init()
	local kind: Tab = "Crate"
	local rolling = false -- a crate is opening on screen
	local found: Cosmetics.Skin? = nil -- what the last crate had, while it is on show
	local shardsBack = 0
	local picked: Cosmetics.Item = Cosmetics.list("Skin")[1]
	local cards: { Card } = {}
	local tabs: { [string]: TextButton } = {}

	local frame = Instance.new("Frame")
	frame.Name = "CosmeticsPanel"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromOffset(WIDTH, HEIGHT)
	frame.BackgroundColor3 = Ui.Colors.Card
	frame.Active = true
	frame.Visible = false
	frame.ZIndex = 10
	frame.Parent = Ui.getScreen()
	Ui.chunky(frame, 24, 5)
	Ui.fit(frame)
	panel = frame

	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, -92, 0, 58)
	header.Position = UDim2.fromOffset(10, 10)
	header.BackgroundColor3 = STALL
	header.Parent = frame
	Ui.chunky(header, 18, 3)
	for i = 0, 4 do -- stripes, like the roof of the stall
		local stripe = box(header, UDim2.new(0, 290 + i * 56, 0.5, 0), UDim2.new(0, 28, 1, -6), WHITE)
		stripe.BackgroundTransparency = 0.84
	end
	local logo = Instance.new("Frame")
	logo.Name = "Logo"
	logo.Position = UDim2.fromOffset(14, 9)
	logo.Size = UDim2.fromOffset(40, 40)
	logo.BackgroundTransparency = 1
	logo.Parent = header
	drawSkin(logo, Cosmetics.Skins[#Cosmetics.Skins])
	Ui.label({
		Name = "Title",
		Text = "Skin Stall",
		Size = UDim2.new(0.5, 0, 0, 38),
		Position = UDim2.fromOffset(66, 10),
		Parent = header,
	}).TextXAlignment =
		Enum.TextXAlignment.Left
	local purse = Instance.new("Frame")
	purse.Name = "Shards"
	purse.AnchorPoint = Vector2.new(1, 0.5)
	purse.Position = UDim2.new(1, -8, 0.5, 0)
	purse.Size = UDim2.fromOffset(190, 42)
	purse.BackgroundColor3 = Ui.Colors.Well
	purse.Parent = header
	Ui.corner(purse, 21)
	shardIcon(purse, 38, UDim2.new(0, 6, 0.5, 0), Vector2.new(0, 0.5))
	local purseLabel = Ui.label({
		Name = "Count",
		Text = "0",
		Size = UDim2.new(1, -60, 0, 30),
		Position = UDim2.new(0, 48, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		Color = SHARD,
		Parent = purse,
	})
	purseLabel.TextXAlignment = Enum.TextXAlignment.Left
	Ui.button({
		Name = "Close",
		Text = "X",
		Size = UDim2.fromOffset(60, 58),
		Position = UDim2.new(1, -12, 0, 10),
		AnchorPoint = Vector2.new(1, 0),
		Color = Ui.Colors.Bad,
		Parent = frame,
	}).Activated
		:Connect(CosmeticsController.close)

	local listWidth = COLUMNS * (CARD.X + GAP) + 14
	local list = Instance.new("ScrollingFrame")
	list.Name = "Cards"
	list.Position = UDim2.fromOffset(16, 142)
	list.Size = UDim2.fromOffset(listWidth, HEIGHT - 158)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 8
	list.ScrollBarImageColor3 = Ui.Colors.Soft
	list.ScrollingDirection = Enum.ScrollingDirection.Y
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.Parent = frame
	local edge = Instance.new("UIPadding") -- room for the outlines, which are drawn outside each card
	edge.PaddingTop = UDim.new(0, 4)
	edge.PaddingLeft = UDim.new(0, 4)
	edge.PaddingBottom = UDim.new(0, 6)
	edge.Parent = list
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(CARD.X, CARD.Y)
	grid.CellPadding = UDim2.fromOffset(GAP, GAP)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = list

	-- What a Star Crate can have, and how likely each is.
	local odds = Instance.new("Frame")
	odds.Name = "Odds"
	odds.Position = UDim2.fromOffset(20, 146)
	odds.Size = UDim2.fromOffset(listWidth - 14, HEIGHT - 166)
	odds.BackgroundTransparency = 1
	odds.Parent = frame
	local ownedMarks: { [string]: TextLabel } = {}
	local rowHeight = (HEIGHT - 166 - (#Cosmetics.Rarities - 1) * GAP) / #Cosmetics.Rarities
	for i, name in Cosmetics.Rarities do
		local rarity = Config.Cosmetics.Rarities[name]
		local skins = Cosmetics.skinsOf(name)
		local rowFrame = Instance.new("Frame")
		rowFrame.Name = name
		rowFrame.Position = UDim2.fromOffset(0, (i - 1) * (rowHeight + GAP))
		rowFrame.Size = UDim2.new(1, 0, 0, rowHeight)
		rowFrame.BackgroundColor3 = rarity.Color:Lerp(Ui.Colors.CardDeep, 0.4)
		rowFrame.Parent = odds
		Ui.chunky(rowFrame, 14, 3)
		local function text(key: string, value: string, y: number, height: number, color: Color3?)
			Ui.label({
				Name = key,
				Text = value,
				Size = UDim2.fromOffset(136, height),
				Position = UDim2.fromOffset(14, y),
				Color = color,
				Parent = rowFrame,
			}).TextXAlignment =
				Enum.TextXAlignment.Left
		end
		text("Chance", percent(rarity.CrateOdds), 6, 32)
		text("Rarity", name, 39, 20, rarity.Color:Lerp(Color3.new(1, 1, 1), 0.35))
		text("Each", `{percent(rarity.CrateOdds / #skins)} each`, 60, 16, Ui.Colors.Soft)
		local step = math.min(108, 324 / #skins)
		for n, skin in skins do
			local middle = 143 + (n - 0.5) * step
			local picture = Instance.new("Frame")
			picture.Name = skin.Id
			picture.Position = UDim2.fromOffset(middle - 25, 5)
			picture.Size = UDim2.fromOffset(50, 50)
			picture.BackgroundTransparency = 1
			picture.Parent = rowFrame
			drawSkin(picture, skin)
			ownedMarks[skin.Id] = Ui.label({
				Name = skin.Id .. "Name",
				Text = skin.DisplayName,
				Size = UDim2.fromOffset(step - 4, 17),
				Position = UDim2.fromOffset(middle - step / 2 + 2, 60),
				Parent = rowFrame,
			})
		end
	end

	-- The picked one, big.
	local side = Instance.new("Frame")
	side.Name = "Picked"
	side.Position = UDim2.fromOffset(listWidth + 26, 82)
	side.Size = UDim2.fromOffset(WIDTH - listWidth - 42, HEIGHT - 98)
	side.BackgroundColor3 = Ui.Colors.Well
	side.Parent = frame
	Ui.corner(side, 18)
	local stage = Instance.new("Frame")
	stage.Name = "Stage"
	stage.Position = UDim2.fromOffset(12, 12)
	stage.Size = UDim2.new(1, -24, 0, 218)
	stage.ClipsDescendants = true
	stage.Parent = side
	Ui.corner(stage, 14)
	Ui.shade(stage, 0.45)
	-- Rays, a stand and a few sparkles behind whatever is on show. The rays stay inside
	-- the stage by themselves, because Roblox doesn't clip things that are turned.
	for i = 0, 5 do
		local ray = box(stage, UDim2.new(0.5, 0, 0.5, -4), UDim2.fromOffset(20, 196), WHITE, i * 30)
		ray.BackgroundTransparency = 0.88
		Ui.corner(ray, 10)
	end
	for i, y in { 201, 194 } do
		local stand = box(
			stage,
			UDim2.new(0.5, 0, 0, y),
			UDim2.fromOffset(150 - i * 14, 16),
			if i == 1 then rgb(214, 160, 52) else rgb(255, 206, 84)
		)
		Ui.corner(stand, 8)
		Ui.stroke(stand, Ui.Colors.Outline, 2)
	end
	for _, spot in
		{
			{ 0.1, 0.16, 12 },
			{ 0.9, 0.24, 14 },
			{ 0.14, 0.7, 9 },
			{ 0.87, 0.74, 10 },
			{ 0.24, 0.4, 7 },
			{ 0.78, 0.5, 7 },
		}
	do
		local spark = box(stage, UDim2.fromScale(spot[1], spot[2]), UDim2.fromOffset(spot[3], spot[3]), WHITE, 45)
		spark.BackgroundTransparency = 0.35
	end
	local art = Instance.new("Frame")
	art.Name = "Art"
	art.AnchorPoint = Vector2.new(0.5, 0.5)
	art.Position = UDim2.new(0.5, 0, 0.5, -10)
	art.Size = UDim2.fromOffset(200, 150)
	art.BackgroundTransparency = 1
	art.Parent = stage
	local view = Instance.new("ViewportFrame")
	view.Name = "View"
	view.Size = UDim2.fromScale(1, 1)
	view.BackgroundTransparency = 1
	view.Ambient = Color3.fromRGB(190, 190, 205)
	view.LightColor = Color3.new(1, 1, 1)
	view.LightDirection = Vector3.new(-1, -1.4, -1)
	view.Parent = stage
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	camera.Parent = view
	view.CurrentCamera = camera
	local nameLabel = Ui.label({
		Name = "Name",
		Text = "",
		Size = UDim2.new(1, -24, 0, 36),
		Position = UDim2.fromOffset(12, 238),
		Parent = side,
	})
	local aboutLabel = Ui.label({
		Name = "About",
		Text = "",
		Size = UDim2.new(1, -24, 0, 24),
		Position = UDim2.fromOffset(12, 278),
		Parent = side,
	})
	local stateLabel = Ui.label({
		Name = "State",
		Text = "",
		Size = UDim2.new(1, -24, 0, 22),
		Position = UDim2.fromOffset(12, 308),
		Color = Ui.Colors.Soft,
		Parent = side,
	})
	local action = Ui.button({
		Name = "Action",
		Text = "",
		Size = UDim2.new(1, -24, 0, 68),
		Position = UDim2.new(0, 12, 1, -12),
		AnchorPoint = Vector2.new(0, 1),
		Parent = side,
	})

	-- Shares the bottom with the other button: WEAR after a crate had a new skin, or
	-- the Robux price of a skin.
	local second = Ui.button({
		Name = "Second",
		Text = "",
		Size = UDim2.new(0.5, -17, 0, 68),
		Position = UDim2.new(0, 12, 1, -12),
		AnchorPoint = Vector2.new(0, 1),
		Color = Ui.Colors.Info,
		Parent = side,
	})
	second.Visible = false
	local function setSecond(text: string?, color: Color3?)
		local both = text ~= nil
		second.Visible = both
		second.Text = text or ""
		second.BackgroundColor3 = color or Ui.Colors.Info
		action.Size = if both then UDim2.new(0.5, -17, 0, 68) else UDim2.new(1, -24, 0, 68)
		action.Position = if both then UDim2.new(0.5, 5, 1, -12) else UDim2.new(0, 12, 1, -12)
	end

	-- Your drone, wearing the picked skin.
	local droneView = DroneModel.viewport(stage)
	local function droneLook(id: string): DroneModel.Look
		local levels: { [string]: number } = {}
		for _, upgrade in Drones.UpgradeIds do
			local level = player:GetAttribute("Drone" .. upgrade)
			levels[upgrade] = if typeof(level) == "number" then level else 0
		end
		return { IsMine = true, Skin = id, Levels = levels }
	end

	-- A copy of the pickaxe you use, wearing the picked skin.
	local model: Model? = nil
	local function showModel(skin: Cosmetics.Skin): boolean
		if model then
			model:Destroy()
			model = nil
		end
		local ready = ReplicatedStorage:FindFirstChild("SkinModels") -- see PickaxeService
		local equipped = player:GetAttribute("EquippedPickaxe")
		local original = if ready and typeof(equipped) == "string" then ready:FindFirstChild(equipped) else nil
		if original == nil or not original:IsA("Model") then
			return false
		end
		local copy = original:Clone()
		local main = copy.PrimaryPart
		if main == nil then
			copy:Destroy()
			return false
		end
		local handle: BasePart = main
		SkinFinish.apply(copy, skin)
		SkinFinish.decorate(copy, skin)
		-- Welds don't move parts in here, so set each part where its weld says.
		handle.CFrame = CFrame.new()
		for _, item in copy:GetDescendants() do
			local held = if item:IsA("Weld") and item.Part0 == handle then item.Part1 else nil
			if held and item:IsA("Weld") then
				held.CFrame = item.C0 * item.C1:Inverse()
			end
		end
		for _, item in copy:GetDescendants() do
			if item:IsA("BasePart") then
				item.Anchored = true
			elseif item:IsA("Weld") then
				item:Destroy()
			end
		end
		copy.Parent = view
		model = copy
		return true
	end

	local function refreshCrate()
		local price = Config.Cosmetics.CrateShards
		local short = price - shards()
		local canWear = found ~= nil and shardsBack == 0 and not isWorn(found)
		setSecond(if canWear then "WEAR" else nil)
		action.BackgroundColor3 = if short > 0 then Ui.Colors.Bad else Ui.Colors.Good
		if found then
			nameLabel.Text = found.DisplayName
			aboutLabel.Text = describe(found)
			aboutLabel.TextColor3 = colorOf(found)
			stateLabel.Text = if shardsBack > 0 then `You own this: {shardsBack} shards back` else "NEW SKIN!"
			action.Text = if canWear then "AGAIN" else `AGAIN: {price} SHARDS`
		else
			nameLabel.Text = "Star Crate"
			aboutLabel.Text = "One random skin"
			aboutLabel.TextColor3 = SHARD
			stateLabel.Text = if short > 0
				then `{short} more shards: break shower meteors`
				else "Skins you own give shards back"
			action.Text = `OPEN: {price} SHARDS`
		end
		for id, mark in ownedMarks do
			mark.TextColor3 = if owns(id) then Ui.Colors.Good else Ui.Colors.Text
		end
	end

	local function refresh()
		if rolling then
			return -- or the numbers would give away what is in the crate
		end
		purseLabel.Text = Ui.formatNumber(shards())
		for tabKind, tab in tabs do
			tab.BackgroundColor3 = if tabKind == kind then STALL else GRAY
		end
		if kind == "Crate" then
			refreshCrate()
			return
		end
		setSecond(if owns(picked.Id) then nil else robuxText(picked.Id), Ui.Colors.Accent)
		for _, card in cards do
			local on = card.item.Id == picked.Id
			Ui.stroke(card.button, if on then Color3.new(1, 1, 1) else Ui.Colors.Outline, 3)
			card.state.Text = if isWorn(card.item)
				then "ON"
				elseif owns(card.item.Id) then "OWNED"
				else `{Cosmetics.price(card.item)}`
			card.price.Visible = not owns(card.item.Id)
			card.state.TextColor3 = if owns(card.item.Id) then Ui.Colors.Good else SHARD
		end
		nameLabel.Text = picked.DisplayName
		aboutLabel.Text = describe(picked)
		aboutLabel.TextColor3 = colorOf(picked)
		if isWorn(picked) then
			stateLabel.Text = "You have this on"
			action.Text = "TAKE OFF"
			action.BackgroundColor3 = GRAY
		elseif owns(picked.Id) then
			stateLabel.Text = "You own this"
			action.Text = "WEAR"
			action.BackgroundColor3 = Ui.Colors.Info
		else
			local price = Cosmetics.price(picked)
			local short = price - shards()
			stateLabel.Text = if short > 0
				then `{short} more shards: break shower meteors`
				else "New looks go on right away"
			action.Text = `{price} SHARDS`
			action.BackgroundColor3 = if short > 0 then Ui.Colors.Bad else Ui.Colors.Good
		end
	end

	local function show(item: Cosmetics.Item)
		stage.BackgroundColor3 = colorOf(item):Lerp(Ui.Colors.Outline, 0.35)
		art:ClearAllChildren()
		art.Rotation = 0
		local skin = Cosmetics.skin(item.Id)
		local shown = skin ~= nil and showModel(skin)
		view.Visible = shown
		droneView.Frame.Visible = item.Kind == "Drone"
		if item.Kind == "Drone" then
			droneView.Show(droneLook(item.Id))
			return
		end
		art.Size = if skin then UDim2.fromOffset(142, 142) else UDim2.fromOffset(216, 142)
		if not shown then
			draw(art, item)
		end
	end

	local function pick(item: Cosmetics.Item)
		picked = item
		show(item)
		refresh()
	end

	local function showCrate()
		found = nil
		view.Visible = false
		droneView.Frame.Visible = false
		stage.BackgroundColor3 = STALL:Lerp(Ui.Colors.Outline, 0.45)
		art:ClearAllChildren()
		art.Rotation = 0
		art.Size = UDim2.fromOffset(216, 150)
		drawCrate(art)
		refresh()
	end

	-- Shakes the crate, then runs past skins, slower and slower, up to the one it had.
	local function playCrate(skin: Cosmetics.Skin)
		local total = Config.Cosmetics.CrateOpenTime
		local shake = total * 0.3
		local began = os.clock()
		while os.clock() - began < shake do
			local t = (os.clock() - began) / shake
			art.Rotation = math.sin(os.clock() * 42) * (2 + 7 * t)
			RunService.RenderStepped:Wait()
		end
		art.Rotation = 0
		local steps = 12
		local last = 0
		for i = 1, steps do
			local pass = math.random(1, #Cosmetics.Skins - 1)
			if pass >= last then
				pass += 1 -- never the same one twice in a row
			end
			last = pass
			local other = Cosmetics.Skins[pass]
			stage.BackgroundColor3 = colorOf(other):Lerp(Ui.Colors.Outline, 0.5)
			art:ClearAllChildren()
			art.Size = UDim2.fromOffset(142, 142)
			drawSkin(art, other)
			-- The waits grow evenly and add up to the time that is left.
			task.wait((total - shake) * 2 * i / (steps * (steps + 1)))
		end
		show(skin)
		-- A flash in the color of its rarity.
		local flash = Instance.new("Frame")
		flash.Size = UDim2.fromScale(1, 1)
		flash.BackgroundColor3 = colorOf(skin):Lerp(Color3.new(1, 1, 1), 0.6)
		flash.ZIndex = 5
		flash.Parent = stage
		Ui.corner(flash, 14)
		TweenService:Create(flash, TweenInfo.new(0.6), { BackgroundTransparency = 1 }):Play()
		Debris:AddItem(flash, 0.7)
	end

	local function showKind(newKind: Tab)
		if rolling then
			return
		end
		kind = newKind
		odds.Visible = newKind == "Crate"
		list.Visible = newKind ~= "Crate"
		for _, card in cards do
			card.button:Destroy()
		end
		table.clear(cards)
		if newKind == "Crate" then
			showCrate()
			return
		end
		local first: Cosmetics.Item? = nil
		for i, item in Cosmetics.list(newKind) do
			local button = Instance.new("TextButton")
			button.Name = item.Id
			button.Text = ""
			button.LayoutOrder = i
			button.BackgroundColor3 = colorOf(item):Lerp(Ui.Colors.CardDeep, 0.4)
			button.Parent = list
			Ui.chunky(button, 14, 3)
			-- A lit circle behind the picture and a gem in the color of its rarity.
			local lit = box(button, UDim2.new(0.5, 0, 0, 38), UDim2.fromOffset(70, 70), WHITE)
			lit.BackgroundTransparency = 0.82
			Ui.corner(lit, 35)
			local gem =
				box(button, UDim2.fromOffset(16, 16), UDim2.fromOffset(13, 13), colorOf(item):Lerp(WHITE, 0.25), 45)
			Ui.corner(gem, 3)
			Ui.stroke(gem, Ui.Colors.Outline, 2)
			local bonus = Cosmetics.coinBonus(item.Id)
			if bonus > 0 then
				Ui.label({
					Name = "Bonus",
					Text = `+{bonus}%`,
					Size = UDim2.fromOffset(40, 17),
					Position = UDim2.new(1, -46, 0, 7),
					Color = Ui.Colors.Gold,
					Parent = button,
				})
			end
			local picture = Instance.new("Frame")
			picture.AnchorPoint = Vector2.new(0.5, 0)
			picture.Position = UDim2.new(0.5, 0, 0, 8)
			picture.Size = if newKind == "Skin" then UDim2.fromOffset(58, 58) else UDim2.fromOffset(94, 58)
			picture.BackgroundTransparency = 1
			picture.Parent = button
			draw(picture, item)
			Ui.label({
				Name = "Name",
				Text = item.DisplayName,
				Size = UDim2.new(1, -12, 0, 21),
				Position = UDim2.fromOffset(6, 71),
				Parent = button,
			})
			local pill = box(button, UDim2.new(0.5, 0, 0, 103), UDim2.fromOffset(120, 20), Ui.Colors.Well)
			pill.Name = "Pill"
			pill.BackgroundTransparency = 0.3
			Ui.corner(pill, 10)
			local state = Ui.label({
				Name = "State",
				Text = "",
				Size = UDim2.new(1, -12, 0, 18),
				Position = UDim2.fromOffset(6, 94),
				Parent = button,
			})
			local price = Instance.new("Frame")
			price.Name = "Price"
			price.Size = UDim2.fromOffset(22, 22)
			price.Position = UDim2.new(0.5, -44, 0, 92)
			price.BackgroundTransparency = 1
			price.Parent = button
			shardIcon(price, 22, UDim2.fromScale(0.5, 0.5), Vector2.new(0.5, 0.5))
			table.insert(cards, { button = button, state = state, price = price, item = item })
			button.Activated:Connect(function()
				pick(item)
			end)
			if first == nil or isWorn(item) then
				first = item -- start on the one you have on
			end
		end
		list.CanvasPosition = Vector2.zero
		if first then
			pick(first)
		end
	end

	local tabWidth = (listWidth - 14 - (#TABS - 1) * GAP) / #TABS
	for i, tab in TABS do
		local button = Ui.button({
			Name = tab.Kind,
			Text = tab.Text,
			Size = UDim2.fromOffset(tabWidth, 48),
			Position = UDim2.fromOffset(20 + (i - 1) * (tabWidth + GAP), 84),
			Parent = frame,
		})
		tabs[tab.Kind] = button
		button.Activated:Connect(function()
			showKind(tab.Kind)
		end)
	end

	local busy = false
	local function ask(what: string, id: string?): (boolean, string, unknown, unknown)
		local called, ok, message, skinId, back = pcall(function()
			return Remotes.get().Cosmetic:InvokeServer(what, id)
		end)
		if called and typeof(message) == "string" then
			return ok == true, message, skinId, back
		end
		return false, "That didn't work. Try again.", nil, nil
	end

	local function openCrate()
		rolling = true
		setSecond(nil)
		action.Text = "OPENING..."
		action.BackgroundColor3 = GRAY
		local ok, message, skinId, back = ask("OpenCrate")
		local skin = if ok and typeof(skinId) == "string" then Cosmetics.skin(skinId) else nil
		if skin then
			view.Visible = false
			stage.BackgroundColor3 = STALL:Lerp(Ui.Colors.Outline, 0.45)
			art:ClearAllChildren()
			art.Size = UDim2.fromOffset(216, 150)
			drawCrate(art)
			nameLabel.Text = "Star Crate"
			aboutLabel.Text = "What will it be?"
			aboutLabel.TextColor3 = SHARD
			stateLabel.Text = ""
			playCrate(skin)
			found = skin
			shardsBack = if typeof(back) == "number" then back else 0
		end
		rolling = false
		refresh()
		HudController.notify(message, if ok then "good" else "bad")
	end

	local function press(what: string, id: string?)
		if busy then
			return
		end
		busy = true
		if what == "OpenCrate" then
			openCrate()
		else
			local ok, message = ask(what, id)
			HudController.notify(message, if ok then "good" else "bad")
		end
		busy = false
	end

	action.Activated:Connect(function()
		if kind == "Crate" then
			press("OpenCrate")
		else
			press(if isWorn(picked) then "TakeOff" elseif owns(picked.Id) then "Wear" else "Buy", picked.Id)
		end
	end)
	second.Activated:Connect(function()
		if kind == "Crate" then
			if found then
				press("Wear", found.Id)
			end
		elseif not busy then
			-- Roblox's own window asks for the money.
			Remotes.get().BuyPass:FireServer(picked.Id)
		end
	end)
	loadPrices(refresh)

	for _, name in { "Shards", "OwnedCosmetics", "WornSkin", "WornTrail", "WornPaint", "WornDrone" } do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end
	onOpen = function()
		showKind(kind)
	end

	-- Turn the pickaxe or the drone slowly while the screen is open.
	RunService.RenderStepped:Connect(function()
		if frame.Visible and droneView.Frame.Visible then
			droneView.Step(os.clock())
		end
		local handle = model and model.PrimaryPart
		if frame.Visible and view.Visible and handle then
			local length = handle.Size.Y
			local middle = Vector3.new(0, length * 0.12, 0)
			local around = CFrame.new(middle) * CFrame.Angles(0, os.clock() * 0.8, 0)
			camera.CFrame = around * CFrame.new(0, length * 0.25, length * 2.7) * CFrame.Angles(math.rad(-5), 0, 0)
		end
	end)
	showKind("Crate")
end

return CosmeticsController
