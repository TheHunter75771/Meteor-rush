--!strict
--[[
	ShopController: the pickaxe shop screen.

	Opens from the SHOP button. Shows every pickaxe from Config with its
	damage, swing speed and price. Buying asks the server (ShopService), which
	checks the price and takes the Coins.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Pickaxes = require(ReplicatedStorage.Shared.Pickaxes)
local Ui = require(script.Parent.Parent.Ui)
local HudController = require(script.Parent.HudController)

local player = Players.LocalPlayer

local ShopController = {}

local function owned(): { [string]: boolean }
	local set: { [string]: boolean } = {}
	local raw = player:GetAttribute("OwnedPickaxes")
	if typeof(raw) == "string" then
		for id in raw:gmatch("[^,]+") do
			set[id] = true
		end
	end
	return set
end

function ShopController.init()
	local screen = Ui.getScreen()

	local openButton = Ui.button({
		Name = "ShopButton",
		Text = "SHOP",
		Size = UDim2.fromOffset(110, 56),
		Position = UDim2.new(0, 16, 0.4, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		Color = Color3.fromRGB(80, 160, 255),
		Parent = screen,
	})

	local panel = Instance.new("Frame")
	panel.Name = "ShopPanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(520, 440)
	panel.BackgroundColor3 = Ui.Colors.Panel
	panel.Visible = false
	panel.ZIndex = 10
	panel.Parent = screen
	Ui.corner(panel, 18)
	Ui.stroke(panel, Ui.Colors.Accent, 3)

	Ui.label({
		Name = "Title",
		Text = "Pickaxe Shop",
		Size = UDim2.new(1, -120, 0, 44),
		Position = UDim2.fromOffset(20, 12),
		Color = Ui.Colors.Accent,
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

	local listFrame = Instance.new("ScrollingFrame")
	listFrame.Name = "List"
	listFrame.Position = UDim2.fromOffset(16, 72)
	listFrame.Size = UDim2.new(1, -32, 1, -88)
	listFrame.BackgroundTransparency = 1
	listFrame.BorderSizePixel = 0
	listFrame.ScrollBarThickness = 8
	listFrame.AutomaticCanvasSize = Enum.AutomaticSize.Y
	listFrame.CanvasSize = UDim2.new()
	listFrame.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 10)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = listFrame

	local rows: { [string]: TextButton } = {}

	local function refresh()
		local ownedSet = owned()
		local equipped = player:GetAttribute("EquippedPickaxe")
		local coins = player:GetAttribute("Coins")
		local coinCount = if typeof(coins) == "number" then coins else 0
		for id, button in rows do
			local pickaxe = Pickaxes.get(id)
			if pickaxe == nil then
				continue
			end
			if equipped == id then
				button.Text = "Equipped"
				button.BackgroundColor3 = Ui.Colors.PanelLight
			elseif ownedSet[id] then
				button.Text = "Equip"
				button.BackgroundColor3 = Ui.Colors.Info
			else
				button.Text = `{Ui.formatNumber(pickaxe.Price)} Coins`
				button.BackgroundColor3 = if coinCount >= pickaxe.Price then Ui.Colors.Good else Ui.Colors.Bad
			end
		end
	end

	for index, pickaxe in Pickaxes.sorted() do
		local row = Instance.new("Frame")
		row.Name = pickaxe.Id
		row.LayoutOrder = index
		row.Size = UDim2.new(1, -12, 0, 76)
		row.BackgroundColor3 = Ui.Colors.PanelLight
		row.Parent = listFrame
		Ui.corner(row)

		local swatch = Instance.new("Frame")
		swatch.Size = UDim2.fromOffset(44, 44)
		swatch.Position = UDim2.new(0, 14, 0.5, 0)
		swatch.AnchorPoint = Vector2.new(0, 0.5)
		swatch.BackgroundColor3 = pickaxe.Color
		swatch.Parent = row
		Ui.corner(swatch, 22)

		Ui.label({
			Name = "Name",
			Text = pickaxe.DisplayName,
			Size = UDim2.new(0.5, -70, 0, 32),
			Position = UDim2.fromOffset(70, 8),
			Parent = row,
		}).TextXAlignment =
			Enum.TextXAlignment.Left

		local swingsPerSecond = math.floor(10 / pickaxe.SwingCooldown) / 10
		Ui.label({
			Name = "Stats",
			Text = `{pickaxe.Damage} ore per hit, {swingsPerSecond} hits/sec`,
			Size = UDim2.new(0.55, -70, 0, 24),
			Position = UDim2.fromOffset(70, 42),
			Color = Ui.Colors.Muted,
			Parent = row,
		}).TextXAlignment =
			Enum.TextXAlignment.Left

		local action = Ui.button({
			Name = "Action",
			Text = "",
			Size = UDim2.new(0.4, 0, 0, 56),
			Position = UDim2.new(1, -10, 0.5, 0),
			AnchorPoint = Vector2.new(1, 0.5),
			Parent = row,
		})
		rows[pickaxe.Id] = action

		local busy = false
		action.Activated:Connect(function()
			if busy then
				return
			end
			local ownedSet = owned()
			if player:GetAttribute("EquippedPickaxe") == pickaxe.Id then
				return
			elseif ownedSet[pickaxe.Id] then
				Remotes.get().EquipPickaxe:FireServer(pickaxe.Id)
			else
				busy = true
				local ok, message = Remotes.get().BuyPickaxe:InvokeServer(pickaxe.Id)
				busy = false
				if typeof(message) == "string" then
					HudController.notify(message, if ok == true then "good" else "bad")
				end
			end
		end)
	end

	openButton.Activated:Connect(function()
		panel.Visible = not panel.Visible
		refresh()
	end)
	closeButton.Activated:Connect(function()
		panel.Visible = false
	end)

	for _, name in { "Coins", "OwnedPickaxes", "EquippedPickaxe" } do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end
	refresh()
end

return ShopController
