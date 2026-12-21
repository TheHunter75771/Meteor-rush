--!strict
--[[
	MainMenu: the first screen, with the village and your own avatar behind it.

	Play continues the save you played last. Saves shows every slot, to play, start
	or erase one. The server keeps the slots and decides what may happen to them
	(SlotService). A save is picked once per visit: to switch, rejoin.

	init.client.luau calls waitForWorld, run and finish, in that order.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SettingsController = require(script.Parent.Controllers.SettingsController)
local Gear = require(script.Parent.Gear)
local MenuHero = require(script.Parent.MenuHero)
local Ui = require(script.Parent.Ui)
local LoadingScreen = require(ReplicatedFirst:WaitForChild("Loading"):WaitForChild("LoadingScreen"))
local Logo = require(ReplicatedFirst:WaitForChild("Loading"):WaitForChild("Logo"))

local player = Players.LocalPlayer

local MainMenu = {}

type SlotInfo = {
	Slot: number,
	Used: boolean,
	Coins: number,
	Rebirths: number,
	Pickaxe: string,
	Backpack: number,
	Warehouse: number,
	Rocket: number,
	Meteors: number,
	PlayedAt: number,
	CanRestore: boolean,
}

local SLOW_LOAD = 20 -- seconds after which the player is told why it takes long
local SPAWN_TIMEOUT = 20 -- seconds to wait for the character before showing the world anyway
local GIVE_UP = 15 -- seconds after which the game shows, even if something in it broke while starting
local SETTLE_TIME = 0.5 -- seconds for the camera and the plot to fall into place
local ROW_HEIGHT, ROW_GAP = 176, 14
local ROWS_TOP = 92
local WINDOW_WIDTH = 860
local PICTURE_ROOM = 180 -- how much narrower a save is without its picture
local COLUMN_WIDTH, COLUMN_HEIGHT = 460, 344
local LOGO_HEIGHT = 250
local PLAY_GREEN = Color3.fromRGB(80, 210, 120)
local NIGHT = Color3.fromRGB(24, 18, 66)

local slots: { SlotInfo } = {}
local cameraStep: RBXScriptConnection? = nil
local picked = false
local finished = false
local busy = false
local refresh: () -> () = function() end
local say: (string) -> () = function() end

-- Asking the server -----------------------------------------------------------------

local function ask(action: string, slot: number?): (boolean, string)
	local reached, ok, message, list = pcall(function()
		return Remotes.get().SaveSlot:InvokeServer(action, slot)
	end)
	if not reached then
		return false, "The server didn't answer. Please try again."
	end
	if typeof(list) == "table" and #list > 0 then
		slots = list
	end
	return ok == true, if typeof(message) == "string" then message else ""
end

-- Erase and restore: shows the answer and the changed list.
local function change(action: string, slot: number)
	if busy then
		return
	end
	busy = true
	local _, message = ask(action, slot)
	busy = false
	refresh()
	say(message)
end

local function play(slot: number)
	if busy then
		return
	end
	busy = true
	SettingsController.close()
	LoadingScreen.show()
	LoadingScreen.setStage(`Opening save {slot}`, 0.7)
	local ok, message = ask("Play", slot)
	busy = false
	if ok then
		picked = true
	else
		LoadingScreen.hide()
		refresh()
		say(message)
	end
end

-- The save Play continues: the one played last, or an empty first one.
local function lastPlayed(): SlotInfo?
	local best: SlotInfo? = nil
	for _, info in slots do
		if info.Used and (best == nil or info.PlayedAt > best.PlayedAt) then
			best = info
		end
	end
	return best or slots[1]
end

local function playedWhen(at: number): string
	local days = math.floor((os.time() - at) / 86400)
	if days < 1 then
		return "played today"
	elseif days == 1 then
		return "played yesterday"
	end
	return `played {days} days ago`
end

-- Drawing -----------------------------------------------------------------------------

local function box(name: string, size: UDim2, position: UDim2, color: Color3?, parent: Instance): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.Size = size
	frame.Position = position
	frame.BorderSizePixel = 0
	if color then
		frame.BackgroundColor3 = color
	else
		frame.BackgroundTransparency = 1
	end
	frame.Parent = parent
	return frame
end

local function leftLabel(parent: Instance, name: string, size: Vector2, at: Vector2, color: Color3?): TextLabel
	local label = Ui.label({
		Name = name,
		Text = "",
		Size = UDim2.fromOffset(size.X, size.Y),
		Position = UDim2.fromOffset(at.X, at.Y),
		Color = color,
		Parent = parent,
	})
	label.TextXAlignment = Enum.TextXAlignment.Left
	return label
end

-- A triangle pointing right: half of a square standing on its corner. The group
-- cuts off the other half.
local function playIcon(props: Ui.IconProps): CanvasGroup
	local icon = Instance.new("CanvasGroup")
	icon.Name = "PlayIcon"
	icon.Size = UDim2.fromOffset(props.Size / 2, props.Size)
	icon.Position = props.Position
	icon.AnchorPoint = props.AnchorPoint or Vector2.zero
	icon.BackgroundTransparency = 1
	icon.Parent = props.Parent
	local side = props.Size / math.sqrt(2)
	local square = box("Square", UDim2.fromOffset(side, side), UDim2.fromScale(0, 0.5), Ui.Colors.Text, icon)
	square.AnchorPoint = Vector2.new(0.5, 0.5)
	square.Rotation = 45
	Ui.corner(square, 4)
	return icon
end

-- Three stacked cards.
local function savesIcon(props: Ui.IconProps): Frame
	local icon = box("SavesIcon", UDim2.fromOffset(props.Size, props.Size), props.Position, nil, props.Parent)
	icon.AnchorPoint = props.AnchorPoint or Vector2.zero
	for i, color in { Color3.fromRGB(150, 226, 255), Color3.fromRGB(255, 205, 60), Color3.fromRGB(110, 230, 150) } do
		local card = box("Card", UDim2.fromScale(0.94, 0.27), UDim2.fromScale(0.03, 0.02 + (i - 1) * 0.34), color, icon)
		Ui.corner(card, 5)
		Ui.stroke(card, Ui.Colors.Outline, 2)
		local dot = box("Dot", UDim2.fromScale(0.16, 0.5), UDim2.fromScale(0.08, 0.25), Ui.Colors.Outline, card)
		Ui.corner(dot, 6)
	end
	return icon
end

-- A button with a picture in front of its words.
local function iconButton(
	props: {
		Name: string,
		Text: string,
		Icon: (Ui.IconProps) -> GuiObject,
		IconSize: number,
		IconAt: number, -- middle of the picture, from the left
		TextHeight: number,
		Size: UDim2,
		Position: UDim2,
		Color: Color3,
		Parent: Instance,
	}
): TextButton
	local button = Ui.button({
		Name = props.Name,
		Text = "",
		Size = props.Size,
		Position = props.Position,
		Color = props.Color,
		Parent = props.Parent,
	})
	local padding = button:FindFirstChildOfClass("UIPadding")
	if padding then
		padding:Destroy()
	end
	props.Icon({
		Size = props.IconSize,
		Position = UDim2.new(0, props.IconAt, 0.46, 0),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = button,
	})
	local left = props.IconAt + props.IconSize / 2 + 8
	local words = Ui.label({
		Name = "Words",
		Text = props.Text,
		Size = UDim2.new(1, -left - 16, 0, props.TextHeight),
		Position = UDim2.new(0, left, 0.45, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		Parent = button,
	})
	words.TextXAlignment = Enum.TextXAlignment.Left
	-- A light edge along the top.
	local shine = box("Shine", UDim2.new(1, -28, 0, 5), UDim2.fromOffset(14, 6), Ui.Colors.Text, button)
	shine.BackgroundTransparency = 0.6
	Ui.corner(shine, 3)
	return button
end

-- A small dark pill with a picture and a few words.
local function chip(
	parent: Instance,
	name: string,
	width: number,
	at: Vector2,
	icon: (Ui.IconProps) -> Frame
): TextLabel
	local pill = box(name, UDim2.fromOffset(width, 34), UDim2.fromOffset(at.X, at.Y), NIGHT, parent)
	Ui.corner(pill, 17)
	icon({ Size = 24, Position = UDim2.new(0, 8, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), Parent = pill })
	return leftLabel(pill, "Text", Vector2.new(width - 50, 20), Vector2.new(40, 7))
end

type Bar = { set: (number, number) -> () }

-- Something being built, piece by piece.
local function progressBar(parent: Instance, name: string, width: number, at: Vector2, color: Color3): Bar
	local holder = box(name, UDim2.fromOffset(width, 40), UDim2.fromOffset(at.X, at.Y), nil, parent)
	leftLabel(holder, "What", Vector2.new(width - 70, 19), Vector2.new(2, 0), Ui.Colors.Soft).Text = name
	local count = Ui.label({
		Name = "Count",
		Text = "",
		Size = UDim2.fromOffset(66, 19),
		Position = UDim2.new(1, -68, 0, 0),
		Parent = holder,
	})
	count.TextXAlignment = Enum.TextXAlignment.Right
	local track = box("Track", UDim2.new(1, 0, 0, 14), UDim2.fromOffset(0, 24), NIGHT, holder)
	Ui.corner(track, 7)
	Ui.stroke(track, Ui.Colors.Outline, 2)
	local fill = box("Fill", UDim2.fromScale(0, 1), UDim2.new(), color, track)
	Ui.corner(fill, 7)
	Ui.shade(fill)
	return {
		set = function(have, all)
			count.Text = `{have}/{all}`
			fill.Visible = have > 0
			fill.Size = UDim2.fromScale(math.clamp(have / math.max(1, all), 0.05, 1), 1)
		end,
	}
end

local pictures: { Gear.Picture } = {}

-- The pickaxe and backpack of a save, on a night sky in the color of the pickaxe.
-- The function shows another save there, or none.
local function gearPanel(parent: Instance, size: Vector2, at: Vector2): ((SlotInfo?) -> (), Frame)
	local panel = box("Panel", UDim2.fromOffset(size.X, size.Y), UDim2.fromOffset(at.X, at.Y), Ui.Colors.Text, parent)
	Ui.corner(panel, 16)
	Ui.stroke(panel, Ui.Colors.Outline, 3)
	local sky = Instance.new("UIGradient")
	sky.Rotation = 90
	sky.Parent = panel
	local random = Random.new(size.X)
	for _ = 1, 14 do
		local wide = random:NextNumber(2, 5)
		local star = box(
			"Star",
			UDim2.fromOffset(wide, wide),
			UDim2.fromScale(random:NextNumber(0.04, 0.94), random:NextNumber(0.05, 0.6)),
			Ui.Colors.Text,
			panel
		)
		star.BackgroundTransparency = random:NextNumber(0.1, 0.6)
		Ui.corner(star, 3)
	end
	local plain = Ui.pickIcon({ -- until the 3D ones are there
		Size = size.Y * 0.55,
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = panel,
	})
	local plus = Ui.label({
		Name = "Plus",
		Text = "+",
		Size = UDim2.fromOffset(90, 90),
		Position = UDim2.fromScale(0.5, 0.48),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Color = Ui.Colors.Soft,
		Parent = panel,
	})
	local picture = Gear.picture(panel, UDim2.fromScale(1, 1), UDim2.new())
	table.insert(pictures, picture)

	local wanted = 0
	local function show(info: SlotInfo?)
		wanted += 1
		local mine = wanted
		local pickaxe = if info and info.Used then Config.Pickaxes[info.Pickaxe] else nil
		local color = if pickaxe then pickaxe.Color else Ui.Colors.PanelLight
		local low = NIGHT:Lerp(color, if pickaxe then 0.85 else 0.45)
		local floor = NIGHT:Lerp(color, 0.3)
		sky.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, NIGHT:Lerp(color, 0.2)),
			ColorSequenceKeypoint.new(0.74, low),
			ColorSequenceKeypoint.new(0.75, floor), -- the ground
			ColorSequenceKeypoint.new(1, NIGHT),
		})
		plus.Visible = info == nil or not info.Used
		plain.Visible = false
		if info == nil or not info.Used then
			picture.clear()
			return
		end
		task.spawn(function()
			while mine == wanted and not finished do
				local shown = picture.show(info.Pickaxe, info.Backpack)
				plain.Visible = not shown
				if shown then
					return
				end
				task.wait(0.5)
			end
		end)
	end
	return show, panel
