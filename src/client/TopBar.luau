--!strict
--[[
	TopBar: the row along the very top of the screen, level with Roblox's own buttons.

	- getLeft(): the shower timer and the menu buttons. Up here Roblox's chat window,
	  which opens under its own buttons, can't cover them.
	- getRow(): Coins, backpack and settings, in the middle.
	- getColumn(): the player list, at the right.
	- onPlaced(): tells what hangs below the row how far down it must stay.

	It keeps clear of Roblox's buttons at the left. With less room, everything moves
	closer together and shrinks a little. On a really small screen the left part goes
	under Roblox's buttons, and the column starts under the row.
]]

local GuiService = game:GetService("GuiService")

local Ui = require(script.Parent.Ui)

local TopBar = {}

-- On a phone the gear and the player list are in the menu, and the shower timer is short.
local PHONE = Ui.isPhone()

TopBar.WIDTH = if PHONE then 363 else 424
TopBar.HEIGHT = 48
TopBar.COLUMN = 354
TopBar.FOLDED = if PHONE then 0 else 172 -- the column when the player list is folded
TopBar.CHIP = 312 -- the small event chips under the player list
TopBar.TIMER = if PHONE then 116 else 192
TopBar.BUTTON = 56
TopBar.GAP = 6

local EDGE = 10 -- from the sides
local TOP = 8
local LINE = 34 -- room for the refinery line under the row
local LINE_HALF = 130 -- half as wide as that line
local SMALLEST = 0.6
local SMALLEST_LINE = 0.8 -- smaller than this, and not everything goes on one line
local SPACE = 14 -- between the three parts
local NARROW = 1000 -- a small phone, or one held upright: things stack instead of sitting side by side
local SPOT = 400 -- how wide messages and the giant meteor bar are, under the row
local QUESTS = if PHONE then 322 else 352 -- where the quest cards at the left end, on phones
local THUMB = 170 -- the MINE button at the right, which must stay free
local BUTTONS = 58 -- how much the shower timer and menu buttons take under the row

local row: Frame? = nil
local rowScale: UIScale? = nil
local column: Frame? = nil
local step: Frame? = nil -- keeps the event chips below the refinery line
local left: Frame? = nil
local leftScale: UIScale? = nil
local buttons = 0 -- in the menu bar
local folded = false -- the player list
local below, narrow = 40, false
local shift, chipsClose = 0, false
local listeners: { (number, boolean) -> () } = {}

