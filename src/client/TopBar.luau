--!strict
--[[
	TopBar: the row along the very top of the screen, level with Roblox's own buttons.

	- getRow(): Coins, backpack and settings, in the middle.
	- getColumn(): the player list and the Coin boosts, at the right. Things in it
	  stack by their LayoutOrder.
	- onPlaced(): tells what hangs below the row how far down it must stay.

	It keeps clear of Roblox's buttons at the left: on a narrow screen the row moves
	over and shrinks, and the column starts under it.
]]

local GuiService = game:GetService("GuiService")

local Ui = require(script.Parent.Ui)

local TopBar = {}

TopBar.WIDTH = 414
TopBar.HEIGHT = 48
TopBar.COLUMN = 320

local EDGE = 10 -- from the sides
local TOP = 8
local LINE = 24 -- room for the refinery line under the row
local SMALLEST = 0.6
local NARROW = 700 -- a phone held upright: things stack instead of sitting side by side
local BUTTONS = 58 -- how much the shower timer and menu buttons take under the row

local row: Frame? = nil
local rowScale: UIScale? = nil
local column: Frame? = nil
local below, narrow = 40, false
local listeners: { (number, boolean) -> () } = {}

local function place()
	local bar, barScale, side = row, rowScale, column
	if bar == nil or barScale == nil or side == nil then
		return
	end
	local screen = Ui.getTopScreen()
	local scale = Ui.getScale()
	local wide = screen.AbsoluteSize.X / scale
	if wide <= 0 then
		return
	end
	local inset = GuiService:GetGuiInset().Y / scale -- how tall Roblox's bar is
	local left = math.max(0, GuiService.TopbarInset.Min.X - screen.AbsolutePosition.X) / scale + EDGE
	local half = TopBar.WIDTH / 2
	local middle, shrink = wide / 2, 1
	if middle - half < left then
		shrink = math.clamp((wide - EDGE - left) / TopBar.WIDTH, SMALLEST, 1)
		middle = left + half * shrink
	end
	barScale.Scale = shrink
	bar.Position = UDim2.fromOffset(middle, TOP)
	local clear = middle + half * shrink + EDGE <= wide - EDGE - TopBar.COLUMN
	side.Position = UDim2.new(1, -EDGE, 0, if clear then TOP else math.max(inset, TOP + TopBar.HEIGHT) + TOP)

	below = math.max(6, TOP + (TopBar.HEIGHT + LINE) * shrink + 6 - inset)
	narrow = wide < NARROW
	if narrow then
		below = math.max(below, BUTTONS)
	end
	for _, listener in listeners do
		task.spawn(listener, below, narrow)
	end
end

local function build()
	if row then
		return
	end
	local screen = Ui.getTopScreen()
	local bar = Instance.new("Frame")
	bar.Name = "TopRow"
	bar.AnchorPoint = Vector2.new(0.5, 0)
	bar.Size = UDim2.fromOffset(TopBar.WIDTH, TopBar.HEIGHT)
	bar.BackgroundTransparency = 1
	bar.Parent = screen
	local barScale = Instance.new("UIScale")
	barScale.Parent = bar
	row, rowScale = bar, barScale

	local side = Instance.new("Frame")
	side.Name = "RightColumn"
	side.AnchorPoint = Vector2.new(1, 0)
	side.Size = UDim2.fromOffset(TopBar.COLUMN, 0)
	side.BackgroundTransparency = 1
	side.Parent = screen
	local layout = Instance.new("UIListLayout")
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = side
	column = side

	screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(place)
	Ui.onScaled(place)
	place()
end

function TopBar.getRow(): Frame
	build()
	return row :: Frame
end

function TopBar.getColumn(): Frame
	build()
	return column :: Frame
end

-- Runs now and whenever it changes, with how far below the top of the HUD screen
-- (Ui.getScreen) the row ends, and whether the screen is narrow (a phone held upright).
function TopBar.onPlaced(listener: (below: number, narrow: boolean) -> ())
	build()
	table.insert(listeners, listener)
	listener(below, narrow)
end

return TopBar
