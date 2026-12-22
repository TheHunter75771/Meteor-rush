--!strict
--[[
	DroneModel: puts a mining drone together.

	The painted model comes from Meshy, one copy per skin (see scripts/paint-drones.py).
	The propellers and the cargo are separate, because they move, and are made by
	scripts/make-drone-kit.py. All are uploaded with upload-meshes.cmd, and the server
	puts them in ReplicatedStorage.DroneKit. Until then a drone of plain parts stands in.
	DroneDecor adds the upgrades and the ornaments of the skin.

	Everything is welded to one anchored part, so moving that part moves it all.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local Drones = require(ReplicatedStorage.Shared.Drones)
local Pieces = require(ReplicatedStorage.Shared.DronePieces)
local Shape = require(ReplicatedStorage.Shared.DroneShape)
local DroneDecor = require(script.Parent.DroneDecor)

local DroneModel = {}

-- What decides how a drone looks.
export type Look = {
	IsMine: boolean,
	Skin: string, -- "" for none
	Levels: Drones.Levels,
}

export type Rotor = {
	Part: BasePart,
	Weld: Weld,
	Home: CFrame, -- the top of the motor
	Offset: CFrame, -- from there to the middle of the piece
}

export type Drone = {
	Model: Model,
	Root: BasePart,
	Rotors: { Rotor },
	Cargo: { BasePart },
	Decor: Folder, -- upgrades and ornaments: taken out of the model when far away
	Tip: Vector3, -- where the drill's beam starts
	Glow: Color3, -- the color of its lights and beam
}

export type View = {
	Frame: ViewportFrame,
	Show: (look: Look) -> (),
	Step: (clock: number) -> (), -- turns the drone; call it every frame
}

type Colors = { Body: Color3, Trim: Color3, Frame: Color3 }

local MINE = Color3.fromRGB(80, 220, 255) -- your own drones
local OTHERS = Color3.fromRGB(255, 170, 70)
local BODY = Color3.fromRGB(232, 236, 242)
local DARK = Color3.fromRGB(52, 56, 66)
local ROCK = Color3.fromRGB(92, 72, 66)
local ORE = Color3.fromRGB(255, 150, 60)
local STAR_ORE = Color3.fromRGB(255, 226, 90) -- a star haul

DroneModel.ROTOR_SPEED = 26 -- radians per second

local TURN = CFrame.Angles(0, math.rad(Config.Refinery.MeshTurn), 0)

-- The same text for two looks that are the same.
function DroneModel.key(look: Look): string
	local text = `{look.IsMine} {look.Skin}`
	for _, id in Drones.UpgradeIds do
		text ..= ` {Drones.levelOf(look.Levels, id)}`
	end
	return text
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

local function attach(root: BasePart, p: BasePart, name: string, offset: CFrame, parent: Instance?): Weld
	local weld = Instance.new("Weld")
	weld.Part0 = root
	weld.Part1 = p
	weld.C0 = offset
	weld.Parent = p
	p.Name = name
	p.Anchored = false
	p.Parent = parent or root.Parent
	return weld
end

-- A see-through disc over each motor, so spinning rotors look fast.
local function addBlurs(root: BasePart, scale: number)
	local wide = Shape.RotorRadius * 2 * scale
	for _, motor in Shape.Motors do
		local disc = part(
			Vector3.new(0.05, wide, wide),
			Color3.fromRGB(214, 222, 232),
			Enum.Material.SmoothPlastic,
			Enum.PartType.Cylinder
		)
		disc.Transparency = 0.8
		-- A cylinder lies along X, so it is turned to lie flat.
		local at = CFrame.new((motor + Vector3.new(0, 0.02, 0)) * scale)
		attach(root, disc, "Blur", at * CFrame.Angles(0, 0, math.rad(90)))
	end
end

-- `body` is the painted model.
local function buildDetailed(kit: Instance, body: BasePart, drone: Drone, colors: Colors, scale: number)
	local root = drone.Root
	root.Size = Vector3.one
	root.Transparency = 1

	local function add(
		name: string,
		at: CFrame,
		tint: Color3,
		material: Enum.Material,
		wide: number?
	): (BasePart, Weld, CFrame)
		local p = (kit:FindFirstChild(name) :: BasePart):Clone()
		local size = scale * (wide or 1)
		local offset = CFrame.new(Pieces[name].Middle * size) * TURN
		p.Size = Pieces[name].Size * size
		p.Color = tint
		p.Material = material
		quiet(p)
		return p, attach(root, p, name, at * offset), offset
	end
	local shell = body:Clone()
	shell.Size = Shape.BodySize * scale
	quiet(shell)
	shell.CastShadow = true
	attach(root, shell, "Shell", CFrame.new(Shape.BodyMiddle * scale) * TURN)
	for _, motor in Shape.Motors do
		local home = CFrame.new(motor * scale)
		-- The piece was made for a guard with a radius of 1.17.
		local p, weld, offset =
			add("DroneRotor", home, colors.Frame, Enum.Material.SmoothPlastic, Shape.RotorRadius / 1.17)
		table.insert(drone.Rotors, { Part = p, Weld = weld, Home = home, Offset = offset })
	end
	local cargoAt = CFrame.new(Shape.Cargo * scale)
	local rock = add("DroneOre", cargoAt, ROCK, Enum.Material.Slate)
	local crystals = add("DroneOreGlow", cargoAt, ORE, Enum.Material.Neon)
	drone.Cargo = { rock, crystals }
end

local function buildPlain(drone: Drone, colors: Colors, scale: number)
	local body, trim, dark = colors.Body, colors.Trim, colors.Frame
	local root = drone.Root
	root.Size = Vector3.one
	root.Transparency = 1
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
	local middle = (Shape.Top + Shape.Belly) / 2
	local shell = add(
		"Shell",
		Vector3.one * Shape.Wide * 2,
		body,
		smooth,
		CFrame.new(0, middle, Shape.Middle),
		Enum.PartType.Ball
	)
	shell.CastShadow = true
	add(
		"Band",
		Vector3.new(0.4, 3.56, 3.56),
		trim,
		smooth,
		CFrame.new(0, middle - 0.3, Shape.Middle) * down,
		Enum.PartType.Cylinder
	)
	add("Eye", Vector3.one * Shape.EyeRadius * 2, drone.Glow, neon, CFrame.new(Shape.Eye), Enum.PartType.Ball)
	local drill = CFrame.new(Shape.Drill) * CFrame.Angles(math.rad(Shape.DrillTilt), 0, 0)
	add(
		"Drill",
		Vector3.new(1, 0.5, 0.5),
		drone.Glow,
		neon,
		drill * CFrame.new(0, 0.5, 0) * down,
		Enum.PartType.Cylinder
	)
	add("Barrel", Vector3.new(1.4, 1.1, 1.1), trim, metal, drill * CFrame.new(0, 1.6, 0) * down, Enum.PartType.Cylinder)
	for _, side in { -1, 1 } do
		add(
			"Leg",
			Vector3.new(0.3, 2, 0.3),
			dark,
			metal,
			CFrame.new(side * 1.45, -1.3, -1.2) * CFrame.Angles(0, 0, side * 0.45)
		)
		add("Foot", Vector3.new(0.5, 0.2, 1.9), trim, smooth, CFrame.new(side * 1.9, Shape.Feet + 0.1, -1.2))
	end
	for _, motor in Shape.Motors do
		local hub = motor - Vector3.new(0, 0.5, 0)
		local from = Vector3.new(0, hub.Y, Shape.Middle)
		local arm = CFrame.lookAt((from + hub) / 2, hub)
		add("Arm", Vector3.new(0.35, 0.3, (hub - from).Magnitude), dark, metal, arm)
		local under = CFrame.new(hub) * down
		add("Motor", Vector3.new(0.9, 0.7, 0.7), dark, metal, under, Enum.PartType.Cylinder)
		local home = CFrame.new(motor * scale)
		local blade: BasePart = part(Vector3.new(Shape.RotorRadius * 1.9, 0.08, 0.26) * scale, dark, smooth)
		local weld = attach(root, blade, "Rotor", home)
		table.insert(drone.Rotors, { Part = blade, Weld = weld, Home = home, Offset = CFrame.identity })
	end
	local cargoAt = CFrame.new(Shape.Cargo) * CFrame.Angles(0.4, 0.7, 0.2)
	drone.Cargo = { add("Cargo", Vector3.new(1.4, 1.2, 1.5), ORE, Enum.Material.Slate, cargoAt) }
end

function DroneModel.build(look: Look): Drone
	local scale = Config.Drones.Size
	local skin = Cosmetics.droneSkin(look.Skin)
	local model = Instance.new("Model")
	model.Name = "MiningDrone"
	local root = part(Vector3.one, BODY, Enum.Material.SmoothPlastic)
	root.Name = "Body"
	root.Anchored = true
	root.Parent = model
	model.PrimaryPart = root
	local decor = Instance.new("Folder")
	decor.Name = "Decor"
	decor.Parent = model

	local mark = if look.IsMine then MINE else OTHERS
	local drone: Drone = {
		Model = model,
		Root = root,
		Rotors = {},
		Cargo = {},
		Decor = decor,
		Tip = Shape.Drill * scale,
		Glow = if skin then skin.Glow else mark,
	}
	local kit = ReplicatedStorage:FindFirstChild("DroneKit")
	local colors: Colors = skin or { Body = BODY, Trim = mark, Frame = DARK }
	local body = if kit then kit:FindFirstChild(look.Skin) or kit:FindFirstChild("DroneBody") else nil
	if kit and body and body:IsA("BasePart") then
		buildDetailed(kit, body, drone, colors, scale)
	else
		buildPlain(drone, colors, scale)
	end
	addBlurs(root, scale)

	local function add(
		size: Vector3,
		at: CFrame,
		color: Color3,
		material: Enum.Material,
		shape: Enum.PartType?
	): BasePart
		-- Ball parts are always round. A mesh inside a block can be a long or flat one.
		local egg = shape == Enum.PartType.Ball and (size.X ~= size.Y or size.Y ~= size.Z)
		local p = part(size * scale, color, material, if egg then Enum.PartType.Block else shape)
		if egg then
			local round = Instance.new("SpecialMesh")
			round.MeshType = Enum.MeshType.Sphere
			round.Parent = p
		end
		attach(root, p, "Decor", CFrame.new(at.Position * scale) * at.Rotation, decor)
		return p
	end
	DroneDecor.skin(add, look.Skin)
	DroneDecor.upgrades(add, look.Levels)
	return drone
end

-- Shows or hides what hangs under the drone. A star haul shines gold.
function DroneModel.setCargo(drone: Drone, carrying: boolean, star: boolean)
	for i, cargo in drone.Cargo do
		cargo.Transparency = if carrying then 0 else 1
		if i == #drone.Cargo then
			cargo.Color = if star then STAR_ORE else ORE
		end
	end
end

function DroneModel.spin(rotor: Rotor, index: number, clock: number): CFrame
	local way = if index % 2 == 0 then 1 else -1
	return rotor.Home * CFrame.Angles(0, clock * DroneModel.ROTOR_SPEED * way, 0) * rotor.Offset
end

-- A drone that turns slowly in a window. It fills `parent`; change Frame to move it.
function DroneModel.viewport(parent: Instance): View
	local frame = Instance.new("ViewportFrame")
	frame.Name = "DroneView"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundTransparency = 1
	frame.Ambient = Color3.fromRGB(190, 190, 205)
	frame.LightColor = Color3.new(1, 1, 1)
	frame.LightDirection = Vector3.new(-1, -1.4, -1)
	frame.Parent = parent
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	camera.Parent = frame
	frame.CurrentCamera = camera

	local shown: Drone? = nil
	return {
		Frame = frame,
		Show = function(look: Look)
			if shown then
				shown.Model:Destroy()
			end
			local drone = DroneModel.build(look)
			DroneModel.setCargo(drone, false, false)
			-- Welds don't move parts in here, so set each part where its weld says.
			drone.Root.CFrame = CFrame.identity
			for _, item in drone.Model:GetDescendants() do
				local held = if item:IsA("Weld") then item.Part1 else nil
				if held and item:IsA("Weld") then
					held.Anchored = true
					held.CFrame = item.C0
				end
			end
			drone.Model.Parent = frame
			shown = drone
		end,
		Step = function(clock: number)
			if shown == nil then
				return
			end
			for i, rotor in shown.Rotors do
				rotor.Part.CFrame = DroneModel.spin(rotor, i, clock)
			end
			local away = Config.Drones.Size * Shape.ViewDistance
			camera.CFrame = CFrame.Angles(0, math.pi + clock * 0.7, 0)
				* CFrame.Angles(math.rad(-20), 0, 0)
				* CFrame.new(0, 0, away)
		end,
	}
end

return DroneModel
