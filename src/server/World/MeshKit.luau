--!strict
--[[
	MeshKit: places the pieces made by scripts/make-refinery-kit.py.

	Each piece is one mesh without a texture. It gets a Roblox material and a
	color here, so the same upload works as gray steel or rusty orange. Copies
	of a piece share one mesh, which Roblox can draw together.

	Until a piece is uploaded (upload-meshes.cmd), a plain box stands in for
	the important ones and the small ones are left out.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local KitPieces = require(script.Parent.KitPieces)
local MeshAssets = require(script.Parent.Parent.Services.MeshAssets)
local WorldParts = require(script.Parent.WorldParts)

local MeshKit = {}

export type Options = {
	Scale: Vector3?, -- stretches the piece (1, 1, 1 = as made)
	Solid: boolean?, -- can players bump into it? (default: no)
	Shadow: boolean?, -- casts a shadow (default: no)
	Transparency: number?,
}

-- Stand-ins for pieces that aren't uploaded: a box as big as the piece times
-- this, or of its own size and place.
type Box = { Times: Vector3?, Size: Vector3?, Middle: Vector3? }
local FULL: Box = { Times = Vector3.one }
local STAND_INS: { [string]: Box } = {
	WallSheet = { Times = Vector3.new(1, 1, 0.7) },
	RoofPanel = { Times = Vector3.new(1, 0.5, 0.98) },
	RoofSkylight = { Size = Vector3.new(25.4, 0.2, 20) },
	RidgeVent = FULL,
	Truss = { Size = Vector3.new(98.4, 0.7, 0.8), Middle = Vector3.new(0, -2.4, 0) },
	Column = { Size = Vector3.new(1.7, 33, 1.5), Middle = Vector3.new(0, 16.5, 0) },
	Girt = FULL,
	Purlin = { Times = Vector3.new(0.4, 1, 1) },
	DoorFrame = { Size = Vector3.new(23.4, 2.8, 2.8), Middle = Vector3.new(0, 21.4, 1.5) },
	DoorCurtain = { Times = Vector3.new(1, 1, 0.4) },
	Gutter = FULL,
	ManDoor = { Size = Vector3.new(4.6, 8, 0.9), Middle = Vector3.new(0, 4, 0) },
	PowerBox = { Size = Vector3.new(5, 6.5, 1.8), Middle = Vector3.new(0, 3.25, 0) },
	Bollard = { Times = Vector3.new(0.5, 1, 0.5) },
	Chimney = { Size = Vector3.new(4.2, 49, 4.2), Middle = Vector3.new(0, 24.5, 0) },
	HighBay = { Times = Vector3.new(0.5, 1, 0.5) },
	BeltFrame = { Size = Vector3.new(7.4, 1.2, 11), Middle = Vector3.new(0, 1.9, 0) },
	GateLeaf = { Size = Vector3.new(15, 0.3, 0.3), Middle = Vector3.new(0, 3.5, 0) },
	Pallet = {},
	Cartons = { Times = Vector3.new(0.95, 1, 0.95) },
	Crate = {},
	SteelBin = {},
	IngotStack = {},
	Drums = { Times = Vector3.new(0.9, 1, 0.9) },
	Sacks = {},
	RackBeams = { Size = Vector3.new(9.7, 0.5, 4.2), Middle = Vector3.new(0, 11.2, 0) },
	CableReel = {},
	ForkliftBody = {},
	CraneGirder = { Times = Vector3.new(1, 0.8, 0.4) },
	CraneTrolley = {},
	CraneRail = { Times = Vector3.new(0.8, 0.9, 1) },
	PipeRun = { Size = Vector3.new(0.8, 0.8, 20), Middle = Vector3.zero },
	CableTray = { Size = Vector3.new(1.8, 0.3, 20), Middle = Vector3.zero },
	Workbench = {},
	ToolChest = {},
	Lockers = {},
	AirTank = { Times = Vector3.new(0.9, 0.7, 0.8) },
	OfficeDesk = {},
	FileCabinet = {},
	Sofa = { Times = Vector3.new(1, 0.7, 1) },
	Canopy = { Size = Vector3.new(24, 0.5, 7.4), Middle = Vector3.new(0, -0.7, -3.7) },
	RoofUnit = { Size = Vector3.new(8, 4.6, 5), Middle = Vector3.new(0, 2.6, 0) },
	WallUnit = { Size = Vector3.new(4.4, 3.2, 1.8), Middle = Vector3.new(0, 0, -1.3) },
	Crystal = { Times = Vector3.new(0.7, 0.8, 0.7) },
	Console = { Size = Vector3.new(5, 7.6, 1), Middle = Vector3.new(0, 3.8, 1.25) },
	HopperShell = { Size = Vector3.new(9, 5, 9), Middle = Vector3.new(0, 9.8, 0) },
	HopperFrame = { Size = Vector3.new(12.8, 0.6, 11.4), Middle = Vector3.new(0, 6.8, 0) },
	OreChute = { Times = Vector3.new(0.4, 1, 0.4) },
	Silo = { Times = Vector3.new(0.8, 1, 0.8) },
	CrusherBody = { Size = Vector3.new(16.8, 5, 10.6), Middle = Vector3.new(0, 10.4, 0) },
	CrusherRoller = { Times = Vector3.new(1, 0.6, 0.6) },
	Flywheel = { Times = Vector3.new(0.5, 0.8, 0.8) },
	MotorUnit = { Times = Vector3.new(0.8, 0.8, 1) },
	SmelterBody = { Size = Vector3.new(15.6, 4.6, 10.6), Middle = Vector3.new(0, 10.3, 0) },
	Crucible = { Size = Vector3.new(5, 3.6, 5), Middle = Vector3.new(0, 2.3, 0) },
	FumeHood = { Size = Vector3.new(11, 1.4, 8.8), Middle = Vector3.new(0, 0.7, 0) },
	DuctStraight = { Times = Vector3.new(0.8, 0.8, 1) },
	PolisherBody = { Size = Vector3.new(16.2, 2.8, 10.2), Middle = Vector3.new(0, 8.8, 0) },
	BrushRoller = { Times = Vector3.new(0.9, 0.7, 0.7) },
	VaultDoor = { Size = Vector3.new(0.9, 7, 7), Middle = Vector3.new(0.45, 0, 0) },
	VendingBody = { Size = Vector3.new(4, 7.4, 1.2), Middle = Vector3.new(0, 3.7, 0.65) },
	SorterBody = { Size = Vector3.new(15.6, 6, 7.8), Middle = Vector3.new(0, 10.6, 0) },
	BeltMotorBody = { Size = Vector3.new(15.6, 0.6, 6.6), Middle = Vector3.new(0, 8.6, 0) },
	EngineBody = { Size = Vector3.new(12, 6, 6.6), Middle = Vector3.new(0, 10.4, 0) },
	BoostTank = { Times = Vector3.new(0.9, 0.9, 0.9) },
	WasherBody = { Size = Vector3.new(15.6, 6, 9.2), Middle = Vector3.new(0, 10.6, 0) },
	PressBody = { Size = Vector3.new(14.6, 3.2, 9.2), Middle = Vector3.new(0, 15.5, 0) },
	PressHead = { Size = Vector3.new(13.4, 2, 8.6), Middle = Vector3.new(0, 1.2, 0) },
	LevelBoard = { Size = Vector3.new(8.3, 5.4, 0.3), Middle = Vector3.new(0, 6.2, 0.3) },
	ButtonPad = { Size = Vector3.new(5.4, 0.2, 5.4), Middle = Vector3.new(0, 0.1, 0) },
	ControlCabinet = FULL,
	JawPlate = { Size = Vector3.new(0.9, 2.3, 2.9), Middle = Vector3.new(0.6, 0, 0) },
	WashArch = { Size = Vector3.new(10, 0.4, 3.8), Middle = Vector3.new(0, 7.9, 0) },
	MagnetGantry = { Size = Vector3.new(24, 0.7, 0.4), Middle = Vector3.new(0, 10.7, 0.95) },
	MagnetTrolley = { Times = Vector3.new(1, 0.5, 1) },
	MagnetHead = { Size = Vector3.new(2.6, 1, 2.6), Middle = Vector3.new(0, 0.5, 0) },
	FurnaceGate = { Size = Vector3.new(8.6, 4.4, 0.4), Middle = Vector3.new(0, 2.2, 0) },
	CoilTower = { Size = Vector3.new(1, 6.4, 1), Middle = Vector3.new(0, 3.2, 0) },
	BuffFrame = { Size = Vector3.new(9.8, 0.6, 4), Middle = Vector3.new(0, 9.3, 0) },
	BuffArm = { Size = Vector3.new(0.7, 5, 0.5), Middle = Vector3.new(0, 4.5, 0) },
	BuffWheel = { Size = Vector3.new(3, 2, 2) },
	StampFrame = { Size = Vector3.new(12.8, 1.6, 2.9), Middle = Vector3.new(0, 10.1, 0) },
	StampHead = { Size = Vector3.new(4.4, 2.3, 3), Middle = Vector3.new(0, 1.15, 0) },
	GripWheel = { Times = Vector3.new(0.8, 0.75, 0.75) },
	BeltConduit = { Size = Vector3.new(8, 0.4, 11), Middle = Vector3.new(0, 1.6, 0) },
	BeamStack = FULL,
	Barricade = { Times = Vector3.new(1, 1, 0.3) },
	SiteLight = { Size = Vector3.new(0.4, 9, 0.4) },
	WrapMachine = { Size = Vector3.new(1.4, 10, 1.4), Middle = Vector3.new(0, 5, 4) },
	PalletJack = { Times = Vector3.new(0.8, 0.2, 1) },
	Dumpster = FULL,
	GasBottles = FULL,
	LadleCart = { Times = Vector3.new(0.7, 1, 0.8) },
	EyeWash = { Size = Vector3.new(0.4, 8.6, 0.4) },
	SodaCan = { Times = Vector3.new(0.9, 1, 0.9) },
	SnackBag = FULL,
	FencePanel = { Size = Vector3.new(10, 0.2, 0.2), Middle = Vector3.new(0, 6.85, 0) },
}

local TURN = CFrame.Angles(0, math.rad(Config.Refinery.MeshTurn), 0)

-- Places a piece. `cframe` is the point the piece is measured from (see the
-- comment next to each piece in the script that makes them).
-- Returns nil if the piece isn't uploaded and has no stand-in.
function MeshKit.place(
	parent: Instance,
	piece: string,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	options: Options?
): BasePart?
	local info = KitPieces[piece]
	assert(info, `Unknown kit piece {piece}`)
	local o: Options = options or {}
	local scale = o.Scale or Vector3.one

	local part: BasePart
	local template = MeshAssets.kitPiece(piece)
	if template then
		part = template:Clone()
		MeshAssets.clearTexture(part :: MeshPart)
		part.Size = info.Size * scale
		part.CFrame = cframe * CFrame.new(info.Middle * scale) * TURN
	else
		local box = STAND_INS[piece]
		if box == nil then
			return nil
		end
		part = Instance.new("Part")
		part.Size = (box.Size or info.Size * (box.Times or Vector3.one)) * scale
		part.CFrame = cframe * CFrame.new((box.Middle or info.Middle) * scale)
	end
	part.Name = piece
	part.Anchored = true
	part.CanCollide = o.Solid == true
	part.CanTouch = false
	part.CanQuery = o.Solid == true
	part.CastShadow = o.Shadow == true
	part.Color = color
	part.Material = material
	part.Transparency = o.Transparency or 0
	part.Parent = parent
	return part
end

-- Lets clients turn `part` around the X axis of `pivot`, in radians per second.
function MeshKit.spin(part: BasePart, pivot: CFrame, speed: number)
	part:SetAttribute("SpinPivot", pivot)
	part:SetAttribute("SpinSpeed", speed)
	CollectionService:AddTag(part, "RefinerySpin")
end

-- Lets clients slide `part` back and forth from where it stands: up to `reach`
-- studs along each axis of `base`, taking `time` seconds for a round trip.
function MeshKit.glide(part: BasePart, base: CFrame, reach: Vector3, time: Vector3)
	part:SetAttribute("GlideBase", base)
	part:SetAttribute("GlideReach", reach)
	part:SetAttribute("GlideTime", time)
	CollectionService:AddTag(part, "RefineryGlide")
end

-- Makes a gliding part move only while the refinery is running.
function MeshKit.glideWhileWorking(part: BasePart)
	part:SetAttribute("GlideWorking", true)
end

export type Work = {
	Kind: string, -- which movement (see BeltWorks on the client)
	Home: CFrame, -- where it touches the ore, lined up with the plot
	Z: number, -- how far along the belt that is
	Side: number?, -- 1 = right of the belt, -1 = left
	Turn: CFrame?, -- points the X axis of Home at the axle, for parts that also spin
	Spin: number?, -- radians per second
}

-- Lets clients move `part` in time with the ore that passes it.
function MeshKit.work(part: BasePart, how: Work)
	local turn = how.Turn or CFrame.new()
	part:SetAttribute("WorkKind", how.Kind)
	part:SetAttribute("WorkHome", how.Home)
	part:SetAttribute("WorkZ", how.Z)
	part:SetAttribute("WorkSide", how.Side or 1)
	part:SetAttribute("WorkTurn", turn)
	part:SetAttribute("WorkSpin", how.Spin or 0)
	part:SetAttribute("WorkOffset", (how.Home * turn):ToObjectSpace(part.CFrame))
	CollectionService:AddTag(part, "RefineryWork")
end

-- Whether the real mesh for this piece has been uploaded and loaded.
function MeshKit.has(piece: string): boolean
	return MeshAssets.kitPiece(piece) ~= nil
end

-- An unseen block that stops players from walking through a kit piece. When the
-- piece's mesh is missing the block shows instead.
function MeshKit.stopper(parent: Instance, piece: string, color: Color3, size: Vector3, cframe: CFrame)
	local hidden = MeshKit.has(piece)
	WorldParts.detail(
		parent,
		"MachineStop",
		size,
		cframe,
		color,
		Enum.Material.Metal,
		{ Solid = true, Transparency = if hidden then 1 else 0, Shadow = not hidden }
	)
end

return MeshKit
