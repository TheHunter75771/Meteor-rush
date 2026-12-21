--!strict
--[[
	UpgradeController: the Upgrades panel.

	Opens from the UPGRADES button (under SHOP) or the terminal on your plot.
	Each row shows the level, what the next level gives, and its price.
	Buying asks the server (UpgradeService), which checks the price and takes
	the Coins.
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Upgrades = require(ReplicatedStorage.Shared.Upgrades)
local Ui = require(script.Parent.Parent.Ui)
local HudController = require(script.Parent.HudController)

local player = Players.LocalPlayer

local UpgradeController = {}

type Row = {
	level: TextLabel,
	change: TextLabel,
	pips: { Frame },
	button: TextButton,
}

local function levelOf(id: string): number
	local value = player:GetAttribute("Upgrade" .. id)
	return if typeof(value) == "number" then value else 1
end

local function formatValue(value: number, unit: string): string
	local text = if value == math.floor(value) then Ui.formatNumber(value) else tostring(value)
	return `{text} {unit}`
end

function UpgradeController.init()
	local screen = Ui.getScreen()

	local openButton = Ui.button({
		Name = "UpgradesButton",
		Text = "UPGRADES",
		Size = UDim2.fromOffset(110, 56),
		Position = UDim2.new(0, 16, 0.4, 66),
		AnchorPoint = Vector2.new(0, 0.5),
		Color = Color3.fromRGB(60, 190, 120),
		Parent = screen,
	})

	local panel = Instance.new("Frame")
	panel.Name = "UpgradesPanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(560, 400)
	panel.BackgroundColor3 = Ui.Colors.Panel
	panel.Visible = false
	panel.ZIndex = 10
	panel.Parent = screen
	Ui.corner(panel, 18)
	Ui.stroke(panel, Color3.fromRGB(60, 190, 120), 3)

	Ui.label({
		Name = "Title",
		Text = "Upgrades",
		Size = UDim2.new(1, -120, 0, 44),
		Position = UDim2.fromOffset(20, 12),
		Color = Color3.fromRGB(120, 255, 170),
		Parent = panel,
	}).TextXAlignment =
		Enum.TextXAlignment.Left

	local closeButton = Ui.button({
		Name = "Close",
		Text = "X",
		Size = UDim2.fromOffset(52, 52),
		Position = UDim2.new(1, -12, 0, 10),
		AnchorPoint = Vector2.new(1, 0),
		Color = Ui.Colors.Bad,
		Parent = panel,
	})

	local list = Instance.new("Frame")
	list.Name = "List"
	list.Position = UDim2.fromOffset(16, 72)
	list.Size = UDim2.new(1, -32, 1, -88)
	list.BackgroundTransparency = 1
	list.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 10)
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
				pip.BackgroundColor3 = if i <= level then upgrade.Color else Ui.Colors.Panel
			end
			local current = upgrade.Levels[level].Value
			if level >= maxLevel then
				row.change.Text = `{formatValue(current, upgrade.Unit)} (max)`
				row.button.Text = "MAXED"
				row.button.BackgroundColor3 = Ui.Colors.PanelLight
			else
				local nextLevel = upgrade.Levels[level + 1]
				row.change.Text =
					`{formatValue(current, upgrade.Unit)}  ->  {formatValue(nextLevel.Value, upgrade.Unit)}`
				row.button.Text = `{Ui.formatNumber(nextLevel.Price)} Coins`
				row.button.BackgroundColor3 = if coinCount >= nextLevel.Price then Ui.Colors.Good else Ui.Colors.Bad
			end
		end
	end

	for index, upgrade in Upgrades.sorted() do
		if upgrade.InRefinery then
			continue -- bought at the machines in your refinery
		end
		local frame = Instance.new("Frame")
		frame.Name = upgrade.Id
		frame.LayoutOrder = index
		frame.Size = UDim2.new(1, 0, 0, 92)
		frame.BackgroundColor3 = Ui.Colors.PanelLight
		frame.Parent = list
		Ui.corner(frame)

		local swatch = Instance.new("Frame")
		swatch.Size = UDim2.fromOffset(10, 70)
		swatch.Position = UDim2.new(0, 10, 0.5, 0)
		swatch.AnchorPoint = Vector2.new(0, 0.5)
		swatch.BackgroundColor3 = upgrade.Color
		swatch.Parent = frame
		Ui.corner(swatch, 5)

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
			Size = UDim2.new(0.2, 0, 0, 22),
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
			Ui.corner(pip, 4)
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
		rows[upgrade.Id] = { level = level, change = change, pips = pips, button = button }

		local busy = false
		button.Activated:Connect(function()
			if busy or levelOf(upgrade.Id) >= #upgrade.Levels then
				return
			end
			busy = true
			local ok, message = Remotes.get().BuyUpgrade:InvokeServer(upgrade.Id)
			busy = false
			if typeof(message) == "string" then
				HudController.notify(message, if ok == true then "good" else "bad")
			end
		end)
	end

	local function open()
		panel.Visible = true
		refresh()
	end
	openButton.Activated:Connect(function()
		if panel.Visible then
			panel.Visible = false
		else
			open()
		end
	end)
	closeButton.Activated:Connect(function()
		panel.Visible = false
	end)

	-- The terminal on your own plot opens the panel too.
	ProximityPromptService.PromptTriggered:Connect(function(prompt, who)
		if who ~= player or prompt.Name ~= "UpgradePrompt" then
			return
		end
		local plot = prompt:FindFirstAncestorOfClass("Model")
		local index = player:GetAttribute("PlotIndex")
		if plot and typeof(index) == "number" and plot.Name == "Plot" .. index then
			open()
		else
			HudController.notify("That's someone else's terminal. Use the one on your plot!", "bad")
		end
	end)

	player:GetAttributeChangedSignal("Coins"):Connect(refresh)
	for id in Config.Upgrades do
		player:GetAttributeChangedSignal("Upgrade" .. id):Connect(refresh)
	end
	refresh()
end

return UpgradeController
