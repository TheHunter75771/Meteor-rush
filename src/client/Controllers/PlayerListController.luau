--!strict
--[[
	PlayerListController: who is on this server, in the game's own style. It takes
	the place of Roblox's list, which MainMenu keeps switched off.

	Most rebirths first, then most Coins. Tap the header, or press Tab, to fold it
	away. It starts folded on phones, where the room is needed.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Look = require(script.Parent.Parent.Look)
local TopBar = require(script.Parent.Parent.TopBar)
local Ui = require(script.Parent.Parent.Ui)

local PlayerListController = {}

local ROW, GAP, EDGE = 50, 6, 8
local WIDTH = TopBar.COLUMN
local MOST_ROWS, MOST_ROWS_SMALL = 7, 3 -- before the list scrolls
local FOLD = TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local MEDALS = { Color3.fromRGB(255, 196, 46), Color3.fromRGB(176, 190, 214), Color3.fromRGB(212, 134, 78) }

type Row = {
	Frame: Frame,
	Place: TextLabel,
	Medal: Frame,
	Name: TextLabel,
	Rebirths: TextLabel,
	Coins: TextLabel,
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
	local frame = Look.box(
		player.Name,
		UDim2.new(1, 0, 0, ROW),
		UDim2.new(),
		if mine then Ui.Colors.Card else Ui.Colors.Well,
		parent
	)
	Ui.corner(frame, 14)
	Ui.stroke(frame, if mine then Ui.Colors.Gold else Ui.Colors.Outline, 2)
	local medal, place = Look.badge(frame, "", 28, Vector2.new(7, 11), Ui.Colors.CardDeep)

	local face = Instance.new("ImageLabel")
	face.Name = "Face"
	face.Size = UDim2.fromOffset(38, 38)
	face.Position = UDim2.fromOffset(42, 6)
	face.BackgroundColor3 = Look.Night
	face.Image = `rbxthumb://type=AvatarHeadShot&id={player.UserId}&w=48&h=48`
	face.Parent = frame
	Ui.corner(face, 19)
	Ui.stroke(face, Ui.Colors.Outline, 2)

	local name = Look.leftLabel(frame, "PlayerName", Vector2.new(134, 23), Vector2.new(87, 4))
	name.Text = player.DisplayName
	-- A long name is cut off with dots, not shrunk until nobody can read it.
	name.TextScaled = false
	name.TextSize = 18
	name.TextTruncate = Enum.TextTruncate.AtEnd
	local rebirths = Look.leftLabel(frame, "Rebirths", Vector2.new(134, 18), Vector2.new(87, 27), Ui.Colors.Soft)
	Ui.coin({
		Size = 22,
		Position = UDim2.new(1, -78, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		Parent = frame,
	})
	local coins =
		Look.leftLabel(frame, "Coins", Vector2.new(46, 22), Vector2.new(WIDTH - 2 * EDGE - 51, 14), Ui.Colors.Gold)
	return { Frame = frame, Place = place, Medal = medal, Name = name, Rebirths = rebirths, Coins = coins }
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
	Ui.corner(header, 18)
	local title = Look.leftLabel(header, "Title", Vector2.new(130, 28), Vector2.new(16, 8))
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
	list.Position = UDim2.fromOffset(EDGE, TopBar.HEIGHT + EDGE)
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
			else UDim2.fromOffset(172, TopBar.HEIGHT)
		if size == shownSize then
			return
		end
		shownSize = size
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
			row.Medal.BackgroundColor3 = MEDALS[i] or Ui.Colors.CardDeep
			local ready = player:GetAttribute("DataLoaded") == true
			local count = number(player, "Rebirths")
			row.Rebirths.Text = if not ready then "Joining..." elseif count == 1 then "1 rebirth" else `{count} rebirths`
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

	opened = UserInputService.KeyboardEnabled or not UserInputService.TouchEnabled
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
