--!strict
--[[
	MeshAssets: loads the 3D meshes for meteors, pickaxes, refineries and the village.

	Two sources, checked in this order:
	  1. MeshUploads: model ids written by upload-meshes.cmd. Each id is a
	     Model asset that holds a MeshPart, loaded with InsertService.
	  2. Config.Meshes: MeshId and TextureId pasted by hand, loaded with
	     AssetService:CreateMeshPartAsync.

	Each mesh is loaded once and cached. Callers get a fresh copy sized to fit
	a box. If an id is blank or fails to load, callers get nil and fall back to
	the part-built look, so the game never breaks on a bad id.
]]

local AssetService = game:GetService("AssetService")
local InsertService = game:GetService("InsertService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local MeshUploads = require(ReplicatedStorage.Shared.MeshUploads)

local MeshAssets = {}

local cache: { [string]: MeshPart | false } = {}
local loading: { [string]: boolean } = {}

local function normalize(id: string): string
	if id:match("^%d+$") then
		return "rbxassetid://" .. id
	end
	return id
end

-- The biggest MeshPart in an uploaded model. Meshy models are one MeshPart,
-- but an FBX with several parts still shows its main piece.
local function biggestMeshPart(root: Instance): MeshPart?
	local best: MeshPart? = nil
	local bestVolume = -1
	for _, item in root:GetDescendants() do
		if item:IsA("MeshPart") then
			local volume = item.Size.X * item.Size.Y * item.Size.Z
			if volume > bestVolume then
				best = item
				bestVolume = volume
			end
		end
	end
	return best
end

local function loadModelMesh(modelId: string): MeshPart?
	local container = InsertService:LoadAsset(tonumber(modelId) :: number)
	local part = biggestMeshPart(container)
	if part == nil then
		container:Destroy()
		error("the model has no MeshPart in it")
	end
	part.Parent = nil
	container:Destroy()
	return part
end

local function loadPastedMesh(meshId: string): MeshPart?
	return AssetService:CreateMeshPartAsync(Content.fromUri(normalize(meshId)), {
		CollisionFidelity = Enum.CollisionFidelity.Box,
		RenderFidelity = Enum.RenderFidelity.Automatic,
	})
end

-- Returns the cached template for an entry, loading it the first time (yields).
local function template(entry: Config.MeshEntry): MeshPart?
	local modelId = entry.ModelId or ""
	local key = if modelId ~= "" then "model:" .. modelId else entry.MeshId
	if key == "" then
		return nil
	end
	while loading[key] do
		task.wait()
	end
	local cached = cache[key]
	if cached ~= nil then
		return if cached then cached else nil
	end
	loading[key] = true
	local ok, result = pcall(function(): MeshPart?
		if modelId ~= "" then
			return loadModelMesh(modelId)
		end
		return loadPastedMesh(entry.MeshId)
	end)
	loading[key] = nil
	if ok and result then
		cache[key] = result
		return result
	end
	warn(`[MeshAssets] Could not load mesh {key}: {result}. Using the part-built look instead.`)
	cache[key] = false
	return nil
end

-- Every meteor mesh that is set: uploaded ones first, then pasted ones.
function MeshAssets.meteors(): { Config.MeshEntry }
	local entries: { Config.MeshEntry } = {}
	for _, modelId in MeshUploads.Meteors do
		table.insert(entries, { MeshId = "", TextureId = "", ModelId = modelId })
	end
	for _, entry in Config.Meshes.Meteors do
		if entry.MeshId ~= "" then
			table.insert(entries, entry)
		end
	end
	return entries
end

-- The mesh for a pickaxe, or nil if none is set. An uploaded mesh wins over
-- a pasted one, and keeps the Rotation from Config.Meshes.
function MeshAssets.pickaxe(pickaxeId: string): Config.MeshEntry?
	local pasted = Config.Meshes.Pickaxes[pickaxeId]
	local modelId = MeshUploads.Pickaxes[pickaxeId]
	if modelId then
		return {
			MeshId = "",
			TextureId = "",
			ModelId = modelId,
			Rotation = if pasted then pasted.Rotation else nil,
		}
	end
	if pasted and pasted.MeshId ~= "" then
		return pasted
	end
	return nil
end

-- A new copy of the mesh, scaled evenly so its longest side is `longest`
-- studs. Returns nil if the mesh is not set or failed to load.
function MeshAssets.make(entry: Config.MeshEntry, longest: number): MeshPart?
	local base = template(entry)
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

-- Removes a mesh's painted texture so its Color and Material show instead.
function MeshAssets.clearTexture(part: MeshPart)
	part.TextureID = ""
	for _, item in part:GetChildren() do
		if item:IsA("SurfaceAppearance") then
			item:Destroy()
		end
	end
end

-- Pieces made by scripts, by kit. Only the uploader writes MeshUploads, so a kit
-- can be missing there until its first upload. Never add an empty one by hand.
local function kit(name: string): { [string]: string }
	return (MeshUploads :: any)[name] or {}
end
local KITS: { [string]: { [string]: string } } = {
	Refinery = kit("Refinery"),
	Village = kit("Village"),
	Nature = kit("Nature"),
}

-- The original of a kit piece (clone it), or nil if it isn't uploaded or didn't
-- load in time. World.MeshKit and World.VillageMeshes place the copies.
function MeshAssets.kitPiece(name: string, kitName: string?): MeshPart?
	local modelId = KITS[kitName or "Refinery"][name]
	if modelId == nil then
		return nil
	end
	return cache["model:" .. modelId] or nil
end

-- The same for a piece of the nature kit. World.NatureKit places the copies.
function MeshAssets.naturePiece(name: string): MeshPart?
	return MeshAssets.kitPiece(name, "Nature")
end

-- Loads every kit at once and waits for them, but never longer than
-- Config.Refinery.MeshWait. Call this before building the map and the plots.
function MeshAssets.loadKit()
	local left = 0
	for _, pieces in KITS do
		for _, modelId in pieces do
			left += 1
			task.spawn(function()
				template({ MeshId = "", TextureId = "", ModelId = modelId })
				left -= 1
			end)
		end
	end
	local giveUpAt = os.clock() + Config.Refinery.MeshWait
	while left > 0 and os.clock() < giveUpAt do
		task.wait()
	end
	if left > 0 then
		warn(`[MeshAssets] {left} mesh pieces were too slow to load. Using plain stand-ins for them.`)
	end
end

-- Load every mesh in the background at startup so the first meteor or
-- pickaxe doesn't wait.
function MeshAssets.init()
	for _, entry in MeshAssets.meteors() do
		task.spawn(template, entry)
	end
	for id in Config.Pickaxes do
		local entry = MeshAssets.pickaxe(id)
		if entry then
			task.spawn(template, entry)
		end
	end
end

return MeshAssets
