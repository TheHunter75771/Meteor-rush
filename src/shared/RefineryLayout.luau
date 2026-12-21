--!strict
--[[
	RefineryLayout: where everything sits inside a refinery.

	The server builds the refinery from these numbers and the client moves ore
	along the belt with them, so both always agree. Positions are in studs from
	the middle of the plot, on top of its floor. -Z is the front (the village
	side) and +Z is the back (the wilds side).
]]

local RefineryLayout = {}

-- The warehouse. Its length is split into bays, with a steel frame between
-- each. The kit pieces in meshes/refinery are made for these sizes.
RefineryLayout.Width = 100
RefineryLayout.BackZ = 54
RefineryLayout.FrontZ = -46
RefineryLayout.Bay = 20
RefineryLayout.WallHeight = 34
RefineryLayout.RidgeHeight = 42

-- Doors: one wide one at the back, two at the front with the vault between.
RefineryLayout.DoorHeight = 20
RefineryLayout.BackDoorWidth = 30
RefineryLayout.FrontDoorWidth = 22
RefineryLayout.FrontDoorX = 26

-- The drop pad, just inside the back door.
RefineryLayout.PadZ = 45.5
RefineryLayout.BackGateWidth = 30

-- The belt runs from the hopper (back) to the coin vault (front).
RefineryLayout.BeltStartZ = 36
RefineryLayout.BeltEndZ = -30
RefineryLayout.BeltTop = 3
RefineryLayout.BeltWidth = 6

-- Machines along the belt.
RefineryLayout.HopperZ = 33
RefineryLayout.HopperMouthY = 12
RefineryLayout.PortalY = 18
RefineryLayout.CrusherZ = 16
RefineryLayout.SmelterZ = -1
RefineryLayout.PolisherZ = -16
RefineryLayout.VaultZ = -34

-- How far the buy consoles stand from the middle of the belt.
RefineryLayout.ConsoleX = 12.2
-- Each console stands toward the front half of its machine, so the machine's side stays visible.
RefineryLayout.ConsoleOffset = -4.4

-- The point everything above is measured from.
function RefineryLayout.base(floor: BasePart): CFrame
	return floor.CFrame * CFrame.new(0, floor.Size.Y / 2, 0)
end

return RefineryLayout
