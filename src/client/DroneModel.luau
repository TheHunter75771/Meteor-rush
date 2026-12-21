--!strict
--[[
	DroneModel: puts a mining drone together.

	The detailed pieces are made by scripts/make-drone-kit.py and uploaded with
	upload-meshes.cmd. The server puts them in ReplicatedStorage.DroneKit. Until
	they are uploaded, a simple drone of plain parts stands in.

	Everything is welded to one anchored part, so moving that part moves it all.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Pieces = require(ReplicatedStorage.Shared.DronePieces)

local DroneModel = {}

export type Rotor = {
	Weld: Weld,
	Home: CFrame, -- the top of the motor
	Offset: CFrame, -- from there to the middle of the piece
}

export type Drone = {
	Model: Model,
	Root: BasePart,
	Rotors: { Rotor },
	Blurs: { BasePart }, -- see-through discs shown while the rotors spin
	Cargo: { BasePart },
	Tip: Vector3, -- where the drill's beam starts
}

local MINE = Color3.fromRGB(80, 220, 255) -- your own drones
local OTHERS = Color3.fromRGB(255, 170, 70)
local BODY = Color3.fromRGB(232, 236, 242)
local DARK = Color3.fromRGB(52, 56, 66)
local ROCK = Color3.fromRGB(92, 72, 66)
local ORE = Color3.fromRGB(255, 150, 60)

-- Where the motors are, the same as in the script that makes the pieces.
local MOTOR = Vector3.new(2.45, 0.75, 2.1)
local CARGO_AT = CFrame.new(0, -1.5, 0.55)
local TIP = Vector3.new(0, -1.62, -0.75)

local TURN = CFrame.Angles(0, math.rad(Config.Refinery.MeshTurn), 0)

function DroneModel.accent(isMine: boolean): Color3
	return if isMine then MINE else OTHERS
end

local function quiet(p: BasePart)
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = false
end

local function part(size: Vector3, color: Color3, material: Enum.Material, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Size = size
	p.Color = color
	p.Material = material
	p.Shape = shape or Enum.PartType.Block
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	quiet(p)
	return p
end

local function attach(root: BasePart, p: BasePart, name: string, offset: CFrame): Weld
	local weld = Instance.new("Weld")
	weld.Part0 = root
	weld.Part1 = p
	weld.C0 = offset
	weld.Parent = p
	p.Name = name
	p.Anchored = false
	p.Parent = root.Parent
	return weld
end

-- A see-through disc over each motor, so spinning rotors look fast.
local function addBlurs(root: BasePart, scale: number, radius: number, blurs: { BasePart })
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			local disc = part(
				Vector3.new(0.05, radius * 2, radius * 2) * scale,
				Color3.fromRGB(214, 222, 232),
				Enum.Material.SmoothPlastic,
				Enum.PartType.Cylinder
			)
			disc.Transparency = 0.8
			local at = Vector3.new(MOTOR.X * x, MOTOR.Y + 0.02, MOTOR.Z * z) * scale
			-- A cylinder lies along X, so it is turned to lie flat.
			attach(root, disc, "Blur", CFrame.new(at) * CFrame.Angles(0, 0, math.rad(90)))
			table.insert(blurs, disc)
		end
	end
end

local function motorFrames(scale: number): { CFrame }
	local list: { CFrame } = {}
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			table.insert(list, CFrame.new(Vector3.new(MOTOR.X * x, MOTOR.Y, MOTOR.Z * z) * scale))
		end
	end
	return list
end

local function buildDetailed(kit: Instance, drone: Drone, accent: Color3, scale: number)
	local root = drone.Root
	root.Size = Vector3.one
	root.Transparency = 1

	local function add(name: string, at: CFrame, color: Color3, material: Enum.Material): (BasePart, Weld, CFrame)
		local p = (kit:FindFirstChild(name) :: BasePart):Clone()
		local offset = CFrame.new(Pieces[name].Middle * scale) * TURN
		p.Size = Pieces[name].Size * scale
		p.Color = color
		p.Material = material
		quiet(p)
		return p, attach(root, p, name, at * offset), offset
	end

	local shell = add("DroneShell", CFrame.identity, BODY, Enum.Material.SmoothPlastic)
	shell.CastShadow = true
	add("DroneTrim", CFrame.identity, accent, Enum.Material.SmoothPlastic)
	add("DroneFrame", CFrame.identity, DARK, Enum.Material.Metal)
	add("DroneGlow", CFrame.identity, accent, Enum.Material.Neon)
	for _, home in motorFrames(scale) do
		local _, weld, offset = add("DroneRotor", home, DARK, Enum.Material.SmoothPlastic)
		table.insert(drone.Rotors, { Weld = weld, Home = home, Offset = offset })
	end
	local cargoAt = CFrame.new(CARGO_AT.Position * scale)
	local rock = add("DroneOre", cargoAt, ROCK, Enum.Material.Slate)
	local crystals = add("DroneOreGlow", cargoAt, ORE, Enum.Material.Neon)
	drone.Cargo = { rock, crystals }
end

local function buildPlain(drone: Drone, accent: Color3, scale: number)
	local root = drone.Root
	root.Size = Vector3.new(2.6, 1.3, 3.4) * scale
	root.Color = BODY
	root.CastShadow = true
	local function add(
		name: string,
		size: Vector3,
		color: Color3,
		material: Enum.Material,
		at: CFrame,
		shape: Enum.PartType?
	)
		local p = part(size * scale, color, material, shape)
		attach(root, p, name, CFrame.new(at.Position * scale) * at.Rotation)
		return p
	end
	local smooth, metal, neon = Enum.Material.SmoothPlastic, Enum.Material.Metal, Enum.Material.Neon
	local down = CFrame.Angles(0, 0, math.rad(90))
	add("Belly", Vector3.new(1.9, 0.6, 2.4), DARK, metal, CFrame.new(0, -0.85, 0))
	add("Top", Vector3.new(1.5, 0.4, 1.8), accent, smooth, CFrame.new(0, 0.8, 0.2))
	add("Eye", Vector3.one, accent, neon, CFrame.new(0, 0, -1.6), Enum.PartType.Ball)
	add("Drill", Vector3.new(0.9, 0.5, 0.5), accent, neon, CFrame.new(0, -1.3, -0.75) * down, Enum.PartType.Cylinder)
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			local corner = Vector3.new(MOTOR.X * x, 0, MOTOR.Z * z)
			local arm = CFrame.lookAt(corner / 2 + Vector3.new(0, 0.2, 0), corner + Vector3.new(0, 0.2, 0))
			add("Arm", Vector3.new(0.35, 0.3, corner.Magnitude), DARK, metal, arm)
			add(
				"Motor",
				Vector3.new(0.9, 0.7, 0.7),
				DARK,
				metal,
				CFrame.new(corner + Vector3.new(0, 0.25, 0)) * down,
				Enum.PartType.Cylinder
			)
		end
	end
	for _, home in motorFrames(scale) do
		local blade = part(Vector3.new(2.2, 0.08, 0.26) * scale, DARK, smooth)
		table.insert(drone.Rotors, { Weld = attach(root, blade, "Rotor", home), Home = home, Offset = CFrame.identity })
	end
	drone.Cargo = {
		add("Cargo", Vector3.new(1.4, 1.2, 1.5), ORE, Enum.Material.Slate, CARGO_AT * CFrame.Angles(0.4, 0.7, 0.2)),
	}
end

function DroneModel.build(isMine: boolean): Drone
	local scale = Config.Drones.Size
	local model = Instance.new("Model")
	model.Name = "MiningDrone"
	local root = part(Vector3.one, BODY, Enum.Material.SmoothPlastic)
	root.Name = "Body"
	root.Anchored = true
	root.Parent = model
	model.PrimaryPart = root

	local drone: Drone = { Model = model, Root = root, Rotors = {}, Blurs = {}, Cargo = {}, Tip = TIP * scale }
	local kit = ReplicatedStorage:FindFirstChild("DroneKit")
	if kit then
		buildDetailed(kit, drone, DroneModel.accent(isMine), scale)
	else
		buildPlain(drone, DroneModel.accent(isMine), scale)
	end
	addBlurs(root, scale, 1.17, drone.Blurs)
	return drone
end

return DroneModel
