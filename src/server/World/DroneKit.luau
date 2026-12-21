--!strict
--[[
	DroneKit: hands the pieces of the mining drone to every player's device, which
	puts the drones together (see DroneModel on the client).

	The pieces are made by scripts/make-drone-kit.py and uploaded with
	upload-meshes.cmd. If any is missing nothing is shared, and the devices build
	a simpler drone.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DronePieces = require(ReplicatedStorage.Shared.DronePieces)
local MeshAssets = require(script.Parent.Parent.Services.MeshAssets)

local DroneKit = {}

function DroneKit.share()
	local folder = Instance.new("Folder")
	folder.Name = "DroneKit"
	for piece in DronePieces do
		local original = MeshAssets.kitPiece(piece, "Drones")
		if original == nil then
			folder:Destroy()
			return
		end
		local p = original:Clone()
		MeshAssets.clearTexture(p)
		p.Name = piece
		p.Parent = folder
	end
	folder.Parent = ReplicatedStorage
end

return DroneKit
