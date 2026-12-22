--!strict
--[[
	UpgradeController: the upgrade panels.

	One panel that shows what the Upgrade Shop sells. (Backpacks have their own
	zoom-in shop, see ShopController. Refinery upgrades are sold at the machines.)
	Each row shows the level, what the next level gives, and its price. Buying
	asks the server (UpgradeService), which checks the price and takes
	the Coins.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Rebirths = require(ReplicatedStorage.Shared.Rebirths)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Upgrades = require(ReplicatedStorage.Shared.Upgrades)
local BuySound = require(script.Parent.Parent.BuySound)
local Ui = require(script.Parent.Parent.Ui)
local UiSound = require(script.Parent.Parent.UiSound)
local HudController = require(script.Parent.HudController)

local player = Players.LocalPlayer

local UpgradeController = {}

local ROW_HEIGHT = 92
local ROW_GAP = 10

local openPanel: (title: string, color: Color3, shows: (Config.UpgradeConfig) -> boolean) -> () = function() end
local closePanel: () -> () = function() end

-- Shows the upgrades sold at one village shop.
function UpgradeController.openStation(stationId: string, title: string, color: Color3)
	openPanel(title, color, function(upgrade)
		return upgrade.Station == stationId
	end)
end

function UpgradeController.close()
	closePanel()
end

type Row = {
	level: TextLabel,
	change: TextLabel,
	pips: { Frame },
	button: TextButton,
	frame: Frame,
}

local function levelOf(id: string): number
	local value = player:GetAttribute("Upgrade" .. id)
	return if typeof(value) == "number" then value else 1
end

local function formatValue(value: number, upgrade: Config.UpgradeConfig): string
	local text = if value == math.floor(value) then Ui.formatNumber(value) else tostring(value)
	return `{text} {if value == 1 and upgrade.UnitOne then upgrade.UnitOne else upgrade.Unit}`
end

function UpgradeController.init()
	local screen = Ui.getScreen()

	local panel = Instance.new("Frame")
	panel.Name = "UpgradesPanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(560, 400)
	panel.BackgroundColor3 = Ui.Colors.Card
	panel.Active = true
	panel.Visible = false
	panel.ZIndex = 10
	panel.Parent = screen
	Ui.chunky(panel, 24, 5)
	Ui.fit(panel)
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, -92, 0, 58)
	header.Position = UDim2.fromOffset(10, 10)
	header.Parent = panel
	Ui.chunky(header, 18, 3)

	local titleLabel = Ui.label({
		Name = "Title",
		Text = "Upgrades",
		Size = UDim2.new(1, -28, 0, 38),
		Position = UDim2.fromOffset(14, 10),
		Parent = header,
	})

	local closeButton = Ui.button({
		Name = "Close",
		Text = "X",
		Size = UDim2.fromOffset(60, 58),
		Position = UDim2.new(1, -12, 0, 10),
		AnchorPoint = Vector2.new(1, 0),
		Color = Ui.Colors.Bad,
		Parent = panel,
	})

	local list = Instance.new("Frame")
	list.Name = "List"
	list.Position = UDim2.fromOffset(16, 82)
	list.Size = UDim2.new(1, -32, 1, -98)
	list.BackgroundTransparency = 1
	list.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, ROW_GAP)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list

	local rows: { [string]: Row } = {}

	local function refresh()
		local coins = player:GetAttribute("Coins")
		local coinCount = if typeof(coins) == "number" then coins else 0
		for id, row in rows do
			local upgrade = Upgrades.get(id)
			if upgrade == nil then
				continue
			end
			local level = levelOf(id)
			local maxLevel = #upgrade.Levels
			row.level.Text = `Level {level}/{maxLevel}`
			for i, pip in row.pips do
				pip.BackgroundColor3 = if i <= level then upgrade.Color else Color3.fromRGB(38, 44, 56)
			end
			local current = upgrade.Levels[level].Value
			if level >= maxLevel then
				row.change.Text = `{formatValue(current, upgrade)} (max)`
				row.button.Text = "MAXED"
				row.button.BackgroundColor3 = Color3.fromRGB(104, 112, 130)
			else
				local nextLevel = upgrade.Levels[level + 1]
				row.change.Text = `{formatValue(current, upgrade)}  ->  {formatValue(nextLevel.Value, upgrade)}`
				local price = Rebirths.price(nextLevel.Price, Rebirths.of(player))
				row.button.Text = `{Ui.formatNumber(price)} Coins`
				row.button.BackgroundColor3 = if coinCount >= price then Ui.Colors.Good else Ui.Colors.Bad
			end
		end
	end

	for index, upgrade in Upgrades.sorted() do
		if upgrade.InRefinery or upgrade.Station == "BackpackShop" then
			continue -- bought at the machines in your refinery, or in the zoom-in shop
		end
		local frame = Instance.new("Frame")
		frame.Name = upgrade.Id
		frame.LayoutOrder = index
		frame.Size = UDim2.new(1, 0, 0, ROW_HEIGHT)
		frame.BackgroundColor3 = Ui.Colors.CardDeep
		frame.Parent = list
		Ui.chunky(frame, 16, 3)

		local swatch = Instance.new("Frame")
		swatch.Size = UDim2.fromOffset(9, 66)
		swatch.Position = UDim2.new(0, 10, 0.5, 0)
		swatch.AnchorPoint = Vector2.new(0, 0.5)
		swatch.BackgroundColor3 = upgrade.Color
		swatch.Parent = frame
		Ui.tube(swatch, 3)

		Ui.label({
			Name = "Name",
			Text = upgrade.DisplayName,
			Size = UDim2.new(0.42, 0, 0, 28),
			Position = UDim2.fromOffset(30, 6),
			Parent = frame,
		}).TextXAlignment =
			Enum.TextXAlignment.Left
		local level = Ui.label({
			Name = "Level",
			Text = "",
			Size = UDim2.new(0.17, 0, 0, 22),
			Position = UDim2.new(0.42, 30, 0, 9),
			Color = upgrade.Color,
			Parent = frame,
		})
		level.TextXAlignment = Enum.TextXAlignment.Left
		local change = Ui.label({
			Name = "Change",
			Text = "",
			Size = UDim2.new(0.62, -30, 0, 22),
			Position = UDim2.fromOffset(30, 38),
			Color = Ui.Colors.Muted,
			Parent = frame,
		})
		change.TextXAlignment = Enum.TextXAlignment.Left

		-- One pip per level.
		local pipRow = Instance.new("Frame")
		pipRow.Name = "Pips"
		pipRow.BackgroundTransparency = 1
		pipRow.Position = UDim2.fromOffset(30, 66)
		pipRow.Size = UDim2.new(0.62, -30, 0, 14)
		pipRow.Parent = frame
		local pipLayout = Instance.new("UIListLayout")
		pipLayout.FillDirection = Enum.FillDirection.Horizontal
		pipLayout.Padding = UDim.new(0, 4)
		pipLayout.Parent = pipRow
		local pips: { Frame } = {}
		for _ = 1, #upgrade.Levels do
			local pip = Instance.new("Frame")
			pip.Size = UDim2.new(1 / #upgrade.Levels, -4, 1, 0)
			pip.BorderSizePixel = 0
			pip.Parent = pipRow
			Ui.tube(pip, 3)
			table.insert(pips, pip)
		end

		local button = Ui.button({
			Name = "Buy",
			Text = "",
			Size = UDim2.new(0.34, 0, 0, 60),
			Position = UDim2.new(1, -10, 0.5, 0),
			AnchorPoint = Vector2.new(1, 0.5),
			Parent = frame,
		})
		rows[upgrade.Id] = { level = level, change = change, pips = pips, button = button, frame = frame }

		local busy = false
		button.Activated:Connect(function()
			if busy then
				return
			elseif levelOf(upgrade.Id) >= #upgrade.Levels then
				UiSound.play("Bad")
				return
			end
			busy = true
			local ok, message = Remotes.get().BuyUpgrade:InvokeServer(upgrade.Id)
			busy = false
			if ok == true then
				BuySound.bought()
			end
			if typeof(message) == "string" then
				HudController.notify(message, if ok == true then "good" else "bad")
			end
		end)
	end

	openPanel = function(title, color, shows)
		local count = 0
		for id, row in rows do
			local upgrade = Upgrades.get(id)
			local visible = if upgrade then shows(upgrade) else false
			row.frame.Visible = visible
			if visible then
				count += 1
			end
		end
		titleLabel.Text = title
		header.BackgroundColor3 = color
		panel.Size = UDim2.fromOffset(560, 82 + count * (ROW_HEIGHT + ROW_GAP) + 6)
		Ui.setOpen(panel, true)
		refresh()
	end
	closePanel = function()
		Ui.setOpen(panel, false)
	end
	closeButton.Activated:Connect(closePanel)

	player:GetAttributeChangedSignal("Coins"):Connect(refresh)
	for id in Config.Upgrades do
		player:GetAttributeChangedSignal("Upgrade" .. id):Connect(refresh)
	end
	refresh()
end

return UpgradeController
