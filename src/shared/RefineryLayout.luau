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
RefineryLayout.CenterZ = -30
RefineryLayout.YardFrontZ = -120
RefineryLayout.YardBackZ = 60

-- The warehouse. Its length is split into bays, with a steel frame between
-- each. The kit pieces in meshes/refinery are made for these sizes.
RefineryLayout.Width = 100
RefineryLayout.BackZ = 54
RefineryLayout.FrontZ = -106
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
RefineryLayout.BeltEndZ = -90
RefineryLayout.BeltTop = 3
RefineryLayout.BeltWidth = 6

-- Machines along the belt.
RefineryLayout.HopperZ = 33
RefineryLayout.HopperMouthY = 12
RefineryLayout.PortalY = 18
RefineryLayout.CrusherZ = 15
RefineryLayout.WasherZ = -3
RefineryLayout.SorterZ = -16
RefineryLayout.SmelterZ = -29
RefineryLayout.EngineZ = -40
RefineryLayout.PolisherZ = -50
RefineryLayout.PressZ = -71
RefineryLayout.BeltMotorZ = -83
RefineryLayout.VaultZ = -94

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
-- Machines whose neighbors need that spot have their own.
RefineryLayout.BoardOffsets = {
	Sorter = 1.1,
	OverdriveEngine = -0.9,
	BeltMotor = -2.8,
} :: { [string]: number }
-- Smaller displays, so the machines behind them stay in view.
RefineryLayout.BoardScales = {
	Sorter = 0.72,
	OverdriveEngine = 0.72,
	BeltMotor = 0.72,
} :: { [string]: number }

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
RefineryLayout.RebirthGate = Vector2.new(49, -113.4)

-- The Drone Bay: on the hatched spot between the two front doors.
RefineryLayout.DroneBay = Vector2.new(0, -112.4)

-- One landing pad per drone, in a row in front of the Drone Bay's board. Four fit
-- between the front doors.
RefineryLayout.DronePadSpacing = 7.2
RefineryLayout.DronePadZ = RefineryLayout.DroneBay.Y - 2.2
RefineryLayout.DronePadTop = 0.6

-- Keepsakes from the traveling merchant stand on the other side of the front yard.
RefineryLayout.KeepsakeStand = Vector2.new(-49, -113.6)

-- The middle of a drone's landing pad, on the ground, from the zero point.
function RefineryLayout.dronePad(index: number, count: number): CFrame
	local across = (index - (count + 1) / 2) * RefineryLayout.DronePadSpacing
	return CFrame.new(across, 0, RefineryLayout.DronePadZ)
end

-- The point everything above is measured from.
function RefineryLayout.base(floor: BasePart): CFrame
	return floor.CFrame * CFrame.new(0, floor.Size.Y / 2, -RefineryLayout.CenterZ)
end

return RefineryLayout
