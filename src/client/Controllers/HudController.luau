--!strict
--[[
	HudController: Coins, backpack, refinery queue and pop-up messages.

	Everything shown here is read from Attributes the server sets on the
	player (see DataService.sync). The client never changes these values.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Ui = require(script.Parent.Parent.Ui)

local player = Players.LocalPlayer

local HudController = {}

local toastFrame: Frame

local function attrNumber(name: string): number
	local value = player:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

function HudController.notify(text: string, kind: string?)
	local color = if kind == "good" then Ui.Colors.Good elseif kind == "bad" then Ui.Colors.Bad else Ui.Colors.Info

	local toast = Instance.new("TextLabel")
	toast.Size = UDim2.new(1, 0, 0, 34)
	toast.BackgroundColor3 = Ui.Colors.Panel
	toast.BackgroundTransparency = 0.15
	toast.TextColor3 = color
	toast.Font = Ui.Font
	toast.TextScaled = true
	toast.Text = text
	toast.Parent = toastFrame
	Ui.corner(toast, 10)
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 4)
	padding.PaddingBottom = UDim.new(0, 4)
	padding.Parent = toast

	-- Keep at most 3 messages on screen.
	local toasts: { TextLabel } = {}
	for _, child in toastFrame:GetChildren() do
		if child:IsA("TextLabel") then
			table.insert(toasts, child)
		end
	end
	if #toasts > 3 then
		toasts[1]:Destroy()
	end

	task.delay(2.5, function()
		if toast.Parent then
			local fade =
				TweenService:Create(toast, TweenInfo.new(0.4), { TextTransparency = 1, BackgroundTransparency = 1 })
			fade:Play()
			fade.Completed:Wait()
			toast:Destroy()
		end
	end)
end

function HudController.init()
	local screen = Ui.getScreen()

	-- Top bar: Coins and backpack ----------------------------------------
	local top = Instance.new("Frame")
	top.Name = "TopBar"
	top.AnchorPoint = Vector2.new(0.5, 0)
	top.Position = UDim2.new(0.5, 0, 0, 8)
	top.Size = UDim2.fromOffset(420, 56)
	top.BackgroundTransparency = 1
	top.Parent = screen

	local coinsBox = Instance.new("Frame")
	coinsBox.Name = "Coins"
	coinsBox.Size = UDim2.fromScale(0.42, 1)
	coinsBox.BackgroundColor3 = Ui.Colors.Panel
	coinsBox.BackgroundTransparency = 0.1
	coinsBox.Parent = top
	Ui.corner(coinsBox)
	Ui.stroke(coinsBox, Ui.Colors.Accent)
	local coinsLabel = Ui.label({
		Name = "Value",
		Text = "Coins: 0",
		Size = UDim2.new(1, -16, 0.7, 0),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Color = Ui.Colors.Accent,
		Parent = coinsBox,
	})

	local bagBox = Instance.new("Frame")
	bagBox.Name = "Backpack"
	bagBox.AnchorPoint = Vector2.new(1, 0)
	bagBox.Position = UDim2.fromScale(1, 0)
	bagBox.Size = UDim2.fromScale(0.55, 1)
	bagBox.BackgroundColor3 = Ui.Colors.Panel
	bagBox.BackgroundTransparency = 0.1
	bagBox.ClipsDescendants = true
	bagBox.Parent = top
	Ui.corner(bagBox)
	Ui.stroke(bagBox)
	local bagFill = Instance.new("Frame")
	bagFill.Name = "Fill"
	bagFill.Size = UDim2.fromScale(0, 1)
	bagFill.BackgroundColor3 = Color3.fromRGB(150, 90, 200)
	bagFill.BorderSizePixel = 0
	bagFill.Parent = bagBox
	Ui.corner(bagFill)
	local bagLabel = Ui.label({
		Name = "Value",
		Text = "Ore 0/0",
		Size = UDim2.new(1, -16, 0.7, 0),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = bagBox,
	})

	local refineryLabel = Ui.label({
		Name = "Refinery",
		Text = "",
		Size = UDim2.new(1, 0, 0, 22),
		Position = UDim2.new(0, 0, 1, 4),
		Color = Ui.Colors.Muted,
		Parent = top,
	})

	-- Toasts under the top bar -------------------------------------------
	toastFrame = Instance.new("Frame")
	toastFrame.Name = "Toasts"
	toastFrame.AnchorPoint = Vector2.new(0.5, 0)
	toastFrame.Position = UDim2.new(0.5, 0, 0, 96)
	toastFrame.Size = UDim2.fromOffset(380, 130)
	toastFrame.BackgroundTransparency = 1
	toastFrame.Parent = Ui.getMessageScreen()
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 4)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = toastFrame

	-- Coins count up smoothly instead of jumping.
	local shownCoins = Instance.new("NumberValue")
	shownCoins.Value = attrNumber("Coins")
	shownCoins.Changed:Connect(function(value)
		coinsLabel.Text = `Coins: {Ui.formatNumber(value)}`
	end)
	coinsLabel.Text = `Coins: {Ui.formatNumber(shownCoins.Value)}`
	local coinsScale = Instance.new("UIScale")
	coinsScale.Parent = coinsBox

	-- The backpack bar pulses while it is full.
	local bagScale = Instance.new("UIScale")
	bagScale.Parent = bagBox
	local pulse = TweenService:Create(
		bagScale,
		TweenInfo.new(0.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Scale = 1.08 }
	)
	local wasFull = false

	-- Live updates --------------------------------------------------------
	local lastCoins = attrNumber("Coins")
	local function refresh()
		local coins = attrNumber("Coins")
		local ore = attrNumber("Ore")
		local capacity = math.max(1, attrNumber("Capacity"))
		local queue = attrNumber("RefineryQueue")

		TweenService:Create(shownCoins, TweenInfo.new(0.4, Enum.EasingStyle.Quad), { Value = coins }):Play()
		if coins > lastCoins then
			coinsScale.Scale = 1.12
			TweenService:Create(coinsScale, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		end
		lastCoins = coins

		local full = ore >= capacity
		if full and not wasFull then
			pulse:Play()
		elseif not full and wasFull then
			pulse:Cancel()
			bagScale.Scale = 1
		end
		wasFull = full
		bagLabel.Text = if ore >= capacity then `FULL {ore}/{capacity}` else `Ore {ore}/{capacity}`
		bagFill.BackgroundColor3 = if ore >= capacity then Ui.Colors.Bad else Color3.fromRGB(150, 90, 200)
		TweenService:Create(bagFill, TweenInfo.new(0.15), { Size = UDim2.fromScale(ore / capacity, 1) }):Play()
		refineryLabel.Text = if queue > 0 then `Refinery: {queue} ore left` else ""
	end

	for _, name in { "Coins", "Ore", "Capacity", "RefineryQueue" } do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end
	refresh()

	Remotes.get().Notify.OnClientEvent:Connect(function(text: unknown, kind: unknown)
		if typeof(text) == "string" then
			HudController.notify(text, if typeof(kind) == "string" then kind else nil)
		end
	end)
end

return HudController
