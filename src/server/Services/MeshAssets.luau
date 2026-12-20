--!strict
--[[
	MeshAssets: loads Noah's uploaded 3D meshes (see Config.Meshes).

	A script can't change a MeshPart's MeshId, so each mesh is loaded once
	with AssetService:CreateMeshPartAsync and cached. Callers get a fresh copy
	sized to fit a box. If an id is blank or fails to load, callers get nil and
	fall back to the part-built look, so the game never breaks on a bad id.
]]

local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local MeshAssets = {}

local cache: { [string]: MeshPart | false } = {}
local loading: { [string]: boolean } = {}

local function normalize(id: string): string
	if id:match("^%d+$") then
		return "rbxassetid://" .. id
	end
	return id
end

-- Returns the cached template for an id, loading it the first time (yields).
local function template(meshId: string): MeshPart?
	if meshId == "" then
		return nil
	end
	local id = normalize(meshId)
	while loading[id] do
		task.wait()
	end
	local cached = cache[id]
	if cached ~= nil then
		return if cached then cached else nil
	end
	loading[id] = true
	local ok, result = pcall(function()
		return AssetService:CreateMeshPartAsync(Content.fromUri(id), {
			CollisionFidelity = Enum.CollisionFidelity.Box,
			RenderFidelity = Enum.RenderFidelity.Automatic,
		})
	end)
	loading[id] = nil
	if ok and result then
		cache[id] = result
		return result
	end
	warn(`[MeshAssets] Could not load mesh {id}: {result}. Using the part-built look instead.`)
	cache[id] = false
	return nil
end

-- A new copy of the mesh, scaled evenly so its longest side is `longest`
-- studs. Returns nil if the mesh is not set or failed to load.
function MeshAssets.make(entry: Config.MeshEntry, longest: number): MeshPart?
	local base = template(entry.MeshId)
	if base == nil then
		return nil
	end
	local part = base:Clone()
	local native = base.Size
	local scale = longest / math.max(native.X, native.Y, native.Z)
	part.Size = native * scale
	if entry.TextureId ~= "" then
		part.TextureID = normalize(entry.TextureId)
	end
	part.Anchored = false
	part.CanCollide = false
	part.CanTouch = false
	part.Massless = true
	return part
end

-- Load every mesh in the background at startup so the first meteor or
-- pickaxe doesn't wait.
function MeshAssets.init()
	for _, entry in Config.Meshes.Meteors do
		task.spawn(template, entry.MeshId)
	end
	for _, entry in Config.Meshes.Pickaxes do
		task.spawn(template, entry.MeshId)
	end
end

return MeshAssets
