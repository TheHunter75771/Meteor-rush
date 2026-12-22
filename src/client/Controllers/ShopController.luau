--!strict
--[[
	ShopController: the Pickaxe Shop and Backpack Shop.

	Using the counter glides the camera to the real items on show, one at a time
	(ShopCamera), and the one you look at comes forward (ShopStage). A card next
	to it shows the stats, how they compare with yours, and the price.

	Move with the arrows, a swipe, the number buttons, or by tapping another item.
	Buying asks the server (ShopService or UpgradeService), which checks the price
	and that you are standing at the shop. The client never sets Coins.
]]

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Shops = require(ReplicatedStorage.Shared.Shops)
local BuySound = require(script.Parent.Parent.BuySound)
local PromptLock = require(script.Parent.Parent.PromptLock)
local ShopCamera = require(script.Parent.Parent.ShopCamera)
local ShopItems = require(script.Parent.Parent.ShopItems)
local ShopStage = require(script.Parent.Parent.ShopStage)
local Ui = require(script.Parent.Parent.Ui)
local UiSound = require(script.Parent.Parent.UiSound)
local HudController = require(script.Parent.HudController)
local SprintController = require(script.Parent.SprintController)

local player = Players.LocalPlayer

local ShopController = {}

local ACTION_NAME = "ShopKeys"
local MAX_STATS = 3
local CARD_WIDTH = 330
local STAT_HEIGHT, STAT_GAP = 50, 8
local CHIP, CHIP_GAP = 46, 14
local SWIPE = 45 -- pixels a finger must travel to count as a swipe
local TAP_REACH = 0.16 -- how close to an item a tap must be, as a share of the screen's height

type StatRow = {
	frame: Frame,
	label: TextLabel,
	value: TextLabel,
	change: TextLabel,
	fill: Frame,
	mine: Frame,
}

type View = {
	root: Frame,
	title: TextLabel,
	titleBox: Frame,
	coins: TextLabel,
	coinBox: Frame,
	close: TextButton,
	card: Frame,
	cardScale: UIScale,
	header: Frame,
	name: TextLabel,
	tag: TextLabel,
	stats: { StatRow },
	note: TextLabel,
	price: TextLabel,
	action: TextButton,
	left: TextButton,
	right: TextButton,
	chips: Frame,
}

local view: View
local chipButtons: { TextButton } = {}
local items: { ShopItems.Item } = {}
local index = 1
local shopModel: Instance? = nil
local isOpen = false
local buying = false
local closedCallback: () -> () = function() end

-- Called when the player closes the shop with a button.
function ShopController.onClosed(callback: () -> ())
	closedCallback = callback
end

-- Layout ---------------------------------------------------------------------------

-- Places everything for a wide or a tall screen, and returns the part of the
-- screen left free for the item, in pixels.
local function layout(): Rect
	local scale = Ui.getScale()
	local size = view.root.AbsoluteSize
	local origin = view.root.AbsolutePosition + GuiService:GetGuiInset()
	local width, height = size.X / scale, size.Y / scale
	local cardHeight = view.card.Size.Y.Offset
	local chipsWidth = #items * (CHIP + CHIP_GAP) - CHIP_GAP
	view.chips.Size = UDim2.fromOffset(chipsWidth, CHIP)

	view.close.Position = UDim2.new(1, -16, 0, 8)
	view.coinBox.Position = UDim2.new(1, -82, 0, 10)
	local left, top, right, bottom
	if width > height then
		-- Wide: card on the right, item in the space on the left.
		left, top, right, bottom = 0, 76, width - CARD_WIDTH - 24, height - CHIP - 28
		view.card.AnchorPoint = Vector2.new(1, 0.5)
		view.card.Position = UDim2.new(1, -20, 0.5, 34)
		view.chips.Position = UDim2.fromOffset((left + right) / 2, height - 16)
		-- On a phone the card needs the full height, so the top row moves beside it.
		if cardHeight + 96 > height then
			view.card.Position = UDim2.new(1, -20, 0.5, 0)
			view.close.Position = UDim2.fromOffset(right - 16, 8)
			view.coinBox.Position = UDim2.fromOffset(right - 82, 10)
		end
	else
		-- Tall: card along the bottom, item above it.
		left, top, right, bottom = 0, 132, width, height - cardHeight - CHIP - 44
		view.card.AnchorPoint = Vector2.new(0.5, 1)
		view.card.Position = UDim2.new(0.5, 0, 1, -16)
		view.chips.Position = UDim2.fromOffset(width / 2, height - cardHeight - 28)
	end
	-- Number buttons shrink a little if they don't fit side by side.
	local room = right - left - 24
	local chipScale = view.chips:FindFirstChildOfClass("UIScale")
	if chipScale then
		chipScale.Scale = math.min(1, room / chipsWidth)
	end
	local middle = (top + bottom) / 2
	view.left.Position = UDim2.fromOffset(left + 16, middle)
	view.right.Position = UDim2.fromOffset(right - 16, middle)
	return Rect.new(
		origin.X + left * scale,
		origin.Y + top * scale,
		origin.X + right * scale,
		origin.Y + bottom * scale
	)
