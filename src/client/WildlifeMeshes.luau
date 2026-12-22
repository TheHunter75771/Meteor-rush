--!strict
--[[
	WildlifeMeshes: copies of the painted animal pieces (deer, rabbits, fish,
	butterflies, tumbleweed). The server puts the originals in
	ReplicatedStorage.WildlifeKit (see World.WildlifeKit on the server). Until a
	piece is uploaded, a smooth oval of the same size and about the same color
	stands in for it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local WildlifePieces = require(ReplicatedStorage.Shared.WildlifePieces)

local WildlifeMeshes = {}

export type Placed = { Part: BasePart, Offset: CFrame } -- from the piece's joint to its middle

local TURN = CFrame.Angles(0, math.rad(Config.Refinery.MeshTurn), 0)
local PLAIN: { { Name: string, Color: Color3 } } = {
	{ Name = "Deer", Color = Color3.fromRGB(142, 110, 80) },
	{ Name = "Gray", Color = Color3.fromRGB(132, 128, 124) },
	{ Name = "Rabbit", Color = Color3.fromRGB(146, 120, 92) },
	{ Name = "Koi", Color = Color3.fromRGB(232, 120, 50) },
	{ Name = "Fish", Color = Color3.fromRGB(120, 124, 90) },
	{ Name = "WingBlue", Color = Color3.fromRGB(70, 130, 230) },
	{ Name = "WingYellow", Color = Color3.fromRGB(248, 220, 90) },
	{ Name = "WingMonarch", Color = Color3.fromRGB(236, 124, 30) },
	{ Name = "Tumbleweed", Color = Color3.fromRGB(176, 142, 92) },
}

local function standIn(piece: string, size: Vector3): BasePart
	local p = Instance.new("Part")
	p.Size = size
	p.Material = Enum.Material.Fabric
	p.Color = Color3.fromRGB(60, 50, 44)
	for _, plain in PLAIN do
		if piece:find(plain.Name, 1, true) then
			p.Color = plain.Color
			break
		end
	end
	local round = Instance.new("SpecialMesh")
	round.MeshType = Enum.MeshType.Sphere
	round.Parent = p
	return p
end

function WildlifeMeshes.joint(piece: string): Vector3
	return WildlifePieces[piece].Joint
end

function WildlifeMeshes.make(parent: Instance, piece: string, scale: number, shadow: boolean): Placed
	local about = WildlifePieces[piece]
	local kit = ReplicatedStorage:FindFirstChild("WildlifeKit")
	local original = kit and kit:FindFirstChild(piece)
	local p: BasePart
	local offset = CFrame.new(about.Middle * scale)
	if original and original:IsA("BasePart") then
		p = original:Clone()
		p.Size = about.Size * scale
		offset *= TURN
	else
		p = standIn(piece, about.Size * scale)
	end
	p.Name = piece
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = shadow
	p.Parent = parent
	return { Part = p, Offset = offset }
end

return WildlifeMeshes
