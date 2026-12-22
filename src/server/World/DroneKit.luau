--!strict
--[[
	DroneKit: hands the pieces of the mining drones to every player's device, which
	puts the drones together (see DroneModel on the client).

	The painted model of each skin is in meshes/drones, named like the skin's id, and the
	one without a skin is DroneBody. If that one, the propeller or the cargo isn't
	uploaded yet nothing is shared, and the devices build a simpler drone. A skin that is
	missing uses DroneBody.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local DronePieces = require(ReplicatedStorage.Shared.DronePieces)
local MeshAssets = require(script.Parent.Parent.Services.MeshAssets)

local DroneKit = {}

local BODY = "DroneBody"

function DroneKit.share()
	local folder = Instance.new("Folder")
	folder.Name = "DroneKit"
	local function add(name: string, painted: boolean): boolean
		local original = MeshAssets.kitPiece(name, "Drones")
		if original == nil then
			return false
		end
		local p = original:Clone()
		if not painted then
			MeshAssets.clearTexture(p)
		end
		p.Name = name
		p.Parent = folder
		return true
	end
	local ready = add(BODY, true)
	for piece in DronePieces do
		ready = ready and add(piece, false)
	end
	if not ready then
		folder:Destroy()
		return
	end
	for _, skin in Cosmetics.Drones do
		add(skin.Id, true)
	end
	folder.Parent = ReplicatedStorage
end

return DroneKit
