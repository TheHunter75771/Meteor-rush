--!strict
-- Written by scripts/make-drone-kit.py. Don't edit by hand.
-- The size of each piece in meshes/drones, and where its middle is
-- measured from the point it is placed by.

export type KitPiece = { Size: Vector3, Middle: Vector3 }

return {
	DroneFrame = { Size = Vector3.new(5.9, 3.264, 5.12), Middle = Vector3.new(0, -0.118, 0) },
	DroneGlow = { Size = Vector3.new(5.7, 3.25, 4.988), Middle = Vector3.new(0, 0.005, 0) },
	DroneOre = { Size = Vector3.new(1.671, 1.44, 1.575), Middle = Vector3.new(0.052, 0, -0.025) },
	DroneOreGlow = { Size = Vector3.new(2.162, 0.998, 2.23), Middle = Vector3.new(0.004, -0.314, -0.003) },
	DroneRotor = { Size = Vector3.new(1.797, 0.199, 2.066), Middle = Vector3.new(0.272, 0.021, 0) },
	DroneShell = { Size = Vector3.new(5.74, 1.65, 5.04), Middle = Vector3.new(0, 0.325, 0) },
	DroneTrim = { Size = Vector3.new(7.62, 1.025, 6.92), Middle = Vector3.new(0, 0.432, 0) },
} :: { [string]: KitPiece }
