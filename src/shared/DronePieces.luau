--!strict
-- Written by scripts/make-drone-kit.py. Don't edit by hand.
-- The size of each piece in meshes/drones, and where its middle is
-- measured from the point it is placed by.

export type KitPiece = { Size: Vector3, Middle: Vector3 }

return {
	DroneOre = { Size = Vector3.new(1.671, 1.44, 1.575), Middle = Vector3.new(0.052, 0, -0.025) },
	DroneOreGlow = { Size = Vector3.new(2.162, 0.998, 2.23), Middle = Vector3.new(0.004, -0.314, -0.003) },
	DroneRotor = { Size = Vector3.new(1.797, 0.199, 2.066), Middle = Vector3.new(0.272, 0.021, 0) },
} :: { [string]: KitPiece }
