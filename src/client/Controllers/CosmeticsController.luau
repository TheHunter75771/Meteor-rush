--!strict
--[[
	CosmeticsController: the Skin Stall screen.

	Up to five tabs. The crate tab shows the odds of a Star Crate and opens one. The others
	(skins, trails, paint, drone skins) have cards on the left and a big preview of the
	picked one on the right, with one button that buys it, puts it on or takes it off.
	The style comes from Look and the 3D pictures from CosmeticPicture.

	Only asks the server (CosmeticService); what you own and wear comes back as
	Attributes. What a crate has is decided on the server: the spinning here is just for
	show.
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
local Rebirths = require(ReplicatedStorage.Shared.Rebirths)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local BuySound = require(script.Parent.Parent.BuySound)
local CosmeticIcons = require(script.Parent.Parent.CosmeticIcons)
local CosmeticPicture = require(script.Parent.Parent.CosmeticPicture)
local Look = require(script.Parent.Parent.Look)
local Ui = require(script.Parent.Parent.Ui)
local HudController = require(script.Parent.HudController)
local NatureController = require(script.Parent.NatureController)

local player = Players.LocalPlayer

local CosmeticsController = {}

local WIDTH, HEIGHT = 760, 500
local TOP = 124 -- where the cards and the preview start
local ROOM = HEIGHT - TOP - 12
local LIST_WIDTH = 440
local PREVIEW_WIDTH = 280
local COLUMNS, GAP = 3, 8
local CARD_WIDTH = 136
local SHARD = CosmeticIcons.Shard
local STALL = Color3.fromRGB(190, 78, 200)
local CRATE_SKY = Color3.fromRGB(64, 170, 232) -- the crate is purple and gold
local PLAIN = Color3.fromRGB(150, 160, 235) -- trails and paint have no rarity
local GRAY = Color3.fromRGB(120, 122, 168)
local WHITE = Color3.new(1, 1, 1)
local PLAIN_BELOW = 0.5 -- slower devices than this get small pictures without ornaments

type Tab = Cosmetics.Kind | "Crate"

local TABS: { { Kind: Tab, Text: string, Icon: (Ui.IconProps) -> Frame } } = {
	{ Kind = "Crate", Text = "Crate", Icon = CosmeticIcons.crate },
	{ Kind = "Skin", Text = "Skins", Icon = Ui.pickIcon },
	{ Kind = "Trail", Text = "Trails", Icon = CosmeticIcons.trail },
	{ Kind = "Paint", Text = "Paint", Icon = CosmeticIcons.paint },
}
if Config.Cosmetics.DroneSkins then
	table.insert(TABS, { Kind = "Drone" :: Tab, Text = "Drones", Icon = CosmeticIcons.drone })
end

local panel: Frame? = nil
local onOpen: () -> () = function() end

function CosmeticsController.open()
	if panel then
		Ui.setOpen(panel, true)
		onOpen()
	end
end

function CosmeticsController.close()
	if panel then
		Ui.setOpen(panel, false)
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

-- The color of the sky behind it.
local function skyOf(item: Cosmetics.Item): Color3
	local skin, trail, paint = Cosmetics.skin(item.Id), Cosmetics.trail(item.Id), Cosmetics.paint(item.Id)
	if skin then
		return skin.Glow:Lerp(skin.Body, 0.35)
	elseif trail then
		return trail.Colors[math.ceil(#trail.Colors / 2) + 1]
	elseif paint then
		return Color3.fromRGB(96, 170, 236) -- one sky for all, so the walls stand out
	end
	return colorOf(item)
end

-- Rare enough for beams of light.
local function shines(item: Cosmetics.Item): boolean
	local rarity = Cosmetics.rarityOf(item)
	return rarity ~= nil and Config.Cosmetics.Rarities[rarity].Order >= 3
end

-- What it does, for the preview. Skins say their bonus instead.
local function describe(item: Cosmetics.Item): string
	if item.Kind == "Trail" then
		return "Follows your swings"
	elseif item.Kind == "Paint" then
		return "For your warehouse"
	elseif item.Kind == "Drone" then
		return if player:GetAttribute("Drones") == 0
			then Drones.howToStart(Rebirths.of(player))
			else "For all your drones"
	end
	return "No Coin bonus"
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

-- "9.33%", without zeros at the end.
local function percent(value: number): string
	return `{math.floor(value * 100 + 0.5) / 100}%`
end

-- The screen ----------------------------------------------------------------------

type Card = {
	item: Cosmetics.Item,
	button: TextButton,
	price: Frame,
	owned: Frame,
	state: TextLabel,
	draw: () -> (),
}
type Page = { list: ScrollingFrame, cards: { Card } }

local function isSlow(): boolean
	return NatureController.quality() < PLAIN_BELOW
end

-- A dark pill along the bottom of a card with what it costs.
local function pricePill(card: Instance, item: Cosmetics.Item, y: number): Frame
	local pill = Look.box("Price", UDim2.fromOffset(70, 24), UDim2.fromOffset(8, y), Look.Night, card)
	Ui.corner(pill, 12)
	CosmeticIcons.shard({
		Size = 22,
		Position = UDim2.new(0, 3, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		Parent = pill,
	})
	Look.leftLabel(pill, "Shards", Vector2.new(40, 18), Vector2.new(27, 3), SHARD).Text =
		tostring(Cosmetics.price(item))
	return pill
end

local function buildCard(list: Instance, item: Cosmetics.Item, order: number, height: number): Card
	local button = Instance.new("TextButton")
	button.Name = item.Id
	button.Text = ""
	button.LayoutOrder = order
	button.BackgroundColor3 = Ui.Colors.Panel
	button.Parent = list
	Ui.chunky(button, 16, 3)
	local size = Vector2.new(CARD_WIDTH - 16, height - 68)
	local scene = Look.scene(button, size, Vector2.new(8, 8), {
		Color = skyOf(item),
		Rays = shines(item),
		Stars = 9,
		Seed = order,
		Radius = 11,
	})
	local rarity = Cosmetics.rarityOf(item)
	if rarity then
		-- Pickaxes leave the bottom right corner free.
		local ribbon = Look.ribbon(scene.Frame, rarity, colorOf(item))
		if item.Kind == "Skin" then
			ribbon.AnchorPoint = Vector2.new(1, 1)
			ribbon.Position = UDim2.new(1, -5, 1, -5)
		end
	end
	local picture = CosmeticPicture.new(scene.Frame, true)
	Look.leftLabel(button, "Name", Vector2.new(CARD_WIDTH - 20, 22), Vector2.new(10, height - 57)).Text =
		item.DisplayName
	local bonus = Cosmetics.coinBonus(item.Id)
	if bonus > 0 then
		local label = Look.leftLabel(
			button,
			"Bonus",
			Vector2.new(42, 18),
			Vector2.new(CARD_WIDTH - 50, height - 29),
			Ui.Colors.Gold
		)
		label.Text = `+{bonus}%`
		label.TextXAlignment = Enum.TextXAlignment.Right
	end
	local owned = Look.box("Owned", UDim2.fromOffset(78, 24), UDim2.fromOffset(8, height - 32), Look.Night, button)
	Ui.corner(owned, 12)
	CosmeticIcons.tick({
		Size = 18,
		Position = UDim2.new(0, 4, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		Parent = owned,
	})
	return {
		item = item,
		button = button,
		price = pricePill(button, item, height - 32),
		owned = owned,
		state = Look.leftLabel(owned, "State", Vector2.new(48, 17), Vector2.new(26, 4)),
		draw = function()
			picture.show(item, isSlow())
		end,
	}
end

-- What a Star Crate can have, and how likely each is. Also gives a function per picture
-- that draws it, and one that ticks what you own.
local function buildOdds(parent: Instance): (Frame, { () -> () }, () -> ())
	local odds = Look.box("Odds", UDim2.fromOffset(LIST_WIDTH, ROOM), UDim2.fromOffset(14, TOP), nil, parent)
	local ticks: { [string]: Frame } = {}
	local draws: { () -> () } = {}
	local height = (ROOM - (#Cosmetics.Rarities - 1) * GAP) / #Cosmetics.Rarities
	for i, name in Cosmetics.Rarities do
		local rarity = Config.Cosmetics.Rarities[name]
		local skins = Cosmetics.skinsOf(name)
		local row = Look.box(
			name,
			UDim2.new(1, 0, 0, height),
			UDim2.fromOffset(0, (i - 1) * (height + GAP)),
			Ui.Colors.Panel:Lerp(rarity.Color, 0.34),
			odds
		)
		Ui.chunky(row, 16, 3)
		Look.leftLabel(row, "Chance", Vector2.new(92, 31), Vector2.new(12, 7)).Text = percent(rarity.CrateOdds)
		Look.leftLabel(row, "Rarity", Vector2.new(92, 19), Vector2.new(12, 38), rarity.Color:Lerp(WHITE, 0.4)).Text =
			name
		Look.leftLabel(row, "Each", Vector2.new(92, 16), Vector2.new(12, 60), Ui.Colors.Soft).Text =
			`{percent(rarity.CrateOdds / #skins)} each`
		local step = math.min(170, (LIST_WIDTH - 112) / #skins)
		for n, skin in skins do
			local left = 106 + (n - 1) * step
			local scene = Look.scene(row, Vector2.new(step - 8, height - 32), Vector2.new(left, 8), {
				Color = skyOf(skin),
				Rays = shines(skin),
				Stars = 6,
				Seed = i * 10 + n,
				Radius = 10,
			})
			scene.Frame.Name = skin.Id
			local picture = CosmeticPicture.new(scene.Frame, true)
			table.insert(draws, function()
				picture.show(skin, isSlow())
			end)
			ticks[skin.Id] = CosmeticIcons.tick({
				Size = 20,
				Position = UDim2.new(1, 4, 0, -4),
				AnchorPoint = Vector2.new(1, 0),
				Parent = scene.Frame,
			})
			Ui.label({
				Name = skin.Id .. "Name",
				Text = skin.DisplayName,
				Size = UDim2.fromOffset(step - 6, 17),
				Position = UDim2.fromOffset(left - 1, height - 21),
				Parent = row,
			})
		end
	end
	return odds, draws, function()
		for id, tick in ticks do
			tick.Visible = owns(id)
		end
	end
end

type Preview = {
	Frame: Frame,
	Scene: Look.Scene,
	Stand: Frame,
	Picture: CosmeticPicture.Picture,
	Name: TextLabel,
	State: TextLabel,
	Action: TextButton,
	Second: TextButton,
	Saving: Look.Bar, -- shards for the next crate
	-- Shows up to two facts, or the saving bar when there are none.
	setFacts: (rarity: string?, bonus: number, about: string?) -> (),
	setSecond: (text: string?, color: Color3?) -> (),
}

-- The picked one, big, with its buttons.
local function buildPreview(parent: Instance): Preview
	local side = Look.box(
		"Picked",
		UDim2.fromOffset(PREVIEW_WIDTH, ROOM),
		UDim2.fromOffset(WIDTH - PREVIEW_WIDTH - 14, TOP),
		Ui.Colors.Panel,
		parent
	)
	Ui.chunky(side, 20, 4)
	local inner = PREVIEW_WIDTH - 20
	local scene =
		Look.scene(side, Vector2.new(inner, 172), Vector2.new(10, 10), { Color = CRATE_SKY, Rays = true, Stars = 22 })
	scene.Frame.Name = "Stage"
	local stand = Look.stand(scene.Frame)
	local holder = Look.box("Holder", UDim2.new(1, 0, 1, -14), UDim2.new(), nil, scene.Frame)
	local picture = CosmeticPicture.new(holder)

	local name = Ui.label({
		Name = "Name",
		Text = "",
		Size = UDim2.fromOffset(inner, 32),
		Position = UDim2.fromOffset(10, 188),
		Parent = side,
	})
	local half = (inner - 8) / 2
	local at = 225
	local rarityLabel = Look.chip(side, "Rarity", half, Vector2.new(10, at))
	local bonusLabel = Look.chip(side, "Bonus", half, Vector2.new(18 + half, at), function(props)
		return Ui.coin(props)
	end)
	bonusLabel.TextColor3 = Ui.Colors.Gold
	local aboutLabel = Look.chip(side, "About", inner, Vector2.new(10, at))
	local saving = Look.bar(side, "Shards for a crate", inner, Vector2.new(10, at - 4), SHARD)
	local chips = { side:FindFirstChild("Rarity"), side:FindFirstChild("Bonus"), side:FindFirstChild("About") }
	local barFrame = side:FindFirstChild("Shards for a crate")

	local state = Ui.label({
		Name = "State",
		Text = "",
		Size = UDim2.fromOffset(inner, 20),
		Position = UDim2.fromOffset(10, 266),
		Color = Ui.Colors.Soft,
		Parent = side,
	})
	local function button(key: string): TextButton
		local b = Ui.button({
			Name = key,
			Text = "",
			Size = UDim2.new(1, -20, 0, 60),
			Position = UDim2.new(0, 10, 1, -10),
			AnchorPoint = Vector2.new(0, 1),
			Parent = side,
		})
		return b
	end
	local action = button("Action")
	-- Shares the bottom with the other button: WEAR after a crate had a new skin, or
	-- the Robux price of a skin.
	local second = button("Second")
	second.Size = UDim2.new(0.5, -14, 0, 60)
	second.Visible = false

	return {
		Frame = side,
		Scene = scene,
		Stand = stand,
		Picture = picture,
		Name = name,
		State = state,
		Action = action,
		Second = second,
		Saving = saving,
		setFacts = function(rarity, bonus, about)
			local show = { rarity ~= nil, rarity ~= nil and bonus > 0, about ~= nil }
			for i, chip in chips do
				if chip and chip:IsA("Frame") then
					chip.Visible = show[i]
				end
			end
			-- Two facts share the row.
			local aboutChip = side:FindFirstChild("About")
			if aboutChip and aboutChip:IsA("Frame") then
				local both = rarity ~= nil
				aboutChip.Size = UDim2.fromOffset(if both then half else inner, 34)
				aboutChip.Position = UDim2.fromOffset(if both then 18 + half else 10, at)
				aboutLabel.Size = UDim2.new(1, -24, 0, 20)
			end
			if barFrame and barFrame:IsA("Frame") then
				barFrame.Visible = rarity == nil and about == nil
			end
			aboutLabel.Text = about or ""
			rarityLabel.Text = rarity or ""
			bonusLabel.Text = `+{bonus}% Coins`
			local look = if rarity then Config.Cosmetics.Rarities[rarity] else nil
			rarityLabel.TextColor3 = if look then look.Color:Lerp(WHITE, 0.2) else WHITE
		end,
		setSecond = function(text, color)
			local both = text ~= nil
			second.Visible = both
			second.Text = text or ""
			second.BackgroundColor3 = color or Ui.Colors.Info
			action.Size = if both then UDim2.new(0.5, -14, 0, 60) else UDim2.new(1, -20, 0, 60)
			action.Position = if both then UDim2.new(0.5, 4, 1, -10) else UDim2.new(0, 10, 1, -10)
		end,
	}
end

function CosmeticsController.init()
	local kind: Tab = "Crate"
	local rolling = false -- a crate is opening on screen
	local found: Cosmetics.Skin? = nil -- what the last crate had, while it is on show
	local shardsBack = 0
	local picked: Cosmetics.Item = Cosmetics.list("Skin")[1]
	local pages: { [string]: Page } = {}
	local tabs: { [string]: TextButton } = {}

	local frame = Look.box(
		"CosmeticsPanel",
		UDim2.fromOffset(WIDTH, HEIGHT),
		UDim2.fromScale(0.5, 0.5),
		Ui.Colors.Card,
		Ui.getScreen()
	)
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Active = true
	frame.Visible = false
	frame.ZIndex = 10
	Ui.chunky(frame, 24, 5)
	Ui.fit(frame)
	panel = frame

	local header = Look.header(frame, "Skin Stall", STALL, Ui.pickIcon)
	local shine = header:FindFirstChild("Shine")
	if shine and shine:IsA("Frame") then
		shine.Size = UDim2.fromOffset(290, 5) -- not behind the small words
	end
	local collected = Look.bar(header, "Collected", 170, Vector2.new(322, 4), Ui.Colors.Accent)
	local purse = Look.box("Shards", UDim2.fromOffset(150, 36), UDim2.new(1, -8, 0.5, 0), Look.Night, header)
	purse.AnchorPoint = Vector2.new(1, 0.5)
	Ui.corner(purse, 18)
	CosmeticIcons.shard({
		Size = 34,
		Position = UDim2.new(0, 5, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		Parent = purse,
	})
	local purseLabel = Look.leftLabel(purse, "Count", Vector2.new(100, 26), Vector2.new(43, 5), SHARD)
	Ui.button({
		Name = "Close",
		Text = "X",
		Size = UDim2.fromOffset(50, 50),
		Position = UDim2.new(1, -10, 0, 10),
		AnchorPoint = Vector2.new(1, 0),
		Color = Ui.Colors.Bad,
		Parent = frame,
	}).Activated
		:Connect(CosmeticsController.close)

	local odds, oddsPictures, tickOdds = buildOdds(frame)
	local preview = buildPreview(frame)
	local action, second = preview.Action, preview.Second

	local function refreshCrate()
		local price = Config.Cosmetics.CrateShards
		local short = price - shards()
		local canWear = found ~= nil and shardsBack == 0 and not isWorn(found)
		preview.setSecond(if canWear then "WEAR" else nil)
		action.BackgroundColor3 = if short > 0 then Ui.Colors.Bad else Ui.Colors.Good
		if found then
			local bonus = Cosmetics.coinBonus(found.Id)
			preview.Name.Text = found.DisplayName
			preview.setFacts(found.Rarity, bonus, if bonus > 0 then nil else "No bonus")
			preview.State.Text = if shardsBack > 0 then `You own this: {shardsBack} shards back` else "NEW SKIN!"
			action.Text = if canWear then "AGAIN" else `AGAIN: {price} SHARDS`
		else
			preview.Name.Text = "Star Crate"
			preview.setFacts(nil, 0, nil)
			preview.Saving.set(math.min(shards(), price), price)
			preview.State.Text = if short > 0
				then "Break shower meteors for shards"
				else "One random skin, or shards back"
			action.Text = `OPEN: {price} SHARDS`
		end
		tickOdds()
	end

	local function refresh()
		if rolling then
			return -- or the numbers would give away what is in the crate
		end
		purseLabel.Text = Ui.formatNumber(shards())
		for tabKind, tab in tabs do
			tab.BackgroundColor3 = if tabKind == kind then STALL else Ui.Colors.CardDeep
		end
		local items = Cosmetics.list(if kind == "Crate" then "Skin" else kind)
		local have = 0
		for _, item in items do
			have += if owns(item.Id) then 1 else 0
		end
		collected.set(have, #items)
		if kind == "Crate" then
			refreshCrate()
			return
		end
		preview.setSecond(if owns(picked.Id) then nil else robuxText(picked.Id), Ui.Colors.Accent)
		local page = pages[kind]
		for _, card in if page then page.cards else {} do
			local on, mine = card.item.Id == picked.Id, owns(card.item.Id)
			if Cosmetics.isExclusive(card.item.Id) then
				if mine and not card.button.Visible then
					card.draw() -- it may have been bought while this page was open
				end
				card.button.Visible = mine
			end
			Ui.stroke(card.button, if on then Ui.Colors.Gold else Ui.Colors.Outline, if on then 4 else 3)
			card.price.Visible = not mine
			card.owned.Visible = mine
			card.state.Text = if isWorn(card.item) then "ON" else "OWNED"
			card.state.TextColor3 = if isWorn(card.item) then Ui.Colors.Gold else Ui.Colors.Good
		end
		local bonus = Cosmetics.coinBonus(picked.Id)
		preview.Name.Text = picked.DisplayName
		preview.setFacts(Cosmetics.rarityOf(picked), bonus, if bonus > 0 then nil else describe(picked))
		if isWorn(picked) then
			preview.State.Text = "You have this on"
			action.Text = "TAKE OFF"
			action.BackgroundColor3 = GRAY
		elseif owns(picked.Id) then
			preview.State.Text = "You own this"
			action.Text = "WEAR"
			action.BackgroundColor3 = Ui.Colors.Info
		else
			local price = Cosmetics.price(picked)
			local short = price - shards()
			preview.State.Text = if short > 0
				then `{short} more shards: break shower meteors`
				else "New looks go on right away"
			action.Text = `{price} SHARDS`
			action.BackgroundColor3 = if short > 0 then Ui.Colors.Bad else Ui.Colors.Good
		end
	end

	local function show(item: Cosmetics.Item, plain: boolean?)
		preview.Scene.setColor(skyOf(item))
		preview.Scene.setRays(shines(item))
		preview.Stand.Visible = item.Kind ~= "Paint" -- the warehouse stands on its own lawn
		preview.Picture.show(item, plain)
	end

	local function pick(item: Cosmetics.Item)
		picked = item
		show(item)
		refresh()
	end

	local function showCrate()
		preview.Scene.setColor(CRATE_SKY)
		preview.Scene.setRays(true)
		preview.Stand.Visible = true
		preview.Picture.show("Crate")
	end

	-- Shakes the crate, then runs past skins, slower and slower, up to the one it had.
	local function playCrate(skin: Cosmetics.Skin)
		local total = Config.Cosmetics.CrateOpenTime
		local shake = total * 0.3
		local began = os.clock()
		local art = preview.Picture.Frame
		while os.clock() - began < shake do
			local t = (os.clock() - began) / shake
			art.Position = UDim2.fromOffset(math.sin(os.clock() * 42) * (2 + 7 * t), 0)
			RunService.RenderStepped:Wait()
		end
		art.Position = UDim2.new()
		local steps = 12
		local last = 0
		for i = 1, steps do
			local pass = math.random(1, #Cosmetics.Skins - 1)
			if pass >= last then
				pass += 1 -- never the same one twice in a row
			end
			last = pass
			show(Cosmetics.Skins[pass], true)
			-- The waits grow evenly and add up to the time that is left.
			task.wait((total - shake) * 2 * i / (steps * (steps + 1)))
		end
		show(skin)
		-- A flash in the color of its rarity.
		local flash =
			Look.box("Flash", UDim2.fromScale(1, 1), UDim2.new(), colorOf(skin):Lerp(WHITE, 0.6), preview.Scene.Frame)
		flash.ZIndex = 5
		Ui.corner(flash, 16)
		TweenService:Create(flash, TweenInfo.new(0.6), { BackgroundTransparency = 1 }):Play()
		Debris:AddItem(flash, 0.7)
	end

	local function buildPage(newKind: Cosmetics.Kind): Page
		local items = table.clone(Cosmetics.list(newKind))
		if newKind == "Skin" then
			for _, skin in Cosmetics.Exclusives do
				table.insert(items, skin)
			end
		end
		local list = Instance.new("ScrollingFrame")
		list.Name = newKind .. "Cards"
		list.Position = UDim2.fromOffset(10, TOP - 4)
		list.Size = UDim2.fromOffset(LIST_WIDTH + 6, ROOM + 8)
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
		-- Two rows fill the page. With more, half of the next one shows that it scrolls.
		local height = if #items > 2 * COLUMNS then 150 else math.floor((ROOM - GAP) / 2)
		local grid = Instance.new("UIGridLayout")
		grid.CellSize = UDim2.fromOffset(CARD_WIDTH, height)
		grid.CellPadding = UDim2.fromOffset(GAP, GAP)
		grid.SortOrder = Enum.SortOrder.LayoutOrder
		grid.Parent = list
		local cards: { Card } = {}
		for i, item in items do
			local card = buildCard(list, item, i, height)
			table.insert(cards, card)
			card.button.Activated:Connect(function()
				pick(item)
			end)
		end
		return { list = list, cards = cards }
	end

	-- One picture per frame, so opening a tab doesn't make a hitch.
	local function drawAll(newKind: Tab, draws: { () -> () })
		task.spawn(function()
			for _, drawOne in draws do
				if kind ~= newKind or not frame.Visible then
					return
				end
				drawOne()
				RunService.RenderStepped:Wait()
			end
		end)
	end

	local function showKind(newKind: Tab)
		if rolling then
			return
		end
		kind = newKind
		odds.Visible = newKind == "Crate"
		for pageKind, page in pages do
			page.list.Visible = pageKind == newKind
		end
		if newKind == "Crate" then
			found = nil
			showCrate()
			refresh()
			drawAll(newKind, oddsPictures)
			return
		end
		local page = pages[newKind]
		if page == nil then
			page = buildPage(newKind)
			pages[newKind] = page
		end
		page.list.CanvasPosition = Vector2.zero
		local start = page.cards[1].item
		for _, card in page.cards do
			if isWorn(card.item) then
				start = card.item -- start on the one you have on
			end
		end
		pick(start)
		local draws = {}
		for _, card in page.cards do
			if card.button.Visible then
				table.insert(draws, card.draw)
			end
		end
		drawAll(newKind, draws)
	end

	local tabWidth = (WIDTH - 28 - (#TABS - 1) * GAP) / #TABS
	for i, tab in TABS do
		local button =
			Look.tab(frame, tab.Kind, tab.Text, tabWidth, Vector2.new(14 + (i - 1) * (tabWidth + GAP), 70), tab.Icon)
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
		preview.setSecond(nil)
		action.Text = "OPENING..."
		action.BackgroundColor3 = GRAY
		local ok, message, skinId, back = ask("OpenCrate")
		local skin = if ok and typeof(skinId) == "string" then Cosmetics.skin(skinId) else nil
		if skin then
			showCrate()
			preview.Name.Text = "Star Crate"
			preview.setFacts(nil, 0, "What will it be?")
			preview.State.Text = ""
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
			if ok and what == "Buy" then
				BuySound.bought()
			end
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

	-- Turn what is on show while the screen is open.
	RunService.RenderStepped:Connect(function()
		if frame.Visible then
			preview.Picture.turn(os.clock())
		end
	end)
	refresh()
end

return CosmeticsController
