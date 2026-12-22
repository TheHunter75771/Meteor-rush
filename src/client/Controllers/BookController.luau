--!strict
--[[
	BookController: the collection book's button, window and "new find" cards.

	Everything shown comes from the "Book" attribute, which BookService (server)
	sets. What there is to find is in Shared/Book.
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Book = require(ReplicatedStorage.Shared.Book)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local BookIcons = require(script.Parent.Parent.BookIcons)
local BookModels = require(script.Parent.Parent.BookModels)
local Look = require(script.Parent.Parent.Look)
local MenuBar = require(script.Parent.Parent.MenuBar)
local Ui = require(script.Parent.Parent.Ui)
local HudController = require(script.Parent.HudController)

local player = Players.LocalPlayer

local BookController = {}

local WIDTH, HEIGHT = 760, 500
local TOP = 124 -- where the cards start
local LEFT_WIDTH, CARDS_HEIGHT, GAP = 464, 312, 8
local SIDE_WIDTH, SIDE_HEIGHT = 266, 366
local CARD_TIME = 2.8 -- seconds a "new find" card stays up
local RARITY_COLORS = {
	Common = Color3.fromRGB(126, 138, 214),
	Rare = Color3.fromRGB(46, 160, 240),
	Epic = Color3.fromRGB(214, 84, 224),
} :: { [Book.Rarity]: Color3 }

type Tab = { button: TextButton, page: Book.Page }
type Card = { button: TextButton, count: TextLabel, find: Book.Find, draw: () -> () }

local found: { [string]: number } = {}
local finished: { [string]: boolean } = {}

local panel: Frame
local header: Frame
local cardArea: Frame
local total: TextLabel
local bonus: TextLabel
local progress: Look.Bar
local reward: TextLabel
local tabs: { Tab } = {}
local cards: { Card } = {}
local drawn = "" -- which cards are there now
local current = Book.Pages[1]
local picked: Book.Find = current.Finds[1] -- the find in the big picture
local entry: MenuBar.Entry

-- The big picture on the right.
local side: {
	scene: Look.Scene,
	picture: BookModels.Picture,
	ribbon: Frame,
	ribbonText: TextLabel,
	unknown: TextLabel,
	name: TextLabel,
	count: TextLabel,
	odds: TextLabel,
	hint: TextLabel,
	shown: string,
}

local function read()
	local text = player:GetAttribute("Book")
	if typeof(text) ~= "string" then
		return
	end
	local ok, sent = pcall(function()
		return HttpService:JSONDecode(text)
	end)
	if ok and typeof(sent) == "table" then
		found = sent.Found or {}
		finished = sent.Pages or {}
	end
end

local function isKnown(find: Book.Find): boolean
	return (found[find.Id] or 0) > 0
end

-- "1 in 100"
local function odds(page: Book.Page, rarity: Book.Rarity): string
	local sharing = 0
	for _, other in page.Finds do
		if other.Rarity == rarity then
			sharing += 1
		end
	end
	return `1 in {math.round(sharing / Config.Book.Chances[rarity])}`
end

local function questionMark(parent: Instance, size: number): TextLabel
	local label = Ui.label({
		Name = "Unknown",
		Text = "?",
		Size = UDim2.fromOffset(size, size),
		Position = UDim2.fromScale(0.5, 0.46),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Color = Ui.Colors.Soft,
		Parent = parent,
	})
	label.ZIndex = 3
	return label
end

-- The sky behind a find, in its color. Also gives a function that puts the 3D picture in.
local function drawScene(parent: Instance, find: Book.Find, size: Vector2, at: Vector2): (Frame, () -> ())
	local known = isKnown(find)
	local scene = Look.scene(parent, size, at, {
		Color = find.Color,
		Rays = known and (find.Rarity == "Rare" or find.Rarity == "Epic"),
		Seed = #find.Name * 31 + size.X,
		Radius = 13,
	})
	if not known then
		scene.setColor(Ui.Colors.PanelLight, 0.4)
	end
	local picture = BookModels.picture(scene.Frame, UDim2.fromScale(1, 1), UDim2.new())
	Ui.corner(picture.view, 13)
	return scene.Frame, function()
		picture.show(find, known)
	end
end

local function drawCard(find: Book.Find, size: Vector2, at: Vector2): Card
	local known = isKnown(find)
	local button = Instance.new("TextButton")
	button.Name = find.Id
	button.Text = ""
	button.Size = UDim2.fromOffset(size.X, size.Y)
	button.Position = UDim2.fromOffset(at.X, at.Y)
	button.BackgroundColor3 = Ui.Colors.Panel
	button.Parent = cardArea
	Ui.chunky(button, 18, 3)
	local scene, draw = drawScene(button, find, Vector2.new(size.X - 12, size.Y - 38), Vector2.new(6, 6))
	if find.Rarity == "Rare" or find.Rarity == "Epic" then
		Look.ribbon(scene, Book.RarityNames[find.Rarity], RARITY_COLORS[find.Rarity])
	end
	if not known then
		questionMark(scene, 46)
	end
	local pill = Look.box(
		"CountPill",
		UDim2.fromOffset(46, 20),
		UDim2.new(1, -6, 0, 6),
		if known then Look.Night else nil,
		scene
	)
	pill.AnchorPoint = Vector2.new(1, 0)
	pill.ZIndex = 3
	Ui.corner(pill, 10)
	local count = Ui.label({
		Name = "Count",
		Text = "",
		Size = UDim2.new(1, -10, 0, 15),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Color = Ui.Colors.Gold,
		Parent = pill,
	})
	Ui.label({
		Name = "Name",
		-- On the page of meteors, that word is clear already.
		Text = if known then (find.Name:gsub(" Meteor$", "")) else "???",
		Size = UDim2.new(1, -16, 0, 21),
		Position = UDim2.new(0.5, 0, 1, -7),
		AnchorPoint = Vector2.new(0.5, 1),
		Color = if known then Ui.Colors.Text else Ui.Colors.Soft,
		Parent = button,
	})
	return { button = button, count = count, find = find, draw = draw }
end

-- Areas have three small cards over two big ones for the rare ores. Meteors have
-- rows of four.
local function drawCards()
	for _, card in cards do
		card.button:Destroy()
	end
	table.clear(cards)
	local finds = current.Finds
	local isArea = #finds == 5
	local perRow = if isArea then 3 else 4
	local y = 0
	for first = 1, #finds, perRow do
		local inRow = math.min(perRow, #finds - first + 1)
		local height = if isArea then (if first == 1 then 136 else 168) else (CARDS_HEIGHT - GAP) / 2
		local width = (LEFT_WIDTH - GAP * (inRow - 1)) / inRow
		for i = 0, inRow - 1 do
			local find = finds[first + i]
			local card = drawCard(find, Vector2.new(width, height), Vector2.new(i * (width + GAP), y))
			card.button.Activated:Connect(function()
				picked = find
				BookController.refresh()
			end)
			table.insert(cards, card)
		end
		y += height + GAP
	end

	-- One picture per frame: a whole page at once would make phones stutter.
	local mine = table.clone(cards)
	task.spawn(function()
		for i, card in mine do
			if cards[i] ~= card then
				return -- another page is open now
			end
			card.draw()
			RunService.RenderStepped:Wait()
		end
	end)
end

local function drawSide()
	local count = found[picked.Id] or 0
	local known = count > 0
	local rarity = picked.Rarity
	local key = picked.Id .. tostring(known)
	if side.shown ~= key then
		side.shown = key
		side.picture.show(picked, known)
		side.scene.setRays(known and (rarity == "Rare" or rarity == "Epic"))
		if known then
			side.scene.setColor(picked.Color)
		else
			side.scene.setColor(Ui.Colors.PanelLight, 0.4)
		end
	end
	side.unknown.Visible = not known
	side.name.Text = if known then picked.Name else "Not found yet"
	side.name.TextColor3 = if known then Ui.Colors.Text else Ui.Colors.Soft
	side.ribbon.Visible = rarity ~= nil
	if rarity then
		local word = Book.RarityNames[rarity]
		side.ribbonText.Text = word
		side.ribbon.Size = UDim2.fromOffset(18 + #word * 8, 20)
		side.ribbon.BackgroundColor3 = RARITY_COLORS[rarity]
	end
	side.count.Text = `{Ui.formatNumber(count)} {if rarity then "found" else "broken"}`
	if rarity then
		side.odds.Text = odds(current, rarity)
	else
		local special = Config.RareMeteors[picked.Id]
		local ore = if special
			then special.Ore
			elseif picked.Id == "Golden" then Config.Shower.GoldenOreMultiplier
			elseif picked.Id == "Shower" then Config.Shower.ShowerOreMultiplier
			elseif picked.Id == "Obsidian" then Config.Weather.Obsidian.Ore
			else nil
		side.odds.Text = if picked.Id == "Giant" then "Team up!" elseif ore then `{ore}x ore` else "1x ore"
	end
	side.hint.Text = if rarity == nil or known
		then `{picked.Hint}.`
		else `Break meteors in the {current.Name} to find it.`
end

function BookController.refresh()
	if not panel.Visible then
		return
	end
	local all, have = 0, 0
	for _, page in Book.Pages do
		all += #page.Finds
		have += Book.countFound(page, found)
	end
	total.Text = `{have}/{all} found`
	bonus.Text = `+{Book.bonus(finished)}% Coins`
	header.BackgroundColor3 = current.Color
	for _, tab in tabs do
		tab.button.BackgroundColor3 = if tab.page == current then tab.page.Color else Ui.Colors.CardDeep
		local words = tab.button:FindFirstChild("Words")
		if words and words:IsA("TextLabel") then
			words.TextColor3 = if finished[tab.page.Id] then Ui.Colors.Gold else Ui.Colors.Text
		end
	end

	-- The 3D pictures are only made again when there is something else to show.
	local wanted = current.Id
	for _, find in current.Finds do
		wanted ..= if isKnown(find) then "1" else "0"
	end
	if wanted ~= drawn then
		drawn = wanted
		drawCards()
	end
	for _, card in cards do
		local count = found[card.find.Id] or 0
		card.count.Text = if count > 0 then `x{Ui.formatNumber(count)}` else ""
		local isPicked = card.find == picked
		Ui.stroke(card.button, if isPicked then Look.Gold else Ui.Colors.Outline, if isPicked then 4 else 3)
	end
	progress.set(Book.countFound(current, found), #current.Finds)
	local done = finished[current.Id] == true
	reward.Text = if done
		then `Earned: +{Config.Book.BonusPerPage}% Coins`
		else `Reward: +{Config.Book.BonusPerPage}% Coins`
	reward.TextColor3 = if done then Ui.Colors.Good else Ui.Colors.Gold
	drawSide()
end

local function openPage(page: Book.Page)
	current = page
	picked = page.Finds[1]
	for _, find in page.Finds do -- start with the rarest one you have
		if isKnown(find) then
			picked = find
		end
	end
	BookController.refresh()
end

function BookController.close()
	Ui.setOpen(panel, false)
end

function BookController.open()
	Ui.setOpen(panel, true)
	entry.setBadge(false)
	openPage(current)
end

local function buildSide()
	local frame =
		Look.box("Side", UDim2.fromOffset(SIDE_WIDTH, SIDE_HEIGHT), UDim2.fromOffset(484, TOP), Ui.Colors.Panel, panel)
	Ui.chunky(frame, 22, 4)
	local scene = Look.scene(
		frame,
		Vector2.new(SIDE_WIDTH - 20, 222),
		Vector2.new(10, 10),
		{ Color = picked.Color, Stars = 22, Rays = true }
	)
	local picture = BookModels.picture(scene.Frame, UDim2.fromScale(1, 1), UDim2.new())
	Ui.corner(picture.view, 16)
	local ribbon, ribbonText = Look.ribbon(scene.Frame, "Common", RARITY_COLORS.Common)
	local hint = Ui.label({
		Name = "Hint",
		Text = "",
		Size = UDim2.fromOffset(SIDE_WIDTH - 32, 46),
		Position = UDim2.fromOffset(16, 316),
		Color = Ui.Colors.Soft,
		Parent = frame,
	})
	hint.TextScaled = false
	hint.TextSize = 20
	hint.TextWrapped = true
	side = {
		scene = scene,
		picture = picture,
		ribbon = ribbon,
		ribbonText = ribbonText,
		unknown = questionMark(scene.Frame, 84),
		name = Ui.label({
			Name = "Name",
			Text = "",
			Size = UDim2.fromOffset(SIDE_WIDTH - 24, 31),
			Position = UDim2.fromOffset(12, 239),
			Parent = frame,
		}),
		count = Look.chip(frame, "CountChip", 124, Vector2.new(10, 277)),
		odds = Look.chip(frame, "OddsChip", 114, Vector2.new(142, 277)),
		hint = hint,
		shown = "",
	}
end

local function build()
	panel = Instance.new("Frame")
	panel.Name = "BookPanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(WIDTH, HEIGHT)
	panel.BackgroundColor3 = Ui.Colors.Card
	panel.Active = true
	panel.Visible = false
	panel.ZIndex = 10
	panel.Parent = Ui.getScreen()
	Ui.chunky(panel, 24, 5)
	Ui.fit(panel)

	header = Look.header(panel, "Collection Book", current.Color, BookIcons.book)
	total = Look.chip(header, "Total", 162, Vector2.new(342, 8), Ui.meteorIcon)
	bonus = Look.chip(header, "Bonus", 158, Vector2.new(512, 8), Ui.coin)
	bonus.TextColor3 = Ui.Colors.Gold
	Ui.button({
		Name = "Close",
		Text = "X",
		Size = UDim2.fromOffset(50, 50),
		Position = UDim2.fromOffset(WIDTH - 60, 10),
		Color = Ui.Colors.Bad,
		Parent = panel,
	}).Activated
		:Connect(BookController.close)

	local tabWidth = (WIDTH - 20 - GAP * (#Book.Pages - 1)) / #Book.Pages
	for i, page in Book.Pages do
		local at = Vector2.new(10 + (i - 1) * (tabWidth + GAP), 70)
		local button = Look.tab(panel, page.Id, page.Name, tabWidth, at, function(props)
			return BookIcons.page(page.Id, props)
		end)
		button.Activated:Connect(function()
			openPage(page)
		end)
		table.insert(tabs, { button = button, page = page })
	end

	cardArea = Look.box("Finds", UDim2.fromOffset(LEFT_WIDTH, CARDS_HEIGHT), UDim2.fromOffset(10, TOP), nil, panel)
	progress = Look.bar(panel, "This page", 264, Vector2.new(14, 446), Ui.Colors.Accent)
	reward = Look.chip(panel, "Reward", 186, Vector2.new(290, 450))
	buildSide()
end

-- New finds -----------------------------------------------------------------------

local waiting: { Book.Find } = {}
local showing = false

local function showCard(find: Book.Find)
	local rarity = find.Rarity
	local card = Instance.new("Frame")
	card.Name = "NewFind"
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.34)
	card.Size = UDim2.fromOffset(372, 104)
	card.BackgroundColor3 = Ui.Colors.Panel
	card.Parent = Ui.getMessageScreen()
	Ui.chunky(card, 20, 4)
	Ui.stroke(card, if rarity then RARITY_COLORS[rarity] else Ui.Colors.Gold, 4)
	local _, draw = drawScene(card, find, Vector2.new(124, 88), Vector2.new(8, 8))
	draw()
	Ui.label({
		Name = "New",
		Text = if rarity and rarity ~= "Common"
			then `New {string.lower(Book.RarityNames[rarity])} find!`
			else "New find!",
		Size = UDim2.fromOffset(220, 26),
		Position = UDim2.fromOffset(142, 18),
		Color = Ui.Colors.Gold,
		Parent = card,
	}).TextXAlignment =
		Enum.TextXAlignment.Left
	Ui.label({
		Name = "Name",
		Text = find.Name,
		Size = UDim2.fromOffset(220, 34),
		Position = UDim2.fromOffset(142, 48),
		Parent = card,
	}).TextXAlignment =
		Enum.TextXAlignment.Left

	local pop = Instance.new("UIScale")
	pop.Scale = 0.5
	pop.Parent = card
	TweenService:Create(pop, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	task.wait(CARD_TIME)
	local shrink =
		TweenService:Create(pop, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Scale = 0 })
	shrink:Play()
	shrink.Completed:Wait()
	card:Destroy()
end

local function onFind(id: unknown, count: unknown)
	local find = if typeof(id) == "string" then Book.find(id) else nil
	if find == nil then
		return
	end
	if count ~= 1 then
		-- Common ones turn up all the time, so only the rare ones are worth a message.
		if find.Rarity == "Rare" or find.Rarity == "Epic" then
			HudController.notify(`Found another {find.Name}!`, "good")
		end
		return
	end
	if not panel.Visible then
		entry.setBadge(true)
	end
	table.insert(waiting, find)
	if showing then
		return
	end
	showing = true
	while #waiting > 0 do
		showCard(table.remove(waiting, 1) :: Book.Find)
	end
	showing = false
end

function BookController.init()
	build()
	entry = MenuBar.add({
		Name = "BookButton",
		Label = "Book",
		Order = 10,
		Color = Color3.fromRGB(255, 186, 74),
		Icon = BookIcons.book,
		Activated = function()
			if Ui.isOpen(panel) then
				BookController.close()
			else
				BookController.open()
			end
		end,
	})
	player:GetAttributeChangedSignal("Book"):Connect(function()
		read()
		BookController.refresh()
	end)
	read()
	-- Shops and villagers open their own windows, so the book steps aside.
	ProximityPromptService.PromptTriggered:Connect(BookController.close)
	Remotes.get().BookFind.OnClientEvent:Connect(onFind)
	RunService.RenderStepped:Connect(function()
		if panel.Visible then
			side.picture.turn(os.clock())
		end
	end)
end

return BookController
