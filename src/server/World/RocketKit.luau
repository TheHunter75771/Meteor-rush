--!strict
--[[
	RocketKit: places the pieces made by scripts/make-rocket-kit.py.

	Each piece is one mesh without a texture. It gets a Roblox material and a
	color here. Meshes are only for looks: players walk against plain hidden
	parts instead. Until a piece is uploaded (upload-meshes.cmd), a plain box or
	cylinder stands in for the important ones and the small ones are left out.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local MeshAssets = require(script.Parent.Parent.Services.MeshAssets)
local GlobePieces = require(script.Parent.GlobePieces)
local RocketPieces = require(script.Parent.RocketPieces)

local RocketKit = {}

local TURN = CFrame.Angles(0, math.rad(Config.Refinery.MeshTurn), 0)
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- stands a cylinder up
local SHADOW_SIZE = 5 -- studs: smaller pieces cast no shadow, which keeps phones fast

-- Stand-ins: as big as the piece times this. Round ones are upright cylinders.
type Box = { Times: Vector3, Round: boolean? }
local FULL: Box = { Times = Vector3.one }
local ROUND: Box = { Times = Vector3.one, Round = true }
local STAND_INS: { [string]: Box } = {
	HullShell = ROUND,
	EngineSkirt = { Times = Vector3.new(0.9, 1, 0.9), Round = true },
	EngineBells = { Times = Vector3.new(0.9, 1, 0.9), Round = true },
	CapsuleShell = { Times = Vector3.new(0.85, 1, 0.85), Round = true },
	CapsuleTip = { Times = Vector3.new(0.25, 1, 0.25), Round = true },
	TowerSection = { Times = Vector3.new(0.5, 1, 0.5) },
	TowerFloor = FULL,
	TowerRail = { Times = Vector3.new(1, 1, 0.3) },
	TowerFooting = FULL,
	ArmBridge = { Times = Vector3.new(1, 0.04, 1) },
	PadSlab = { Times = Vector3.new(0.96, 1, 0.8) },
	PadMount = { Times = Vector3.new(0.7, 0.3, 0.7), Round = true },
	TankShell = ROUND,
	FloodMast = { Times = Vector3.new(0.2, 1, 0.3) },
	FloodLens = FULL,
	CableRun = FULL,
	PowerBank = FULL,
	HutWalls = FULL,
	HutRoof = { Times = Vector3.new(1, 0.4, 1) },
	DraftTable = { Times = Vector3.new(0.8, 0.8, 0.8) },
	StarGlobe = { Times = Vector3.new(0.4, 1, 0.4) },
	EngineCradle = { Times = Vector3.new(0.9, 0.2, 0.9) },
	HullSaddle = { Times = Vector3.new(1, 0.4, 1) },
	CapsuleStand = { Times = Vector3.one, Round = true },
	RuinConcrete = { Times = Vector3.new(0.9, 0.3, 0.9), Round = true },
	Bollard = ROUND,
	CabinDash = { Times = Vector3.new(1, 0.9, 0.45) },
	CabinSeat = { Times = Vector3.new(0.85, 1, 0.3) },
}

-- `cframe` is the point the piece is measured from (see the comment next to each
-- piece in the script that makes them). Returns nil if the piece isn't uploaded
-- and has no stand-in.
function RocketKit.place(
	parent: Instance,
	piece: string,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material
): BasePart?
	local info = RocketPieces[piece]
	assert(info, `Unknown rocket piece {piece}`)
	local part: BasePart
	local template = MeshAssets.kitPiece(piece, "Rocket")
	if template then
		local mesh = template:Clone()
		MeshAssets.clearTexture(mesh)
		mesh.Size = info.Size
		mesh.CFrame = cframe * CFrame.new(info.Middle) * TURN
		part = mesh
	else
		local box = STAND_INS[piece]
		if box == nil then
			return nil
		end
		local block = Instance.new("Part")
		local size = info.Size * box.Times
		if box.Round then
			block.Shape = Enum.PartType.Cylinder
			block.Size = Vector3.new(size.Y, size.X, size.Z)
			block.CFrame = cframe * CFrame.new(info.Middle) * UPRIGHT
		else
			block.Size = size
			block.CFrame = cframe * CFrame.new(info.Middle)
		end
		part = block
	end
	part.Name = piece
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = info.Size.Magnitude > SHADOW_SIZE
	part.Color = color
	part.Material = material
	part.Parent = parent
	return part
end

-- The four painted pieces of a world (scripts/make-globes.py) as a ball with this
-- radius around the origin. False, and nothing is placed, until all four are uploaded.
function RocketKit.globe(parent: Instance, name: string, radius: number): boolean
	local made: { MeshPart } = {}
	for tile = 1, 4 do
		local template = MeshAssets.kitPiece(name .. tile, "Rocket")
		if template == nil then
			return false
		end
		local info = GlobePieces[name .. tile]
		local mesh = template:Clone()
		mesh.Name = name .. tile
		mesh.Size = info.Size * radius
		mesh.CFrame = CFrame.new(info.Middle * radius) * TURN
		mesh.Anchored = true
		mesh.CanCollide = false
		mesh.CanTouch = false
		mesh.CanQuery = false
		mesh.CastShadow = false
		mesh.Material = Enum.Material.SmoothPlastic
		table.insert(made, mesh)
	end
	for _, mesh in made do
		mesh.Parent = parent
	end
	return true
end

return RocketKit
