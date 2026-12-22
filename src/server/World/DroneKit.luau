--!strict
--[[
	DroneKit: hands the pieces of the mining drones to every player's device, which
	puts the drones together (see DroneModel on the client).

	The painted DroneBody and the pieces from scripts/make-drone-kit.py must all be
	uploaded, or nothing is shared and the devices build a simpler drone. The painted
	model of a skin has the skin's id as its name. If one is missing, that skin shows on
	the normal drone.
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
	for piece in DronePieces do
		if not add(piece, false) then
			folder:Destroy()
			return
		end
	end
	if not add(BODY, true) then
		folder:Destroy()
		return
	end
	for _, skin in Cosmetics.Drones do
		add(skin.Id, true)
	end
	folder.Parent = ReplicatedStorage
end

return DroneKit