end

-- Card -----------------------------------------------------------------------------

local ACTIONS: { [string]: { Text: string, Color: Color3 } } = {
	Buy = { Text = "BUY", Color = Ui.Colors.Good },
	Short = { Text = "NOT ENOUGH COINS", Color = Ui.Colors.Bad },
	Equip = { Text = "EQUIP", Color = Ui.Colors.Info },
	InUse = { Text = "EQUIPPED", Color = Color3.fromRGB(104, 112, 130) },
	Outgrown = { Text = "YOURS IS BIGGER", Color = Color3.fromRGB(104, 112, 130) },
	Locked = { Text = "LOCKED", Color = Color3.fromRGB(104, 112, 130) },
}

local TAGS = {
	Buy = "You can afford it!",
	Short = "Keep mining!",
	Equip = "Owned",
	InUse = "Using now",
	Outgrown = "Owned",
	Locked = "Locked",
}

-- The pickaxe or backpack itself on its small button, with its number in the corner.
local function showItem(chip: TextButton, item: ShopItems.Item)
	if chip:GetAttribute("Shows") == item.Key then
		return
	end
	chip:SetAttribute("Shows", item.Key)
	local old = chip:FindFirstChild("Picture")
	if old then
		old:Destroy()
	end
	local props: Ui.IconProps = {
		Size = CHIP - 8,
		Position = UDim2.fromScale(0.5, 0.45),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = chip,
	}
	local picture = if item.Pickaxe
		then Ui.pickaxeIcon(item.Pickaxe.Id, props)
		else Ui.backpackIcon(item.Level or 1, props)
	picture.Name = "Picture"
end

