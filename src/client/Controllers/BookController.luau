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
local TweenService = game:GetService("TweenService")

local Book = require(ReplicatedStorage.Shared.Book)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local BookIcons = require(script.Parent.Parent.BookIcons)
local MenuBar = require(script.Parent.Parent.MenuBar)
local Ui = require(script.Parent.Parent.Ui)
local HudController = require(script.Parent.HudController)

local player = Players.LocalPlayer

local BookController = {}

local WIDTH, HEIGHT = 676, 500
local CELL = Vector2.new(152, 118)
local CELL_GAP = 10
local GRID_TOP = 142
local CARD_TIME = 2.6 -- seconds a "new find" card stays up
local RARITY_COLORS = {
	Common = Color3.fromRGB(205, 212, 255),
	Rare = Color3.fromRGB(96, 214, 255),
	Epic = Color3.fromRGB(255, 150, 255),
} :: { [Book.Rarity]: Color3 }

type Tab = { button: TextButton, page: Book.Page }

local found: { [string]: number } = {}
local finished: { [string]: boolean } = {}

local panel: Frame
local grid: Frame
local total: TextLabel
local detailName: TextLabel
local detailText: TextLabel
local tabs: { Tab } = {}
local current = Book.Pages[1]
local picked: string? = nil -- the find whose details are shown
local entry: MenuBar.Entry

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

-- "1 in 100", for the details line.
local function odds(page: Book.Page, find: Book.Find): string
	local rarity = find.Rarity
	if rarity == nil then
		return ""
	end
	local sharing = 0
	for _, other in page.Finds do
		if other.Rarity == rarity then
			sharing += 1
		end
	end
	return `{Book.RarityNames[rarity]}, about 1 in {math.round(sharing / Config.Book.Chances[rarity])}`
end

local function showDetails()
	local find = if picked then Book.find(picked) else nil
	if find == nil or Book.pageOf(find.Id) ~= current then
		local reward = `+{Config.Book.BonusPerPage}% Coins for good`
		detailName.Text = if finished[current.Id] then `Page finished: {reward}` else `Fill this page: {reward}`
		detailName.TextColor3 = if finished[current.Id] then Ui.Colors.Good else Ui.Colors.Gold
		detailText.Text = if current.Id == "Meteors"
			then "Break each type of meteor. Tap one to see where it falls."
			else `Break meteors in the {current.Name} to find these. Tap one to see more.`
		return
	end
	local count = found[find.Id] or 0
	local rarity = find.Rarity
	detailName.TextColor3 = if rarity then RARITY_COLORS[rarity] else current.Color:Lerp(Color3.new(1, 1, 1), 0.4)
	if rarity == nil then
		detailName.Text = if count > 0 then `{find.Name}: {Ui.formatNumber(count)} broken` else "Not found yet"
		detailText.Text = find.Hint
	elseif count > 0 then
		detailName.Text = `{find.Name}: {Ui.formatNumber(count)} found`
		detailText.Text = `{find.Hint}. {odds(current, find)}`
	else
		detailName.Text = "Not found yet"
		detailText.Text = `{odds(current, find)} from meteors in the {current.Name}`
	end
end

local function buildCell(find: Book.Find, x: number, y: number)
	local count = found[find.Id] or 0
	local known = count > 0
	local cell = Instance.new("TextButton")
	cell.Name = find.Id
	cell.Text = ""
	cell.Size = UDim2.fromOffset(CELL.X, CELL.Y)
	cell.Position = UDim2.new(0.5, x, 0, y)
	cell.BackgroundColor3 = if known then Ui.Colors.CardDeep else Ui.Colors.Well
	cell.Parent = grid
	Ui.corner(cell, 16)
	local border = if picked == find.Id
		then Ui.Colors.Gold
		elseif known and find.Rarity then RARITY_COLORS[find.Rarity]
		else Ui.Colors.Outline
	Ui.stroke(cell, border, 3)
	BookIcons.find(find, known, {
		Size = 64,
		Position = UDim2.new(0.5, 0, 0, 8),
		AnchorPoint = Vector2.new(0.5, 0),
		Parent = cell,
	})
	Ui.label({
		Name = "Name",
		Text = if known then find.Name else "???",
		Size = UDim2.new(1, -12, 0, 24),
		Position = UDim2.fromOffset(6, 84),
		Color = if known then Ui.Colors.Text else Ui.Colors.Soft,
		Parent = cell,
	})
	if count > 1 then
		local label = Ui.label({
			Name = "Count",
			Text = `x{Ui.formatNumber(count)}`,
			Size = UDim2.fromOffset(54, 20),
			Position = UDim2.new(1, -8, 0, 6),
			AnchorPoint = Vector2.new(1, 0),
			Color = Ui.Colors.Gold,
			Parent = cell,
		})
		label.TextXAlignment = Enum.TextXAlignment.Right
	end
	return cell
end

