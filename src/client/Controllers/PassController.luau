--!strict
--[[
	PassController: the game pass shop screen.

	Shows the passes and the products from Config as cards side by side, in a section
	for each kind. A computer shows everything at once. Phones fit three cards in a row,
	or two when held upright, and have a button for every section at the top. The buttons only ask the server,
	which opens Roblox's own purchase window (PassService). Prices are read from
	Roblox, so what players see is what they pay, also where Roblox sets a lower
	price for their country. Anything without an id says "Opening soon", or
	"Try free" in Studio.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Passes = require(ReplicatedStorage.Shared.Passes)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local StarterController = require(script.Parent.StarterController)
local CosmeticIcons = require(script.Parent.Parent.CosmeticIcons)
local Look = require(script.Parent.Parent.Look)
local RobuxPrice = require(script.Parent.Parent.RobuxPrice)
local Ui = require(script.Parent.Parent.Ui)
local UiSound = require(script.Parent.Parent.UiSound)

local player = Players.LocalPlayer

local PassController = {}

local FULL = 1100 -- the window with everything side by side
local WIDE, NARROW = 700, 500 -- with three and with two cards in a row
local MAX_HEIGHT = 664
local LIST_TOP, TABS_HEIGHT = 70, 54
local GAP, PAD = 10, 10
local HEADING = 40 -- the colored strip on top of a section
local PICTURE_HEIGHT, CARD_HEIGHT = 84, 226
local BANNER_HEIGHT = 108
local SCROLL_INFO = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local AMBER = Color3.fromRGB(196, 124, 20)
local GREEN = Color3.fromRGB(40, 140, 82)
local BLUE = Color3.fromRGB(44, 104, 178)
local TEAL = Color3.fromRGB(24, 134, 128)
local GOLD = Color3.fromRGB(186, 134, 20)
local PICTURES: { [string]: string } = {
	FasterSprint = "Speed",
	AutoMine = "PickSteel",
	VIP = "Crown",
	Teleport = "Warp",
	PocketBeacon = "Radio",
	DoubleOre = "Shard",
	CoinsSmall = "CoinPouch",
	CoinsMedium = "CoinChest",
	CoinsLarge = "CoinVault",
	CoinBoost = "DoubleCoins",
	MeteorShower = "Meteor",
	StarterBundle = "Gift",
}

local panel: Frame? = nil
local arrange: () -> () = function() end
local prices: { [number]: string } = {}
local refreshers: { () -> () } = {}

local function refreshAll()
	for _, refresh in refreshers do
		refresh()
	end
end

function PassController.open()
	if panel then
		arrange()
		Ui.setOpen(panel, true)
		refreshAll()
	end
end

function PassController.close()
	if panel then
		Ui.setOpen(panel, false)
	end
end

-- Asks Roblox for a price until it answers, then redraws.
local function loadPrice(id: number, infoType: Enum.InfoType)
	RobuxPrice.load(id, infoType, function(price)
		prices[id] = `{price} Robux`
		refreshAll()
	end)
end

type Offer = { Key: string, Id: number, DisplayName: string, Description: string, Color: Color3 }
type CardOptions = {
	Offer: Offer,
	Describe: () -> string,
	Owned: (() -> boolean)?,
	Look: (() -> ())?, -- opens a window of its own instead of buying
	Banner: boolean?, -- lies down: the picture at the left and the button at the right
}

local function addWords(card: Frame, name: string, height: number, color: Color3, align: Enum.TextXAlignment): TextLabel
	local label = Ui.label({
		Name = name,
		Text = "",
		Size = UDim2.new(1, -16, 0, height),
		Position = UDim2.fromOffset(8, 0),
		Color = color,
		Parent = card,
	})
	label.TextXAlignment = align
	Ui.outline(label)
	return label
end

local function addCard(parent: Instance, options: CardOptions): Frame
	local offer, look = options.Offer, options.Look
	local card = Instance.new("Frame")
	card.Name = offer.Key
	card.BackgroundColor3 = Ui.Colors.CardDeep:Lerp(offer.Color, 0.16)
	card.Parent = parent
	Ui.chunky(card, 14, 3)
	local picture = Look.box("Picture", UDim2.new(1, -16, 0, PICTURE_HEIGHT), UDim2.fromOffset(8, 8), nil, card)
	picture.BackgroundTransparency = 0
	Ui.tile(picture, offer.Color:Lerp(Ui.Colors.Well, 0.45))
	Ui.picture(PICTURES[offer.Key] or "Coin", {
		Size = 74,
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = picture,
	}, Ui.coin)
	local tick = Ui.picture("Tick", {
		Size = 28,
		Position = UDim2.new(1, -4, 0, 4),
		AnchorPoint = Vector2.new(1, 0),
		Parent = picture,
	}, CosmeticIcons.tick)
	tick.ZIndex = 2

	local align = if options.Banner then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center
	local name = addWords(card, "Name", 27, offer.Color:Lerp(Ui.Colors.Text, 0.35), align)
	name.Text = offer.DisplayName
	local description = addWords(card, "Description", 44, Ui.Colors.Soft, align)
	description.TextWrapped = true
	description.TextScaled = false
	description.TextSize = 19
	local button = Ui.button({
		Name = "Buy",
		Text = "",
		Size = UDim2.new(1, -16, 0, 46),
		Position = UDim2.new(0.5, 0, 1, -8),
		AnchorPoint = Vector2.new(0.5, 1),
		Color = Ui.Colors.Good,
		Parent = card,
	})
	if options.Banner then
		picture.Size = UDim2.new(0.26, 0, 1, -16)
		name.Position, name.Size = UDim2.new(0.26, 22, 0, 14), UDim2.new(0.42, -26, 0, 28)
		description.Position, description.Size = UDim2.new(0.26, 22, 0, 46), UDim2.new(0.42, -26, 0, 48)
		button.AnchorPoint = Vector2.new(1, 0.5)
		button.Position, button.Size = UDim2.new(1, -12, 0.5, 0), UDim2.new(0.32, -12, 0, 52)
	else
		name.Position = UDim2.fromOffset(8, PICTURE_HEIGHT + 12)
		description.Position = UDim2.fromOffset(8, PICTURE_HEIGHT + 39)
	end
	button.Activated:Connect(function()
		if look then
			look()
		elseif offer.Id ~= 0 or RunService:IsStudio() then
			Remotes.get().BuyPass:FireServer(offer.Key)
		else
			UiSound.play("Bad") -- opening soon
		end
	end)

	table.insert(refreshers, function()
		description.Text = options.Describe()
		local live = offer.Id ~= 0
		local studio = RunService:IsStudio()
		local owned = options.Owned ~= nil and options.Owned()
		tick.Visible = owned
		if look then
			button.Text = "Look inside"
			button.BackgroundColor3 = Ui.Colors.Info
		elseif owned then
			button.Text = if live then "Owned" else "On (tap to stop)"
			button.BackgroundColor3 = Ui.Colors.Off
		elseif live then
			button.Text = prices[offer.Id] or "Buy"
			button.BackgroundColor3 = Ui.Colors.Good
		else
			button.Text = if studio then "Try free (Studio)" else "Opening soon"
			button.BackgroundColor3 = if studio then Ui.Colors.Accent else Ui.Colors.Off
		end
	end)
	return card
end

local function income(): number
	local value = player:GetAttribute("RefineryIncome")
	return if typeof(value) == "number" then value else 0
end

type Section = { Frame: Frame, Cards: { Frame } }

-- A panel with a colored strip that says what kind of thing is in it.
local function addSection(parent: Instance, title: string, color: Color3): Section
	local frame = Instance.new("Frame")
	frame.Name = title
	frame.BackgroundColor3 = Ui.Colors.Panel
	frame.Parent = parent
	Ui.chunky(frame, 14, 3)
	local strip = Look.box("Heading", UDim2.new(1, -12, 0, HEADING - 6), UDim2.fromOffset(6, 6), color, frame)
	Ui.chunky(strip, 10, 2)
	local words = Ui.label({
		Name = "Title",
		Text = title,
		Size = UDim2.new(1, -20, 0, 24),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = strip,
	})
	Ui.outline(words)
	return { Frame = frame, Cards = {} }
end

-- Puts a section and its cards in place, and gives its height. A last row that isn't
-- full shares the width.
local function placeSection(
	section: Section,
	x: number,
	y: number,
	width: number,
	columns: number,
	tall: number
): number
	local inner = width - 2 * PAD
	local count = #section.Cards
	for i, card in section.Cards do
		local row = math.floor((i - 1) / columns)
		local inRow = math.min(columns, count - row * columns)
		local wide = math.floor((inner - (inRow - 1) * GAP) / inRow)
		card.Size = UDim2.fromOffset(wide, tall)
		card.Position = UDim2.fromOffset(PAD + (i - 1 - row * columns) * (wide + GAP), HEADING + 8 + row * (tall + GAP))
	end
	local height = HEADING + 8 + math.ceil(count / columns) * (tall + GAP) - GAP + PAD
	section.Frame.Position = UDim2.fromOffset(x, y)
	section.Frame.Size = UDim2.fromOffset(width, height)
	return height
end

local function build(frame: Frame)
	local list = Instance.new("ScrollingFrame")
	list.Name = "List"
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 8
	list.ScrollBarImageColor3 = Ui.Colors.Gold
	list.Parent = frame

	-- The Starter Bundle comes first while it can be bought. Everything else moves up
	-- when it can't.
	local once = addSection(list, "Only once", TEAL)
	table.insert(
		once.Cards,
		addCard(once.Frame, {
			Offer = Config.StarterBundle,
			Banner = true,
			Describe = function()
				return Config.StarterBundle.Description
			end,
			Look = function()
				PassController.close()
				StarterController.open()
			end,
		})
	)

	local forever = addSection(list, "Passes: yours forever", AMBER)
	for _, pass in Config.GamePasses do
		table.insert(
			forever.Cards,
			addCard(forever.Frame, {
				Offer = pass,
				Describe = function()
					return pass.Description
				end,
				Owned = function()
					return Passes.has(player, pass.Key)
				end,
			})
		)
		if pass.Id ~= 0 then
			loadPrice(pass.Id, Enum.InfoType.GamePass)
		end
		player:GetAttributeChangedSignal(Passes.attribute(pass.Key)):Connect(refreshAll)
	end

	local boosts = addSection(list, "Boosts", GREEN)
	local events = addSection(list, "Events", BLUE)
	local coins = addSection(list, "Coin packs", GOLD)
	for _, product in Config.Products do
		local section = if product.Kind == "Coins" then coins elseif product.Kind == "Boost" then boosts else events
		table.insert(
			section.Cards,
			addCard(section.Frame, {
				Offer = product,
				Describe = function()
					-- Always the exact number of Coins, before anyone pays.
					return if product.Kind == "Coins"
						then `{Ui.formatNumber(Passes.packCoins(product, income()))} Coins for you`
						else product.Description
				end,
			})
		)
		if product.Id ~= 0 then
			loadPrice(product.Id, Enum.InfoType.Product)
		end
	end

	-- One button for each section, which scrolls to it.
	local tabs: { TextButton } = {}
	for _, tab in
		{
			{ Text = "Passes", Icon = "Crown", Color = AMBER, Section = forever },
			{ Text = "Boosts", Icon = "DoubleCoins", Color = GREEN, Section = boosts },
			{ Text = "Events", Icon = "Meteor", Color = BLUE, Section = events },
			{ Text = "Coins", Icon = "CoinChest", Color = GOLD, Section = coins },
		}
	do
		local button = Look.tab(frame, tab.Text, tab.Text, 100, Vector2.zero, Look.icon(tab.Icon))
		button.BackgroundColor3 = tab.Color
		button.Activated:Connect(function()
			local down = tab.Section.Frame.AbsolutePosition.Y - list.AbsolutePosition.Y
			TweenService:Create(list, SCROLL_INFO, { CanvasPosition = list.CanvasPosition + Vector2.new(0, down) })
				:Play()
		end)
		table.insert(tabs, button)
	end

	arrange = function()
		local room = Ui.getScreen().AbsoluteSize / Ui.getScale() - Vector2.new(24, 24)
		local all = room.X >= FULL and room.Y >= 560
		local columns = if all then #Config.GamePasses elseif room.X >= WIDE then 3 else 2
		local width = if all then FULL elseif columns == 3 then WIDE else NARROW
		frame.Size = UDim2.fromOffset(width, math.clamp(room.Y, 320, MAX_HEIGHT))
		Ui.refit(frame)
		local top = LIST_TOP + (if all then 0 else TABS_HEIGHT)
		list.Position = UDim2.fromOffset(14, top)
		list.Size = UDim2.new(1, -28, 1, -top - 12)

		local tabWidth = math.floor((width - 28 - (#tabs - 1) * 8) / #tabs)
		for i, button in tabs do
			button.Visible = not all
			button.Size = UDim2.fromOffset(tabWidth, 44)
			button.Position = UDim2.fromOffset(14 + (i - 1) * (tabWidth + 8), LIST_TOP)
		end

		local inner = width - 28 - 14 -- leaves room for the scroll bar
		local y = 3
		once.Frame.Visible = StarterController.isOffered()
		if once.Frame.Visible then
			y += placeSection(once, 3, y, inner, 1, BANNER_HEIGHT) + GAP
		end
		y += placeSection(forever, 3, y, inner, columns, CARD_HEIGHT) + GAP
		if all then
			-- The other sections share one row, each as wide as its cards need.
			local row = { boosts, events, coins }
			local cards = #boosts.Cards + #events.Cards + #coins.Cards
			local spare = inner - (#row - 1) * GAP - #row * (2 * PAD) - (cards - #row) * GAP
			local wide = math.floor(spare / cards)
			local x, tall = 3, 0
			for _, section in row do
				local count = #section.Cards
				local across = count * wide + (count - 1) * GAP + 2 * PAD
				tall = math.max(tall, placeSection(section, x, y, across, count, CARD_HEIGHT))
				x += across + GAP
			end
			y += tall
		else
			local half = math.floor((inner - GAP) / 2)
			local left = placeSection(boosts, 3, y, half, 1, CARD_HEIGHT)
			y += math.max(left, placeSection(events, 3 + half + GAP, y, half, 1, CARD_HEIGHT)) + GAP
			y += placeSection(coins, 3, y, inner, columns, CARD_HEIGHT)
		end
		list.CanvasSize = UDim2.fromOffset(0, y + 4)
	end
	player:GetAttributeChangedSignal("StarterOffer"):Connect(arrange)
	Ui.onScaled(arrange)
	arrange()

	player:GetAttributeChangedSignal("RefineryIncome"):Connect(function()
		if frame.Visible then
			refreshAll()
		end
	end)
	refreshAll()
end

function PassController.init()
	local frame = Instance.new("Frame")
	frame.Name = "PassPanel"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromOffset(WIDE, MAX_HEIGHT)
	frame.BackgroundColor3 = Ui.Colors.Card
	frame.Active = true -- taps on the panel must not swing the pickaxe
	frame.Visible = false
	frame.ZIndex = 10
	frame.Parent = Ui.getScreen()
	Ui.chunky(frame, 24, 5)
	Ui.fit(frame)
	panel = frame

	Look.header(frame, "Game Pass Shop", AMBER, Ui.crownIcon)
	Ui.button({
		Name = "Close",
		Text = "X",
		Size = UDim2.fromOffset(50, 50),
		Position = UDim2.new(1, -12, 0, 10),
		AnchorPoint = Vector2.new(1, 0),
		Color = Ui.Colors.Bad,
		Parent = frame,
	}).Activated
		:Connect(PassController.close)
	build(frame)
end

return PassController
