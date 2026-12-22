--!strict
--[[
	DroneShape: where things are on the mining drone's painted model.

	Measured on meshes/drones/DroneBody.glb, in studs before Config.Drones.Size, from
	the middle of the drone. X is its right and it looks along -Z. DroneModel hangs the
	propellers and cargo by these, and DroneDecor the upgrades and skins.
]]

return {
	BodySize = Vector3.new(7.589, 4.83, 6.856),
	BodyMiddle = Vector3.zero,
	ViewDistance = 15.5, -- how far the camera stands in the menus
	Motors = { -- the tops of its motors: the back ones sit higher
		Vector3.new(-2.37, 1.24, -2.02),
		Vector3.new(-2.6, 2.06, 2.26),
		Vector3.new(2.37, 1.24, -2.02),
		Vector3.new(2.6, 2.06, 2.26),
	},
	RotorRadius = 1.04, -- the propellers turn just above the guards
	Middle = -0.4, -- its round body sits a bit to the front
	Top = 2.3, -- the drone's back
	Belly = -0.6,
	Feet = -2.41, -- the bottom of its skids, which stand on the landing pad
	Front = -2.25,
	Back = 1.4,
	Wide = 1.73, -- half as wide as its body
	Saucer = 2, -- a ring this big goes around the body, above the front propellers
	SaucerMiddle = Vector3.new(0, 1.55, -0.1),
	Side = Vector3.new(1.73, 0.95, -0.4), -- middle of its right side
	Eye = Vector3.new(0, 1.2, -2.2),
	EyeRadius = 0.6,
	Drill = Vector3.new(0, -1.87, -3.43), -- the tip, where the beam starts
	DrillTilt = 52, -- degrees from pointing straight down to pointing ahead
	DrillRadius = 0.58, -- of its housing, which starts 1.1 behind the tip
	Mast = Vector3.new(0.85, 1.75, 0.65), -- where the scanner stands
	Tail = Vector3.new(0, 0.95, 1.35), -- where a skin's tail starts
	Battery = Vector3.new(0, 0.22, 1.15), -- where the batteries sit
	Cargo = Vector3.new(0, -0.95, 0.6),
}