end

type Row = {
	update: (SlotInfo) -> (),
	-- Without the picture, for a narrow screen.
	narrow: (boolean) -> (),
}

local function buildRow(parent: Instance, index: number, confirm: (number) -> ()): Row
	local row = box(
		"Save" .. index,
		UDim2.new(1, -36, 0, ROW_HEIGHT),
		UDim2.fromOffset(18, ROWS_TOP + (index - 1) * (ROW_HEIGHT + ROW_GAP)),
		Ui.Colors.Panel,
		parent
	)
	Ui.chunky(row, 22, 4)

	local showGear, picture = gearPanel(row, Vector2.new(214, ROW_HEIGHT - 24), Vector2.new(12, 12))
	local badge = box("Badge", UDim2.fromOffset(48, 48), UDim2.fromOffset(2, 2), Ui.Colors.Accent, row)
	badge.ZIndex = 3
	Ui.chunky(badge, 24, 3)
	Ui.label({
		Name = "Number",
		Text = tostring(index),
		Size = UDim2.fromOffset(34, 34),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = badge,
	})

	local words = box("Words", UDim2.fromScale(1, 1), UDim2.new(), nil, row)
	local title = leftLabel(words, "Title", Vector2.new(170, 34), Vector2.new(244, 12))
	local details = leftLabel(words, "Details", Vector2.new(200, 20), Vector2.new(414, 20), Ui.Colors.Soft)
	local full = box("Full", UDim2.fromScale(1, 1), UDim2.new(), nil, words) -- only for saves in use
	Ui.coin({ Size = 26, Position = UDim2.fromOffset(245, 53), Parent = full })
	local coins = leftLabel(full, "Coins", Vector2.new(330, 32), Vector2.new(279, 50), Ui.Colors.Gold)
	local rebirths = chip(full, "Rebirths", 122, Vector2.new(243, 88), Ui.meteorIcon)
	local pick = chip(full, "Pickaxe", 158, Vector2.new(371, 88), Ui.pickIcon)
	local bag = chip(full, "Backpack", 92, Vector2.new(535, 88), Ui.bagIcon)
	local warehouse = progressBar(full, "Warehouse", 184, Vector2.new(244, 126), Ui.Colors.Accent)
	local rocket = progressBar(full, "Rocket", 184, Vector2.new(442, 126), Ui.Colors.Info)
	local hint = leftLabel(words, "Hint", Vector2.new(384, 24), Vector2.new(244, 62), Ui.Colors.Soft)
	local keeps = leftLabel(words, "Keeps", Vector2.new(384, 20), Vector2.new(244, 98), Ui.Colors.Soft)

	local playButton = Ui.button({
		Name = "Play",
		Text = "Play",
		Size = UDim2.fromOffset(160, 82),
		Position = UDim2.new(1, -16, 0, 16),
		AnchorPoint = Vector2.new(1, 0),
		Color = PLAY_GREEN,
		Parent = row,
	})
	local side = Ui.button({
		Name = "Side",
		Text = "Erase",
		Size = UDim2.fromOffset(160, 48),
		Position = UDim2.new(1, -16, 1, -16),
		AnchorPoint = Vector2.new(1, 1),
		Color = Ui.Colors.CardDeep,
		Parent = row,
	})
	playButton.Activated:Connect(function()
		play(index)
	end)
	side.Activated:Connect(function()
		local info = slots[index]
		if info and info.Used then
			confirm(index)
		elseif info and info.CanRestore then
			change("Restore", index)
		end
	end)

	return {
		narrow = function(on)
			picture.Visible = not on
			words.Position = UDim2.fromOffset(if on then -PICTURE_ROOM else 0, 0)
		end,
		update = function(info)
			local best = lastPlayed()
			title.Text = `Save {index}`
			full.Visible = info.Used
			hint.Visible = not info.Used
			keeps.Visible = not info.Used
			side.Visible = info.Used or info.CanRestore
			badge.BackgroundColor3 = if info.Used then Ui.Colors.Accent else Ui.Colors.CardDeep
			-- The save that PLAY continues has a gold edge.
			local isBest = info.Used and best ~= nil and best.Slot == index
			Ui.stroke(row, if isBest then Ui.Colors.Gold else Ui.Colors.Outline, if isBest then 5 else 4)
			showGear(info)
			if info.Used then
				local pickaxe = Config.Pickaxes[info.Pickaxe]
				coins.Text = Ui.formatNumber(info.Coins)
				details.Text = playedWhen(info.PlayedAt)
				rebirths.Text = `Rebirth {info.Rebirths}`
				pick.Text = if pickaxe then pickaxe.DisplayName else "Pickaxe"
				bag.Text = `Lv {info.Backpack}`
				warehouse.set(info.Warehouse, #Config.Building.Pieces)
				rocket.set(info.Rocket, #Config.Rocket.Pieces)
				playButton.Text = "Play"
				side.Text = "Erase"
			else
				details.Text = if info.CanRestore then "erased" else "empty"
				hint.Text = if info.CanRestore then "Undo brings your old save back." else "Start a new game here."
				keeps.Text = "Your skins, passes and streak come along."
				playButton.Text = "New"
				side.Text = "Undo"
			end
		end,
	}
end

-- Asks once more before a save is erased. Covers the list.
local function buildConfirm(parent: Instance): (number) -> ()
	local cover = box("Confirm", UDim2.fromScale(1, 1), UDim2.new(), Ui.Colors.CardDeep, parent)
	cover.ZIndex = 5
	cover.Visible = false
	cover.Active = true
	Ui.corner(cover, 22)
	local function line(name: string, height: number, y: number, color: Color3?): TextLabel
		return Ui.label({
			Name = name,
			Text = "",
			Size = UDim2.new(1, -60, 0, height),
			Position = UDim2.fromOffset(30, y),
			Color = color,
			Parent = cover,
		})
	end
	local showGear, picture = gearPanel(cover, Vector2.new(214, 136), Vector2.new())
	picture.AnchorPoint = Vector2.new(0.5, 0)
	picture.Position = UDim2.new(0.5, 0, 0, 80)
	local title = line("Title", 52, 232)
	line("What", 28, 298).Text = "Its Coins, gear, warehouse and quests go away."
	line("Stays", 28, 336, Ui.Colors.Soft).Text = "Your game passes and other saves stay."
	line("Undo", 28, 374, Ui.Colors.Soft).Text = "You can undo it until you start a new game here."
	local keep = Ui.button({
		Name = "Keep",
		Text = "Keep it",
		Size = UDim2.fromOffset(250, 78),
		Position = UDim2.new(0.5, -12, 0, 440),
		AnchorPoint = Vector2.new(1, 0),
		Color = PLAY_GREEN,
		Parent = cover,
	})
	local erase = Ui.button({
		Name = "Erase",
		Text = "Erase",
		Size = UDim2.fromOffset(250, 78),
		Position = UDim2.new(0.5, 12, 0, 440),
		Color = Ui.Colors.Bad,
		Parent = cover,
	})
	local slot = 0
	keep.Activated:Connect(function()
		cover.Visible = false
	end)
	erase.Activated:Connect(function()
		cover.Visible = false
		change("Erase", slot)
	end)
	return function(index)
		slot = index
		showGear(slots[index])
		title.Text = `Erase save {index}?`
		cover.Visible = true
	end
end

local function buildSaves(screen: ScreenGui): Frame
	local count = Config.SaveSlots.Count
	local window = box(
		"Saves",
		UDim2.fromOffset(WINDOW_WIDTH, ROWS_TOP + count * (ROW_HEIGHT + ROW_GAP) + 34),
		UDim2.fromScale(0.5, 0.5),
		Ui.Colors.Card,
		screen
	)
	window.AnchorPoint = Vector2.new(0.5, 0.5)
	window.Visible = false
	window.Active = true
	Ui.chunky(window, 24, 5)
	Ui.fit(window)
	Ui.label({
		Name = "Heading",
		Text = "Your saves",
		Size = UDim2.new(1, -170, 0, 50),
		Position = UDim2.new(0.5, 0, 0, 20),
		AnchorPoint = Vector2.new(0.5, 0),
		Parent = window,
	})
	local close = Ui.button({
		Name = "Close",
		Text = "X",
		Size = UDim2.fromOffset(60, 60),
		Position = UDim2.new(1, -16, 0, 16),
		AnchorPoint = Vector2.new(1, 0),
		Color = Ui.Colors.Bad,
		Parent = window,
	})
	close.Activated:Connect(function()
		window.Visible = false
	end)
	local message = Ui.label({
		Name = "Message",
		Text = "",
		Size = UDim2.new(1, -40, 0, 24),
		Position = UDim2.new(0.5, 0, 1, -12),
		AnchorPoint = Vector2.new(0.5, 1),
		Color = Ui.Colors.Gold,
		Parent = window,
	})

	local rows: { Row } = {}
	local confirm: (number) -> ()
	for i = 1, count do
		rows[i] = buildRow(window, i, function(index)
			confirm(index)
		end)
	end
	confirm = buildConfirm(window)

	-- A phone held upright has no room for the pictures, or the words get too small.
	local function place()
		local narrow = screen.AbsoluteSize.X < screen.AbsoluteSize.Y
		local width = WINDOW_WIDTH - (if narrow then PICTURE_ROOM else 0)
		window.Size = UDim2.fromOffset(width, ROWS_TOP + count * (ROW_HEIGHT + ROW_GAP) + 34)
		for _, row in rows do
			row.narrow(narrow)
		end
		Ui.refit(window)
	end
	screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	place()

	local drawTitle = refresh
	refresh = function()
		drawTitle()
		for i, row in rows do
			local info = slots[i]
			if info then
				row.update(info)
			end
		end
	end
	say = function(what)
		message.Text = what
		if what ~= "" then
			window.Visible = true
		end
	end
	return window
end

local function buildTitle(screen: ScreenGui, openSaves: () -> ()): (boolean) -> ()
	-- Soft shadows behind the buttons and along the bottom, so they stand out from any sky.
	local shadow = box("Shadow", UDim2.fromScale(1, 1), UDim2.new(), Color3.fromRGB(18, 14, 52), screen)
	local fade = Instance.new("UIGradient")
	fade.Parent = shadow
	local floor = box("Floor", UDim2.fromScale(1, 0.3), UDim2.fromScale(0, 0.7), Color3.fromRGB(18, 14, 52), screen)
	local rise = Instance.new("UIGradient")
	rise.Rotation = 90
	rise.Transparency = NumberSequence.new(1, 0.35)
	rise.Parent = floor

	local top = box("Top", UDim2.fromOffset(460, 220), UDim2.new(), nil, screen) -- the size of the logo
	top.AnchorPoint = Vector2.new(0.5, 0)
	local logoScale = Instance.new("UIScale")
	logoScale.Parent = top
	Logo.create(top, UDim2.new(), Vector2.zero, Ui.getScale() * LOGO_HEIGHT / 220)

	local column = box("Title", UDim2.fromOffset(COLUMN_WIDTH, COLUMN_HEIGHT), UDim2.new(), nil, screen)
	column.AnchorPoint = Vector2.new(0.5, 1)
	local columnScale = Instance.new("UIScale")
	columnScale.Parent = column

	local playButton = iconButton({
		Name = "Play",
		Text = "PLAY",
		Icon = playIcon,
		IconSize = 72,
		IconAt = 136,
		TextHeight = 72,
		Size = UDim2.fromOffset(COLUMN_WIDTH, 112),
		Position = UDim2.new(),
		Color = PLAY_GREEN,
		Parent = column,
	})

	-- What PLAY continues.
	local card = box("Continue", UDim2.fromOffset(COLUMN_WIDTH, 124), UDim2.fromOffset(0, 126), Ui.Colors.Panel, column)
	Ui.chunky(card, 20, 4)
	local showGear = gearPanel(card, Vector2.new(140, 104), Vector2.new(10, 10))
	local which = leftLabel(card, "Which", Vector2.new(278, 32), Vector2.new(166, 12))
	local coin = Ui.coin({ Size = 24, Position = UDim2.fromOffset(167, 51), Parent = card })
	local coins = leftLabel(card, "Coins", Vector2.new(250, 28), Vector2.new(198, 49), Ui.Colors.Gold)
	local about = leftLabel(card, "About", Vector2.new(278, 22), Vector2.new(166, 86), Ui.Colors.Soft)

	local half = (COLUMN_WIDTH - 14) / 2
	local savesButton = iconButton({
		Name = "SavesButton",
		Text = "Saves",
		Icon = savesIcon,
		IconSize = 40,
		IconAt = 54,
		TextHeight = 38,
		Size = UDim2.fromOffset(half, 74),
		Position = UDim2.fromOffset(0, 264),
		Color = Ui.Colors.Info,
		Parent = column,
	})
	local settingsButton = iconButton({
		Name = "SettingsButton",
		Text = "Settings",
		Icon = Ui.gearIcon,
		IconSize = 40,
		IconAt = 40,
		TextHeight = 38,
		Size = UDim2.fromOffset(half, 74),
		Position = UDim2.fromOffset(half + 14, 264),
		Color = Ui.Colors.PanelLight,
		Parent = column,
	})
	playButton.Activated:Connect(function()
		local info = lastPlayed()
		if info then
			play(info.Slot)
		end
	end)
	savesButton.Activated:Connect(function()
		openSaves()
	end)
	settingsButton.Activated:Connect(function()
		SettingsController.open()
	end)

	-- Your name, at the feet of your avatar.
	local plate = box("NamePlate", UDim2.fromOffset(330, 84), UDim2.new(), Ui.Colors.Panel, screen)
	plate.AnchorPoint = Vector2.new(0.5, 1)
	Ui.chunky(plate, 20, 4)
	Ui.label({
		Name = "Name",
		Text = player.DisplayName,
		Size = UDim2.new(1, -32, 0, 36),
		Position = UDim2.fromOffset(16, 10),
		Parent = plate,
	})
	local rank = Ui.label({
		Name = "Rank",
		Text = "",
		Size = UDim2.new(1, -32, 0, 22),
		Position = UDim2.fromOffset(16, 50),
		Color = Ui.Colors.Gold,
		Parent = plate,
	})

	-- Next to the avatar on a wide screen. On a phone held upright the logo goes to
	-- the top and the buttons to the bottom, with the avatar between them.
	local function place()
		local size = screen.AbsoluteSize
		local units = size / Ui.getScale()
		local wide = size.X > size.Y
		local room = if wide then units.Y - 40 else units.Y * 0.62
		local fit =
			math.min(if wide then 1.3 else 1, room / (LOGO_HEIGHT + 20 + COLUMN_HEIGHT), (units.X - 30) / COLUMN_WIDTH)
		columnScale.Scale = fit
		logoScale.Scale = LOGO_HEIGHT / 220 * fit
		if wide then
			local tall = (LOGO_HEIGHT + 20 + COLUMN_HEIGHT) * fit
			local x = math.max(0.2 * units.X, COLUMN_WIDTH * fit / 2 + 24)
			top.Position = UDim2.new(0, x, 0.5, -tall / 2)
			column.Position = UDim2.new(0, x, 0.5, tall / 2)
			plate.Position = UDim2.new(0.765, 0, 1, -28)
			fade.Rotation = 0
			fade.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.2),
				NumberSequenceKeypoint.new(0.3, 0.38),
				NumberSequenceKeypoint.new(0.56, 1),
				NumberSequenceKeypoint.new(1, 1),
			})
		else
			top.Position = UDim2.new(0.5, 0, 0.05, 0)
			column.Position = UDim2.new(0.5, 0, 1, -40)
			fade.Rotation = 90
			fade.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.35),
				NumberSequenceKeypoint.new(0.3, 1),
				NumberSequenceKeypoint.new(0.62, 1),
				NumberSequenceKeypoint.new(1, 0.25),
			})
		end
		plate.Visible = wide and top.Visible
	end
	screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	place()

	refresh = function()
		local info = lastPlayed()
		if info == nil then
			return
		end
		local pickaxe = Config.Pickaxes[info.Pickaxe] or Config.Pickaxes[Config.StarterPickaxe]
		showGear(info)
		coin.Visible = info.Used
		coins.Visible = info.Used
		if info.Used then
			which.Text = `Continue save {info.Slot}`
			coins.Text = `{Ui.formatNumber(info.Coins)} Coins`
			about.Text = `{pickaxe.DisplayName}, {playedWhen(info.PlayedAt)}`
			about.Position = UDim2.fromOffset(166, 86)
			rank.Text = `Rebirth {info.Rebirths}  -  {Ui.formatNumber(info.Meteors)} meteors broken`
		else
			which.Text = "New game"
			about.Text = "Your first meteor is on its way."
			about.Position = UDim2.fromOffset(166, 54)
			rank.Text = "New miner"
		end
		task.spawn(MenuHero.equip, pickaxe.Id, info.Backpack)
	end
	return function(on)
		column.Visible = on
		top.Visible = on
		place()
	end
