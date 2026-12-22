--!strict
--[[
	PassController: the game pass shop screen.

	Lists the passes and the products from Config. The buttons only ask the server,
	which opens Roblox's own purchase window (PassService). Prices are read from
	Roblox, so what players see is what they pay, also where Roblox sets a lower
	price for their country. Anything without an id says "Opening soon", or
	"Try free" in Studio.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Passes = require(ReplicatedStorage.Shared.Passes)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local StarterController = require(script.Parent.StarterController)
local Look = require(script.Parent.Parent.Look)
local RobuxPrice = require(script.Parent.Parent.RobuxPrice)
local Ui = require(script.Parent.Parent.Ui)
local UiSound = require(script.Parent.Parent.UiSound)

local player = Players.LocalPlayer

local PassController = {}

-- Tall enough that the second heading shows, so players see there is more below.
local WIDTH, HEIGHT = 600, 512
local ROW_WIDTH, ROW_HEIGHT, GAP = 556, 60, 9
local BUTTON_WIDTH = 168
local PICTURES: { [string]: string } = {
	FasterSprint = "Speed",
	AutoMine = "PickSteel",
	VIP = "Crown",
	Teleport = "Warp",
	PocketBeacon = "Radio",
	DoubleOre = "Shard",
	CoinsMedium = "Crate",
	CoinsLarge = "Lock",
	CoinBoost = "Clock",
	MeteorShower = "Meteor",
	StarterBundle = "Gift",
}

local panel: Frame? = nil
local prices: { [number]: string } = {}
local refreshers: { () -> () } = {}

local function refreshAll()
	for _, refresh in refreshers do
		refresh()
	end
end

function PassController.open()
	if panel then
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

local function addText(
	parent: Instance,
	name: string,
	value: string,
	height: number,
	y: number,
	color: Color3?
): TextLabel
	local label = Ui.label({
		Name = name,
		Text = value,
		Size = UDim2.new(1, -28, 0, height),
		Position = UDim2.fromOffset(16, y),
		Color = color,
		Parent = parent,
	})
	label.TextXAlignment = Enum.TextXAlignment.Left
	Ui.outline(label)
	return label
end

type Offer = { Key: string, Id: number, DisplayName: string, Description: string, Color: Color3 }

-- `look` is for an offer with a window of its own: the button opens that instead of buying.
local function addRow(
	parent: Instance,
	y: number,
	offer: Offer,
	describe: () -> string,
	owned: () -> boolean,
	look: (() -> ())?
)
	local card = Instance.new("Frame")
	card.Name = offer.Key
	card.Size = UDim2.fromOffset(ROW_WIDTH, ROW_HEIGHT)
	card.Position = UDim2.fromOffset(3, y)
	card.BackgroundColor3 = Ui.Colors.CardDeep:Lerp(offer.Color, 0.14)
	card.Parent = parent
	Ui.chunky(card, 14, 3)
	local spot = Look.box("Spot", UDim2.fromOffset(48, 46), UDim2.fromOffset(7, 7), Ui.Colors.Well, card)
	Ui.tile(spot, offer.Color:Lerp(Ui.Colors.Well, 0.3))
	Ui.picture(PICTURES[offer.Key] or "Coin", {
		Size = 40,
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = spot,
	}, Ui.coin)

	local name = addText(card, "Name", offer.DisplayName, 26, 6, offer.Color:Lerp(Ui.Colors.Text, 0.3))
	name.Size = UDim2.new(1, -BUTTON_WIDTH - 90, 0, name.Size.Y.Offset)
	name.Position += UDim2.fromOffset(50, 0)
	local description = addText(card, "Description", "", 19, 34, Ui.Colors.Soft)
	description.Size = UDim2.new(1, -BUTTON_WIDTH - 90, 0, description.Size.Y.Offset)
	description.Position += UDim2.fromOffset(50, 0)
	local button = Ui.button({
		Name = "Buy",
		Text = "",
		Size = UDim2.fromOffset(BUTTON_WIDTH, 44),
		Position = UDim2.new(1, -8, 0.5, 0),
		AnchorPoint = Vector2.new(1, 0.5),
		Color = Ui.Colors.Good,
		Parent = card,
	})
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
		description.Text = describe()
		local live = offer.Id ~= 0
		local studio = RunService:IsStudio()
		if look then
			button.Text = "Look inside"
			button.BackgroundColor3 = Ui.Colors.Info
		elseif owned() then
			button.Text = if live then "Owned" else "On (tap to stop)"
			button.BackgroundColor3 = Color3.fromRGB(104, 112, 130)
		elseif live then
			button.Text = prices[offer.Id] or "Buy"
			button.BackgroundColor3 = Ui.Colors.Good
		else
			button.Text = if studio then "Try free (Studio)" else "Opening soon"
			button.BackgroundColor3 = if studio then Ui.Colors.Accent else Color3.fromRGB(104, 112, 130)
		end
	end)
end

local function income(): number
	local value = player:GetAttribute("RefineryIncome")
	return if typeof(value) == "number" then value else 0
end

local function build(frame: Frame)
	local list = Instance.new("ScrollingFrame")
	list.Name = "List"
	list.Position = UDim2.fromOffset(14, 70)
	list.Size = UDim2.new(1, -28, 1, -84)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 8
	list.ScrollBarImageColor3 = Ui.Colors.Gold
	list.Parent = frame

	-- The Starter Bundle comes first while it can be bought. Everything else moves up
	-- when it can't.
	local bundle = Instance.new("Frame")
	bundle.Name = "Bundle"
	bundle.Size = UDim2.new(1, 0, 0, 38 + ROW_HEIGHT + GAP + 10)
	bundle.BackgroundTransparency = 1
	bundle.Parent = list
	addText(bundle, "Heading", "Only once", 28, 4, Ui.Colors.Gold)
	addRow(bundle, 42, Config.StarterBundle, function()
		return Config.StarterBundle.Description
	end, function()
		return false
	end, function()
		PassController.close()
		StarterController.open()
	end)
	local rest = Instance.new("Frame")
	rest.Name = "Rest"
	rest.BackgroundTransparency = 1
	rest.Parent = list

	local y = 4
	local function heading(value: string)
		addText(rest, "Heading", value, 28, y, Ui.Colors.Gold)
		y += 38
	end
	local function nextRow(): number
		local top = y
		y += ROW_HEIGHT + GAP
		return top
	end

	heading("Keep forever")
	for _, pass in Config.GamePasses do
		addRow(rest, nextRow(), pass, function()
			return pass.Description
		end, function()
			return Passes.has(player, pass.Key)
		end)
		if pass.Id ~= 0 then
			loadPrice(pass.Id, Enum.InfoType.GamePass)
		end
		player:GetAttributeChangedSignal(Passes.attribute(pass.Key)):Connect(refreshAll)
	end
	y += 6

	heading("Boosts and Coins")
	for _, product in Config.Products do
		addRow(rest, nextRow(), product, function()
			-- Always the exact number of Coins, before anyone pays.
			return if product.Kind == "Coins"
				then `{Ui.formatNumber(Passes.packCoins(product, income()))} Coins for you`
				else product.Description
		end, function()
			return false
		end)
		if product.Id ~= 0 then
			loadPrice(product.Id, Enum.InfoType.Product)
		end
	end
	rest.Size = UDim2.new(1, 0, 0, y)

	local function placeRest()
		bundle.Visible = StarterController.isOffered()
		local top = if bundle.Visible then bundle.Size.Y.Offset else 0
		rest.Position = UDim2.fromOffset(0, top)
		list.CanvasSize = UDim2.fromOffset(0, top + y)
	end
	player:GetAttributeChangedSignal("StarterOffer"):Connect(placeRest)
	placeRest()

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
	frame.Size = UDim2.fromOffset(WIDTH, HEIGHT)
	frame.BackgroundColor3 = Ui.Colors.Card
	frame.Active = true -- taps on the panel must not swing the pickaxe
	frame.Visible = false
	frame.ZIndex = 10
	frame.Parent = Ui.getScreen()
	Ui.chunky(frame, 24, 5)
	Ui.fit(frame)
	panel = frame

	Look.header(frame, "Game Pass Shop", Color3.fromRGB(196, 124, 20), Ui.crownIcon)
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
