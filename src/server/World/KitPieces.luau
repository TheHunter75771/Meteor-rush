--!strict
-- Written by scripts/make-refinery-kit.py. Don't edit by hand.
-- The size of each piece in meshes/refinery, and where its middle is
-- measured from the point it is placed by.

export type KitPiece = { Size: Vector3, Middle: Vector3 }

return {
	BeltDrive = { Size = Vector3.new(9.7, 3.225, 4.2), Middle = Vector3.new(0.85, -0.687, 1.35) },
	BeltFrame = { Size = Vector3.new(8.14, 3.75, 11), Middle = Vector3.new(0, 1.875, 0) },
	BeltRollers = { Size = Vector3.new(6.8, 1.46, 9.902), Middle = Vector3.new(0, 1.55, 0) },
	Bollard = { Size = Vector3.new(1.9, 4.02, 1.9), Middle = Vector3.new(0, 2.01, 0) },
	CageLadder = { Size = Vector3.new(2.76, 38, 3.65), Middle = Vector3.new(0, 19, -0.825) },
	Chimney = { Size = Vector3.new(7.4, 50.6, 7.4), Middle = Vector3.new(0, 25.3, 0) },
	Column = { Size = Vector3.new(3.2, 33.15, 3), Middle = Vector3.new(0, 16.575, 0) },
	Crack = { Size = Vector3.new(11.44, 0.05, 4.516), Middle = Vector3.new(0.711, 0.01, -0.359) },
	CrossBrace = { Size = Vector3.new(0.66, 14.4, 19.8), Middle = Vector3.new(0, 0, 0) },
	DoorCurtain = { Size = Vector3.new(21.8, 3.03, 0.92), Middle = Vector3.new(0, -1.515, -0.21) },
	DoorFrame = { Size = Vector3.new(24.743, 22.88, 3.94), Middle = Vector3.new(0.672, 11.44, 1.23) },
	Downpipe = { Size = Vector3.new(2.45, 34.051, 1.5), Middle = Vector3.new(0.425, 17.074, 0) },
	DrainGrate = { Size = Vector3.new(10, 0.1, 1.36), Middle = Vector3.new(0, 0.03, 0) },
	ExhaustFan = { Size = Vector3.new(5, 5, 1.877), Middle = Vector3.new(0, 0, -0.059) },
	FanBlades = { Size = Vector3.new(3.743, 3.936, 0.5), Middle = Vector3.new(0.11, 0, 0) },
	FencePanel = { Size = Vector3.new(10.38, 7.25, 0.4), Middle = Vector3.new(0, 3.625, 0) },
	GableSheet = { Size = Vector3.new(100.047, 8.296, 0.95), Middle = Vector3.new(0, 4.1, 0.025) },
	GateLeaf = { Size = Vector3.new(15.17, 6.95, 0.55), Middle = Vector3.new(0.065, 3.455, -0.075) },
	Girt = { Size = Vector3.new(0.8, 1.3, 19.6), Middle = Vector3.new(0, 0, 0) },
	Gutter = { Size = Vector3.new(1.5, 1.538, 20), Middle = Vector3.new(0, -0.089, 0) },
	HighBay = { Size = Vector3.new(4.3, 3.95, 4.3), Middle = Vector3.new(0, -1.975, 0) },
	ManDoor = { Size = Vector3.new(5.2, 8.66, 2.591), Middle = Vector3.new(0, 4.33, -0.554) },
	PowerBox = { Size = Vector3.new(5.4, 11, 2.3), Middle = Vector3.new(0, 5.5, -0.15) },
	Purlin = { Size = Vector3.new(0.9, 1, 20), Middle = Vector3.new(0, 0, 0) },
	RidgeVent = { Size = Vector3.new(6.819, 3.061, 20), Middle = Vector3.new(0, 1.277, 0) },
	RoofPanel = { Size = Vector3.new(25.4, 0.56, 20.3), Middle = Vector3.new(0, 0.21, 0) },
	RoofSkylight = { Size = Vector3.new(25.4, 0.98, 20.12), Middle = Vector3.new(0, 0.39, 0) },
	Stain = { Size = Vector3.new(6.694, 0.05, 6.373), Middle = Vector3.new(0.434, 0.01, 0.349) },
	TireMarks = { Size = Vector3.new(7.111, 0.05, 18.083), Middle = Vector3.new(0, 0.01, -0.033) },
	Truss = { Size = Vector3.new(100.3, 10.3, 1.7), Middle = Vector3.new(0, 2.45, 0) },
	VentBase = { Size = Vector3.new(3.6, 2.1, 3.6), Middle = Vector3.new(0, 1.05, 0) },
	VentTurbine = { Size = Vector3.new(3, 2.25, 2.954), Middle = Vector3.new(0, 0.075, 0) },
	WallLamp = { Size = Vector3.new(4.45, 2.247, 2.9), Middle = Vector3.new(2.225, 0.674, 0) },
	WallSheet = { Size = Vector3.new(10, 14, 0.72), Middle = Vector3.new(0, 0, -0.01) },
	WindowBay = { Size = Vector3.new(20, 6.02, 1.7), Middle = Vector3.new(0, -0.01, 0) },
} :: { [string]: KitPiece }