end

-- Camera and the rest of the screen ------------------------------------------------

local function setRobloxUi(on: boolean)
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, on)
	end)
	pcall(function()
		GuiService.TouchControlsEnabled = on
	end)
end

-- The camera looks past your avatar at the village square, and drifts a little.
local function startCamera()
	local tuning = Config.Menu
	local started = os.clock()
	cameraStep = RunService.RenderStepped:Connect(function()
		local camera = Workspace.CurrentCamera
		if camera == nil then
			return
		end
		local time = os.clock() - started
		local ground = Vector3.new(0, MenuHero.ground(), 0)
		local from = tuning.Camera + ground
		local size = camera.ViewportSize
		-- A phone held upright only has room for the avatar.
		local target = if size.X > size.Y then tuning.LookAt else tuning.Hero + Vector3.new(0, 3.4, 0)
		local drift = math.rad(tuning.SwayDegrees) * math.sin(time * 2 * math.pi / tuning.SwayTime)
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfView = tuning.Fov
		camera.CFrame = CFrame.lookAt(from, target + ground) * CFrame.Angles(drift * 0.3, drift, 0)
		for _, picture in pictures do
			picture.turn(time)
		end
	end)
end

-- ------------------------------------------------------------------------------------

-- Waits until the server has built the world and loaded the player's saves.
function MainMenu.waitForWorld()
	LoadingScreen.show()
	LoadingScreen.setStage("Getting the world ready", 0.9)
	setRobloxUi(false)
	Ui.setFocused(true)
	local started = os.clock()
	-- If the server broke while starting, it spawns players without a menu.
	while player:GetAttribute("SaveReady") ~= true and player.Character == nil do
		if os.clock() - started > SLOW_LOAD then
			LoadingScreen.setStage("Still opening your saves, hang on", 0.95)
		end
		task.wait(0.1)
	end
