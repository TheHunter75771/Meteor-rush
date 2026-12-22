--!strict
--[[
	HudController: Coins, backpack, refinery queue and pop-up messages.

	Everything shown here is read from Attributes the server sets on the
	player (see DataService.sync). The client never changes these values.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local TopBar = require(script.Parent.Parent.TopBar)
local TopSpot = require(script.Parent.Parent.TopSpot)
local Ui = require(script.Parent.Parent.Ui)
local UiSound = require(script.Parent.Parent.UiSound)

local player = Players.LocalPlayer

local HudController = {}

local POP_IN = TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local POP_OUT = TweenInfo.new(0.15, Enum.EasingStyle.Back, Enum.EasingDirection.In)

local function attrNumber(name: string): number
	local value = player:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

-- `sound` is a name from UiSound, or "None". Left out, it follows from the kind: "good"
-- sounds like something the player just did worked, so news needs "Info".
function HudController.notify(text: string, kind: string?, sound: string?)
	local color = if kind == "good" then Ui.Colors.Good elseif kind == "bad" then Ui.Colors.Bad else Ui.Colors.Info
	if UiSound.isName(sound) then
		UiSound.play(sound :: any)
	elseif sound ~= "None" then
		UiSound.play(if kind == "good" then "Good" elseif kind == "bad" then "Bad" else "Info")
	end

	TopSpot.message(text, function(hold)
		local toast = Instance.new("Frame")
		toast.Name = "Toast"
		toast.AnchorPoint = Vector2.new(0.5, 0)
		toast.Size = UDim2.fromOffset(400, 40)
		toast.Position = UDim2.fromScale(0.5, 0)
		toast.BackgroundColor3 = color
		toast.Parent = TopSpot.getHolder()
		Ui.chunky(toast, 20, 3)
		Ui.label({
			Name = "Words",
			Text = text,
			Size = UDim2.new(1, -32, 0, 28),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Parent = toast,
		})
		local pop = Instance.new("UIScale")
		pop.Scale = 0.6
		pop.Parent = toast
		TweenService:Create(pop, POP_IN, { Scale = 1 }):Play()
		hold()
		TweenService:Create(pop, POP_OUT, { Scale = 0 }):Play()
		task.wait(POP_OUT.Time)
		toast:Destroy()
	end, kind == "bad")
end

function HudController.init()
	-- Top bar: Coins and backpack ----------------------------------------
	local top = TopBar.getRow()

	local coinsBox = Instance.new("Frame")
	coinsBox.Name = "Coins"
	coinsBox.Size = UDim2.new(0, 160, 1, 0)
	coinsBox.BackgroundColor3 = Ui.Colors.Panel
	coinsBox.Parent = top
	Ui.chunky(coinsBox, 16, 3)
	local coinsGlass = Instance.new("Frame")
	coinsGlass.Name = "Glass"
	coinsGlass.AnchorPoint = Vector2.new(0, 0.5)
	coinsGlass.Position = UDim2.new(0, 24, 0.5, 0)
	coinsGlass.Size = UDim2.new(1, -31, 0, 32)
	coinsGlass.BackgroundColor3 = Ui.Colors.Well
	coinsGlass.Parent = coinsBox
	Ui.well(coinsGlass)
	Ui.coin({
		Size = 39,
		Position = UDim2.new(0, 4, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		Parent = coinsBox,
	})
	local coinsLabel = Ui.label({
		Name = "Value",
		Text = "0",
		Size = UDim2.new(1, -62, 0, 32),
		Position = UDim2.new(0, 50, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		Color = Ui.Colors.Gold,
		Parent = coinsBox,
	})
	coinsLabel.TextXAlignment = Enum.TextXAlignment.Left

	local bagBox = Instance.new("Frame")
	bagBox.Name = "Backpack"
	bagBox.Position = UDim2.fromOffset(173, 0)
	bagBox.Size = UDim2.new(0, 190, 1, 0)
	bagBox.BackgroundColor3 = Ui.Colors.Panel
	bagBox.Parent = top
	Ui.chunky(bagBox, 16, 3)
	-- The bar inside, which fills up as you mine.
	local bagBar = Instance.new("Frame")
	bagBar.Name = "Bar"
	bagBar.AnchorPoint = Vector2.new(0, 0.5)
	bagBar.Position = UDim2.new(0, 50, 0.5, 0)
	bagBar.Size = UDim2.new(1, -62, 0, 29)
	bagBar.BackgroundColor3 = Ui.Colors.Well
	bagBar.BorderSizePixel = 0
	bagBar.Parent = bagBox
	Ui.well(bagBar)
	local bagFill = Instance.new("Frame")
	bagFill.Name = "Fill"
	bagFill.Size = UDim2.fromScale(0, 1)
	bagFill.BorderSizePixel = 0
	bagFill.Parent = bagBar
	Ui.tube(bagFill)
	-- Marks along the bar, like on a gauge.
	for i = 1, 4 do
		local mark = Instance.new("Frame")
		mark.Name = "Mark"
		mark.AnchorPoint = Vector2.new(0.5, 1)
		mark.Position = UDim2.fromScale(i / 5, 1)
		mark.Size = UDim2.new(0, 2, if i % 2 == 0 then 0.22 else 0.14, 0)
		mark.BackgroundColor3 = Ui.Colors.Steel
		mark.BackgroundTransparency = 0.45
		mark.BorderSizePixel = 0
		mark.Parent = bagBar
	end
	Ui.bagIcon({
		Size = 37,
		Position = UDim2.new(0, 8, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		Parent = bagBox,
	})
	local bagLabel = Ui.label({
		Name = "Value",
		Text = "0 / 0",
		Size = UDim2.new(1, -12, 0, 25),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = bagBar,
	})

	local refineryPlate = Instance.new("Frame")
	refineryPlate.Name = "RefineryPlate"
	refineryPlate.AnchorPoint = Vector2.new(0.5, 0)
	refineryPlate.Position = UDim2.new(0.5, 0, 1, 5)
	refineryPlate.Size = UDim2.fromOffset(270, 28)
	refineryPlate.BackgroundColor3 = Ui.Colors.Panel
	refineryPlate.Visible = false
	refineryPlate.Parent = top
	Ui.chunky(refineryPlate, 10, 2)
	local refineryLabel = Ui.label({
		Name = "Refinery",
		Text = "",
		Size = UDim2.new(1, -20, 0, 21),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Color = Ui.Colors.Soft,
		Parent = refineryPlate,
	})

	-- Coins count up smoothly instead of jumping.
	local shownCoins = Instance.new("NumberValue")
	shownCoins.Value = attrNumber("Coins")
	shownCoins.Changed:Connect(function(value)
		coinsLabel.Text = Ui.formatNumber(value)
	end)
	coinsLabel.Text = Ui.formatNumber(shownCoins.Value)
	local coinsScale = Instance.new("UIScale")
	coinsScale.Parent = coinsBox

	-- The backpack bar pulses while it is full.
	local bagScale = Instance.new("UIScale")
	bagScale.Parent = bagBox
	local pulse = TweenService:Create(
		bagScale,
		TweenInfo.new(0.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Scale = 1.04 }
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
		bagLabel.Text = if full then "FULL!" else `{Ui.formatNumber(ore)} / {Ui.formatNumber(capacity)} ore`
		bagFill.BackgroundColor3 = if full then Ui.Colors.Bad else Color3.fromRGB(150, 76, 232)
		TweenService
			:Create(bagFill, TweenInfo.new(0.15), { Size = UDim2.fromScale(math.clamp(ore / capacity, 0, 1), 1) })
			:Play()
		-- The line under the row: what to do now, or what is going on.
		refineryLabel.TextColor3 = if full then Ui.Colors.Gold else Ui.Colors.Soft
		refineryLabel.Text = if full
			then "Take your ore to your base!"
			elseif queue > 0 then `Your refinery: {Ui.formatNumber(queue)} ore to go`
			else ""
		-- A phone only has room for what to do now.
		refineryPlate.Visible = refineryLabel.Text ~= "" and (full or not Ui.isPhone())
	end

	for _, name in { "Coins", "Ore", "Capacity", "RefineryQueue" } do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end
	refresh()

	-- While you hold MINE, the server says "Backpack full!" again and again. Once is enough
	-- to hear.
	local heardAt: { [string]: number } = {}
	Remotes.get().Notify.OnClientEvent:Connect(function(text: unknown, kind: unknown, sound: unknown)
		if typeof(text) ~= "string" then
			return
		end
		local now = os.clock()
		for heard, at in heardAt do
			if now - at >= Config.UiSounds.RepeatAfter then
				heardAt[heard] = nil
			end
		end
		local again = heardAt[text] ~= nil
		heardAt[text] = heardAt[text] or now
		HudController.notify(
			text,
			if typeof(kind) == "string" then kind else nil,
			if again then "None" elseif typeof(sound) == "string" then sound else nil
		)
	end)
end

return HudController
