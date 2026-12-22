--!strict
--[[
	PickaxeService: puts the equipped pickaxe in the character's right hand.

	The pickaxe is a model built from parts (no free models), colored from
	Config.Pickaxes. Each tier has its own design: Rusty is chipped and patched,
	Iron has a wrapped grip and collar, Crystal grows glowing spikes, and Plasma
	has a glowing core that throws sparks. The others (KIT_LOOKS) are modeled in
	scripts/make-village-kit.py. The pickaxe is welded to the hand, so it never shows up in the
	backpack hotbar and can't be dropped. It is rebuilt when the player
	respawns or equips a different pickaxe.

	The swing itself is played by every client (EffectsController) when the
	character's "Swings" attribute goes up (MiningService bumps it on a hit).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Pickaxes = require(ReplicatedStorage.Shared.Pickaxes)
local Config = require(ReplicatedStorage.Shared.Config)
local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local SkinFinish = require(ReplicatedStorage.Shared.SkinFinish)
local MeshAssets = require(script.Parent.MeshAssets)
local VillageMeshes = require(script.Parent.Parent.World.VillageMeshes)

local PickaxeService = {}

local MODEL_NAME = "PickaxeModel"

local function makePart(name: string, size: Vector3, color: Color3, material: Enum.Material, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.Anchored = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function weld(a: BasePart, b: BasePart, c0: CFrame): Weld
	local w = Instance.new("Weld")
	w.Part0 = a
	w.Part1 = b
	w.C0 = c0
	w.Parent = b
	return w
end

-- Every part of the pickaxe is welded to the handle. Offsets are in the
-- handle's space: the handle runs along Y, and the head sits on top running
-- along Z, so the two picks point forward and back.
type Builder = {
	model: Model,
	handle: Part,
	head: Part,
	add: (
		name: string,
		size: Vector3,
		color: Color3,
		material: Enum.Material,
		offset: CFrame,
		shape: Enum.PartType?
	) -> Part,
}

local WOOD = Color3.fromRGB(110, 75, 45)
local DARK_WOOD = Color3.fromRGB(70, 45, 28)
local LEATHER = Color3.fromRGB(75, 50, 35)
local STEEL = Color3.fromRGB(85, 88, 96)

local function newBuilder(pickaxe: Config.PickaxeConfig, handleColor: Color3, handleMaterial: Enum.Material): Builder
	local model = Instance.new("Model")
	model.Name = MODEL_NAME
	model:SetAttribute("PickaxeId", pickaxe.Id)

	local handle = makePart("Handle", Vector3.new(0.3, 3.2, 0.3), handleColor, handleMaterial, model)
	model.PrimaryPart = handle

	local function add(
		name: string,
		size: Vector3,
		color: Color3,
		material: Enum.Material,
		offset: CFrame,
		shape: Enum.PartType?
	): Part
		local p = makePart(name, size, color, material, model)
		if shape then
			p.Shape = shape
		end
		weld(handle, p, offset)
		return p
	end

	-- The "PickHead" part must exist: clients aim hit effects and the swing
	-- trail from it. It must NOT be called "Head": the character already has a
	-- Head, and two parts with that name make the swing animation warn.
	local head =
		add("PickHead", Vector3.new(0.45, 0.45, 2.4), pickaxe.Color, Enum.Material.Metal, CFrame.new(0, 1.5, 0))
	return { model = model, handle = handle, head = head, add = add }
end

-- Two curved picks that grow out of the ends of the head and bend down
-- along an arc. Each segment sits at the middle of its slice of the arc and is
-- a little longer than the slice, so neighbors overlap and there are no gaps.
local function addPicks(b: Builder, color: Color3, material: Enum.Material, segments: number, thickness: number)
	local arcRadius = 1.6
	local arcAngle = math.rad(55)
	local startZ = 1.05 -- starts inside the end of the head
	for _, side in { -1, 1 } do
		for i = 1, segments do
			local a0 = (i - 1) / segments * arcAngle
			local a1 = i / segments * arcAngle
			local mid = (a0 + a1) / 2
			local z = side * (startZ + arcRadius * math.sin(mid))
			local y = 1.5 - arcRadius * (1 - math.cos(mid))
			local length = arcRadius * (a1 - a0) * 1.4 + 0.08
			local size = thickness * (1 - (i - 1) / segments * 0.6)
			b.add(
				"Tip",
				Vector3.new(size, size, length),
				color,
				material,
				CFrame.new(0, y, z) * CFrame.Angles(side * mid, 0, 0)
			)
		end
		-- A sharp point at the end.
		local z = side * (startZ + arcRadius * math.sin(arcAngle))
		local y = 1.5 - arcRadius * (1 - math.cos(arcAngle))
		local point = thickness * 0.3
		b.add(
			"Point",
			Vector3.new(point, point, 0.3),
			color,
			material,
			CFrame.new(0, y, z) * CFrame.Angles(side * arcAngle, 0, 0)
		)
	end
end

-- Rusty: chipped, patched, nails sticking out, a split handle.
local function buildRusty(pickaxe: Config.PickaxeConfig): Model
	local b = newBuilder(pickaxe, WOOD, Enum.Material.Wood)
	b.head.Material = Enum.Material.CorrodedMetal
	addPicks(b, pickaxe.Color, Enum.Material.CorrodedMetal, 3, 0.4)
	-- Chips knocked out of the head: darker wedges on the edges.
	local rust = Color3.fromRGB(120, 70, 40)
	for i, z in { -0.7, 0.2, 0.9 } do
		b.add(
			"Chip",
			Vector3.new(0.47, 0.12, 0.25),
			rust,
			Enum.Material.CorrodedMetal,
			CFrame.new(0, 1.5 + (if i % 2 == 0 then 0.18 else -0.18), z) * CFrame.Angles(0, 0, math.rad(20 * i))
		)
	end
	-- A rope lashing where the head meets the handle.
	for i = 0, 2 do
		b.add(
			"Rope",
			Vector3.new(0.36, 0.08, 0.36),
			Color3.fromRGB(180, 150, 100),
			Enum.Material.Fabric,
			CFrame.new(0, 1.15 - i * 0.12, 0) * CFrame.Angles(0, math.rad(25 * i), 0)
		)
	end
	-- A crack in the handle, patched with a nail.
	b.add("Crack", Vector3.new(0.05, 0.7, 0.31), DARK_WOOD, Enum.Material.Wood, CFrame.new(0.06, 0.2, 0))
	b.add(
		"Nail",
		Vector3.new(0.06, 0.45, 0.06),
		STEEL,
		Enum.Material.Metal,
		CFrame.new(0, 0.3, 0.12) * CFrame.Angles(math.rad(80), 0, 0)
	)
	return b.model
end

-- Iron: clean steel head, a wrapped leather grip and a metal collar.
local function buildIron(pickaxe: Config.PickaxeConfig): Model
	local b = newBuilder(pickaxe, DARK_WOOD, Enum.Material.Wood)
	b.head.Size = Vector3.new(0.5, 0.5, 2.4)
	addPicks(b, pickaxe.Color, Enum.Material.Metal, 4, 0.45)
	-- Collar: a steel block hugging the handle under the head, with rivets.
	b.add("Collar", Vector3.new(0.5, 0.55, 0.62), STEEL, Enum.Material.DiamondPlate, CFrame.new(0, 1.2, 0))
	for _, x in { -0.26, 0.26 } do
		for _, z in { -0.2, 0.2 } do
			b.add(
				"Rivet",
				Vector3.new(0.1, 0.1, 0.1),
				Color3.fromRGB(210, 210, 215),
				Enum.Material.Metal,
				CFrame.new(x, 1.2, z),
				Enum.PartType.Ball
			)
		end
	end
	-- Leather wrap: angled bands down the lower half of the handle.
	for i = 0, 6 do
		b.add(
			"Wrap",
			Vector3.new(0.35, 0.1, 0.35),
			if i % 2 == 0 then LEATHER else Color3.fromRGB(95, 65, 45),
			Enum.Material.Leather,
			CFrame.new(0, -0.5 - i * 0.15, 0) * CFrame.Angles(math.rad(12), math.rad(45), 0)
		)
	end
	b.add("Pommel", Vector3.new(0.42, 0.2, 0.42), STEEL, Enum.Material.Metal, CFrame.new(0, -1.62, 0))
	return b.model
end

-- Crystal: a dark grip, the head grown from crystal spikes that glow.
local function buildCrystal(pickaxe: Config.PickaxeConfig): Model
	local b = newBuilder(pickaxe, Color3.fromRGB(40, 45, 70), Enum.Material.Slate)
	b.head.Material = Enum.Material.Glass
	b.head.Transparency = 0.15
	b.head.Reflectance = 0.2
	addPicks(b, pickaxe.Color, Enum.Material.Glass, 4, 0.45)
	-- Spikes jutting up and out of the head.
	local random = Random.new(7)
	for i = 1, 7 do
		local z = -1.0 + (i - 1) * (2.0 / 6)
		local height = random:NextNumber(0.4, 0.9)
		local spike = b.add(
			"Spike",
			Vector3.new(0.18, height, 0.18),
			pickaxe.Color:Lerp(Color3.new(1, 1, 1), random:NextNumber(0, 0.4)),
			Enum.Material.Neon,
			CFrame.new(0, 1.7 + height / 2 - 0.1, z)
				* CFrame.Angles(random:NextNumber(-0.5, 0.5), 0, random:NextNumber(-0.4, 0.4))
		)
		spike.Transparency = 0.1
	end
	-- Crystal shards set into the handle.
	for i = 0, 2 do
		b.add(
			"Shard",
			Vector3.new(0.12, 0.3, 0.12),
			pickaxe.Color,
			Enum.Material.Neon,
			CFrame.new(0.17, 0.6 - i * 0.6, 0) * CFrame.Angles(0, 0, math.rad(25))
		)
	end
	b.add(
		"Gem",
		Vector3.new(0.4, 0.4, 0.4),
		pickaxe.Color,
		Enum.Material.Neon,
		CFrame.new(0, -1.7, 0) * CFrame.Angles(math.rad(45), 0, math.rad(45))
	)
	local light = Instance.new("PointLight")
	light.Color = pickaxe.Color
	light.Range = 7
	light.Brightness = 1.5
	light.Parent = b.head
	return b.model
end

-- Plasma: a metal frame around a glowing core, with sparks and energy rings.
local function buildPlasma(pickaxe: Config.PickaxeConfig): Model
	local b = newBuilder(pickaxe, Color3.fromRGB(30, 30, 38), Enum.Material.Metal)
	b.head.Material = Enum.Material.Neon
	b.head.Size = Vector3.new(0.3, 0.3, 2.3)
	-- Frame rails above and below the glowing core.
	for _, y in { 0.24, -0.24 } do
		b.add("Rail", Vector3.new(0.4, 0.12, 2.5), STEEL, Enum.Material.Metal, CFrame.new(0, 1.5 + y, 0))
	end
	addPicks(b, Color3.fromRGB(60, 60, 75), Enum.Material.Metal, 4, 0.42)
	-- Neon edges on the picks.
	for _, side in { -1, 1 } do
		b.add(
			"Edge",
			Vector3.new(0.12, 0.12, 0.8),
			pickaxe.Color,
			Enum.Material.Neon,
			CFrame.new(0, 1.15, side * 1.85) * CFrame.Angles(side * math.rad(40), 0, 0)
		)
	end
	-- The core: a glowing ball in the middle of the head.
	local core = b.add(
		"Core",
		Vector3.new(0.55, 0.55, 0.55),
		pickaxe.Color:Lerp(Color3.new(1, 1, 1), 0.35),
		Enum.Material.Neon,
		CFrame.new(0, 1.5, 0),
		Enum.PartType.Ball
	)
	-- Energy rings down the handle.
	for i = 0, 3 do
		b.add(
			"Ring",
			Vector3.new(0.1, 0.42, 0.42),
			pickaxe.Color,
			Enum.Material.Neon,
			CFrame.new(0, 0.6 - i * 0.6, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Enum.PartType.Cylinder
		)
	end
	b.add("Pommel", Vector3.new(0.45, 0.3, 0.45), STEEL, Enum.Material.DiamondPlate, CFrame.new(0, -1.7, 0))

	local light = Instance.new("PointLight")
	light.Color = pickaxe.Color
	light.Range = 9
	light.Brightness = 2
	light.Parent = core

	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "Sparks"
	sparks.Texture = "rbxasset://textures/particles/fire_sparks_main.dds"
	sparks.Color = ColorSequence.new(pickaxe.Color, Color3.new(1, 1, 1))
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new(0.25, 0)
	sparks.Lifetime = NumberRange.new(0.2, 0.45)
	sparks.Rate = 18
	sparks.Speed = NumberRange.new(2, 5)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Parent = core
	return b.model
end

-- Pickaxes modeled in three pieces ("<Id>PickGrip", "...Head" and "...Glow"), with
-- the color and material of each.
type KitLook = {
	Grip: Color3,
	GripMaterial: Enum.Material,
	Head: Color3,
	HeadMaterial: Enum.Material,
	Glow: Color3,
	GlowMaterial: Enum.Material,
	Light: number?, -- how far it lights its surroundings, in studs
	Sparks: number?, -- particles per second
}

local KIT_LOOKS: { [string]: KitLook } = {
	Steel = {
		Grip = DARK_WOOD,
		GripMaterial = Enum.Material.Wood,
		Head = Color3.fromRGB(116, 134, 158),
		HeadMaterial = Enum.Material.Metal,
		Glow = Color3.fromRGB(196, 158, 92),
		GlowMaterial = Enum.Material.Metal,
	},
	Obsidian = {
		Grip = Color3.fromRGB(74, 58, 62),
		GripMaterial = Enum.Material.Wood,
		Head = Color3.fromRGB(34, 26, 46),
		HeadMaterial = Enum.Material.Glacier,
		Glow = Color3.fromRGB(150, 90, 235),
		GlowMaterial = Enum.Material.Neon,
		Light = 6,
	},
	Magma = {
		Grip = Color3.fromRGB(58, 46, 44),
		GripMaterial = Enum.Material.Basalt,
		Head = Color3.fromRGB(52, 42, 42),
		HeadMaterial = Enum.Material.Basalt,
		Glow = Color3.fromRGB(255, 104, 30),
		GlowMaterial = Enum.Material.Neon,
		Light = 9,
		Sparks = 12,
	},
	Frost = {
		Grip = Color3.fromRGB(70, 96, 128),
		GripMaterial = Enum.Material.Metal,
		Head = Color3.fromRGB(150, 212, 240),
		HeadMaterial = Enum.Material.Ice,
		Glow = Color3.fromRGB(232, 250, 255),
		GlowMaterial = Enum.Material.Neon,
		Light = 9,
		Sparks = 8,
	},
	Void = {
		Grip = Color3.fromRGB(40, 34, 58),
		GripMaterial = Enum.Material.Metal,
		Head = Color3.fromRGB(46, 32, 84),
		HeadMaterial = Enum.Material.Metal,
		Glow = Color3.fromRGB(160, 96, 255),
		GlowMaterial = Enum.Material.Neon,
		Light = 11,
		Sparks = 16,
	},
	Starforged = {
		Grip = Color3.fromRGB(44, 52, 88),
		GripMaterial = Enum.Material.Metal,
		Head = Color3.fromRGB(226, 172, 74),
		HeadMaterial = Enum.Material.Metal,
		Glow = Color3.fromRGB(255, 240, 190),
		GlowMaterial = Enum.Material.Neon,
		Light = 13,
		Sparks = 22,
	},
}

local function buildKitPickaxe(pickaxe: Config.PickaxeConfig, look: KitLook): Model
	local b = newBuilder(pickaxe, look.Grip, look.GripMaterial)
	local ready = true
	for _, name in { "Grip", "Head", "Glow" } do
		ready = ready and VillageMeshes.has(`{pickaxe.Id}Pick{name}`)
	end
	if ready then
		-- The plain handle and head stay, unseen, for the grip and the hit effects.
		b.handle.Transparency = 1
		b.head.Transparency = 1
		local function add(name: string, color: Color3, material: Enum.Material)
			local mesh =
				VillageMeshes.place(b.model, `{pickaxe.Id}Pick{name}`, b.handle.CFrame, color, material, Vector3.one)
			if mesh then
				mesh.Name = "Mesh" .. name
				mesh.Massless = true
				weld(b.handle, mesh, b.handle.CFrame:ToObjectSpace(mesh.CFrame))
				mesh.Anchored = false
			end
		end
		add("Grip", look.Grip, look.GripMaterial)
		add("Head", look.Head, look.HeadMaterial)
		add("Glow", look.Glow, look.GlowMaterial)
	else
		b.head.Color = look.Head
		b.head.Material = look.HeadMaterial
		addPicks(b, look.Head, look.HeadMaterial, 4, 0.46)
		for _, side in { -1, 1 } do
			b.add(
				"Edge",
				Vector3.new(0.5, 0.12, 0.9),
				look.Glow,
				look.GlowMaterial,
				CFrame.new(0, 1.42, side * 0.75) * CFrame.Angles(side * 0.1, 0, 0)
			)
		end
		b.add("Pommel", Vector3.new(0.42, 0.24, 0.42), look.Glow, look.GlowMaterial, CFrame.new(0, -1.66, 0))
	end
	if look.Light then
		local light = Instance.new("PointLight")
		light.Color = look.Glow
		light.Range = look.Light
		light.Brightness = 1.6
		light.Parent = b.head
	end
	if look.Sparks then
		local sparks = Instance.new("ParticleEmitter")
		sparks.Name = "Sparks"
		sparks.Texture = "rbxasset://textures/particles/fire_sparks_main.dds"
		sparks.Color = ColorSequence.new(look.Glow, Color3.new(1, 1, 1))
		sparks.LightEmission = 1
		sparks.Size = NumberSequence.new(0.22, 0)
		sparks.Lifetime = NumberRange.new(0.3, 0.6)
		sparks.Rate = look.Sparks
		sparks.Speed = NumberRange.new(1, 3)
		sparks.SpreadAngle = Vector2.new(180, 180)
		sparks.Parent = b.head
	end
	return b.model
end

local BUILDERS: { [string]: (Config.PickaxeConfig) -> Model } = {
	Starter = buildRusty,
	Iron = buildIron,
	Crystal = buildCrystal,
	Plasma = buildPlasma,
}

-- Shrinks a finished pickaxe so it fits the character. Every part is welded
-- to the handle, so scaling sizes and weld offsets scales the whole design.
local function scaleModel(model: Model, factor: number)
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			item.Size *= factor
		elseif item:IsA("Weld") then
			item.C0 = CFrame.new(item.C0.Position * factor) * item.C0.Rotation
			item.C1 = CFrame.new(item.C1.Position * factor) * item.C1.Rotation
		elseif item:IsA("PointLight") then
			item.Range *= factor
		elseif item:IsA("ParticleEmitter") then
			item.Speed = NumberRange.new(item.Speed.Min * factor, item.Speed.Max * factor)
		end
	end
end

-- Builds a pickaxe from Noah's mesh, if one is set (see MeshAssets). The
-- Handle and Head stay as invisible parts so the grip and the hit effects
-- work the same as the part-built pickaxes.
local function buildMeshPickaxe(pickaxe: Config.PickaxeConfig): Model?
	local entry = MeshAssets.pickaxe(pickaxe.Id)
	if entry == nil then
		return nil
	end
	local mesh = MeshAssets.make(entry, Config.Meshes.PickaxeLength)
	if mesh == nil then
		return nil
	end
	local b = newBuilder(pickaxe, WOOD, Enum.Material.Wood)
	b.handle.Transparency = 1
	b.head.Transparency = 1
	mesh.Name = "Mesh"
	mesh.CanQuery = false
	mesh.Parent = b.model
	-- Stand the mesh on the bottom of the handle.
	local rotation = entry.Rotation or Vector3.zero
	local turn = CFrame.Angles(math.rad(rotation.X), math.rad(rotation.Y), math.rad(rotation.Z))
	local height = (turn:VectorToWorldSpace(mesh.Size)).Y
	weld(b.handle, mesh, CFrame.new(0, -b.handle.Size.Y / 2 + math.abs(height) / 2, 0) * turn)
	return b.model
end

local function buildPickaxe(pickaxe: Config.PickaxeConfig): Model
	local meshModel = buildMeshPickaxe(pickaxe)
	if meshModel then
		scaleModel(meshModel, Config.PickaxeScale)
		return meshModel
	end
	local look = KIT_LOOKS[pickaxe.Id]
	if look then
		local model = buildKitPickaxe(pickaxe, look)
		scaleModel(model, Config.PickaxeScale)
		return model
	end
	local builder = BUILDERS[pickaxe.Id]
	if builder then
		local model = builder(pickaxe)
		scaleModel(model, Config.PickaxeScale)
		return model
	end
	-- Fallback for any future pickaxe without its own design yet.
	local b = newBuilder(pickaxe, WOOD, Enum.Material.Wood)
	addPicks(b, pickaxe.Color, Enum.Material.Metal, 3, 0.4)
	scaleModel(b.model, Config.PickaxeScale)
	return b.model
end

-- Skins --------------------------------------------------------------------------
-- One copy of every pickaxe someone has held this session, ready for
-- a skin. The Skin Stall screen uses these too, so they are kept in ReplicatedStorage.

local skinModels = Instance.new("Folder")
skinModels.Name = "SkinModels"
local preparing: { [string]: boolean } = {}

-- Swaps the painted mesh for the same pickaxe in three pieces, which can be colored
-- one by one. Leaves the model alone if the pieces aren't uploaded.
local function useSkinPieces(model: Model, pickaxeId: string)
	local whole = model:FindFirstChild("Mesh")
	local hold = whole and whole:FindFirstChildOfClass("Weld")
	local entries = MeshAssets.skinPieces(pickaxeId)
	if whole == nil or not whole:IsA("MeshPart") or hold == nil or entries == nil then
		return
	end
	local pieces: { MeshPart } = {}
	for name, entry in entries do
		local piece = MeshAssets.make(entry, 1)
		if piece == nil then
			return
		end
		MeshAssets.clearTexture(piece)
		piece.Name = "Mesh" .. name
		piece.Size = whole.Size -- every piece is cut to fill the same box as the whole
		piece.CanQuery = false
		table.insert(pieces, piece)
	end
	for _, piece in pieces do
		piece.Parent = model
		weld(model.PrimaryPart :: BasePart, piece, hold.C0)
	end
	whole:Destroy()
end

-- Waits for the meshes to load the first time.
local function skinnable(pickaxe: Config.PickaxeConfig): Model
	while preparing[pickaxe.Id] do
		task.wait()
	end
	local ready = skinModels:FindFirstChild(pickaxe.Id)
	if ready and ready:IsA("Model") then
		return ready
	end
	preparing[pickaxe.Id] = true
	local ok, result = pcall(function(): Model
		local model = buildPickaxe(pickaxe)
		useSkinPieces(model, pickaxe.Id)
		return model
	end)
	preparing[pickaxe.Id] = nil
	if not ok then
		error(result)
	end
	local model = result :: Model
	model.Name = pickaxe.Id
	model.Parent = skinModels
	return model
end

local function buildSkinned(pickaxe: Config.PickaxeConfig, skin: Cosmetics.Skin?): Model
	if skin == nil then
		return buildPickaxe(pickaxe)
	end
	local model = skinnable(pickaxe):Clone()
	model.Name = MODEL_NAME
	SkinFinish.apply(model, skin)
	-- Clients add the ornaments (see SkinController). They wait for all of these parts.
	local pieces = 0
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			pieces += 1
		end
	end
	model:SetAttribute("Pieces", pieces)
	model:SetAttribute("SkinId", skin.Id)
	CollectionService:AddTag(model, "SkinnedPickaxe")
	return model
end

-- A copy of a pickaxe to show off in the shop. `scale` 1 = the size players
-- hold. It hangs upright, centered on `cframe`. Waits for its mesh to load.
function PickaxeService.display(
	pickaxe: Config.PickaxeConfig,
	scale: number,
	cframe: CFrame,
	skin: Cosmetics.Skin?
): Model
	local model = buildSkinned(pickaxe, skin)
	model.Name = "Display" .. pickaxe.Id
	scaleModel(model, scale)
	model:SetAttribute("DisplayScale", scale) -- so a copy can go back to the size players hold
	local handle = model.PrimaryPart :: BasePart
	handle.Anchored = true -- everything else is welded to the handle
	handle.CFrame = cframe
	return model
end

local function getHand(character: Model): BasePart?
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if hand and hand:IsA("BasePart") then
		return hand
	end
	return nil
end

-- Held upright in the fist, head forward. The weld is named "Grip" so clients can
-- find it to play the swing.
local function putInHand(model: Model, character: Model, hand: BasePart)
	-- The offset shrinks with the pickaxe so the fist still holds the grip.
	local gripOffset = Vector3.new(0, -0.3, -0.9 * Config.PickaxeScale)
	local grip = weld(hand, model.PrimaryPart :: BasePart, CFrame.new(gripOffset) * CFrame.Angles(math.rad(-90), 0, 0))
	grip.Name = "Grip"
	model.Parent = character
end

-- Gives a pickaxe to a character that isn't a player's, for the trailer mode.
function PickaxeService.giveTo(character: Model, pickaxe: Config.PickaxeConfig)
	local hand = getHand(character)
	if hand then
		putInHand(buildSkinned(pickaxe, nil), character, hand)
	end
end

local function equipVisual(player: Player)
	local character = player.Character
	if character == nil then
		return
	end
	local hand = getHand(character)
	local equipped = player:GetAttribute("EquippedPickaxe")
	local pickaxe = if typeof(equipped) == "string" then Pickaxes.get(equipped) else nil
	if hand == nil or pickaxe == nil then
		return
	end
	local worn = player:GetAttribute("WornSkin")
	local skin = if typeof(worn) == "string" then Cosmetics.skin(worn) else nil
	local skinId = if skin then skin.Id else ""

	local old = character:FindFirstChild(MODEL_NAME)
	if old then
		if old:GetAttribute("PickaxeId") == pickaxe.Id and old:GetAttribute("SkinId") == skinId then
			return
		end
		old:Destroy()
	end

	local model = buildSkinned(pickaxe, skin)
	-- Loading the mesh can take a moment. Meanwhile the player may have switched
	-- again, respawned, or been given this same pickaxe by another call.
	if
		player.Character ~= character
		or player:GetAttribute("EquippedPickaxe") ~= pickaxe.Id
		or player:GetAttribute("WornSkin") ~= worn
		or character:FindFirstChild(MODEL_NAME)
	then
		model:Destroy()
		return
	end
	model:SetAttribute("SkinId", skinId)
	putInHand(model, character, hand)
	skinnable(pickaxe) -- so the Skin Stall can show it
end

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(function(character)
		-- Wait for the body parts to exist before attaching.
		character:WaitForChild("Humanoid")
		local hand = character:WaitForChild("RightHand", 5) or character:FindFirstChild("Right Arm")
		if hand then
			equipVisual(player)
		end
	end)
	for _, name in { "EquippedPickaxe", "WornSkin" } do
		player:GetAttributeChangedSignal(name):Connect(function()
			equipVisual(player)
		end)
	end
	if player.Character then
		equipVisual(player)
	end
end

function PickaxeService.init()
	skinModels.Parent = ReplicatedStorage
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
end

return PickaxeService
