--!strict
--[[
	DroneShape: where things are on the mining drone's painted model.

	Measured on meshes/drones/DroneBody.glb, in studs before Config.Drones.Size, from
	the middle of the drone. X is its right and it looks along -Z. DroneModel hangs the
	propellers and cargo by these, and DroneDecor the upgrades and skins.
]]

return {
	BodySize = Vector3.new(7.6, 3.3, 6.9),
	BodyMiddle = Vector3.zero,
	ViewDistance = 19, -- how far the camera stands in the menus
	Motors = {
		Vector3.new(-2.45, 0.75, -2.1),
		Vector3.new(-2.45, 0.75, 2.1),
		Vector3.new(2.45, 0.75, -2.1),
		Vector3.new(2.45, 0.75, 2.1),
	},
	RotorRadius = 1.17, -- of the round hole in each guard
	Top = 0.9, -- the drone's back
	Belly = -0.85,
	Feet = -1.75, -- the bottom of its skids, which stand on the landing pad
	Front = -1.9,
	Back = 1.8,
	Wide = 1.3, -- half as wide as its body
	Saucer = 1.95, -- a ring this big goes around the body, inside the propellers
	Side = Vector3.new(1.3, 0.1, 0), -- middle of its right side
	Eye = Vector3.new(0, 0.02, -1.95),
	Drill = Vector3.new(0, -1.62, -0.75), -- the tip, where the beam starts
	DrillRadius = 0.24,
	Mast = Vector3.new(0.62, 0.8, 1.15), -- where the scanner stands
	Tail = Vector3.new(0, 0.2, 1.8), -- where the batteries sit
	Cargo = Vector3.new(0, -1.5, 0.55),
}