local function refresh(animate: boolean)
	local item = items[index]
	if item == nil then
		return
	end
	local state = ShopItems.state(item)
	local coins = ShopItems.coins()
	view.coins.Text = Ui.formatNumber(coins)
	view.header.BackgroundColor3 = item.Color
	view.name.Text = item.Name
	view.tag.Text = `{index} of {#items}  -  {TAGS[state]}`

	local stats = ShopItems.stats(item)
	for i, row in view.stats do
		local stat = stats[i]
		row.frame.Visible = stat ~= nil
		if stat == nil then
			continue
		end
		row.label.Text = stat.Label
		row.value.Text = stat.Text
		row.change.Text = if stat.Change == 0 then "" else stat.ChangeText
		row.change.TextColor3 = if stat.Change > 0 then Color3.fromRGB(120, 255, 140) else Color3.fromRGB(255, 130, 130)
		row.mine.Position = UDim2.fromScale(stat.Mine, 0.5)
		row.mine.Visible = stat.Change ~= 0
		local size = UDim2.fromScale(math.max(stat.Share, 0.04), 1)
		if animate then
			row.fill.Size = UDim2.fromScale(0, 1)
			TweenService:Create(
				row.fill,
				TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0, false, 0.1 + i * 0.07),
				{ Size = size }
			):Play()
		else
			row.fill.Size = size
		end
	end

	local note = ShopItems.note(item)
	if state == "Locked" then
		note = `Buy level {(item.Level or 2) - 1} first.`
	elseif state == "Short" then
		note = `You need {Ui.formatNumber(item.Price - coins)} more Coins.`
	end
	view.note.Text = note
	view.price.Text = if item.Price > 0 then Ui.formatNumber(item.Price) else "Free"

	local action = ACTIONS[state]
	view.action.Text = if state == "InUse" and item.Level then "WEARING IT" else action.Text
	view.action.BackgroundColor3 = action.Color

	for i, chip in chipButtons do
		local other = items[i]
		if other == nil then
			continue
		end
		local selected = i == index
		chip.BackgroundColor3 = if selected
			then Ui.Colors.Gold
			elseif ShopItems.isOwned(other) then Ui.Colors.Good
			else Ui.Colors.Tile
		showItem(chip, other)
		local size = if selected then CHIP + 8 else CHIP
		chip.Size = UDim2.fromOffset(size, size)
	end
	view.left.Visible = index > 1
	view.right.Visible = index < #items

	if animate then
		view.cardScale.Scale = 0.92
		TweenService
			:Create(view.cardScale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
			:Play()
	end
end

-- Moving between items -------------------------------------------------------------

local function aim()
	local shop, item = shopModel, items[index]
	if shop == nil or item == nil then
		return
	end
	local spot, model = ShopStage.find(shop, item.Key)
	if spot == nil then
		return
	end
	local at = if model then model:GetBoundingBox().Position else spot.Position
	ShopCamera.aim({
		At = at,
		Outward = spot.CFrame.LookVector,
		Size = if item.Pickaxe then Config.ShopView.PickaxeSize else Config.ShopView.BackpackSize,
		Area = layout(),
	})
end

local look: (to: number) -> ()
look = function(to: number)
	index = math.clamp(to, 1, #items)
	local shop, item = shopModel, items[index]
	if shop == nil or item == nil then
		return
	end
	local spot, model = ShopStage.find(shop, item.Key)
	if spot and model then
		ShopStage.show(model, spot.CFrame.LookVector, item.Color, item.Pickaxe == nil)
	else
		ShopStage.clear()
		-- Its mesh is still loading. Look again soon.
		task.delay(0.5, function()
			if isOpen and items[index] == item and select(2, ShopStage.find(shop, item.Key)) then
				look(index)
			end
		end)
	end
	refresh(true)
	aim()
end

local function moveBy(steps: number)
	if isOpen and items[index + steps] then
		UiSound.play("Pick")
		look(index + steps)
	end
end

-- The item closest to a tap, if it is close enough.
local function itemAt(point: Vector2): number?
	local camera = Workspace.CurrentCamera
	local shop = shopModel
	if camera == nil or shop == nil then
		return nil
	end
	local best: number? = nil
	local bestDistance = camera.ViewportSize.Y * TAP_REACH
	for i, item in items do
		local spot = ShopStage.find(shop, item.Key)
		if spot then
			local onScreen, visible = camera:WorldToViewportPoint(spot.Position)
			local distance = (Vector2.new(onScreen.X, onScreen.Y) - point).Magnitude
			if visible and distance < bestDistance then
				best, bestDistance = i, distance
			end
		end
	end
	return best
end

local function act()
	local item = items[index]
	if not isOpen or buying or item == nil then
		return
	end
	local state = ShopItems.state(item)
	if state == "Equip" and item.Pickaxe then
		Remotes.get().EquipPickaxe:FireServer(item.Pickaxe.Id)
		ShopStage.celebrate(false)
	elseif state == "Buy" then
		buying = true
		local called, ok, message = pcall(function(): (unknown, unknown)
			if item.Pickaxe then
				return Remotes.get().BuyPickaxe:InvokeServer(item.Pickaxe.Id)
			end
			return Remotes.get().BuyUpgrade:InvokeServer("Backpack")
		end)
		buying = false
		if not called then
			HudController.notify("That didn't go through. Try again.", "bad")
			return
		end
		if ok == true then
			BuySound.bought()
		end
		if ok == true and isOpen and items[index] == item then
			ShopStage.celebrate(true)
		end
		if typeof(message) == "string" then
			HudController.notify(message, if ok == true then "good" else "bad")
		end
	else
		UiSound.play("Bad") -- too few Coins, a level too early, or already in use
	end
end

-- Opening and closing --------------------------------------------------------------

local function onKey(_name: string, inputState: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
	if inputState == Enum.UserInputState.Begin then
		local key = input.KeyCode
		if key == Enum.KeyCode.Left or key == Enum.KeyCode.Q or key == Enum.KeyCode.ButtonL1 then
			moveBy(-1)
		elseif key == Enum.KeyCode.Right or key == Enum.KeyCode.E or key == Enum.KeyCode.ButtonR1 then
			moveBy(1)
		elseif key == Enum.KeyCode.Return or key == Enum.KeyCode.ButtonA then
			task.spawn(act)
		else
			closedCallback()
		end
	end
	return Enum.ContextActionResult.Sink
end

function ShopController.open(shop: Shops.Shop, counter: BasePart)
	if isOpen then
		return
	end
	isOpen = true
	UiSound.play("Open")
	shopModel = counter.Parent
	items = ShopItems.list(shop.Id)

	Ui.setFocused(true)
	PromptLock.set("Shop", true)
	GuiService.TouchControlsEnabled = false -- so a swipe can't walk you out of the shop
	view.title.Text = shop.DisplayName
	view.titleBox.BackgroundColor3 = shop.Color
	for i, chip in chipButtons do
		chip.Visible = i <= #items
	end
	-- The card is only as tall as this shop's stats need.
	local count = #ShopItems.stats(items[1])
	view.card.Size = UDim2.fromOffset(CARD_WIDTH, 246 + count * (STAT_HEIGHT + STAT_GAP))
	view.root.Visible = true
	ContextActionService:BindActionAtPriority(
		ACTION_NAME,
		onKey,
		false,
		Enum.ContextActionPriority.High.Value,
		Enum.KeyCode.Left,
		Enum.KeyCode.Right,
		Enum.KeyCode.Q,
		Enum.KeyCode.E,
		Enum.KeyCode.X,
		Enum.KeyCode.Return,
		Enum.KeyCode.ButtonL1,
		Enum.KeyCode.ButtonR1,
		Enum.KeyCode.ButtonA,
		Enum.KeyCode.ButtonB
	)
	look(ShopItems.firstIndex(items))
end

function ShopController.close()
	if not isOpen then
		return
	end
	isOpen = false
	UiSound.play("Close")
	ContextActionService:UnbindAction(ACTION_NAME)
	view.root.Visible = false
	ShopStage.clear()
	ShopCamera.leave(function()
		SprintController.refresh()
	end)
	Ui.setFocused(false)
	PromptLock.set("Shop", false)
	GuiService.TouchControlsEnabled = true
	shopModel = nil
end

-- Building the screen --------------------------------------------------------------

local function box(props: {
	Name: string,
	Size: UDim2,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	Color: Color3,
	Corner: number?,
	Parent: Instance,
}): Frame
	local f = Instance.new("Frame")
	f.Name = props.Name
	f.Size = props.Size
	f.Position = props.Position or UDim2.new()
	f.AnchorPoint = props.AnchorPoint or Vector2.zero
	f.BackgroundColor3 = props.Color
	f.BorderSizePixel = 0
	f.Parent = props.Parent
	Ui.corner(f, props.Corner)
	return f
end

local function text(
	parent: Instance,
	name: string,
	size: UDim2,
	position: UDim2,
	align: Enum.TextXAlignment,
	color: Color3?
): TextLabel
	local l = Ui.label({ Name = name, Text = "", Size = size, Position = position, Color = color, Parent = parent })
	l.TextXAlignment = align
	Ui.outline(l)
	return l
end

local function buildStat(card: Frame, i: number): StatRow
	local row = box({
		Name = "Stat" .. i,
		Size = UDim2.new(1, -28, 0, STAT_HEIGHT),
		Position = UDim2.fromOffset(14, 88 + (i - 1) * (STAT_HEIGHT + STAT_GAP)),
		Color = Ui.Colors.Well,
		Parent = card,
	})
	Ui.well(row)
	local LEFT, RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right
	local label = text(row, "Label", UDim2.new(0.54, 0, 0, 20), UDim2.fromOffset(12, 6), LEFT, Ui.Colors.Soft)
	local value = text(row, "Value", UDim2.fromOffset(60, 25), UDim2.new(1, -72, 0, 4), RIGHT)
	local change = text(row, "Change", UDim2.fromOffset(56, 20), UDim2.new(1, -134, 0, 6), RIGHT)
	local bar = box({
		Name = "Bar",
		Size = UDim2.new(1, -24, 0, 13),
		Position = UDim2.fromOffset(12, 32),
		Color = Color3.fromRGB(38, 44, 56),
		Parent = row,
	})
	Ui.well(bar, 4)
	local fill = box({ Name = "Fill", Size = UDim2.fromScale(0.5, 1), Color = Ui.Colors.Gold, Parent = bar })
	Ui.tube(fill, 3)
	-- A white mark shows where the one you use now is.
	local mine = box({
		Name = "Mine",
		Size = UDim2.new(0, 5, 1, 8),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Color = Color3.new(1, 1, 1),
		Corner = 3,
		Parent = bar,
	})
	Ui.stroke(mine, Ui.Colors.Outline, 2)
	return { frame = row, label = label, value = value, change = change, fill = fill, mine = mine }
end

local function buildCard(root: Frame)
	local card = box({
		Name = "Card",
		Size = UDim2.fromOffset(CARD_WIDTH, 420),
		Color = Ui.Colors.Card,
		Corner = 24,
		Parent = root,
	})
	card.Active = true -- a tap on the card must not count as a tap on the item behind it
	Ui.chunky(card, 24, 4)
	Ui.bolts(card, 13)
	Ui.topper(card, 150)
	local cardScale = Instance.new("UIScale")
	cardScale.Parent = card

	local header = box({
		Name = "Header",
		Size = UDim2.new(1, -20, 0, 68),
		Position = UDim2.fromOffset(10, 10),
		Color = Ui.Colors.Gold,
		Corner = 18,
		Parent = card,
	})
	Ui.chunky(header, 18, 3)
	local CENTER = Enum.TextXAlignment.Center
	local name = text(header, "Name", UDim2.new(1, -24, 0, 34), UDim2.fromOffset(12, 6), CENTER)
	local tag = text(header, "Tag", UDim2.new(1, -24, 0, 18), UDim2.fromOffset(12, 43), CENTER)

	local stats: { StatRow } = {}
	for i = 1, MAX_STATS do
		table.insert(stats, buildStat(card, i))
	end

	-- These sit at the bottom, so they follow the card's height.
	local note = text(card, "Note", UDim2.new(1, -36, 0, 20), UDim2.new(0, 18, 1, -156), CENTER, Ui.Colors.Gold)
	local priceRow = box({
		Name = "Price",
		Size = UDim2.new(1, -28, 0, 44),
		Position = UDim2.new(0, 14, 1, -126),
		Color = Ui.Colors.Well,
		Parent = card,
	})
	Ui.well(priceRow)
	Ui.coin({
		Size = 34,
		Position = UDim2.new(0, 14, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		Parent = priceRow,
	})
	local price = text(
		priceRow,
		"Value",
		UDim2.new(1, -66, 0, 30),
		UDim2.fromOffset(58, 7),
		Enum.TextXAlignment.Left,
		Ui.Colors.Gold
	)
	local action = Ui.button({
		Name = "Action",
		Text = "",
		Size = UDim2.new(1, -28, 0, 60),
		Position = UDim2.new(0, 14, 1, -73),
		Parent = card,
	})
	action.Activated:Connect(act)
	return card, cardScale, header, name, tag, stats, note, price, action
end

local function arrow(root: Frame, name: string, symbol: string, anchorX: number, steps: number): TextButton
	local b = Ui.button({
		Name = name,
		Text = symbol,
		Size = UDim2.fromOffset(62, 72),
		AnchorPoint = Vector2.new(anchorX, 0.5),
		Color = Ui.Colors.Accent,
		Parent = root,
	})
	b.Activated:Connect(function()
		moveBy(steps)
	end)
	return b
end

function ShopController.init()
	local root = Instance.new("Frame")
	root.Name = "Shop"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.Visible = false
	root.Parent = Ui.getStageScreen()

	-- Top row: shop name, your Coins, close.
	local titleBox = box({
		Name = "Title",
		Size = UDim2.fromOffset(200, 44),
		Position = UDim2.fromOffset(16, 10),
		Color = Ui.Colors.Card,
		Corner = 18,
		Parent = root,
	})
	Ui.chunky(titleBox, 18, 4)
	local title = text(titleBox, "Text", UDim2.new(1, -28, 0, 28), UDim2.fromOffset(14, 8), Enum.TextXAlignment.Center)
	local coinBox = box({
		Name = "Coins",
		Size = UDim2.fromOffset(160, 44),
		Position = UDim2.new(1, -82, 0, 10),
		AnchorPoint = Vector2.new(1, 0),
		Color = Ui.Colors.Well,
		Corner = 22,
		Parent = root,
	})
	Ui.chunky(coinBox, 22, 4)
	Ui.coin({ Size = 32, Position = UDim2.new(0, 8, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), Parent = coinBox })
	local coins = text(
		coinBox,
		"Value",
		UDim2.new(1, -58, 0, 28),
		UDim2.fromOffset(46, 8),
		Enum.TextXAlignment.Left,
		Ui.Colors.Gold
	)
	local close = Ui.button({
		Name = "Close",
		Text = "X",
		Size = UDim2.fromOffset(52, 50),
		AnchorPoint = Vector2.new(1, 0),
		Color = Ui.Colors.Bad,
		Parent = root,
	})
	close.Activated:Connect(function()
		closedCallback()
	end)

	local card, cardScale, header, name, tag, stats, note, price, action = buildCard(root)
	local left = arrow(root, "Previous", "<", 0, -1)
	local right = arrow(root, "Next", ">", 1, 1)

	-- One small button per item.
	local chips = Instance.new("Frame")
	chips.Name = "Items"
	chips.AnchorPoint = Vector2.new(0.5, 1)
	chips.BackgroundTransparency = 1
	chips.Parent = root
	Instance.new("UIScale").Parent = chips
	local most = math.max(#ShopItems.list("PickaxeShop"), #ShopItems.list("BackpackShop"))
	for i = 1, most do
		local chip = Ui.button({
			Name = "Item" .. i,
			Text = "",
			Size = UDim2.fromOffset(CHIP, CHIP),
			Position = UDim2.fromOffset((i - 0.5) * (CHIP + CHIP_GAP) - CHIP_GAP / 2, CHIP / 2),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Sound = "Pick",
			Parent = chips,
		})
		Ui.label({
			Name = "Number",
			Text = tostring(i),
			Size = UDim2.fromOffset(18, 15),
			Position = UDim2.new(1, -3, 1, -5),
			AnchorPoint = Vector2.new(1, 1),
			Parent = chip,
		}).ZIndex =
			2
		chip.Activated:Connect(function()
			if isOpen and i ~= index and items[i] then
				look(i)
			end
		end)
		table.insert(chipButtons, chip)
	end

	view = {
		root = root,
		title = title,
		titleBox = titleBox,
		coins = coins,
		coinBox = coinBox,
		close = close,
		card = card,
		cardScale = cardScale,
		header = header,
		name = name,
		tag = tag,
		stats = stats,
		note = note,
		price = price,
		action = action,
		left = left,
		right = right,
		chips = chips,
	}

	-- Swipe to the next item, or tap one to go to it.
	local touches: { [InputObject]: Vector2 } = {}
	UserInputService.InputBegan:Connect(function(input, processed)
		local kind = input.UserInputType
		if
			isOpen
			and not processed
			and (kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1)
		then
			touches[input] = Vector2.new(input.Position.X, input.Position.Y)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		local from = touches[input]
		touches[input] = nil
		if from == nil or not isOpen then
			return
		end
		local to = Vector2.new(input.Position.X, input.Position.Y)
		local moved = to - from
		if math.abs(moved.X) > SWIPE and math.abs(moved.X) > math.abs(moved.Y) then
			moveBy(if moved.X < 0 then 1 else -1)
		elseif moved.Magnitude < SWIPE then
			local tapped = itemAt(to + GuiService:GetGuiInset())
			if tapped and tapped ~= index then
				UiSound.play("Pick")
				look(tapped)
			end
		end
	end)

	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if isOpen then
			aim() -- the phone was turned or the window resized
		end
	end)
	-- The server put the other pickaxe in your hand.
	player:GetAttributeChangedSignal("EquippedPickaxe"):Connect(function()
		if isOpen then
			UiSound.play("Equip")
		end
	end)
	for _, attribute in { "Coins", "OwnedPickaxes", "EquippedPickaxe", "UpgradeBackpack" } do
		player:GetAttributeChangedSignal(attribute):Connect(function()
			if isOpen then
				refresh(false)
			end
		end)
	end
end

return ShopController