local function refresh()
	if not panel.Visible then
		return
	end
	local all, have = 0, 0
	for _, page in Book.Pages do
		all += #page.Finds
		have += Book.countFound(page, found)
	end
	total.Text = `{have} / {all}`
	for _, tab in tabs do
		local page = tab.page
		tab.button.Text = `{page.Name} {Book.countFound(page, found)}/{#page.Finds}`
		tab.button.TextColor3 = if finished[page.Id] then Ui.Colors.Gold else Ui.Colors.Text
		tab.button.BackgroundColor3 = if page == current then page.Color else Ui.Colors.CardDeep
	end

	grid:ClearAllChildren()
	-- Two rows, the first one longer. On area pages that puts the rare ores below.
	local finds = current.Finds
	local perRow = math.ceil(#finds / 2)
	for i, find in finds do
		local row = (i - 1) // perRow
		local inRow = if row == 0 then perRow else #finds - perRow
		local width = inRow * CELL.X + (inRow - 1) * CELL_GAP
		local x = ((i - 1) % perRow) * (CELL.X + CELL_GAP) - width / 2
		buildCell(find, x, row * (CELL.Y + CELL_GAP)).Activated:Connect(function()
			picked = if picked == find.Id then nil else find.Id
			refresh()
		end)
	end
	showDetails()
end

function BookController.close()
	panel.Visible = false
end

function BookController.open()
	panel.Visible = true
	entry.setBadge(false)
	refresh()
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

	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, -92, 0, 58)
	header.Position = UDim2.fromOffset(10, 10)
	header.BackgroundColor3 = Color3.fromRGB(224, 84, 84)
	header.Parent = panel
	Ui.chunky(header, 18, 3)
	BookIcons.book({
		Size = 42,
		Position = UDim2.new(0, 12, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		Parent = header,
	})
	Ui.label({
		Name = "Title",
		Text = "Collection Book",
		Size = UDim2.new(1, -200, 0, 36),
		Position = UDim2.fromOffset(66, 11),
		Parent = header,
	}).TextXAlignment =
		Enum.TextXAlignment.Left
	total = Ui.label({
		Name = "Total",
		Text = "",
		Size = UDim2.fromOffset(110, 30),
		Position = UDim2.new(1, -16, 0.5, 0),
		AnchorPoint = Vector2.new(1, 0.5),
		Color = Ui.Colors.Gold,
		Parent = header,
	})
	total.TextXAlignment = Enum.TextXAlignment.Right
	Ui.button({
		Name = "Close",
		Text = "X",
		Size = UDim2.fromOffset(60, 58),
		Position = UDim2.new(1, -12, 0, 10),
		AnchorPoint = Vector2.new(1, 0),
		Color = Ui.Colors.Bad,
		Parent = panel,
	}).Activated
		:Connect(BookController.close)

	local gap = 8
	local tabWidth = (WIDTH - 32 - gap * (#Book.Pages - 1)) / #Book.Pages
	for i, page in Book.Pages do
		local button = Ui.button({
			Name = page.Id,
			Text = page.Name,
			Size = UDim2.fromOffset(tabWidth, 50),
			Position = UDim2.fromOffset(16 + (i - 1) * (tabWidth + gap), 80),
			Parent = panel,
		})
		-- Limits the letters to one height, so short names don't get bigger ones.
		local padding = button:FindFirstChildOfClass("UIPadding")
		if padding then
			padding.PaddingTop = UDim.new(0.24, 0)
			padding.PaddingBottom = UDim.new(0.36, 0)
		end
		button.Activated:Connect(function()
			current = page
			picked = nil
			refresh()
		end)
		table.insert(tabs, { button = button, page = page })
	end

	grid = Instance.new("Frame")
	grid.Name = "Finds"
	grid.Position = UDim2.fromOffset(16, GRID_TOP)
	grid.Size = UDim2.new(1, -32, 0, CELL.Y * 2 + CELL_GAP)
	grid.BackgroundTransparency = 1
	grid.Parent = panel

	local details = Instance.new("Frame")
	details.Name = "Details"
	details.Position = UDim2.fromOffset(16, 402)
	details.Size = UDim2.new(1, -32, 0, 82)
	details.BackgroundColor3 = Ui.Colors.Well
	details.Parent = panel
	Ui.corner(details, 16)
	detailName = Ui.label({
		Name = "Name",
		Text = "",
		Size = UDim2.new(1, -28, 0, 30),
		Position = UDim2.fromOffset(14, 9),
		Parent = details,
	})
	detailText = Ui.label({
		Name = "Text",
		Text = "",
		Size = UDim2.new(1, -28, 0, 25),
		Position = UDim2.fromOffset(14, 45),
		Color = Ui.Colors.Soft,
		Parent = details,
	})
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
	card.Size = UDim2.fromOffset(330, 84)
	card.BackgroundColor3 = Ui.Colors.CardDeep
	card.Parent = Ui.getMessageScreen()
	Ui.chunky(card, 20, 4)
	Ui.stroke(card, if rarity then RARITY_COLORS[rarity] else Ui.Colors.Gold, 4)
	BookIcons.find(find, true, {
		Size = 60,
		Position = UDim2.new(0, 14, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		Parent = card,
	})
	Ui.label({
		Name = "New",
		Text = if rarity and rarity ~= "Common"
			then `New {string.lower(Book.RarityNames[rarity])} find!`
			else "New find!",
		Size = UDim2.fromOffset(228, 24),
		Position = UDim2.fromOffset(88, 12),
		Color = Ui.Colors.Gold,
		Parent = card,
	}).TextXAlignment =
		Enum.TextXAlignment.Left
	Ui.label({
		Name = "Name",
		Text = find.Name,
		Size = UDim2.fromOffset(228, 32),
		Position = UDim2.fromOffset(88, 38),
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
		Order = 10,
		Color = Color3.fromRGB(255, 186, 74),
		Icon = BookIcons.book,
		Activated = function()
			if panel.Visible then
				BookController.close()
			else
				BookController.open()
			end
		end,
	})
	player:GetAttributeChangedSignal("Book"):Connect(function()
		read()
		refresh()
	end)
	read()
	-- Shops and villagers open their own windows, so the book steps aside.
	ProximityPromptService.PromptTriggered:Connect(BookController.close)
	Remotes.get().BookFind.OnClientEvent:Connect(onFind)
end

return BookController
