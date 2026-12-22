--!strict
--[[
	RefineryLayout: where everything sits inside a refinery.

	The server builds the refinery from these numbers and the client moves ore
	along the belt with them, so both always agree. Positions are in studs from
	a point on top of the plot's floor (its middle is at CenterZ).
	-Z is the front (the village side) and +Z is the back (the wilds side).
]]

local RefineryLayout = {}

-- The plot: its middle, and its front and back edges.
RefineryLayout.CenterZ = -50
RefineryLayout.YardFrontZ = -160
RefineryLayout.YardBackZ = 60

-- The warehouse. Its length is split into bays, with a steel frame between
-- each. The kit pieces in meshes/refinery are made for these sizes.
RefineryLayout.Width = 100
RefineryLayout.BackZ = 54
RefineryLayout.FrontZ = -146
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
RefineryLayout.BeltEndZ = -130
RefineryLayout.BeltTop = 3
RefineryLayout.BeltWidth = 6

-- Machines along the belt, with about 9 studs of open belt between them.
RefineryLayout.HopperZ = 33
RefineryLayout.HopperMouthY = 12
RefineryLayout.PortalY = 18
RefineryLayout.CrusherZ = 12
RefineryLayout.WasherZ = -8
RefineryLayout.SorterZ = -26
RefineryLayout.SmelterZ = -45
RefineryLayout.EngineZ = -63
RefineryLayout.PolisherZ = -81
RefineryLayout.PressZ = -100
RefineryLayout.BeltMotorZ = -117
RefineryLayout.VaultZ = -134

-- Where each machine works on the ore: on the open belt in front of its way in.
RefineryLayout.WorkZ = {
	RefinerySpeed = RefineryLayout.CrusherZ + 9.6,
	Washer = RefineryLayout.WasherZ + 9.1,
	Sorter = RefineryLayout.SorterZ + 7.4,
	Smelter = RefineryLayout.SmelterZ + 9.8,
	OverdriveEngine = RefineryLayout.EngineZ + 8,
	Polisher = RefineryLayout.PolisherZ + 9.4,
	Press = RefineryLayout.PressZ + 9.2,
	BeltMotor = RefineryLayout.BeltMotorZ + 7.9,
} :: { [string]: number }

-- Which upgrade belongs to the machine at which spot.
RefineryLayout.MachineZ = {
	RefineryStorage = RefineryLayout.HopperZ,
	RefinerySpeed = RefineryLayout.CrusherZ,
	Washer = RefineryLayout.WasherZ,
	Smelter = RefineryLayout.SmelterZ,
	Polisher = RefineryLayout.PolisherZ,
	Press = RefineryLayout.PressZ,
	BeltMotor = RefineryLayout.BeltMotorZ,
	Sorter = RefineryLayout.SorterZ,
	OverdriveEngine = RefineryLayout.EngineZ,
} :: { [string]: number }

-- Each machine has a display and a step-on button on both sides of the belt,
-- this far from its middle. They stand toward the front half of the machine,
-- so its side stays visible.
RefineryLayout.BoardX = 12.6
RefineryLayout.ButtonX = 16.4
RefineryLayout.BoardOffset = -3.4

-- Where the button for each building piece stands (X and Z), clear of
-- everything in the finished warehouse.
RefineryLayout.PieceButtons = {
	Fence = Vector2.new(24, 27),
	Frame = Vector2.new(-24, 18),
	Walls = Vector2.new(-24, 9),
	Roof = Vector2.new(-24, 0),
	Doors = Vector2.new(24, 0),
	Lights = Vector2.new(24, -8),
	Racks = Vector2.new(-24, -9),
	Stock = Vector2.new(24, -25),
	Pipes = Vector2.new(-24, -25),
	Workshop = Vector2.new(24, -45),
	Crane = Vector2.new(24, -35),
	Office = Vector2.new(-24, -35),
	BreakRoom = Vector2.new(-24, -45),
	Walkways = Vector2.new(-24, -55),
	Loading = Vector2.new(24, -55),
	Rooftop = Vector2.new(24, -65),
} :: { [string]: Vector2 }

-- The rebirth gate: in the corner of the front yard, beside the right-hand door.
RefineryLayout.RebirthGate = Vector2.new(49, RefineryLayout.YardFrontZ + 6.6)

-- The Drone Bay: a deck of its own on the ground beside the plot, just around the corner
-- from the back gate. Its -Z looks away from the warehouse. PlotSpots keeps the ground
-- under it level and free of meteors and trees.
RefineryLayout.DroneDeck = { Length = 32, Depth = 12, Z = 36 } -- along the plot, out from it, its middle
RefineryLayout.DroneBay = CFrame.new(-64.6, -0.35, RefineryLayout.DroneDeck.Z) * CFrame.Angles(0, math.rad(90), 0)

-- One landing pad per drone, in a row in front of the Drone Bay's board.
RefineryLayout.DronePadSpacing = 7.2
RefineryLayout.DronePadTop = 0.6

-- Where a drone brings its ore, all from the zero point. It comes down behind the back
-- gate (each drone in its own lane), flies in through the back door and lets go of the
-- ore above the edge of the hopper, below the chute.
RefineryLayout.DroneDoor = Vector3.new(0, 13, 68)
RefineryLayout.DroneLane = 7
RefineryLayout.DroneDrop = Vector3.new(0, 15.9, RefineryLayout.HopperZ + 4.2)
RefineryLayout.DroneOreEnd = Vector3.new(0, RefineryLayout.HopperMouthY - 3, RefineryLayout.HopperZ + 1)
-- On the way back to its pad it goes around the corner of the warehouse, not through it.
RefineryLayout.DroneCorner = Vector3.new(-66.8, 13, 74)

-- Keepsakes from the traveling merchant stand on the other side of the front yard.
RefineryLayout.KeepsakeStand = Vector2.new(-49, RefineryLayout.YardFrontZ + 6.4)

-- The middle of a drone's landing pad, on the deck, from the zero point. The first is
-- the closest to the back gate.
function RefineryLayout.dronePad(index: number, count: number): CFrame
	local across = (index - (count + 1) / 2) * RefineryLayout.DronePadSpacing
	return RefineryLayout.DroneBay * CFrame.new(across, 0, -2.2)
end

-- Where that drone waits behind the back gate before it brings its ore in.
function RefineryLayout.droneDoor(index: number, count: number): Vector3
	return RefineryLayout.DroneDoor + Vector3.new(((count + 1) / 2 - index) * RefineryLayout.DroneLane, 0, 0)
end

-- The point everything above is measured from.
function RefineryLayout.base(floor: BasePart): CFrame
	return floor.CFrame * CFrame.new(0, floor.Size.Y / 2, -RefineryLayout.CenterZ)
end

return RefineryLayout
