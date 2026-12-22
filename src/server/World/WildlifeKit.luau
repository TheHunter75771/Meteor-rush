--!strict
--[[
	WildlifeKit: hands the painted animal pieces to every player's device, which
	puts the animals together and moves them (see WildlifeMeshes, DeerRig and
	RabbitRig on the client). Made by scripts/make-wildlife-kit.py and uploaded
	with upload-meshes.cmd. A piece that is missing has a plain stand-in there.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WildlifePieces = require(ReplicatedStorage.Shared.WildlifePieces)
local MeshAssets = require(script.Parent.Parent.Services.MeshAssets)

local WildlifeKit = {}

function WildlifeKit.share()
	local old = ReplicatedStorage:FindFirstChild("WildlifeKit")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "WildlifeKit"
	for piece in WildlifePieces do
		local original = MeshAssets.kitPiece(piece, "Wildlife")
		if original then
			local p = original:Clone()
			p.Name = piece
			p.Parent = folder
		end
	end
	folder.Parent = ReplicatedStorage
end

return WildlifeKit