end

-- Shows the menu, and waits until the player has picked a save and stands in the world.
function MainMenu.run()
	if player:GetAttribute("SaveReady") == true then
		local screen = Ui.getTitleScreen()
		screen.IgnoreGuiInset = true -- the shadow reaches the top edge
		local saves: Frame
		local setTitle = buildTitle(screen, function()
			say("")
			saves.Visible = true
		end)
		saves = buildSaves(screen)
		saves:GetPropertyChangedSignal("Visible"):Connect(function()
			setTitle(not saves.Visible)
		end)
		while not ask("List") or #slots == 0 do
			task.wait(1)
		end
		startCamera()
		task.spawn(MenuHero.show)
		refresh()
		LoadingScreen.hide()
		while not picked do
			task.wait()
		end
		LoadingScreen.setStage("Landing at your base", 0.95)
	else
		MainMenu.finish()
	end

	while player:GetAttribute("DataLoaded") ~= true do
		player:GetAttributeChangedSignal("DataLoaded"):Wait()
	end
	local started = os.clock()
	while player.Character == nil and os.clock() - started < SPAWN_TIMEOUT do
		task.wait(0.1)
	end
	task.delay(GIVE_UP, MainMenu.finish)
end

-- Hands the screen and the camera to the game.
function MainMenu.finish()
	if finished then
		return
	end
	finished = true
	if cameraStep then
		cameraStep:Disconnect()
		cameraStep = nil
	end
	MenuHero.hide()
	for _, picture in pictures do
		picture.clear()
	end
	local camera = Workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Custom
		camera.FieldOfView = 70
	end
	Ui.getTitleScreen().Enabled = false
	setRobloxUi(true)
	task.wait(SETTLE_TIME)
	Ui.setFocused(false)
	LoadingScreen.hide()
end

return MainMenu
