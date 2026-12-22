--!strict
--[[
	TopSpot: the one place where the game tells you something, right under the top bar.

	The rule for every announcement: short, one at a time, at the top edge, never in the
	middle of the view, and no countdown that is already on the screen somewhere else.
	So messages (HudController.notify) and cards (Moments) all wait for each other here:
	- TopSpot.message(text, show): a line of text. It makes room sooner when others wait.
	- TopSpot.card(show): a card for something special.
	- TopSpot.getHolder(): what they are built in. Its top middle is the spot.

	Things that stay on for a while, like events, get a small chip instead (EventChip).
]]

local TopBar = require(script.Parent.TopBar)
local Ui = require(script.Parent.Ui)

local TopSpot = {}

local MOST_WAITING = 3 -- messages; the oldest ones are dropped
local STAY, STAY_BUSY = 2.5, 1.1 -- seconds a message is up, and when others are waiting

-- `hold` waits until it is time to go.
type Show = (hold: () -> ()) -> ()
type Item = { Text: string?, Show: Show }

local waiting: { Item } = {}
local current: Item? = nil
local since = 0 -- when the current message was last said
local top, drop = 24, 0
local shift = 0 -- to the right of the middle, on a small phone
local crowded, chips = false, 0 -- on a small screen the event chips are in the way
local movers: { (number, number) -> () } = {}
local holder: Frame? = nil

local function getTop(): number
	return top + (if crowded then chips else 0)
end

local function place()
	if holder then
		holder.Position = UDim2.new(0.5, shift, 0, getTop() + drop)
	end
	for _, move in movers do
		move(getTop(), shift)
	end
end

function TopSpot.getHolder(): Frame
	if holder then
		return holder
	end
	local frame = Instance.new("Frame")
	frame.Name = "TopSpot"
	frame.AnchorPoint = Vector2.new(0.5, 0)
	frame.Size = UDim2.fromOffset(400, 40)
	frame.BackgroundTransparency = 1
	frame.Parent = Ui.getMessageScreen()
	holder = frame
	TopBar.onPlaced(function(below)
		top = below
		shift, crowded = TopBar.getSpot()
		place()
	end)
	return frame
end

-- For what hangs at the same spot (the giant meteor's bar): runs now and whenever it moves.
function TopSpot.onMoved(move: (top: number, shift: number) -> ())
	TopSpot.getHolder()
	table.insert(movers, move)
	move(getTop(), shift)
end

-- While something else is open at this spot (the menu of a phone), nothing shows here.
function TopSpot.setQuiet(on: boolean)
	TopSpot.getHolder().Visible = not on
end

-- How much height the event chips take (EventChip).
function TopSpot.setChips(pixels: number)
	chips = pixels
	place()
end

-- Moves the spot down when something else hangs under the top bar.
function TopSpot.setDrop(pixels: number)
	drop = pixels
	place()
end

local function hold()
	while true do
		local stay = if #waiting > 0 then STAY_BUSY else STAY
		if os.clock() - since >= stay then
			return
		end
		task.wait(0.1)
	end
end

local function run()
	task.spawn(function()
		while #waiting > 0 do
			local item = table.remove(waiting, 1) :: Item
			current = item
			since = os.clock()
			-- One that fails must not hold up all the others.
			local ok, problem = pcall(item.Show, hold)
			if not ok then
				warn(`[TopSpot] {problem}`)
			end
		end
		current = nil
	end)
end

local function add(item: Item, first: boolean?)
	table.insert(waiting, if first then 1 else #waiting + 1, item)
	if current == nil then
		run()
	end
end

-- `first` is for an answer to what the player just did: it goes ahead of the others.
function TopSpot.message(text: string, show: Show, first: boolean?)
	if current and current.Text == text then
		since = os.clock() -- already up: it stays a bit longer
		return
	end
	local messages = 0
	for _, item in waiting do
		if item.Text == text then
			return
		elseif item.Text then
			messages += 1
		end
	end
	if messages >= MOST_WAITING then
		for i, item in waiting do
			if item.Text then
				table.remove(waiting, i)
				break
			end
		end
	end
	add({ Text = text, Show = show }, first)
end

-- Takes a message back that is no longer true. Returns whether nobody has seen it yet.
function TopSpot.cancel(text: string): boolean
	if current and current.Text == text then
		since = -math.huge
		return false
	end
	for i, item in waiting do
		if item.Text == text then
			table.remove(waiting, i)
			return true
		end
	end
	return false
end

function TopSpot.card(show: () -> ())
	add({
		Text = nil,
		Show = function(_hold)
			show()
		end,
	})
end

return TopSpot
