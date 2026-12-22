--!strict
--[[
	MenuBar: the row of small round-cornered buttons beside the shower timer.

	Every window that opens from the HUD adds its button here, so they line up and
	never cover each other. Each has its name written on it. Lower Order numbers stand further left.

	On a phone there is only one button, Menu, and the others are in a tray under it. The
	red dot is on Menu while one of the buttons inside has one. The gear and the player
	list are in there too (SettingsController, PlayerListController).
]]

local UserInputService = game:GetService("UserInputService")

local TopBar = require(script.Parent.TopBar)
local TopSpot = require(script.Parent.TopSpot)
local Ui = require(script.Parent.Ui)

local MenuBar = {}

local PHONE = Ui.isPhone()

-- For messages: "Open Daily at the top."
MenuBar.Where = if PHONE then "in the menu" else "at the top"

export type Entry = {
	Button: TextButton,
	setBadge: (on: boolean) -> (), -- a red dot: there is something new inside
	setLabel: (text: string) -> (),
}

local SIZE = TopBar.BUTTON
local GAP = TopBar.GAP

local row: Frame? = nil
local entries: { TextButton } = {}

local BIG = 76 -- the buttons in the tray are for thumbs
local COLUMNS = 3
local EDGE = 12

local tray: Frame? = nil -- phones only
local trayOpen = false
local dots: { [TextButton]: Frame } = {} -- the red dot of each button
local menuDot: Frame? = nil

-- Tells the top bar how much room the buttons need.
local function count()
	local shown = 0
	for _, button in entries do
		if button.Visible then
			shown += 1
		end
	end
	if not PHONE then
		TopBar.setButtons(shown)
		return
	end
	local frame, dot = tray, menuDot
	if frame and dot then
		local lines = math.ceil(shown / COLUMNS)
		frame.Size = UDim2.fromOffset(
			2 * EDGE + COLUMNS * (BIG + GAP) - GAP,
			2 * EDGE + lines * (BIG + GAP) - GAP + 4 -- the plate has a deeper lower edge
		)
		local new = false
		for button, each in dots do
			new = new or (button.Visible and each.Visible)
		end
		dot.Visible = new and not trayOpen
	end
end

local function setTray(on: boolean)
	if tray and on ~= trayOpen then
		trayOpen = on
		Ui.setOpen(tray, on)
		TopSpot.setQuiet(on) -- a message would cover the buttons it talks about
		count()
	end
end

local function makeDot(button: TextButton): Frame
	local dot = Instance.new("Frame")
	dot.Name = "Badge"
	dot.Size = UDim2.fromOffset(15, 15)
	dot.Position = UDim2.new(1, -3, 0, 3)
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.BackgroundColor3 = Ui.Colors.Bad
	dot.Visible = false
	dot.ZIndex = 3
	dot.Parent = button
	Ui.corner(dot, 8)
	Ui.stroke(dot, Ui.Colors.Outline, 2)
	return dot
end

-- One square button with a picture and a word. `size` is its width.
local function makeButton(props: {
	Name: string,
	Label: string,
	Color: Color3,
	Icon: (Ui.IconProps) -> any,
	Size: number,
	Parent: Instance,
}): (TextButton, TextLabel)
	local button = Ui.button({
		Name = props.Name,
		Text = "",
		Size = UDim2.fromOffset(props.Size, props.Size),
		Color = props.Color,
		Parent = props.Parent,
	})
	-- The padding is there for text. Without it the icon can sit in the middle.
	local padding = button:FindFirstChildOfClass("UIPadding")
	if padding then
		padding:Destroy()
	end
	local share = props.Size / SIZE
	props.Icon({
		Size = math.floor(34 * share),
		Position = UDim2.new(0.5, 0, 0, math.floor(20 * share)),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = button,
	})
	local label = Ui.label({
		Name = "Label",
		Text = props.Label,
		Size = UDim2.new(1, -4, 0, 21),
		Position = UDim2.new(0.5, 0, 1, math.floor(-5 * share)),
		AnchorPoint = Vector2.new(0.5, 1),
		Parent = button,
	})
	label.ZIndex = 2
	return button, label
