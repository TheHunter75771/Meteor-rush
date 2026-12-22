--!strict
--[[
	MeshAssets: loads the 3D meshes for meteors, pickaxes, backpacks, refineries,
	the village and its people.

	Two sources, checked in this order:
	  1. MeshUploads: model ids written by upload-meshes.cmd. Each id is a
	     Model asset loaded with InsertService. A kit is uploaded as a few
	     files that each hold many pieces, so several piece names share one id:
	     the file is loaded once and each piece is found by its name.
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

local KIT_LOADERS = 40 -- kit pieces loading at the same time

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

-- The piece called `name` in a loaded model. A kit file holds many pieces, each
-- a MeshPart (or a Model of them) named after its piece. A model uploaded as
-- one piece on its own may carry any name, so unless `byNameOnly` is set, a
-- model with a single MeshPart in it gives that one.
local function findPiece(container: Instance, name: string?, byNameOnly: boolean?): MeshPart?
	if name then
		-- Roblox's importer names a piece's holder "<name>_Node" when the piece's
		-- node and mesh share a name, and the MeshPart inside it "<name>".
		local wanted = name:lower()
		local holder = wanted .. "_node"
		for _, item in container:GetDescendants() do
			local itemName = item.Name:lower()
			if itemName == wanted or itemName == holder then
				if item:IsA("MeshPart") then
					return item
				end
				local inside = biggestMeshPart(item)
				if inside then
					return inside
				end
			end
		end
		if byNameOnly then
			return nil
		end
		local count = 0
		for _, item in container:GetDescendants() do
			if item:IsA("MeshPart") then
				count += 1
			end
		end
		if count ~= 1 then
			return nil
		end
	end
	return biggestMeshPart(container)
end

local function loadModelMesh(modelId: string, name: string?): MeshPart?
	local container = InsertService:LoadAsset(tonumber(modelId) :: number)
	local part = findPiece(container, name)
	if part == nil then
		container:Destroy()
		error(if name then `the model has no piece called {name}` else "the model has no MeshPart in it")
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

-- A copy of `base` whose collision follows the real shape of the mesh
-- (uploaded meshes often come with a rough box or hull). Clients raycast
-- meteors to put hit marks and cracks exactly on the rock, so meteors need it.
-- Falls back to `base` if Roblox can't make it.
local preciseCache: { [MeshPart]: MeshPart } = {}
local function precise(base: MeshPart): MeshPart
	if base.CollisionFidelity == Enum.CollisionFidelity.PreciseConvexDecomposition then
		return base
	end
	local cached = preciseCache[base]
	if cached then
		return cached
	end
	local ok, result = pcall(function(): MeshPart
		local part = AssetService:CreateMeshPartAsync(base.MeshContent, {
			CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition,
			RenderFidelity = Enum.RenderFidelity.Automatic,
		})
		part.TextureContent = base.TextureContent
		part.Color = base.Color
		part.Material = base.Material
		for _, child in base:GetChildren() do
			if child:IsA("SurfaceAppearance") then
				child:Clone().Parent = part
			end
		end
		return part
	end)
	if ok then
		preciseCache[base] = result
		return result
	end
	warn(`[MeshAssets] Could not make precise collision for a meteor mesh: {result}`)
	preciseCache[base] = base
	return base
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

-- The giant meteor's own mesh (meshes/giant/Giant.glb), or nil until it is uploaded.
-- Only the uploader writes MeshUploads, so its table is missing before that.
function MeshAssets.giant(): Config.MeshEntry?
	local uploads: { [string]: string } = (MeshUploads :: any).Giant or {}
	local modelId = uploads.Giant
	return if modelId then { MeshId = "", TextureId = "", ModelId = modelId } else nil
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

-- The mesh for a backpack level, or nil if that level has none uploaded. Only the
-- uploader writes MeshUploads, so its table is missing until the first upload.
function MeshAssets.backpack(level: number): Config.MeshEntry?
	local uploads: { [string]: string } = (MeshUploads :: any).Backpacks or {}
	local modelId = uploads[`Level{level}`]
	return if modelId then { MeshId = "", TextureId = "", ModelId = modelId } else nil
end

-- A pickaxe cut into the pieces that skins color (see scripts/make-skin-pieces.py):
-- its grip, head and glowing bits. Nil until all three are uploaded.
function MeshAssets.skinPieces(pickaxeId: string): { [string]: Config.MeshEntry }?
	local uploads: { [string]: string } = (MeshUploads :: any).Skin or {}
	local pieces: { [string]: Config.MeshEntry } = {}
	for _, name in { "Grip", "Head", "Glow" } do
		local modelId = uploads[pickaxeId .. name]
		if modelId == nil then
			return nil
		end
		pieces[name] = { MeshId = "", TextureId = "", ModelId = modelId }
	end
	return pieces
end

-- A new copy of the mesh, scaled evenly so its longest side is `longest`
-- studs. Returns nil if the mesh is not set or failed to load. With
-- `preciseCollision`, raycasts hit the mesh's real shape (used for meteors).
function MeshAssets.make(entry: Config.MeshEntry, longest: number, preciseCollision: boolean?): MeshPart?
	local loaded = template(entry)
	if loaded == nil then
		return nil
	end
	local base = if preciseCollision then precise(loaded) else loaded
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
	Villagers = kit("Villagers"),
	Items = kit("Items"), -- painted, see Shared/VillagerItems
	Rocket = kit("Rocket"),
	Planet = kit("Planet"),
	Drones = kit("Drones"),
	Wildlife = kit("Wildlife"), -- painted
}

local function pieceKey(modelId: string, name: string): string
	return `model:{modelId}:{name}`
end

-- The original of a kit piece (clone it), or nil if it isn't uploaded or didn't
-- load in time. World.MeshKit and World.VillageMeshes place the copies.
function MeshAssets.kitPiece(name: string, kitName: string?): MeshPart?
	local modelId = KITS[kitName or "Refinery"][name]
	if modelId == nil then
		return nil
	end
	return cache[pieceKey(modelId, name)] or nil
end

-- The same for a piece of the nature kit. World.NatureKit places the copies.
function MeshAssets.naturePiece(name: string): MeshPart?
	return MeshAssets.kitPiece(name, "Nature")
end

-- How many kit pieces are still to load, and when the last one arrived.
local kitLeft = 0
local kitMoved = 0

-- Loads one kit file and keeps each of `names` from it. Pieces it doesn't hold
-- stay missing, so they get plain stand-ins.
local function loadKitFile(modelId: string, names: { string })
	local ok, container = pcall(function(): Instance
		return InsertService:LoadAsset(tonumber(modelId) :: number)
	end)
	if not ok then
		warn(`[MeshAssets] Could not load kit file {modelId}: {container}. Using plain stand-ins instead.`)
		for _, name in names do
			cache[pieceKey(modelId, name)] = false
		end
		return
	end
	-- Find every piece before taking any out, so the file still looks the way
	-- the importer made it. A file that holds one piece on its own (an older
	-- upload) may name it anything; a file shared by several pieces may not.
	local found: { [string]: MeshPart } = {}
	local missing: { string } = {}
	for _, name in names do
		local part = findPiece(container, name, #names > 1)
		if part then
			found[name] = part
		else
			table.insert(missing, name)
		end
	end
	for _, name in names do
		local part = found[name]
		if part then
			part.Parent = nil
		end
		cache[pieceKey(modelId, name)] = part or false
	end
	container:Destroy()
	if #missing > 0 then
		warn(`[MeshAssets] Kit file {modelId} has no piece called {table.concat(missing, ", ")}.`)
	end
end

-- Starts loading every kit file and returns at once. Each file is asked for
-- once, however many pieces it holds, and a few load side by side, so Roblox
-- isn't asked for hundreds in the same moment.
function MeshAssets.startKit()
	local byFile: { [string]: { string } } = {}
	local waiting: { string } = {}
	local total = 0
	for _, pieces in KITS do
		for name, modelId in pieces do
			local names = byFile[modelId]
			if names == nil then
				names = {}
				byFile[modelId] = names
				table.insert(waiting, modelId)
			end
			table.insert(names, name)
			total += 1
		end
	end
	kitLeft = total
	kitMoved = os.clock()
	for _ = 1, KIT_LOADERS do
		task.spawn(function()
			while true do
				local modelId = table.remove(waiting)
				if modelId == nil then
					return
				end
				local names = byFile[modelId]
				loadKitFile(modelId, names)
				kitLeft -= #names
				kitMoved = os.clock()
			end
		end)
	end
end

-- Waits for the kits. Gives up on the rest after Config.Refinery.MeshWait seconds,
-- or sooner when nothing has arrived for a while. Call this before placing pieces.
function MeshAssets.waitForKit()
	local giveUpAt = os.clock() + Config.Refinery.MeshWait
	while kitLeft > 0 and os.clock() < giveUpAt and os.clock() - kitMoved < Config.Refinery.MeshStall do
		task.wait()
	end
	if kitLeft > 0 then
		warn(`[MeshAssets] {kitLeft} mesh pieces were too slow to load. Using plain stand-ins for them.`)
	end
end

-- Load every mesh in the background at startup so the first meteor or
-- pickaxe doesn't wait.
function MeshAssets.init()
	local giant = MeshAssets.giant()
	if giant then
		task.spawn(template, giant)
	end
	for _, entry in MeshAssets.meteors() do
		task.spawn(template, entry)
	end
	for id in Config.Pickaxes do
		local entry = MeshAssets.pickaxe(id)
		if entry then
			task.spawn(template, entry)
		end
	end
	for level in Config.Upgrades.Backpack.Levels do
		local entry = MeshAssets.backpack(level)
		if entry then
			task.spawn(template, entry)
		end
	end
end

return MeshAssets
