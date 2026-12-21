--!strict
--[[
	CosmeticsController: the Skin Stall screen.

	Three tabs (skins, trails, paint). Cards on the left, a big preview of the picked
	one on the right, with one button that buys it, puts it on or takes it off. Only
	asks the server (CosmeticService); what you own and wear comes back as Attributes.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SkinFinish = require(ReplicatedStorage.Shared.SkinFinish)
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

local TABS: { { Kind: Cosmetics.Kind, Text: string } } = {
	{ Kind = "Skin", Text = "Skins" },
	{ Kind = "Trail", Text = "Trails" },
	{ Kind = "Paint", Text = "Paint" },
}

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
	local skin = Cosmetics.skin(item.Id)
	return if skin then Config.Cosmetics.Rarities[skin.Rarity].Color else PLAIN
end

local function describe(item: Cosmetics.Item): string
	local skin = Cosmetics.skin(item.Id)
	if skin then
		local bonus = Cosmetics.coinBonus(skin.Id)
		return if bonus > 0 then `{skin.Rarity}: +{bonus}% Coins while worn` else `{skin.Rarity}: just for looks`
	end
	return if item.Kind == "Trail" then "Follows every swing" else "Colors your whole warehouse"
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

local function drawSkin(parent: Instance, skin: Cosmetics.Skin)
	local art = box(parent, UDim2.fromScale(0.5, 0.5), UDim2.fromScale(1, 1), Color3.new())
	art.BackgroundTransparency = 1
	art.Rotation = 40
	local function piece(x: number, y: number, w: number, h: number, color: Color3, turn: number?)
		local f = box(art, UDim2.fromScale(x, y), UDim2.fromScale(w, h), color, turn)
		Ui.corner(f, 4)
		Ui.stroke(f, Ui.Colors.Outline, 2)
	end
	piece(0.5, 0.56, 0.13, 0.86, skin.Grip)
	piece(0.5, 0.93, 0.18, 0.13, skin.Glow)
	piece(0.24, 0.24, 0.44, 0.17, skin.Body, -24)
	piece(0.76, 0.24, 0.44, 0.17, skin.Body, 24)
	piece(0.5, 0.17, 0.26, 0.22, skin.Glow)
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
	piece(0.5, 0.5, 0.34, 0.05, paint.Trim)
	piece(0.5, 0.9, 0.88, 0.05, paint.Trim)
end

local function draw(parent: Instance, item: Cosmetics.Item)
	local skin, trail, paint = Cosmetics.skin(item.Id), Cosmetics.trail(item.Id), Cosmetics.paint(item.Id)
	if skin then
		drawSkin(parent, skin)
	elseif trail then
		drawTrail(parent, trail)
	elseif paint then
		drawPaint(parent, paint)
	end
end

-- The screen ----------------------------------------------------------------------

type Card = { button: TextButton, state: TextLabel, item: Cosmetics.Item }

function CosmeticsController.init()
	local kind: Cosmetics.Kind = "Skin"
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
	panel = frame

	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, -92, 0, 58)
	header.Position = UDim2.fromOffset(10, 10)
	header.BackgroundColor3 = STALL
	header.Parent = frame
	Ui.chunky(header, 18, 3)
	Ui.label({
		Name = "Title",
		Text = "Skin Stall",
		Size = UDim2.new(0.5, 0, 0, 38),
		Position = UDim2.fromOffset(18, 10),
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
	local art = Instance.new("Frame")
	art.Name = "Art"
	art.AnchorPoint = Vector2.new(0.5, 0.5)
	art.Position = UDim2.fromScale(0.5, 0.5)
	art.Size = UDim2.fromOffset(230, 160)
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

	local function refresh()
		purseLabel.Text = Ui.formatNumber(shards())
		for _, card in cards do
			local on = card.item.Id == picked.Id
			Ui.stroke(card.button, if on then Color3.new(1, 1, 1) else Ui.Colors.Outline, 3)
			card.state.Text = if isWorn(card.item)
				then "ON"
				elseif owns(card.item.Id) then "OWNED"
				else `{Cosmetics.price(card.item)} shards`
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
		for tabKind, tab in tabs do
			tab.BackgroundColor3 = if tabKind == kind then STALL else GRAY
		end
	end

	local function pick(item: Cosmetics.Item)
		picked = item
		stage.BackgroundColor3 = colorOf(item):Lerp(Ui.Colors.Outline, 0.35)
		art:ClearAllChildren()
		local skin = Cosmetics.skin(item.Id)
		local shown = skin ~= nil and showModel(skin)
		view.Visible = shown
		if not shown then
			draw(art, item)
		end
		refresh()
	end

	local function showKind(newKind: Cosmetics.Kind)
		kind = newKind
		for _, card in cards do
			card.button:Destroy()
		end
		table.clear(cards)
		local first: Cosmetics.Item? = nil
		for i, item in Cosmetics.list(newKind) do
			local button = Instance.new("TextButton")
			button.Name = item.Id
			button.Text = ""
			button.LayoutOrder = i
			button.BackgroundColor3 = colorOf(item):Lerp(Ui.Colors.CardDeep, 0.4)
			button.Parent = list
			Ui.chunky(button, 14, 3)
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
				Position = UDim2.new(0, 6, 0, 71),
				Parent = button,
			})
			local state = Ui.label({
				Name = "State",
				Text = "",
				Size = UDim2.new(1, -12, 0, 18),
				Position = UDim2.new(0, 6, 0, 94),
				Parent = button,
			})
			table.insert(cards, { button = button, state = state, item = item })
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
	action.Activated:Connect(function()
		if busy then
			return
		end
		busy = true
		local ask = if isWorn(picked) then "TakeOff" elseif owns(picked.Id) then "Wear" else "Buy"
		local called, ok, message = pcall(function()
			return Remotes.get().Cosmetic:InvokeServer(ask, picked.Id)
		end)
		busy = false
		if called and typeof(message) == "string" then
			HudController.notify(message, if ok == true then "good" else "bad")
		end
	end)

	for _, name in { "Shards", "OwnedCosmetics", "WornSkin", "WornTrail", "WornPaint" } do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end
	onOpen = function()
		showKind(kind)
	end

	-- Turn the pickaxe slowly while the screen is open.
	RunService.RenderStepped:Connect(function()
		local handle = model and model.PrimaryPart
		if frame.Visible and view.Visible and handle then
			local length = handle.Size.Y
			local middle = Vector3.new(0, length * 0.12, 0)
			local around = CFrame.new(middle) * CFrame.Angles(0, os.clock() * 0.8, 0)
			camera.CFrame = around * CFrame.new(0, length * 0.25, length * 2.7) * CFrame.Angles(math.rad(-5), 0, 0)
		end
	end)
	showKind("Skin")
end

return CosmeticsController