end

-- Three thick lines, which everybody knows from other games and apps.
local function menuIcon(props: Ui.IconProps): Frame
	local box = Instance.new("Frame")
	box.Name = "Lines"
	box.Size = UDim2.fromOffset(28, 22)
	box.Position = props.Position
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.BackgroundTransparency = 1
	box.Parent = props.Parent
	for i = 0, 2 do
		local line = Instance.new("Frame")
		line.Name = "Line"
		line.Size = UDim2.new(1, 0, 0, 5)
		line.Position = UDim2.fromOffset(0, i * 8)
		line.BackgroundColor3 = Ui.Colors.Text
		line.Parent = box
		Ui.corner(line, 3)
		Ui.stroke(line, Ui.Colors.Outline, 1.5)
	end
	return box
end

-- The Menu button and its tray. Returns what the other buttons go in.
local function buildTray(bar: Frame): Frame
	local menu = makeButton({
		Name = "MenuButton",
		Label = "Menu",
		Color = Ui.Colors.Info,
		Icon = menuIcon,
		Size = SIZE,
		Parent = bar,
	})
	menuDot = makeDot(menu)
	TopBar.setButtons(1)

	local frame = Instance.new("Frame")
	frame.Name = "MenuTray"
	frame.Position = UDim2.fromOffset(0, SIZE + 8)
	frame.BackgroundColor3 = Ui.Colors.Panel
	frame.Active = true -- taps between the buttons must not swing the pickaxe
	frame.Visible = false
	frame.Parent = TopBar.getLeft()
	Ui.chunky(frame, 16, 3)
	local inside = Instance.new("Frame")
	inside.Name = "Buttons"
	inside.Position = UDim2.fromOffset(EDGE, EDGE)
	inside.Size = UDim2.new(1, -2 * EDGE, 1, -2 * EDGE)
	inside.BackgroundTransparency = 1
	inside.Parent = frame
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(BIG, BIG)
	grid.CellPadding = UDim2.fromOffset(GAP, GAP)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = inside
	tray = frame

	menu.Activated:Connect(function()
		setTray(not trayOpen)
	end)
	-- A tap on the world closes it. Taps on buttons are `handled`.
	UserInputService.InputBegan:Connect(function(input, handled)
		if not handled and input.UserInputType == Enum.UserInputType.Touch then
			setTray(false)
		end
	end)
	Ui.onFocus(function()
		setTray(false)
	end)
	return inside
end

local function getRow(): Frame
	if row then
		return row
	end
	local frame = Instance.new("Frame")
	frame.Name = "MenuBar"
	frame.Position = UDim2.fromOffset(TopBar.TIMER + GAP, 0)
	frame.Size = UDim2.fromOffset(0, SIZE)
	frame.AutomaticSize = Enum.AutomaticSize.X
	frame.BackgroundTransparency = 1
	frame.Parent = TopBar.getLeft()
	if PHONE then
		local inside = buildTray(frame)
		row = inside
		return inside
	end
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, GAP)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = frame
	row = frame
	return frame
end

function MenuBar.add(
	props: {
		Name: string,
		Label: string, -- one short word: what is inside
		Order: number,
		Color: Color3,
		Icon: (Ui.IconProps) -> any,
		Activated: () -> (),
	}
): Entry
	local button, label = makeButton({
		Name = props.Name,
		Label = props.Label,
		Color = props.Color,
		Icon = props.Icon,
		Size = if PHONE then BIG else SIZE,
		Parent = getRow(),
	})
	button.LayoutOrder = props.Order
	local badge = makeDot(button)
	dots[button] = badge
	table.insert(entries, button)
	button:GetPropertyChangedSignal("Visible"):Connect(count)
	count()
	button.Activated:Connect(function()
		setTray(false)
		props.Activated()
	end)
	return {
		Button = button,
		setBadge = function(on)
			badge.Visible = on
			count()
		end,
		setLabel = function(text)
			label.Text = text
		end,
	}
end

return MenuBar
