--!strict
--[[
	MerchantController: the traveling merchant's shop window, and the timers of the
	charms you bought.

	Every row says exactly what you get and what it costs. The server
	(MerchantService) checks and sells.
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Rebirths = require(ReplicatedStorage.Shared.Rebirths)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local WorldEvents = require(ReplicatedStorage.Shared.WorldEvents)
local HudController = require(script.Parent.HudController)
local PromptLock = require(script.Parent.Parent.PromptLock)
local Ui = require(script.Parent.Parent.Ui)

local MerchantController = {}

local player = Players.LocalPlayer
local settings = Config.WorldEvents.Merchant

local GRAY = Color3.fromRGB(120, 122, 168)
local PURPLE = Color3.fromRGB(128, 78, 190)
local ROW_HEIGHT = 66
local TOP = 82

local ICON_COLORS: { [string]: Color3 } = {
	Whetstone = Color3.fromRGB(130, 160, 200),
	Boots = Color3.fromRGB(180, 118, 72),
	Lantern = Color3.fromRGB(255, 190, 96),
	Globe = Color3.fromRGB(58, 82, 190),
	Telescope = Color3.fromRGB(206, 158, 74),
	Geode = Color3.fromRGB(168, 96, 232),
	Idol = Color3.fromRGB(255, 205, 60),
}

type Row = {
	Frame: Frame,
	Icon: Frame,
	Title: TextLabel,
	Text: TextLabel,
	Button: TextButton,
	Id: string,
}

local window: Frame? = nil
local timeLabel: TextLabel? = nil
local rows: { Row } = {}
local counter: BasePart? = nil -- the cart whose window is open
local busy = false

local function getNumber(name: string): number
	local value = player:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

local function owns(id: string): boolean
	local list = player:GetAttribute("Keepsakes")
	return typeof(list) == "string" and table.find(list:split(","), id) ~= nil
end

-- Everything on sale: the charms first, then today's keepsakes.
local function goods(): { string }
	local ids: { string } = {}
	for _, charm in settings.Charms do
		table.insert(ids, charm.Id)
	end
	for _, id in WorldEvents.stock() do
		table.insert(ids, id)
	end
	return ids
end

local function refreshRow(row: Row)
	local charm, keepsake = WorldEvents.charm(row.Id), WorldEvents.keepsake(row.Id)
	row.Frame.Visible = charm ~= nil or keepsake ~= nil
	row.Icon.BackgroundColor3 = ICON_COLORS[row.Id] or Ui.Colors.Gold
	local price, taken = 0, nil :: string?
	if charm then
		row.Title.Text = charm.DisplayName
		row.Text.Text = charm.Text
		price = getNumber("CharmPrice")
		if getNumber(WorldEvents.charmAttribute(row.Id)) + settings.CharmTime > settings.CharmMax then
			taken = "Plenty"
		end
	elseif keepsake then
		row.Title.Text = keepsake.DisplayName
		row.Text.Text = `{keepsake.Text}. For your plot.`
		price = Rebirths.price(keepsake.Price, Rebirths.of(player))
		if owns(row.Id) then
			taken = "Yours"
		end
	end
	row.Button.Text = taken or `{Ui.formatNumber(price)} Coins`
	row.Button.BackgroundColor3 = if taken
		then GRAY
		elseif getNumber("Coins") < price then Ui.Colors.Bad
		else Ui.Colors.Good
end

local function refresh()
	local frame = window
	if frame == nil or not frame.Visible then
		return
	end
	local ids = goods()
	for i, row in rows do
		row.Id = ids[i] or ""
		refreshRow(row)
	end
	frame.Size = UDim2.fromOffset(520, TOP + math.min(#ids, #rows) * (ROW_HEIGHT + 8) + 10)
end

function MerchantController.close()
	counter = nil
	if window then
		window.Visible = false
	end
	PromptLock.set("Merchant", false)
end

local function open(part: BasePart)
	local frame = window
	if frame == nil then
		return
	end
	counter = part
	frame.Visible = true
	PromptLock.set("Merchant", true)
	refresh()
end

local function buy(id: string)
	if busy or id == "" then
		return
	end
	busy = true
	local worked, ok, message = pcall(function()
		return Remotes.get().BuyMerchant:InvokeServer(id)
	end)
	busy = false
	if worked then
		HudController.notify(tostring(message), if ok == true then "good" else "bad")
	else
		HudController.notify("That didn't go through. Please try again.", "bad")
	end
	refresh()
end

local function buildRow(parent: Frame, index: number): Row
	local frame = Instance.new("Frame")
	frame.Name = "Row" .. index
	frame.Position = UDim2.fromOffset(14, TOP + (index - 1) * (ROW_HEIGHT + 8))
	frame.Size = UDim2.new(1, -28, 0, ROW_HEIGHT)
	frame.BackgroundColor3 = Ui.Colors.Well
	frame.Parent = parent
	Ui.corner(frame, 14)
	Ui.stroke(frame, Ui.Colors.Outline, 3)
	local icon = Instance.new("Frame")
	icon.Name = "Icon"
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, 12, 0.5, 0)
	icon.Size = UDim2.fromOffset(38, 38)
	icon.Parent = frame
	Ui.corner(icon, if index <= #settings.Charms then 10 else 19) -- charms square, keepsakes round
	Ui.stroke(icon, Ui.Colors.Outline, 3)
	Ui.shade(icon)
	local title = Ui.label({
		Name = "Title",
		Text = "",
		Size = UDim2.new(1, -212, 0, 26),
		Position = UDim2.fromOffset(62, 8),
		Parent = frame,
	})
	title.TextXAlignment = Enum.TextXAlignment.Left
	local text = Ui.label({
		Name = "Text",
		Text = "",
		Size = UDim2.new(1, -212, 0, 19),
		Position = UDim2.fromOffset(62, 37),
		Color = Ui.Colors.Soft,
		Parent = frame,
	})
	text.TextXAlignment = Enum.TextXAlignment.Left
	local button = Ui.button({
		Name = "Buy",
		Text = "",
		Size = UDim2.fromOffset(134, 46),
		Position = UDim2.new(1, -10, 0.5, 0),
		AnchorPoint = Vector2.new(1, 0.5),
		Color = Ui.Colors.Good,
		Parent = frame,
	})
	local row: Row = { Frame = frame, Icon = icon, Title = title, Text = text, Button = button, Id = "" }
	button.Activated:Connect(function()
		buy(row.Id)
	end)
	return row
end

local function buildWindow()
	local frame = Instance.new("Frame")
	frame.Name = "MerchantPanel"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromOffset(520, 390)
	frame.BackgroundColor3 = Ui.Colors.Card
	frame.Active = true
	frame.Visible = false
	frame.ZIndex = 10
	frame.Parent = Ui.getScreen()
	Ui.chunky(frame, 22, 5)
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, -86, 0, 56)
	header.Position = UDim2.fromOffset(10, 10)
	header.BackgroundColor3 = PURPLE
	header.Parent = frame
	Ui.chunky(header, 16, 3)
	local title = Ui.label({
		Name = "Title",
		Text = "Traveling merchant",
		Size = UDim2.new(1, -170, 0, 32),
		Position = UDim2.fromOffset(14, 12),
		Parent = header,
	})
	title.TextXAlignment = Enum.TextXAlignment.Left
	local leaves = Ui.label({
		Name = "Leaves",
		Text = "",
		Size = UDim2.fromOffset(142, 22),
		Position = UDim2.new(1, -12, 0.5, 0),
		AnchorPoint = Vector2.new(1, 0.5),
		Color = Ui.Colors.Gold,
		Parent = header,
	})
	leaves.TextXAlignment = Enum.TextXAlignment.Right
	timeLabel = leaves
	Ui.button({
		Name = "Close",
		Text = "X",
		Size = UDim2.fromOffset(56, 56),
		Position = UDim2.new(1, -10, 0, 10),
		AnchorPoint = Vector2.new(1, 0),
		Color = Ui.Colors.Bad,
		Parent = frame,
	}).Activated
		:Connect(MerchantController.close)
	for i = 1, #settings.Charms + settings.KeepsakesPerVisit do
		table.insert(rows, buildRow(frame, i))
	end
	window = frame
end

-- "Star Whetstone 9:41" on the right edge, under the 2x Coins
-- timer and the friend bonus (see PerkController).
local function buildCharmTimers()
	for i, charm in settings.Charms do
		local label = Ui.label({
			Name = "CharmTimer" .. charm.Id,
			Text = "",
			Size = UDim2.fromOffset(190, 22),
			Position = UDim2.new(1, -16, 0, 150 + (i - 1) * 25),
			AnchorPoint = Vector2.new(1, 0),
			Color = Color3.fromRGB(214, 180, 255),
			Parent = Ui.getScreen(),
		})
		label.TextXAlignment = Enum.TextXAlignment.Right
		local attribute = WorldEvents.charmAttribute(charm.Id)
		local function update()
			local left = getNumber(attribute)
			label.Visible = left > 0
			label.Text = string.format("%s %d:%02d", charm.DisplayName, left // 60, left % 60)
		end
		player:GetAttributeChangedSignal(attribute):Connect(update)
		update()
	end
end

local function walkedAway(part: BasePart): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root == nil or not root:IsA("BasePart") or (root.Position - part.Position).Magnitude > Config.Stations.Range
end

function MerchantController.init()
	buildWindow()
	buildCharmTimers()
	ProximityPromptService.PromptTriggered:Connect(function(prompt, who)
		local part = prompt.Parent
		if who == player and prompt.Name == "MerchantPrompt" and part and part:IsA("BasePart") then
			open(part)
		end
	end)
	for _, name in { "Coins", "Rebirths", "CharmPrice", "Keepsakes" } do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end
	Workspace:GetAttributeChangedSignal("MerchantStock"):Connect(refresh)
	task.spawn(function()
		while true do
			task.wait(0.25)
			local part, label = counter, timeLabel
			if part == nil or label == nil then
				continue
			end
			if walkedAway(part) or not WorldEvents.isOn("Merchant") then
				MerchantController.close()
			else
				local left = math.ceil(WorldEvents.timeLeft())
				label.Text = string.format("Leaves in %d:%02d", left // 60, left % 60)
			end
		end
	end)
end

return MerchantController
