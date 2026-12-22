--!strict
--[[
	StarterController: the Starter Bundle's window and its button.

	The window opens by itself once, a little after a player leaves the shop with their
	first pickaxe. After that it only opens from its button or the Game Pass Shop. There
	is no countdown: the offer stays until they buy it.

	The server (PassService) decides who can buy it, with the "StarterOffer" attribute,
	and gives everything. When it can't be bought, none of this shows.
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local Passes = require(ReplicatedStorage.Shared.Passes)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local CosmeticIcons = require(script.Parent.Parent.CosmeticIcons)
local CosmeticPicture = require(script.Parent.Parent.CosmeticPicture)
local Look = require(script.Parent.Parent.Look)
local MenuBar = require(script.Parent.Parent.MenuBar)
local RobuxPrice = require(script.Parent.Parent.RobuxPrice)
local Ui = require(script.Parent.Parent.Ui)

local player = Players.LocalPlayer

local StarterController = {}

local WIDTH, HEIGHT = 640, 372
local LEFT = 250 -- how wide the picture is
local ROW_HEIGHT, GAP = 62, 8
local TOP = 74
local BUNDLE = Config.StarterBundle
local TEAL = Color3.fromRGB(28, 160, 152)

local panel: Frame? = nil
local onOpen: () -> () = function() end

function StarterController.isOffered(): boolean
	return player:GetAttribute("StarterOffer") == true
end

function StarterController.open()
	if panel and StarterController.isOffered() then
		Ui.setOpen(panel, true)
		onOpen()
	end
end

function StarterController.close()
	if panel then
		Ui.setOpen(panel, false)
	end
end

local function coins(): number
	local income = player:GetAttribute("RefineryIncome")
	return Passes.packCoins(BUNDLE, if typeof(income) == "number" then income else 0)
end

-- One thing in the bundle: a picture, its name and a line about it.
local function addRow(parent: Instance, index: number, about: string, icon: (Ui.IconProps) -> GuiObject): TextLabel
	local width = WIDTH - LEFT - 42
	local row = Look.box(
		"Row" .. index,
		UDim2.fromOffset(width, ROW_HEIGHT),
		UDim2.fromOffset(LEFT + 28, TOP + (index - 1) * (ROW_HEIGHT + GAP)),
		Ui.Colors.Panel,
		parent
	)
	Ui.chunky(row, 16, 3)
	local disc = Look.box("Disc", UDim2.fromOffset(46, 46), UDim2.fromOffset(9, 8), Look.Night, row)
	Ui.corner(disc, 23)
	icon({ Size = 32, Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), Parent = disc })
	Look.leftLabel(row, "About", Vector2.new(width - 78, 18), Vector2.new(66, 36), Ui.Colors.Soft).Text = about
	return Look.leftLabel(row, "What", Vector2.new(width - 78, 25), Vector2.new(66, 9))
end

local function doubleIcon(props: Ui.IconProps): GuiObject
	return Ui.label({
		Name = "Double",
		Text = "2x",
		Size = UDim2.fromOffset(props.Size, props.Size),
		Position = props.Position,
		AnchorPoint = props.AnchorPoint,
		Color = Ui.Colors.Good,
		Parent = props.Parent,
	})
end

-- Another window is open, so the offer waits for its turn. Every window is Active.
local function isBusy(): boolean
	if Ui.isFocused() then
		return true
	end
	for _, item in Ui.getScreen():GetChildren() do
		if item:IsA("Frame") and item.Active and item.Visible then
			return true
		end
	end
	return false
end

function StarterController.init()
	local skin = Cosmetics.skin(BUNDLE.Skin :: string)
	assert(skin, "The Starter Bundle needs a skin that exists")

	local frame = Look.box(
		"StarterPanel",
		UDim2.fromOffset(WIDTH, HEIGHT),
		UDim2.fromScale(0.5, 0.5),
		Ui.Colors.Card,
		Ui.getScreen()
	)
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Active = true
	frame.Visible = false
	frame.ZIndex = 10
	Ui.chunky(frame, 24, 5)
	Ui.fit(frame)
	panel = frame

	Look.header(frame, BUNDLE.DisplayName, TEAL, CosmeticIcons.gift)
	Ui.button({
		Name = "Close",
		Text = "X",
		Size = UDim2.fromOffset(50, 50),
		Position = UDim2.new(1, -10, 0, 10),
		AnchorPoint = Vector2.new(1, 0),
		Color = Ui.Colors.Bad,
		Parent = frame,
	}).Activated
		:Connect(StarterController.close)

	local listHeight = 3 * ROW_HEIGHT + 2 * GAP
	local scene = Look.scene(frame, Vector2.new(LEFT, listHeight), Vector2.new(14, TOP), {
		Color = skin.Glow:Lerp(skin.Body, 0.45),
		Rays = true,
		Stars = 20,
	})
	Look.stand(scene.Frame)
	local holder = Look.box("Holder", UDim2.new(1, 0, 1, -14), UDim2.new(), nil, scene.Frame)
	local picture = CosmeticPicture.new(holder)

	local bonus = Cosmetics.coinBonus(skin.Id)
	addRow(frame, 1, `+{bonus}% Coins while you wear it`, Ui.pickIcon).Text = `{skin.DisplayName} skin`
	local coinLabel = addRow(frame, 2, "To spend right away", Ui.coin)
	addRow(frame, 3, `For {BUNDLE.BoostMinutes} minutes of playing`, doubleIcon).Text = "2x refinery Coins"

	local bottom = TOP + listHeight + 14
	local note = Ui.label({
		Name = "Note",
		Text = "One per player",
		Size = UDim2.fromOffset(LEFT, 24),
		Position = UDim2.fromOffset(14, bottom + 6),
		Parent = frame,
	})
	note.TextColor3 = Ui.Colors.Gold
	Ui.label({
		Name = "NoRush",
		Text = "No rush, it stays here until you want it",
		Size = UDim2.fromOffset(LEFT, 18),
		Position = UDim2.fromOffset(14, bottom + 32),
		Color = Ui.Colors.Soft,
		Parent = frame,
	})
	local buy = Ui.button({
		Name = "Buy",
		Text = if BUNDLE.Id == 0 then "Try free (Studio)" else "Buy",
		Size = UDim2.fromOffset(WIDTH - LEFT - 42, 60),
		Position = UDim2.fromOffset(LEFT + 28, bottom),
		Color = Ui.Colors.Good,
		Parent = frame,
	})
	buy.Activated:Connect(function()
		-- Roblox's own window asks for the money.
		Remotes.get().BuyPass:FireServer(BUNDLE.Key)
	end)
	if BUNDLE.Id ~= 0 then
		RobuxPrice.load(BUNDLE.Id, Enum.InfoType.Product, function(price)
			buy.Text = `{price} Robux`
		end)
	end

	local function refreshCoins()
		coinLabel.Text = `{Ui.formatNumber(coins())} Coins` -- the exact number, before anyone pays
	end
	player:GetAttributeChangedSignal("RefineryIncome"):Connect(refreshCoins)
	refreshCoins()
	onOpen = function()
		picture.show(skin)
	end

	local entry = MenuBar.add({
		Name = "StarterBundle",
		Label = "Bundle",
		Order = 40, -- last, so nothing moves when it goes away
		Color = TEAL,
		Icon = CosmeticIcons.gift,
		Activated = function()
			if Ui.isOpen(frame) then
				StarterController.close()
			else
				StarterController.open()
			end
		end,
	})
	entry.Button.Visible = StarterController.isOffered()

	-- Only when it becomes available while playing, not every time they join.
	local shownOnce = StarterController.isOffered()
	player:GetAttributeChangedSignal("StarterOffer"):Connect(function()
		local offered = StarterController.isOffered()
		entry.Button.Visible = offered
		if not offered then
			StarterController.close()
		elseif not shownOnce then
			shownOnce = true
			repeat
				task.wait(Config.StarterBundleDelay)
			until not isBusy()
			StarterController.open()
		end
	end)
	-- Shops and villagers open their own windows, so this one steps aside.
	ProximityPromptService.PromptTriggered:Connect(StarterController.close)
	RunService.RenderStepped:Connect(function()
		if frame.Visible then
			picture.turn(os.clock())
		end
	end)
end

return StarterController
