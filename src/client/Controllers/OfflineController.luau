--!strict
--[[
	OfflineController: the "Welcome back" card.

	Shows the Coins the refinery made while the player was away. The server
	(OfflineService) works out the amount and pays it when they tap Collect.
	Closing the card keeps the Coins for the next visit.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Drones = require(ReplicatedStorage.Shared.Drones)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local HudController = require(script.Parent.HudController)
local Ui = require(script.Parent.Parent.Ui)

local player = Players.LocalPlayer

local OfflineController = {}

local GRAY = Color3.fromRGB(120, 122, 168)

local shown: Frame? = nil

function OfflineController.isOpen(): boolean
	return shown ~= nil and shown.Visible
end

local function attribute(name: string): number
	local value = player:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

-- "3 h 20 min", or only the part that matters.
local function describeTime(seconds: number): string
	local minutes = math.floor(seconds / 60)
	local hours = math.floor(minutes / 60)
	if hours >= 48 then
		return `{math.floor(hours / 24)} days`
	elseif hours == 0 then
		return `{minutes} min`
	elseif minutes % 60 == 0 then
		return `{hours} h`
	end
	return `{hours} h {minutes % 60} min`
end

function OfflineController.init()
	local card = Instance.new("Frame")
	card.Name = "OfflineCard"
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Size = UDim2.fromOffset(380, 262)
	card.BackgroundColor3 = Ui.Colors.Card
	card.Active = true
	card.Visible = false
	card.ZIndex = 10
	card.Parent = Ui.getScreen()
	shown = card
	Ui.chunky(card, 22, 4)
	local pop = Instance.new("UIScale")
	pop.Parent = card

	Ui.label({
		Name = "Title",
		Text = "Welcome back!",
		Size = UDim2.new(1, -120, 0, 36),
		Position = UDim2.new(0.5, 0, 0, 14),
		AnchorPoint = Vector2.new(0.5, 0),
		Parent = card,
	})
	local close = Ui.button({
		Name = "Close",
		Text = "X",
		Size = UDim2.fromOffset(46, 44),
		Position = UDim2.new(1, -10, 0, 10),
		AnchorPoint = Vector2.new(1, 0),
		Color = Ui.Colors.Bad,
		Parent = card,
	})
	local story = Ui.label({
		Name = "Story",
		Text = "",
		Size = UDim2.new(1, -40, 0, 22),
		Position = UDim2.fromOffset(20, 60),
		Color = Ui.Colors.Soft,
		Parent = card,
	})

	local well = Instance.new("Frame")
	well.Name = "Amount"
	well.Size = UDim2.new(1, -40, 0, 60)
	well.Position = UDim2.fromOffset(20, 90)
	well.BackgroundColor3 = Ui.Colors.Well
	well.Parent = card
	Ui.corner(well, 16)
	Ui.stroke(well, Ui.Colors.Outline, 3)
	Ui.coin({
		Size = 40,
		Position = UDim2.new(0, 14, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		Parent = well,
	})
	local amount = Ui.label({
		Name = "Value",
		Text = "0",
		Size = UDim2.new(1, -84, 0, 40),
		Position = UDim2.new(0, 66, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		Color = Ui.Colors.Gold,
		Parent = well,
	})

	local collect = Ui.button({
		Name = "Collect",
		Text = "Collect",
		Size = UDim2.fromOffset(220, 56),
		Position = UDim2.new(0.5, 0, 0, 162),
		AnchorPoint = Vector2.new(0.5, 0),
		Color = Ui.Colors.Good,
		Parent = card,
	})
	Ui.label({
		Name = "Limit",
		Text = `Your refinery earns for up to {Config.Offline.MaxHours} hours while you're away.`,
		Size = UDim2.new(1, -40, 0, 18),
		Position = UDim2.fromOffset(20, 230),
		Color = Ui.Colors.Soft,
		Parent = card,
	})

	local busy = false
	local closed = false -- they said "later"; don't ask again this visit

	local function refresh()
		local coins = attribute("OfflineCoins")
		local show = coins > 0 and not closed
		local away = attribute("OfflineSeconds")
		local drones = Drones.count(attribute("Rebirths"))
		local makers = if drones == 0
			then "Your refinery"
			elseif drones == 1 then "Your refinery and drone"
			else "Your refinery and drones"
		amount.Text = Ui.formatNumber(coins)
		story.Text = if away > 0
			then `You were away {describeTime(away)}. {makers} made:`
			else `{makers} made this while you were away:`
		collect.Text = if busy then "..." else "Collect"
		collect.BackgroundColor3 = if busy then GRAY else Ui.Colors.Good
		if show and not card.Visible then
			pop.Scale = 0.6
			TweenService:Create(pop, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
				:Play()
		end
		card.Visible = show
	end

	close.Activated:Connect(function()
		closed = true
		refresh()
		HudController.notify("Your Coins are saved for your next visit.", "info")
	end)
	collect.Activated:Connect(function()
		if busy then
			return
		end
		busy = true
		refresh()
		local coins = attribute("OfflineCoins")
		local worked, ok, message = pcall(function()
			return Remotes.get().Claim:InvokeServer("Offline")
		end)
		busy = false
		if worked and ok == true then
			HudController.notify(`+{Ui.formatNumber(coins)} Coins from your refinery!`, "good")
		else
			HudController.notify(
				if worked then tostring(message) else "That didn't go through. Please try again.",
				"bad"
			)
		end
		refresh()
	end)

	for _, name in { "OfflineCoins", "OfflineSeconds", "Rebirths" } do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end
	refresh()
end

return OfflineController
