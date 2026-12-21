--!strict
--[[
	PassController: the game pass shop screen.

	Lists the passes and the products from Config. The buttons only ask the server,
	which opens Roblox's own purchase window (PassService). Prices are read from
	Roblox, so what players see is what they pay, also where Roblox sets a lower
	price for their country. Anything without an id says "Opening soon", or
	"Try free" in Studio.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Passes = require(ReplicatedStorage.Shared.Passes)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Ui = require(script.Parent.Parent.Ui)

local player = Players.LocalPlayer

local PassController = {}

local WIDTH, HEIGHT = 660, 540
local CARD_WIDTH, CARD_HEIGHT, GAP = 304, 132, 12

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
		panel.Visible = true
		refreshAll()
	end
end

function PassController.close()
	if panel then
		panel.Visible = false
	end
end

-- Asks Roblox for a price until it answers, then redraws.
local function loadPrice(id: number, infoType: Enum.InfoType)
	task.spawn(function()
		for try = 1, 5 do
			local ok, info = pcall(function()
				return MarketplaceService:GetProductInfoAsync(id, infoType)
			end)
			if ok and info and typeof(info.PriceInRobux) == "number" then
				prices[id] = `{info.PriceInRobux} Robux`
				refreshAll()
				return
			end
			task.wait(try * 4)
		end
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

local function addCard(
	parent: Instance,
	x: number,
	y: number,
	offer: Offer,
	describe: () -> string,
	owned: () -> boolean
)
	local card = Instance.new("Frame")
	card.Name = offer.Key
	card.Size = UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT)
	card.Position = UDim2.fromOffset(x, y)
	card.BackgroundColor3 = Ui.Colors.Well
	card.Parent = parent
	Ui.corner(card, 18)
	Ui.stroke(card, offer.Color, 3)

	addText(card, "Name", offer.DisplayName, 28, 10, offer.Color)
	local description = addText(card, "Description", "", 20, 42, Ui.Colors.Soft)
	local button = Ui.button({
		Name = "Buy",
		Text = "",
		Size = UDim2.new(1, -28, 0, 50),
		Position = UDim2.new(0, 14, 1, -60),
		Color = Ui.Colors.Good,
		Parent = card,
	})
	button.Activated:Connect(function()
		if offer.Id ~= 0 or RunService:IsStudio() then
			Remotes.get().BuyPass:FireServer(offer.Key)
		end
	end)

	table.insert(refreshers, function()
		description.Text = describe()
		local live = offer.Id ~= 0
		local studio = RunService:IsStudio()
		if owned() then
			button.Text = if live then "Owned" else "On (tap to stop)"
			button.BackgroundColor3 = Ui.Colors.Card
		elseif live then
			button.Text = prices[offer.Id] or "Buy"
			button.BackgroundColor3 = Ui.Colors.Good
		else
			button.Text = if studio then "Try free (Studio)" else "Opening soon"
			button.BackgroundColor3 = if studio then Ui.Colors.Accent else Ui.Colors.CardDeep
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
	list.Position = UDim2.fromOffset(14, 78)
	list.Size = UDim2.new(1, -28, 1, -92)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 8
	list.ScrollBarImageColor3 = Ui.Colors.Gold
	list.Parent = frame

	local y = 4
	local function heading(value: string)
		addText(list, "Heading", value, 28, y, Ui.Colors.Gold)
		y += 38
	end
	-- Two cards to a row.
	local function place(i: number): (number, number)
		local column, row = (i - 1) % 2, (i - 1) // 2
		return 3 + column * (CARD_WIDTH + GAP), y + row * (CARD_HEIGHT + GAP)
	end

	heading("Keep forever")
	for i, pass in Config.GamePasses do
		local x, top = place(i)
		addCard(list, x, top, pass, function()
			return pass.Description
		end, function()
			return Passes.has(player, pass.Key)
		end)
		if pass.Id ~= 0 then
			loadPrice(pass.Id, Enum.InfoType.GamePass)
		end
		player:GetAttributeChangedSignal(Passes.attribute(pass.Key)):Connect(refreshAll)
	end
	y += math.ceil(#Config.GamePasses / 2) * (CARD_HEIGHT + GAP) + 6

	heading("Boosts and Coins")
	for i, product in Config.Products do
		local x, top = place(i)
		addCard(list, x, top, product, function()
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
	y += math.ceil(#Config.Products / 2) * (CARD_HEIGHT + GAP)
	list.CanvasSize = UDim2.fromOffset(0, y)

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
	Ui.corner(frame, 24)
	Ui.stroke(frame, Ui.Colors.Outline, 5)
	Ui.shade(frame, 0.72)
	panel = frame

	local title = addText(frame, "Title", "Game Pass Shop", 44, 16, Ui.Colors.Gold)
	title.Size = UDim2.new(1, -110, 0, 44)
	Ui.button({
		Name = "Close",
		Text = "X",
		Size = UDim2.fromOffset(54, 54),
		Position = UDim2.new(1, -12, 0, 12),
		AnchorPoint = Vector2.new(1, 0),
		Color = Ui.Colors.Bad,
		Parent = frame,
	}).Activated
		:Connect(PassController.close)
	build(frame)
end

return PassController
