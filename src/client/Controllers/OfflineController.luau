--!strict
--[[
	OfflineController: the "Welcome back" card.

	Shows the Coins the refinery made while the player was away. The server
	(OfflineService) works out the amount and pays it when they tap Collect.
	Closing the card keeps the Coins for the next visit.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local HudController = require(script.Parent.HudController)
local Look = require(script.Parent.Parent.Look)
local TopBar = require(script.Parent.Parent.TopBar)
local Ui = require(script.Parent.Parent.Ui)

local player = Players.LocalPlayer

local OfflineController = {}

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
	TopBar.onPlaced(function()
		-- Clear of the quest cards on a small screen. On a phone they step aside for it.
		card.Position = UDim2.new(0.5, if Ui.isPhone() then 0 else TopBar.getSpot(), 0.5, 0)
	end)
	card.Size = UDim2.fromOffset(400, 266)
	card.BackgroundColor3 = Ui.Colors.Card
	card.Active = true
	card.Visible = false
	card.ZIndex = 10
	card.Parent = Ui.getScreen()
	shown = card
	Ui.chunky(card, 22, 4)
	Ui.fit(card)

	Look.header(card, "Welcome back!", Ui.Colors.Info, Look.icon("Clock"))
	local story = Ui.label({
		Name = "Story",
		Text = "",
		Size = UDim2.new(1, -40, 0, 22),
		Position = UDim2.fromOffset(20, 69),
		Color = Ui.Colors.Soft,
		Parent = card,
	})

	local well = Instance.new("Frame")
	well.Name = "Amount"
	well.Size = UDim2.new(1, -40, 0, 60)
	well.Position = UDim2.fromOffset(20, 98)
	well.BackgroundColor3 = Ui.Colors.Well
	well.Parent = card
	Ui.well(well)
	Ui.coin({
		Size = 48,
		Position = UDim2.new(0, 10, 0.5, 0),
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
		Position = UDim2.new(0.5, 0, 0, 168),
		AnchorPoint = Vector2.new(0.5, 0),
		Color = Ui.Colors.Good,
		Parent = card,
	})
	Ui.label({
		Name = "Limit",
		Text = `Your refinery earns for up to {Config.Offline.MaxHours} hours while you're away.`,
		Size = UDim2.new(1, -40, 0, 18),
		Position = UDim2.fromOffset(20, 234),
		Color = Ui.Colors.Soft,
		Parent = card,
	})

	local busy = false
	local closed = false -- they said "later"; don't ask again this visit

	local function refresh()
		local coins = attribute("OfflineCoins")
		local show = coins > 0 and not closed
		local away = attribute("OfflineSeconds")
		local drones = attribute("Drones")
		local makers = if drones == 0
			then "Your refinery"
			elseif drones == 1 then "Your refinery and drone"
			else "Your refinery and drones"
		amount.Text = Ui.formatNumber(coins)
		story.Text = if away > 0
			then `You were away {describeTime(away)}. {makers} made:`
			else `{makers} made this while you were away:`
		collect.Text = if busy then "..." else "Collect"
		collect.BackgroundColor3 = if busy then Ui.Colors.Off else Ui.Colors.Good
		Ui.setOpen(card, show)
	end

	Look.close(card, function()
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
			HudController.notify(`+{Ui.formatNumber(coins)} Coins from your refinery!`, "good", "Collect")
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
