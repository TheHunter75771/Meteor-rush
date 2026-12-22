--!strict
--[[
	ThumbButtons: where the round buttons for the right thumb go on a touch screen.

	They stand in two rings around Roblox's own jump button. That button is not the same
	size and not in the same corner on every device, so its real place is looked up.
]]

local Players = game:GetService("Players")

local Ui = require(script.Parent.Ui)

local ThumbButtons = {}

export type Spot = "Mine" | "Sprint" | "Beam" | "Warp" | "Auto"

-- Which way from the jump button (90 is straight up, 180 is left), and how far the middle
-- is from its edge.
local SPOTS: { [Spot]: { Angle: number, Away: number } } = {
	Mine = { Angle = 90, Away = 73 },
	Sprint = { Angle = 150, Away = 73 },
	Beam = { Angle = 119, Away = 135 },
	Warp = { Angle = 150, Away = 165 },
	Auto = { Angle = 90, Away = 171 },
}

local placed: { [GuiObject]: Spot } = {}
local watched: GuiObject? = nil
local started = false

-- Roblox makes this button itself, and only once someone uses the touch screen.
local function findJump(): GuiObject?
	local playerGui = Players.LocalPlayer:FindFirstChild("PlayerGui")
	local touchGui = playerGui and playerGui:FindFirstChild("TouchGui")
	local frame = touchGui and touchGui:FindFirstChild("TouchControlFrame")
	local jump = frame and frame:FindFirstChild("JumpButton")
	return if jump and jump:IsA("GuiObject") then jump else nil
end

-- The middle of the jump button, in pixels from the bottom right corner, and its radius.
local function measure(screen: Vector2, origin: Vector2, jump: GuiObject?): (Vector2, number)
	if jump and jump.AbsoluteSize.X > 0 then
		local radius = jump.AbsoluteSize.X / 2
		local middle = jump.AbsolutePosition + jump.AbsoluteSize / 2 - origin
		local from = screen - middle
		-- Anywhere else than in the corner, it is not something to stand around.
		if from.X >= radius and from.Y >= radius and from.X < screen.X / 2 and from.Y < screen.Y / 2 then
			return from, radius
		end
	end
	-- The same numbers as in Roblox's TouchJump script.
	local small = math.min(screen.X, screen.Y) <= 500
	return if small then Vector2.new(60, 55) else Vector2.new(110, 150), if small then 35 else 60
end

local function place()
	local gui, scale = Ui.getPlayScreen(), Ui.getScale()
	if gui.AbsoluteSize.X <= 0 then
		return
	end
	local jump = findJump()
	if jump and jump ~= watched then
		watched = jump
		jump:GetPropertyChangedSignal("AbsolutePosition"):Connect(place)
		jump:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	end
	local from, radius = measure(gui.AbsoluteSize, gui.AbsolutePosition, jump)
	for thing, spot in placed do
		local way = SPOTS[spot]
		local far, angle = radius / scale + way.Away, math.rad(way.Angle)
		thing.Position = UDim2.new(
			1,
			math.round(-from.X / scale + math.cos(angle) * far),
			1,
			math.round(-from.Y / scale - math.sin(angle) * far)
		)
	end
end

-- Keeps something at a spot. Its AnchorPoint becomes its middle.
function ThumbButtons.put(thing: GuiObject, spot: Spot)
	thing.AnchorPoint = Vector2.new(0.5, 0.5)
	placed[thing] = spot
	if not started then
		started = true
		local gui = Ui.getPlayScreen()
		gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
		gui:GetPropertyChangedSignal("AbsolutePosition"):Connect(place)
		Ui.onScaled(place)
		Players.LocalPlayer:WaitForChild("PlayerGui").ChildAdded:Connect(function(child)
			if child.Name == "TouchGui" then
				task.delay(1, place) -- its buttons come a moment later
			end
		end)
		task.delay(2, place)
	end
	place()
end

-- Lets go again, for a button that has another place without touch.
function ThumbButtons.release(thing: GuiObject)
	placed[thing] = nil
end

return ThumbButtons
