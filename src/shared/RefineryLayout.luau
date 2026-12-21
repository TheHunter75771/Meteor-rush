--!strict
--[[
	RefineryLayout: where everything sits inside a refinery.

	The server builds the refinery from these numbers and the client moves ore
	along the belt with them, so both always agree. Positions are in studs from
	the middle of the plot, on top of its floor. -Z is the front (the village
	side) and +Z is the back (the wilds side).
]]

local RefineryLayout = {}

-- The building.
RefineryLayout.Width = 56
RefineryLayout.BackZ = 44
RefineryLayout.FrontZ = -32
RefineryLayout.WallHeight = 21
RefineryLayout.RidgeHeight = 27

-- The drop pad, just outside the back of the building.
RefineryLayout.PadZ = 50
RefineryLayout.BackGateWidth = 24

-- The belt runs from the hopper (back) to the coin vault (front).
RefineryLayout.BeltStartZ = 36
RefineryLayout.BeltEndZ = -23
RefineryLayout.BeltTop = 3
RefineryLayout.BeltWidth = 6

-- Machines along the belt.
RefineryLayout.HopperZ = 33
RefineryLayout.HopperMouthY = 12
RefineryLayout.PortalY = 18
RefineryLayout.CrusherZ = 17
RefineryLayout.SmelterZ = 2
RefineryLayout.PolisherZ = -12
RefineryLayout.VaultZ = -27

-- How far the buy consoles stand from the middle of the belt.
RefineryLayout.ConsoleX = 11

-- The point everything above is measured from.
function RefineryLayout.base(floor: BasePart): CFrame
	return floor.CFrame * CFrame.new(0, floor.Size.Y / 2, 0)
end

return RefineryLayout
