--!strict
--[[
	PlayerListController: who is on this server, in the game's own style. It takes
	the place of Roblox's list, which MainMenu keeps switched off.

	Built like a notice board on the refinery gate: a steel frame with bolts, warning
	stripes, and a metal plate for every player with their pickaxe on it.

	Most rebirths first, then most Coins. Tap the header, or press Tab, to fold it
	away. On a phone it is not on the screen until you open it from the menu.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Pickaxes = require(ReplicatedStorage.Shared.Pickaxes)
local Look = require(script.Parent.Parent.Look)
local MenuBar = require(script.Parent.Parent.MenuBar)
local TopBar = require(script.Parent.Parent.TopBar)
local Ui = require(script.Parent.Parent.Ui)
local UiSound = require(script.Parent.Parent.UiSound)

local PlayerListController = {}

local ROW, GAP, EDGE = 58, 7, 11
local WIDTH = TopBar.COLUMN
local MOST_ROWS, MOST_ROWS_SMALL = 7, 2 -- before the list scrolls
local FOLD = TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local MEDALS = { Color3.fromRGB(255, 196, 46), Color3.fromRGB(176, 190, 214), Color3.fromRGB(212, 134, 78) }

type Row = {
	Frame: Frame,
	Place: TextLabel,
	Medal: Frame,
	Crown: Frame,
	Name: TextLabel,
	Rebirths: TextLabel,
	Coins: TextLabel,
	Pickaxe: TextLabel,
	PickSpot: Frame, -- holds a picture of it
}

local me = Players.LocalPlayer
local rows: { [Player]: Row } = {}
local opened = true
local upright = false -- a phone held upright

local function number(player: Player, name: string): number
	local value = player:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

local function makeRow(parent: Instance, player: Player): Row
	local mine = player == me
	local wide = WIDTH - 2 * EDGE - 4
	local frame = Look.box(
		player.Name,
		UDim2.new(1, -4, 0, ROW),
		UDim2.new(),
		if mine then Color3.fromRGB(128, 92, 30) else Ui.Colors.CardDeep,
		parent
	)
	Ui.chunky(frame, 13, 2)
	if mine then
		Ui.stroke(frame, Ui.Colors.Gold, 2)
		Ui.glow(frame, Ui.Colors.Gold)
	end
	-- A strip in the color of the place, down the left side.
	local medal = Look.box("Strip", UDim2.new(0, 28, 1, -8), UDim2.fromOffset(4, 4), Ui.Colors.CardDeep, frame)
	Ui.corner(medal, 4)
	Ui.stroke(medal, Ui.Colors.Outline, 1.5)
	Ui.shade(medal, 0.6)
	local crown = Ui.crownIcon({
		Size = 20,
		Position = UDim2.new(0.5, 0, 0, 13),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = medal,
	})
	local place = Ui.label({
		Name = "Place",
		Text = "",
		Size = UDim2.fromOffset(26, 24),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = medal,
	})

	local face = Instance.new("ImageLabel")
	face.Name = "Face"
	face.Size = UDim2.fromOffset(42, 42)
	face.Position = UDim2.fromOffset(40, 8)
	face.BackgroundColor3 = Ui.Colors.Well
	face.Image = `rbxthumb://type=AvatarHeadShot&id={player.UserId}&w=48&h=48`
	face.Parent = frame
	Ui.well(face)

	local name = Look.leftLabel(frame, "PlayerName", Vector2.new(wide - 91 - 84, 24), Vector2.new(91, 6))
	name.Text = player.DisplayName
	-- A long name is cut off with dots, not shrunk until nobody can read it.
	name.TextScaled = false
	name.TextSize = 23
	name.TextTruncate = Enum.TextTruncate.AtEnd
	Ui.coin({
		Size = 22,
		Position = UDim2.fromOffset(wide - 80, 7),
		Parent = frame,
	})
	local coins = Look.leftLabel(frame, "Coins", Vector2.new(50, 22), Vector2.new(wide - 55, 7), Ui.Colors.Gold)
	local rebirths = Look.leftLabel(frame, "Rebirths", Vector2.new(80, 18), Vector2.new(91, 33), Ui.Colors.Soft)
	local pick = Look.leftLabel(frame, "Pickaxe", Vector2.new(104, 18), Vector2.new(wide - 109, 33))
	local pickSpot = Look.box("PickSpot", UDim2.fromOffset(24, 24), UDim2.fromOffset(wide - 136, 29), nil, frame)
	return {
		Frame = frame,
		Place = place,
		Medal = medal,
		Crown = crown,
		Name = name,
		Rebirths = rebirths,
		Coins = coins,
		Pickaxe = pick,
		PickSpot = pickSpot,
	}
end

function PlayerListController.init()
	local panel = Instance.new("Frame")
	panel.Name = "PlayerList"
	panel.BackgroundColor3 = Ui.Colors.Panel
	panel.LayoutOrder = 1
	panel.ClipsDescendants = true
	panel.Active = true
	panel.Parent = TopBar.getColumn()
	Ui.chunky(panel, 18, 3)
	Ui.bolts(panel, 12)

	local header = Ui.button({
		Name = "Header",
		Text = "",
		Size = UDim2.new(1, 0, 0, TopBar.HEIGHT),
		Color = Ui.Colors.Accent,
		Parent = panel,
	})
	local padding = header:FindFirstChildOfClass("UIPadding")
	if padding then
		padding:Destroy()
	end
	Ui.friendsIcon({
		Size = 28,
		Position = UDim2.fromOffset(12, 7),
		Parent = header,
	})
	local title = Look.leftLabel(header, "Title", Vector2.new(88, 27), Vector2.new(46, 8))
	-- Only seen while the list is open: the folded header ends before it.
	Ui.hazard(header, UDim2.fromOffset(124, 16), UDim2.fromOffset(178, 13))
	local arrow = Ui.label({
		Name = "Arrow",
		Text = "▲",
		Size = UDim2.fromOffset(20, 20),
		Position = UDim2.new(1, -24, 0, 22),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = header,
	})

	local list = Instance.new("ScrollingFrame")
	list.Name = "List"
	list.Position = UDim2.fromOffset(EDGE, TopBar.HEIGHT + EDGE - 1)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 4
	list.ScrollBarImageColor3 = Ui.Colors.Soft
	list.ScrollingDirection = Enum.ScrollingDirection.Y
	list.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, GAP)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list

	local shownSize: UDim2? = nil
	local function resize(quick: boolean)
		local screen = Ui.getScreen()
		local tall = screen.AbsoluteSize.Y / Ui.getScale()
		local count = #Players:GetPlayers()
		local most = if tall > 640 and not upright then MOST_ROWS else MOST_ROWS_SMALL
		local function height(n: number): number
			return n * (ROW + GAP) - GAP + 4
		end
		list.CanvasSize = UDim2.fromOffset(0, height(count))
		list.Size = UDim2.new(1, -2 * EDGE, 0, height(math.min(count, most)))
		local size = if opened
			then UDim2.fromOffset(WIDTH, TopBar.HEIGHT + 2 * EDGE + height(math.min(count, most)))
			else UDim2.fromOffset(TopBar.FOLDED, TopBar.HEIGHT)
		if size == shownSize then
			return
		end
		shownSize = size
		panel.Visible = opened or not Ui.isPhone()
		TopBar.setFolded(not opened)
		if quick then
			panel.Size = size
		else
			TweenService:Create(panel, FOLD, { Size = size }):Play()
		end
		TweenService:Create(arrow, FOLD, { Rotation = if opened then 0 else 180 }):Play()
	end

	local function refresh()
		local players = Players:GetPlayers()
		title.Text = if #players == 1 then "1 player" else `{#players} players`
		table.sort(players, function(a: Player, b: Player): boolean
			local more, less = number(a, "Rebirths"), number(b, "Rebirths")
			if more ~= less then
				return more > less
			end
			local rich, poor = number(a, "Coins"), number(b, "Coins")
			if rich ~= poor then
				return rich > poor
			end
			return a.UserId < b.UserId
		end)
		for i, player in players do
			local row = rows[player]
			if row == nil then
				row = makeRow(list, player)
				rows[player] = row
			end
			row.Frame.LayoutOrder = i
			row.Place.Text = tostring(i)
			row.Place.Position = UDim2.fromScale(0.5, if i == 1 then 0.68 else 0.5)
			row.Crown.Visible = i == 1
			row.Medal.BackgroundColor3 = MEDALS[i] or Ui.Colors.CardDeep
			local ready = player:GetAttribute("DataLoaded") == true
			local count = number(player, "Rebirths")
			row.Rebirths.Text = if not ready then "Joining..." elseif count == 1 then "1 rebirth" else `{count} rebirths`
			local equipped = player:GetAttribute("EquippedPickaxe")
			local pickaxe = if typeof(equipped) == "string" then Pickaxes.get(equipped) else nil
			row.Pickaxe.Text = if pickaxe then pickaxe.DisplayName else ""
			if pickaxe and row.PickSpot:GetAttribute("Shows") ~= pickaxe.Id then
				row.PickSpot:SetAttribute("Shows", pickaxe.Id)
				row.PickSpot:ClearAllChildren()
				Ui.pickaxeIcon(pickaxe.Id, { Size = 24, Position = UDim2.new(), Parent = row.PickSpot })
			end
			row.Pickaxe.TextColor3 = if pickaxe then pickaxe.Color:Lerp(Ui.Colors.Text, 0.45) else Ui.Colors.Soft
			row.Coins.Text = Ui.shortNumber(number(player, "Coins"))
		end
		for player, row in rows do
			if player.Parent ~= Players then
				row.Frame:Destroy()
				rows[player] = nil
			end
		end
	end

	local function setOpen(on: boolean)
		opened = on
		UiSound.play(if on then "SwitchOn" else "SwitchOff")
		resize(false)
	end
	header.Activated:Connect(function()
		setOpen(not opened)
	end)
	UserInputService.InputBegan:Connect(function(input, handled)
		if input.KeyCode == Enum.KeyCode.Tab and not handled then
			setOpen(not opened)
		end
	end)

	if Ui.isPhone() then
		opened = false
		MenuBar.add({
			Name = "PlayersButton",
			Label = "Players",
			Order = 50,
			Color = Ui.Colors.Accent,
			Icon = Ui.friendsIcon,
			Activated = function()
				setOpen(not opened)
			end,
		})
	end
	refresh()
	resize(true)
	Players.PlayerAdded:Connect(function()
		refresh()
		resize(false)
	end)
	Players.PlayerRemoving:Connect(function()
		task.defer(function()
			refresh()
			resize(false)
		end)
	end)
	Ui.onScaled(function()
		resize(true)
	end)
	TopBar.onPlaced(function(_, narrow)
		upright = narrow
		resize(true)
	end)
	-- Coins change all the time, so once a second is enough.
	task.spawn(function()
		while true do
			task.wait(1)
			refresh()
			resize(false)
		end
	end)
end

return PlayerListController
