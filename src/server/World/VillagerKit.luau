--!strict
--[[
	VillagerKit: hands the pieces of the villagers to every player's device, which
	puts the people together and moves them (see VillagerBody on the client).

	The pieces are made by scripts/make-villager-kit.py and uploaded with
	upload-meshes.cmd. If any is missing, the attribute NoVillagerKit tells the
	devices to draw their plain villagers instead. Pieces named Trim... are small
	extras, so the villagers simply go without the ones that are missing.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local VillagerItems = require(ReplicatedStorage.Shared.VillagerItems)
local VillagerPieces = require(ReplicatedStorage.Shared.VillagerPieces)
local MeshAssets = require(script.Parent.Parent.Services.MeshAssets)

local VillagerKit = {}

-- The painted things they hold. Any that is missing has a plain version in the kit.
local function shareItems()
	local old = ReplicatedStorage:FindFirstChild("VillagerItems")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "VillagerItems"
	for name in VillagerItems.Items do
		local original = MeshAssets.kitPiece(name, "Items")
		if original then
			local p = original:Clone()
			p.Name = name
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Parent = folder
		end
	end
	folder.Parent = ReplicatedStorage
end

function VillagerKit.share()
	local old = ReplicatedStorage:FindFirstChild("VillagerKit")
	if old then
		old:Destroy()
	end
	shareItems()
	local folder = Instance.new("Folder")
	folder.Name = "VillagerKit"
	for piece in VillagerPieces do
		local original = MeshAssets.kitPiece(piece, "Villagers")
		if original == nil and piece:sub(1, 4) == "Trim" then
			continue
		end
		if original == nil then
			ReplicatedStorage:SetAttribute("NoVillagerKit", true)
			folder:Destroy()
			return
		end
		local p = original:Clone()
		MeshAssets.clearTexture(p)
		p.Name = piece
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Parent = folder
	end
	folder:SetAttribute("Pieces", #folder:GetChildren()) -- so devices know when all have arrived
	ReplicatedStorage:SetAttribute("NoVillagerKit", nil)
	folder.Parent = ReplicatedStorage
end

return VillagerKit
