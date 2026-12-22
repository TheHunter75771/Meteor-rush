--!strict
--[[
	MerchantController: the traveling merchant's shop window, and the timers of the
	charms you bought.

	A little stall: an awning, a shelf with the goods turning slowly on it, and the
	merchant's words at the bottom. Every card says exactly what you get and what it
	costs. The server (MerchantService) checks and sells.
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Rebirths = require(ReplicatedStorage.Shared.Rebirths)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local WorldEvents = require(ReplicatedStorage.Shared.WorldEvents)
local BuySound = require(script.Parent.Parent.BuySound)
local HudController = require(script.Parent.HudController)
local PromptLock = require(script.Parent.Parent.PromptLock)
local Ui = require(script.Parent.Parent.Ui)

local MerchantController = {}

local player = Players.LocalPlayer
local settings = Config.WorldEvents.Merchant

local GRAY = Color3.fromRGB(120, 122, 168)
local PURPLE = Color3.fromRGB(128, 78, 190)
local CREAM = Color3.fromRGB(255, 240, 214)
local WOOD = Color3.fromRGB(150, 98, 58)
local WHITE = Color3.new(1, 1, 1)

local CARD, CARD_HEIGHT, GAP, EDGE = 182, 318, 12, 18 -- the cards, in UI pixels
local TOP = 150 -- where the cards start
local STAGE = 146 -- height of a card's picture
local STRIPES = 14 -- of the awning

local GLOW: { [string]: Color3 } = {
	Whetstone = Color3.fromRGB(104, 164, 226),
	Boots = Color3.fromRGB(86, 178, 132),
	Lantern = Color3.fromRGB(226, 128, 62),
	Globe = Color3.fromRGB(92, 112, 226),
	Telescope = Color3.fromRGB(72, 150, 176),
	Geode = Color3.fromRGB(150, 92, 216),
	Idol = Color3.fromRGB(206, 104, 60),
}
-- What the merchant says; another line on every visit.
local WORDS = {
	"I walked three valleys to bring you these.",
	"Look all you like. Touch only what you pay for.",
	"Next time I'll have other keepsakes with me.",
	"That one? It hummed all the way here.",
	"I never carry the same bag twice.",
}

type Card = {
	Frame: Frame,
	Stage: Frame,
	View: ViewportFrame,
	Camera: Camera,
	Title: TextLabel,
	Text: TextLabel,
	Badge: Frame,
	BadgeText: TextLabel,
	Button: TextButton,
	Coin: Frame,
	Id: string,
	Shown: string, -- the id whose model is in the picture
	Middle: Vector3,
	Away: number, -- from the camera to the model
}

local window: Frame? = nil
local timeLabel: TextLabel? = nil
local coinsLabel: TextLabel? = nil
local wordsLabel: TextLabel? = nil
local cards: { Card } = {}
local turn = 0 -- how far the goods have turned
local counter: BasePart? = nil -- the cart whose window is open
local busy = false

local function getNumber(name: string): number
	local value = player:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

local function visitNumber(): number
	local value = Workspace:GetAttribute("WorldEventEndsAt")
	return if typeof(value) == "number" then math.floor(value) else 0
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

-- Puts a copy of the real model in the card's picture (see KeepsakeBuilder).
local function showModel(card: Card)
	if card.Shown == card.Id then
		return
	end
	local old = card.View:FindFirstChildOfClass("Model")
	if old then
		old:Destroy()
	end
	card.Shown = ""
	local models = ReplicatedStorage:FindFirstChild("MerchantGoods")
	local original = models and models:FindFirstChild(card.Id)
	if original == nil or not original:IsA("Model") then
		return
	end
	local model = original:Clone()
	local box, size = model:GetBoundingBox()
	model.Parent = card.View
	card.Shown = card.Id
	card.Middle = box.Position
	card.Away = size.Magnitude / 2 / math.sin(math.rad(card.Camera.FieldOfView / 2)) * 0.88
end

-- The goods stand still and the camera walks around them, which costs less.
local function turnGoods()
	for _, card in cards do
		if card.Shown ~= "" and card.Frame.Visible then
			local around = CFrame.Angles(0, turn, 0) * CFrame.Angles(math.rad(-16), 0, 0)
			card.Camera.CFrame = CFrame.new(card.Middle) * around * CFrame.new(0, 0, card.Away)
		end
	end
end

local function refreshCard(card: Card)
	local charm, keepsake = WorldEvents.charm(card.Id), WorldEvents.keepsake(card.Id)
	card.Frame.Visible = charm ~= nil or keepsake ~= nil
	card.Stage.BackgroundColor3 = GLOW[card.Id] or PURPLE
	local price, taken = 0, nil :: string?
	local badge, badgeColor = "", PURPLE
	if charm then
		card.Title.Text = charm.DisplayName
		card.Text.Text = charm.Text
		price = getNumber("CharmPrice")
		local left = getNumber(WorldEvents.charmAttribute(card.Id))
		if left > 0 then
			badge, badgeColor = string.format("%d:%02d left", left // 60, left % 60), Ui.Colors.Good
		else
			badge, badgeColor = "Charm", Ui.Colors.Info
		end
		if left + settings.CharmTime > settings.CharmMax then
			taken = "Plenty"
		end
	elseif keepsake then
		card.Title.Text = keepsake.DisplayName
		card.Text.Text = `{keepsake.Text}. Stands at your plot.`
		price = Rebirths.price(keepsake.Price, Rebirths.of(player))
		badge = "Keepsake"
		if owns(card.Id) then
			taken = "Yours"
			badge, badgeColor = "At your plot", Ui.Colors.Good
		end
	end
	card.Badge.BackgroundColor3 = badgeColor
	card.BadgeText.Text = badge
	card.Button.Text = taken or Ui.formatNumber(price)
	card.Coin.Visible = taken == nil
	local padding = card.Button:FindFirstChildOfClass("UIPadding")
	if padding then
		padding.PaddingLeft = if taken then UDim.new(0.08, 0) else UDim.new(0, 42) -- room for the coin
	end
	card.Button.BackgroundColor3 = if taken
		then GRAY
		elseif getNumber("Coins") < price then Ui.Colors.Bad
		else Ui.Colors.Good
	showModel(card)
end

local function refresh()
	local frame = window
	if frame == nil or not frame.Visible then
		return
	end
	local ids = goods()
	for i, card in cards do
		card.Id = ids[i] or ""
		refreshCard(card)
	end
	if coinsLabel then
		coinsLabel.Text = Ui.formatNumber(getNumber("Coins"))
	end
	turnGoods()
end

function MerchantController.close()
	counter = nil
	if window then
		Ui.setOpen(window, false)
	end
	PromptLock.set("Merchant", false)
end

local function open(part: BasePart)
	local frame = window
	if frame == nil then
		return
	end
	counter = part
	Ui.setOpen(frame, true)
	PromptLock.set("Merchant", true)
	if wordsLabel then
		-- The same line for the whole visit, and for everybody.
		wordsLabel.Text = WORDS[visitNumber() % #WORDS + 1]
	end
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
	if worked and ok == true then
		BuySound.bought()
	end
	if worked then
		HudController.notify(tostring(message), if ok == true then "good" else "bad")
	else
		HudController.notify("That didn't go through. Please try again.", "bad")
	end
	refresh()
end

local function box(parent: Instance, name: string, position: UDim2, size: UDim2, color: Color3): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.Position = position
	frame.Size = size
	frame.BackgroundColor3 = color
	frame.BorderSizePixel = 0
	frame.Parent = parent
	return frame
end

-- The picture of a card: light behind the thing, sparkles, a plank to stand on.
local function buildStage(parent: Frame): (Frame, ViewportFrame, Camera)
	local stage = box(parent, "Stage", UDim2.fromOffset(8, 8), UDim2.new(1, -16, 0, STAGE), PURPLE)
	Ui.corner(stage, 14)
	Ui.shade(stage, 0.5)
	-- The rays are short enough to stay inside; Roblox doesn't clip what is turned.
	for i = 0, 5 do
		local ray = box(stage, "Ray", UDim2.new(0.5, 0, 0.5, -6), UDim2.fromOffset(12, 122), WHITE)
		ray.AnchorPoint = Vector2.new(0.5, 0.5)
		ray.Rotation = i * 30
		ray.BackgroundTransparency = 0.88
		Ui.corner(ray, 6)
	end
	for _, spot in { { 0.12, 0.42, 9 }, { 0.88, 0.34, 11 }, { 0.16, 0.74, 6 }, { 0.84, 0.68, 7 } } do
		local place = UDim2.fromScale(spot[1], spot[2])
		local spark = box(stage, "Spark", place, UDim2.fromOffset(spot[3], spot[3]), WHITE)
		spark.AnchorPoint = Vector2.new(0.5, 0.5)
		spark.Rotation = 45
		spark.BackgroundTransparency = 0.35
	end
	local plank = box(stage, "Plank", UDim2.new(0, 0, 1, -20), UDim2.new(1, 0, 0, 20), WOOD)
	Ui.corner(plank, 6)
	Ui.stroke(plank, Ui.Colors.Outline, 2)
	Ui.shade(plank, 0.7)
	local shadow = box(stage, "Shadow", UDim2.new(0.5, 0, 1, -21), UDim2.fromOffset(96, 12), Color3.new())
	shadow.AnchorPoint = Vector2.new(0.5, 0.5)
	shadow.BackgroundTransparency = 0.6
	Ui.corner(shadow, 6)
	local view = Instance.new("ViewportFrame")
	view.Name = "View"
	view.Position = UDim2.fromOffset(14, 16)
	view.Size = UDim2.new(1, -28, 1, -26)
	view.BackgroundTransparency = 1
	view.Ambient = Color3.fromRGB(176, 176, 196)
	view.LightColor = WHITE
	view.LightDirection = Vector3.new(-1, -1.4, -1)
	view.Parent = stage
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	camera.Parent = view
	view.CurrentCamera = camera
	return stage, view, camera
end

local function buildCard(parent: Frame, index: number): Card
	local place = UDim2.fromOffset(EDGE + (index - 1) * (CARD + GAP), TOP)
	local frame = box(parent, "Card" .. index, place, UDim2.fromOffset(CARD, CARD_HEIGHT), Ui.Colors.Well)
	Ui.corner(frame, 18)
	Ui.stroke(frame, Ui.Colors.Outline, 3)
	local stage, view, camera = buildStage(frame)
	local badge = box(frame, "Badge", UDim2.fromOffset(14, 14), UDim2.fromOffset(104, 26), PURPLE)
	Ui.corner(badge, 13)
	Ui.stroke(badge, Ui.Colors.Outline, 2)
	local badgeText = Ui.label({
		Name = "Text",
		Text = "",
		Size = UDim2.new(1, -14, 0, 20),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = badge,
	})
	local title = Ui.label({
		Name = "Title",
		Text = "",
		Size = UDim2.new(1, -16, 0, 27),
		Position = UDim2.fromOffset(8, STAGE + 16),
		Parent = frame,
	})
	local text = Ui.label({
		Name = "Text",
		Text = "",
		Size = UDim2.new(1, -20, 0, 54),
		Position = UDim2.fromOffset(10, STAGE + 47),
		Color = Ui.Colors.Soft,
		Parent = frame,
	})
	text.TextWrapped = true
	text.TextScaled = false
	text.TextSize = 20
	local button = Ui.button({
		Name = "Buy",
		Text = "",
		Size = UDim2.new(1, -20, 0, 52),
		Position = UDim2.new(0.5, 0, 1, -10),
		AnchorPoint = Vector2.new(0.5, 1),
		Color = Ui.Colors.Good,
		Parent = frame,
	})
	-- Beside the button's text, not in it: the button has padding of its own.
	local coin = Ui.coin({
		Size = 26,
		Position = UDim2.new(0, 20, 1, -39),
		AnchorPoint = Vector2.new(0, 0.5),
		Parent = frame,
	})
	coin.ZIndex = 2
	local card: Card = {
		Frame = frame,
		Stage = stage,
		View = view,
		Camera = camera,
		Title = title,
		Text = text,
		Badge = badge,
		BadgeText = badgeText,
		Button = button,
		Coin = coin,
		Id = "",
		Shown = "",
		Middle = Vector3.zero,
		Away = 6,
	}
	button.Activated:Connect(function()
		buy(card.Id)
	end)
	return card
end

-- The striped cloth over the goods, with round ends that hang down.
local function buildAwning(parent: Frame, width: number)
	local step = (width - 20) / STRIPES
	local rail = box(parent, "Rail", UDim2.fromOffset(10, 78), UDim2.new(1, -20, 0, 12), WOOD)
	rail.ZIndex = 2
	Ui.corner(rail, 6)
	Ui.stroke(rail, Ui.Colors.Outline, 2)
	Ui.shade(rail, 0.7)
	for i = 0, STRIPES - 1 do
		local x = 10 + i * step
		local color = if i % 2 == 0 then PURPLE else CREAM
		local stripe = box(parent, "Stripe", UDim2.fromOffset(x, 88), UDim2.fromOffset(step, 48), color)
		Ui.corner(stripe, 20)
		Ui.stroke(stripe, Ui.Colors.Outline, 2)
	end
	for i = 0, STRIPES - 1 do
		-- Only the lower end is round: this fills the upper corners.
		local x = 10 + i * step
		local color = if i % 2 == 0 then PURPLE else CREAM
		box(parent, "StripeTop", UDim2.fromOffset(x, 86), UDim2.fromOffset(step, 26), color)
		local fold = box(parent, "Fold", UDim2.fromOffset(x, 86), UDim2.fromOffset(step, 14), Color3.new())
		fold.BackgroundTransparency = 0.78
	end
end

local function buildWindow()
	local count = #settings.Charms + settings.KeepsakesPerVisit
	local width = EDGE * 2 + count * CARD + (count - 1) * GAP
	local frame = Instance.new("Frame")
	frame.Name = "MerchantPanel"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromOffset(width, TOP + CARD_HEIGHT + 60)
	frame.BackgroundColor3 = Ui.Colors.Card
	frame.Active = true
	frame.Visible = false
	frame.ZIndex = 10
	frame.Parent = Ui.getScreen()
	Ui.chunky(frame, 22, 5)
	Ui.fit(frame)
	buildAwning(frame, width)
	local header = box(frame, "Header", UDim2.fromOffset(10, 10), UDim2.new(1, -86, 0, 56), PURPLE)
	Ui.chunky(header, 16, 3)
	local title = Ui.label({
		Name = "Title",
		Text = "Traveling merchant",
		Size = UDim2.new(1, -390, 0, 34),
		Position = UDim2.fromOffset(16, 11),
		Parent = header,
	})
	title.TextXAlignment = Enum.TextXAlignment.Left
	local leaves = Ui.label({
		Name = "Leaves",
		Text = "",
		Size = UDim2.fromOffset(160, 24),
		Position = UDim2.new(1, -176, 0.5, 0),
		AnchorPoint = Vector2.new(1, 0.5),
		Color = Ui.Colors.Gold,
		Parent = header,
	})
	leaves.TextXAlignment = Enum.TextXAlignment.Right
	timeLabel = leaves
	-- What you have to spend.
	local purse = box(header, "Purse", UDim2.new(1, -10, 0.5, 0), UDim2.fromOffset(150, 38), Ui.Colors.Well)
	purse.AnchorPoint = Vector2.new(1, 0.5)
	Ui.corner(purse, 19)
	Ui.stroke(purse, Ui.Colors.Outline, 2)
	Ui.coin({ Size = 28, Position = UDim2.new(0, 6, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), Parent = purse })
	coinsLabel = Ui.label({
		Name = "Coins",
		Text = "",
		Size = UDim2.new(1, -50, 0, 26),
		Position = UDim2.new(0, 40, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		Parent = purse,
	})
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
	for i = 1, count do
		table.insert(cards, buildCard(frame, i))
	end
	wordsLabel = Ui.label({
		Name = "Words",
		Text = "",
		Size = UDim2.new(1, -60, 0, 26),
		Position = UDim2.new(0.5, 0, 1, -17),
		AnchorPoint = Vector2.new(0.5, 1),
		Color = CREAM,
		Parent = frame,
	})
	window = frame
end

-- "Star Whetstone 9:41" at the bottom of the screen, where nothing else stands.
local function buildCharmTimers()
	for i, charm in settings.Charms do
		local label = Ui.label({
			Name = "CharmTimer" .. charm.Id,
			Text = "",
			Size = UDim2.fromOffset(190, 22),
			Position = UDim2.new(0.5, 0, 1, -20 - (i - 1) * 22),
			AnchorPoint = Vector2.new(0.5, 1),
			Color = Color3.fromRGB(214, 180, 255),
			Parent = Ui.getScreen(),
		})
		label.ZIndex = 0 -- the talk window opens over them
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
	local watched = { "Coins", "Rebirths", "CharmPrice", "Keepsakes" }
	for _, charm in settings.Charms do
		table.insert(watched, WorldEvents.charmAttribute(charm.Id))
	end
	for _, name in watched do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end
	RunService.Heartbeat:Connect(function(dt)
		if window and window.Visible then
			turn = (turn + dt * 0.7) % (math.pi * 2)
			turnGoods()
		end
	end)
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
