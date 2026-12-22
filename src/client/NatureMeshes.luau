--!strict
--[[
	NatureMeshes: copies of the small nature pieces (grass, flowers, stones,
	birds) for things this device draws by itself. The server puts the originals
	in ReplicatedStorage.NatureKit (see World.NatureKit on the server). When a
	piece isn't there, callers get nil and draw their simpler version.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local NaturePieces = require(ReplicatedStorage.Shared.NaturePieces)

local NatureMeshes = {}

local TURN = CFrame.Angles(0, math.rad(Config.Refinery.MeshTurn), 0)

function NatureMeshes.has(piece: string): boolean
	local kit = ReplicatedStorage:FindFirstChild("NatureKit")
	return kit ~= nil and kit:FindFirstChild(piece) ~= nil
end

-- From the point a piece is measured from (its foot, or a wing's hinge) to its middle.
function NatureMeshes.offset(piece: string, scale: number): CFrame
	return CFrame.new(NaturePieces[piece].Middle * scale) * TURN
end

-- A copy with its foot at `cframe`.
function NatureMeshes.place(
	parent: Instance,
	piece: string,
	cframe: CFrame,
	scale: number,
	color: Color3,
	material: Enum.Material
): BasePart?
	local kit = ReplicatedStorage:FindFirstChild("NatureKit")
	local original = kit and kit:FindFirstChild(piece)
	if original == nil or not original:IsA("BasePart") then
		return nil
	end
	local p = original:Clone()
	p.Size = NaturePieces[piece].Size * scale
	p.CFrame = cframe * NatureMeshes.offset(piece, scale)
	p.Color = color
	-- The same as NatureKit on the server: Roblox's grass texture turns leaves nearly black.
	p.Material = if material == Enum.Material.Grass then Enum.Material.Plaster else material
	p.Parent = parent
	return p
end

return NatureMeshes
