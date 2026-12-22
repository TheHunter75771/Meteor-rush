--!strict
--[[
	VillageMeshes: places the pieces made by scripts/make-village-kit.py.

	Each piece is one mesh without a texture. It gets a Roblox material and a
	color here. Copies of a piece share one mesh, which Roblox can draw together.

	Meshes are only for looks: players walk against plain hidden parts instead.
	Until the pieces are uploaded (upload-meshes.cmd), `has` is false and the
	village falls back to its part-built look.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local MeshAssets = require(script.Parent.Parent.Services.MeshAssets)
local VillagePieces = require(script.Parent.VillagePieces)

local VillageMeshes = {}

local TURN = CFrame.Angles(0, math.rad(Config.Refinery.MeshTurn), 0)
local SHADOW_SIZE = 3 -- studs: smaller pieces cast no shadow, which keeps phones fast

-- Drawing shadows costs as much as drawing the pieces again, several times over. These
-- lie flat on a wall, a roof or the ground, or sit in something that casts its own
-- shadow, so nobody misses theirs.
local NO_SHADOW: { [string]: boolean } = {}
for _, piece in
	{
		-- On the ground
		"EdgeStones",
		"FlowerStems",
		"FlowerHeads",
		"Wheat",
		-- On walls and roofs
		"StoneBase",
		"StoneFace",
		"Quoins",
		"RoofTiles",
		"RoofTilesB",
		"RidgeTiles",
		"WindowFrame",
		"Shutter",
		"FlowerBox",
		"BoxLeaves",
		"BoxBlooms",
		"DoorFrame",
		"DoorIron",
		"Ivy",
		-- In troughs, trays and shops, or around something bigger
		"TroughLeaves",
		"TroughBlooms",
		"BarrelHoops",
		"BenchIron",
		"Lantern",
		"SignBracket",
		"FruitHeap",
		"BreadHeap",
		"Books",
		"ClothBolts",
		"FoldedCloth",
		"Curtain",
	}
do
	NO_SHADOW[piece] = true
end

-- Whether the mesh for this piece has been uploaded and loaded.
function VillageMeshes.has(piece: string): boolean
	return MeshAssets.kitPiece(piece, "Village") ~= nil
end

-- Places a piece, or returns nil if it isn't uploaded. `cframe` is the point the
-- piece is measured from (see the comment next to each piece in the script that
-- makes them). `scale` stretches it (1, 1, 1 = as made).
function VillageMeshes.place(
	parent: Instance,
	piece: string,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	scale: Vector3?
): MeshPart?
	local info = VillagePieces[piece]
	assert(info, `Unknown village piece {piece}`)
	local template = MeshAssets.kitPiece(piece, "Village")
	if template == nil then
		return nil
	end
	local by = scale or Vector3.one
	local part = template:Clone()
	MeshAssets.clearTexture(part)
	part.Name = piece
	part.Size = info.Size * by
	part.CFrame = cframe * CFrame.new(info.Middle * by) * TURN
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = part.Size.Magnitude > SHADOW_SIZE and not NO_SHADOW[piece]
	part.Color = color
	part.Material = material
	part.Parent = parent
	return part
end

return VillageMeshes
