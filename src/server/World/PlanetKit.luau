--!strict
--[[
	PlanetKit: places the pieces made by scripts/make-planet-kit.py.

	Each piece is one mesh without a texture. It gets a Roblox material and a
	color here. Meshes are only for looks: players walk against plain hidden
	parts (PlanetKit.solid). Until a piece is uploaded (upload-meshes.cmd), a
	plain shape stands in for the important ones and the rest are left out.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local MeshAssets = require(script.Parent.Parent.Services.MeshAssets)
local PlanetPieces = require(script.Parent.PlanetPieces)
local WorldParts = require(script.Parent.WorldParts)

local PlanetKit = {}

local TURN = CFrame.Angles(0, math.rad(Config.Refinery.MeshTurn), 0)
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- stands a cylinder up
local SHADOW_SIZE = 5 -- studs: smaller pieces cast no shadow, which keeps phones fast

-- Stand-ins: as big as the piece times this.
type StandIn = { Times: Vector3, Shape: ("Box" | "Round" | "Ball")? }
local STAND_INS: { [string]: StandIn } = {
	Crystals1 = { Times = Vector3.new(0.25, 1, 0.25) },
	Crystals2 = { Times = Vector3.new(0.25, 1, 0.25) },
	Crystals3 = { Times = Vector3.new(0.25, 1, 0.25) },
	Spire1 = { Times = Vector3.new(0.45, 1, 0.45), Shape = "Round" },
	Spire2 = { Times = Vector3.new(0.45, 1, 0.45), Shape = "Round" },
	Spire3 = { Times = Vector3.new(0.45, 1, 0.45), Shape = "Round" },
	Boulder1 = { Times = Vector3.one * 0.9 },
	Boulder2 = { Times = Vector3.one * 0.9 },
	Boulder3 = { Times = Vector3.one * 0.8 },
	FloatRock1 = { Times = Vector3.new(0.8, 0.5, 0.8) },
	FloatRock2 = { Times = Vector3.new(0.8, 0.5, 0.8) },
	Bulbs1Stalk = { Times = Vector3.new(0.08, 1, 0.08), Shape = "Round" },
	Bulbs2Stalk = { Times = Vector3.new(0.08, 1, 0.08), Shape = "Round" },
	Vent = { Times = Vector3.new(0.6, 1, 0.6), Shape = "Round" },
	LanderHull = { Times = Vector3.one, Shape = "Round" },
	LanderLegs = { Times = Vector3.new(0.7, 0.2, 0.5) },
	CargoRing = { Times = Vector3.new(1, 0.4, 1), Shape = "Round" },
	CargoMast = { Times = Vector3.new(0.25, 1, 0.2) },
	CrateBox = { Times = Vector3.one },
	PadDeck = { Times = Vector3.new(1, 1, 1), Shape = "Round" },
	PadEdge = { Times = Vector3.new(0.85, 0.6, 0.85), Shape = "Round" },
	HeartCore = { Times = Vector3.new(0.4, 1, 0.35) },
	HeartBase = { Times = Vector3.new(0.6, 0.6, 0.6), Shape = "Round" },
	Lantern1Trunk = { Times = Vector3.new(0.3, 1, 0.3), Shape = "Round" },
	Lantern2Trunk = { Times = Vector3.new(0.3, 1, 0.3), Shape = "Round" },
	Lantern3Trunk = { Times = Vector3.new(0.3, 1, 0.3), Shape = "Round" },
	Lantern1Cap = { Times = Vector3.new(0.9, 0.6, 0.9), Shape = "Round" },
	Lantern2Cap = { Times = Vector3.new(0.9, 0.6, 0.9), Shape = "Round" },
	Lantern3Cap = { Times = Vector3.new(0.9, 0.6, 0.9), Shape = "Round" },
	Monolith1 = { Times = Vector3.new(0.5, 1, 0.22) },
	Monolith2 = { Times = Vector3.new(0.5, 1, 0.25) },
	Column1 = { Times = Vector3.new(0.65, 1, 0.65), Shape = "Round" },
	Column2 = { Times = Vector3.new(0.65, 1, 0.65), Shape = "Round" },
	Skull = { Times = Vector3.new(0.45, 0.7, 0.7) },
	Pool1 = { Times = Vector3.new(0.6, 0.6, 0.6), Shape = "Round" },
	Pool2 = { Times = Vector3.new(0.6, 0.6, 0.6), Shape = "Round" },
	DomeShell = { Times = Vector3.new(0.95, 0.9, 0.95), Shape = "Round" },
	SolarCells = { Times = Vector3.new(1, 0.1, 1) },
	RoverBody = { Times = Vector3.new(0.7, 0.5, 1) },
	CommsMast = { Times = Vector3.new(0.1, 1, 0.1) },
	FuelTank = { Times = Vector3.new(0.9, 0.9, 0.9), Shape = "Round" },
	TrailPost = { Times = Vector3.new(0.25, 0.9, 0.25), Shape = "Round" },
	TrailLamp = { Times = Vector3.one, Shape = "Round" },
	BridgeDeck = { Times = Vector3.new(1, 0.4, 1) },
	DrifterBell = { Times = Vector3.one * 0.8, Shape = "Round" },
	Moon = { Times = Vector3.one, Shape = "Ball" },
	TempleCurb = { Times = Vector3.new(1, 0.5, 1) },
	TempleSteps = { Times = Vector3.new(1, 0.6, 1) },
	TempleTrough = { Times = Vector3.new(1, 0.6, 1) },
	TempleBasin = { Times = Vector3.new(0.95, 0.9, 0.95), Shape = "Round" },
	TempleRoller = { Times = Vector3.one },
	TempleRing1 = { Times = Vector3.new(0.1, 1, 0.5) },
	TempleStar = { Times = Vector3.new(0.5, 0.7, 0.8) },
	TempleBell = { Times = Vector3.new(0.7, 0.85, 0.7), Shape = "Round" },
	TempleBellFrame = { Times = Vector3.new(0.15, 1, 0.9) },
	TempleVault = { Times = Vector3.one, Shape = "Round" },
	TempleDome = { Times = Vector3.new(0.7, 1, 0.7), Shape = "Round" },
	TempleProng = { Times = Vector3.new(0.4, 1, 0.4), Shape = "Round" },
	TempleArch = { Times = Vector3.new(1, 0.3, 1) },
	TemplePlanter = { Times = Vector3.new(0.8, 1, 0.8), Shape = "Round" },
	GiantBall = { Times = Vector3.one, Shape = "Ball" },
}

-- `cframe` is the point the piece is measured from: the middle of its foot. Returns
-- nil if the piece isn't uploaded and has no stand-in.
function PlanetKit.place(
	parent: Instance,
	piece: string,
	cframe: CFrame,
	scale: Vector3,
	color: Color3,
	material: Enum.Material
): BasePart?
	local info = PlanetPieces[piece]
	assert(info, `Unknown planet piece {piece}`)
	local size = info.Size * scale
	local middle = cframe * CFrame.new(info.Middle * scale)
	local part: BasePart
	local template = MeshAssets.kitPiece(piece, "Planet")
	if template then
		local mesh = template:Clone()
		MeshAssets.clearTexture(mesh)
		mesh.Size = size
		mesh.CFrame = middle * TURN
		part = mesh
	else
		local plain = STAND_INS[piece]
		if plain == nil then
			return nil
		end
		local block = Instance.new("Part")
		size *= plain.Times
		if plain.Shape == "Round" then
			block.Shape = Enum.PartType.Cylinder
			block.Size = Vector3.new(size.Y, size.X, size.Z)
			block.CFrame = middle * UPRIGHT
		else
			block.Shape = if plain.Shape == "Ball" then Enum.PartType.Ball else Enum.PartType.Block
			block.Size = size
			block.CFrame = middle
		end
		part = block
	end
	part.Name = piece
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = size.Magnitude > SHADOW_SIZE
	part.Color = color
	part.Material = material
	part.Parent = parent
	return part
end

-- A hidden solid shape to bump into. It also keeps meteors from landing there.
function PlanetKit.solid(parent: Instance, size: Vector3, cframe: CFrame, round: boolean?): Part
	local part = WorldParts.part({
		Name = "Solid",
		Size = if round then Vector3.new(size.Y, size.X, size.Z) else size,
		CFrame = if round then cframe * UPRIGHT else cframe,
		Color = Color3.new(),
		Shape = if round then Enum.PartType.Cylinder else nil,
		Transparency = 1,
		Parent = parent,
	})
	part.CastShadow = false
	return part
end

return PlanetKit
