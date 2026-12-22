--!strict
--[[
	EarthMountains: the mountain range around Earth, made of 16 big painted meshes.

	Their shape is that of a real range (see scripts/make-mountain-kit.py). They
	stand behind the invisible wall, so nobody can touch them. Until they are all
	uploaded, EarthTerrain builds simpler mountains out of the ground instead.
]]

local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local RangePieces = require(ReplicatedStorage.Shared.RangePieces)
local MeshAssets = require(script.Parent.Parent.Services.MeshAssets)
local EarthShape = require(script.Parent.EarthShape)
local NatureKit = require(script.Parent.NatureKit)

local EarthMountains = {}

local TURN = CFrame.Angles(0, math.rad(Config.Refinery.MeshTurn), 0)

-- Roblox draws far meshes in a rough version, but these are always far away. This
-- makes a copy that keeps its full shape.
local function sharp(original: MeshPart): MeshPart
	local ok, result = pcall(function(): MeshPart
		local part = AssetService:CreateMeshPartAsync(original.MeshContent, {
			CollisionFidelity = Enum.CollisionFidelity.Box,
			RenderFidelity = Enum.RenderFidelity.Precise,
		})
		part.TextureContent = original.TextureContent
		for _, child in original:GetChildren() do
			if child:IsA("SurfaceAppearance") then
				child:Clone().Parent = part
			end
		end
		return part
	end)
	if ok then
		return result
	end
	warn(`[EarthMountains] Using the rough version of a mountain: {result}`)
	return original:Clone()
end

function EarthMountains.build(folder: Folder)
	if not EarthShape.HasRange then
		return
	end
	local model = Instance.new("Model")
	model.Name = "Mountains"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent -- never unloaded
	local missing = 0
	for name, info in RangePieces.Pieces do
		local original = MeshAssets.naturePiece(name)
		if original == nil then
			missing += 1
			continue
		end
		-- Each copy is a request to Roblox. All at once and in the background, so the
		-- server start doesn't wait for one after the other.
		task.spawn(function()
			local part = sharp(original)
			part.Name = name
			part.Size = info.Size
			part.CFrame = CFrame.new(info.Middle) * TURN
			part.Color = Color3.new(1, 1, 1)
			part.Material = Enum.Material.Plaster -- matte: smooth plastic shines like satin
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			part.Parent = model
		end)
	end
	if missing > 0 then
		warn(`[EarthMountains] {missing} pieces of the mountains did not load.`)
	end
	local random = Random.new(Config.Decor.Seed)
	local pines = RangePieces.Pines
	for i = 1, #pines - 3, 4 do
		if random:NextNumber() < Config.Earth.Density then
			local ground = Vector3.new(pines[i], pines[i + 1], pines[i + 2])
			NatureKit.farPine(model, ground, pines[i + 3], random)
		end
	end
	model.Parent = folder
end

return EarthMountains
