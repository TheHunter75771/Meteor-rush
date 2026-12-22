--!strict
-- Written by scripts/make-globes.py. Don't edit by hand.
-- The size of each painted piece of a ball with a radius of 1 stud, and where its
-- middle is measured from the middle of the ball.

export type GlobePiece = { Size: Vector3, Middle: Vector3 }

return {
	EarthTile1 = { Size = Vector3.new(0.91355, 0.67456, 1.0937), Middle = Vector3.new(-0.45677, 0.66267, 0.05315) },
	EarthTile2 = { Size = Vector3.new(0.91355, 0.67456, 1.0937), Middle = Vector3.new(0.45677, 0.66267, 0.05315) },
	EarthTile3 = { Size = Vector3.new(0.91355, 1.03718, 0.75594), Middle = Vector3.new(-0.45677, 0.28141, 0.62201) },
	EarthTile4 = { Size = Vector3.new(0.91355, 1.03718, 0.75594), Middle = Vector3.new(0.45677, 0.28141, 0.62201) },
	VesperTile1 = { Size = Vector3.new(0.99978, 0.99978, 1.16266), Middle = Vector3.new(-0.49989, 0.49989, 0.41867) },
	VesperTile2 = { Size = Vector3.new(0.99978, 0.99978, 1.16016), Middle = Vector3.new(0.49989, 0.49989, 0.41992) },
	VesperTile3 = { Size = Vector3.new(0.99978, 0.99978, 1.16266), Middle = Vector3.new(-0.49989, -0.49989, 0.41867) },
	VesperTile4 = { Size = Vector3.new(0.99978, 0.99978, 1.16266), Middle = Vector3.new(0.49989, -0.49989, 0.41867) },
} :: { [string]: GlobePiece }