local function place()
	local bar, barScale, side, group, groupScale = row, rowScale, column, left, leftScale
	if bar == nil or barScale == nil or side == nil or group == nil or groupScale == nil then
		return
	end
	local screen, hud = Ui.getTopScreen(), Ui.getScreen()
	local scale = Ui.getScale()
	-- As wide as the rest of the HUD. The top screen itself can be wider: it also goes
	-- under the panel that Roblox opens at the right side of a phone.
	local from = math.max(0, hud.AbsolutePosition.X - screen.AbsolutePosition.X) / scale
	local wide = math.min(hud.AbsoluteSize.X, screen.AbsoluteSize.X) / scale
	if wide <= 0 then
		return
	end
	local inset = GuiService:GetGuiInset().Y / scale -- how tall Roblox's bar is
	local start = math.max(0, GuiService.TopbarInset.Min.X - hud.AbsolutePosition.X) / scale + EDGE
	local half = TopBar.WIDTH / 2
	local middle, shrink = wide / 2, 1
	local groupWidth = TopBar.TIMER + buttons * (TopBar.GAP + TopBar.BUTTON)
	local groupShrink, groupAt = 1, Vector2.new(start, TOP - 4)
	if start + groupWidth + SPACE > middle - half then
		-- No room beside a row in the middle. Try one line, all a little smaller.
		local room = wide - start - EDGE - TopBar.FOLDED - 2 * SPACE
		local fits = room / (groupWidth + TopBar.WIDTH)
		if fits >= SMALLEST_LINE then
			shrink = math.min(1, fits)
			groupShrink = shrink
			middle = start + groupWidth * shrink + SPACE + half * shrink
		else
			groupAt = Vector2.new(EDGE, inset + 3)
			if middle - half < start then
				shrink = math.clamp((wide - EDGE - start) / TopBar.WIDTH, SMALLEST, 1)
				middle = start + half * shrink
			end
		end
	end
	groupScale.Scale = groupShrink
	group.Position = UDim2.fromOffset(from + groupAt.X, groupAt.Y)
	barScale.Scale = shrink
	bar.Position = UDim2.fromOffset(from + middle, TOP)
	-- With the player list away, the event chips are what stands there on a phone.
	local columnWidth = if not folded then TopBar.COLUMN elseif PHONE then TopBar.CHIP else TopBar.FOLDED
	local clear = middle + half * shrink + EDGE <= wide - EDGE - columnWidth
	side.Position =
		UDim2.fromOffset(from + wide - EDGE, if clear then TOP else math.max(inset, TOP + TopBar.HEIGHT) + TOP)

	if step then
		step.Visible = clear and folded and middle + LINE_HALF * shrink + EDGE > wide - EDGE - TopBar.CHIP
	end

	below = math.max(6, TOP + (TopBar.HEIGHT + LINE) * shrink + 6 - inset)
	narrow = wide < NARROW
	if narrow then
		below = math.max(below, BUTTONS)
	end
	-- On a small phone the left part or the quest cards reach under the row. Then what
	-- hangs there moves to the right. (Narrow screens already start below the left part.)
	local taken = QUESTS
	if groupAt.X == EDGE and not narrow then
		taken = math.max(taken, EDGE + groupWidth)
	end
	local clearAt = taken + 8 + SPOT / 2
	if clearAt <= wide - THUMB - SPOT / 2 then
		shift = math.max(0, clearAt - wide / 2)
	else
		shift = 0
		if groupAt.X == EDGE then
			below = math.max(below, BUTTONS) -- no room beside the left part, so under it
		end
	end
	chipsClose = wide / 2 + shift + SPOT / 2 + EDGE > wide - EDGE - TopBar.CHIP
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

	local group = Instance.new("Frame")
	group.Name = "TopLeft"
	group.Size = UDim2.fromOffset(TopBar.TIMER, TopBar.BUTTON)
	group.BackgroundTransparency = 1
	group.Parent = screen
	local groupScale = Instance.new("UIScale")
	groupScale.Parent = group
	left, leftScale = group, groupScale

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
	local gap = Instance.new("Frame")
	gap.Name = "Step"
	gap.Size = UDim2.fromOffset(1, LINE - 12)
	gap.BackgroundTransparency = 1
	gap.LayoutOrder = 2 -- after the player list, before the chips
	gap.Visible = false
	gap.Parent = side
	step = gap

	for _, gui in { screen, Ui.getScreen() } do
		gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
		gui:GetPropertyChangedSignal("AbsolutePosition"):Connect(place)
	end
	GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(place)
	Ui.onScaled(place)
	place()
end

function TopBar.getRow(): Frame
	build()
	return row :: Frame
end

function TopBar.getLeft(): Frame
	build()
	return left :: Frame
end

-- How many buttons the menu bar has, so there is room for them.
function TopBar.setButtons(count: number)
	if count ~= buttons then
		buttons = count
		place()
	end
end

-- An open player list needs more room than a folded one.
function TopBar.setFolded(on: boolean)
	if on ~= folded then
		folded = on
		place()
	end
end

function TopBar.getColumn(): Frame
	build()
	return column :: Frame
end

-- For what hangs in the middle under the row (TopSpot): how far it stays right of the
-- middle, and whether the event chips are in its way. Changes along with onPlaced.
function TopBar.getSpot(): (number, boolean)
	return shift, chipsClose
end

-- Runs now and whenever it changes, with how far below the top of the HUD screen
-- (Ui.getScreen) the row ends, and whether the screen is narrow (a small phone, or one held upright).
function TopBar.onPlaced(listener: (below: number, narrow: boolean) -> ())
	build()
	table.insert(listeners, listener)
	listener(below, narrow)
end

return TopBar
