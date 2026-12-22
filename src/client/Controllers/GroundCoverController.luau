--!strict
--[[
	GroundCoverController: small details on the ground right around you (grass
	tufts, wildflowers, pebbles, twigs, toadstools, dry scrub), on this device
	only. The ground is split into squares; each square always grows the same
	thing, and squares come and go as you walk. That way the whole map looks
	detailed, but only a small circle of it exists at any time. The first planet
	has its own things (growPlanet).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Planet = require(ReplicatedStorage.Shared.Planet)
local PlotSpots = require(ReplicatedStorage.Shared.PlotSpots)
local NatureController = require(script.Parent.NatureController)
local NatureMeshes = require(script.Parent.Parent.NatureMeshes)

local GroundCoverController = {}

local SQUARE = 6 -- studs
local M = Enum.Material
local BLACK = Color3.new(0, 0, 0)

type Patch = { X: number, Z: number, Y: number, Model: Model? }

local patches: { [string]: Patch } = {}
local folder: Folder

local ray = RaycastParams.new()
ray.FilterType = Enum.RaycastFilterType.Include

local function castDown(x: number, z: number, nearY: number): RaycastResult?
	ray.FilterDescendantsInstances = { Workspace.Terrain }
	return Workspace:Raycast(Vector3.new(x, nearY + 50, z), Vector3.yAxis * -120, ray)
end

-- True where something is built over this spot: a floor, a button, a roof, a rock.
-- Nothing grows there. Only looks as high as a room, so bridges and beams high up don't count.
local ROOM = Vector3.new(3, 13, 3)
local built = OverlapParams.new()
built.FilterType = Enum.RaycastFilterType.Include
built.MaxParts = 1

local function isCovered(x: number, y: number, z: number): boolean
	return #Workspace:GetPartBoundsInBox(CFrame.new(x, y + ROOM.Y / 2 - 0.5, z), ROOM, built) > 0
end

-- The map and the player's own rocket site. Looked up again now and then, because
-- they load late.
local function findBuilt()
	local places: { Instance } = {}
	for _, name in { "Map", "MyRocket" } do
		local place = Workspace:FindFirstChild(name)
		if place then
			table.insert(places, place)
		end
	end
	built.FilterDescendantsInstances = places
end

local function bit(
	parent: Instance,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
)
	local p = Instance.new("Part")
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material
	p.Shape = shape or Enum.PartType.Block
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = parent
end

local function tuft(parent: Instance, at: CFrame, random: Random, color: Color3, tall: number)
	for k = 1, 4 do
		local height = tall * random:NextNumber(0.7, 1.2)
		local blade = at
			* CFrame.Angles(0, k * 1.6 + random:NextNumber(0, 0.7), 0)
			* CFrame.new(0, 0, 0.2)
			* CFrame.Angles(random:NextNumber(0.15, 0.5), 0, 0)
			* CFrame.new(0, height / 2 - 0.15, 0)
		bit(parent, Vector3.new(0.22, height, 0.06), blade, color:Lerp(BLACK, random:NextNumber(0, 0.2)), M.Grass)
	end
end

local FLOWERS = {
	Color3.fromRGB(255, 220, 90),
	Color3.fromRGB(245, 245, 255),
	Color3.fromRGB(255, 140, 175),
	Color3.fromRGB(165, 135, 255),
	Color3.fromRGB(110, 170, 255),
}

local function flowers(parent: Instance, at: CFrame, random: Random)
	local color = FLOWERS[random:NextInteger(1, #FLOWERS)]
	for _ = 1, 3 do
		local height = random:NextNumber(0.7, 1.3)
		local spot = at * CFrame.new(random:NextNumber(-1, 1), 0, random:NextNumber(-1, 1))
		bit(
			parent,
			Vector3.new(0.09, height, 0.09),
			spot * CFrame.new(0, height / 2, 0),
			Color3.fromRGB(76, 134, 58),
			M.Grass
		)
		bit(parent, Vector3.new(0.5, 0.14, 0.5), spot * CFrame.new(0, height, 0), color, M.SmoothPlastic)
		bit(
			parent,
			Vector3.one * 0.2,
			spot * CFrame.new(0, height + 0.07, 0),
			Color3.fromRGB(250, 200, 70),
			M.SmoothPlastic,
			Enum.PartType.Ball
		)
	end
end

local function pebbles(parent: Instance, at: CFrame, random: Random, color: Color3)
	for _ = 1, random:NextInteger(1, 3) do
		local size = random:NextNumber(0.3, 0.95)
		bit(
			parent,
			Vector3.new(size * 1.3, size * 0.7, size),
			at
				* CFrame.new(random:NextNumber(-1.4, 1.4), size * 0.15, random:NextNumber(-1.4, 1.4))
				* CFrame.Angles(0, size * 9, 0.1),
			color:Lerp(BLACK, random:NextNumber(0, 0.25)),
			M.Slate
		)
	end
end

local function twig(parent: Instance, at: CFrame, random: Random)
	local length = random:NextNumber(1.5, 3)
	local brown = Color3.fromRGB(104, 78, 54)
	bit(parent, Vector3.new(length, 0.16, 0.16), at * CFrame.new(0, 0.1, 0), brown, M.Wood)
	bit(
		parent,
		Vector3.new(length * 0.4, 0.12, 0.12),
		at * CFrame.new(length * 0.2, 0.12, 0.25) * CFrame.Angles(0, 0.7, 0),
		brown,
		M.Wood
	)
end

local function toadstools(parent: Instance, at: CFrame, random: Random)
	for _ = 1, 3 do
		local size = random:NextNumber(0.35, 0.7)
		local spot = at * CFrame.new(random:NextNumber(-0.8, 0.8), 0, random:NextNumber(-0.8, 0.8))
		bit(
			parent,
			Vector3.new(size * 0.35, size, size * 0.35),
			spot * CFrame.new(0, size * 0.4, 0),
			Color3.fromRGB(238, 230, 212),
			M.SmoothPlastic
		)
		bit(
			parent,
			Vector3.new(size, size * 0.4, size),
			spot * CFrame.new(0, size * 0.95, 0),
			Color3.fromRGB(196, 74, 54),
			M.SmoothPlastic
		)
	end
end

-- Flower fields: big patches of the meadows where one flower grows everywhere.
type Field = { Petal: Color3, Tall: number, Spike: boolean }
local FIELDS: { Field } = {
	{ Petal = Color3.fromRGB(150, 112, 220), Tall = 2.1, Spike = true }, -- lavender
	{ Petal = Color3.fromRGB(226, 64, 48), Tall = 1.6, Spike = false }, -- poppies
	{ Petal = Color3.fromRGB(250, 206, 70), Tall = 1.7, Spike = false }, -- buttercups
	{ Petal = Color3.fromRGB(96, 140, 236), Tall = 1.8, Spike = true }, -- bluebells
}

local function fieldAt(x: number, z: number): Field?
	if math.noise(x / 80, z / 80, 3.3) < 0.2 then
		return nil
	end
	-- Changes slowly over the map, so a field keeps one kind of flower.
	local pick = math.noise(x / 260, z / 260, 9.1) + 0.5
	return FIELDS[math.clamp(math.floor(pick * #FIELDS) + 1, 1, #FIELDS)]
end

local function fieldFlowers(parent: Instance, at: CFrame, random: Random, field: Field)
	local green = Color3.fromRGB(84, 138, 62)
	for _ = 1, 5 do
		local height = field.Tall * random:NextNumber(0.75, 1.2)
		local spot = at
			* CFrame.new(random:NextNumber(-3, 3), 0, random:NextNumber(-3, 3))
			* CFrame.Angles(random:NextNumber(-0.12, 0.12), 0, random:NextNumber(-0.12, 0.12))
		local petal = field.Petal:Lerp(Color3.new(1, 1, 1), random:NextNumber(0, 0.22))
		bit(parent, Vector3.new(0.1, height, 0.1), spot * CFrame.new(0, height / 2, 0), green, M.Grass)
		if field.Spike then
			local bloom = Vector3.new(0.3, height * 0.5, 0.3)
			bit(parent, bloom, spot * CFrame.new(0, height * 0.85, 0), petal, M.SmoothPlastic)
		else
			bit(parent, Vector3.new(0.7, 0.2, 0.7), spot * CFrame.new(0, height, 0), petal, M.SmoothPlastic)
		end
	end
end

-- The mesh version of a square. Same idea as grow() below, with real shapes.
local GREENS = { Color3.fromRGB(86, 108, 52), Color3.fromRGB(104, 118, 58), Color3.fromRGB(72, 94, 46) }
local HEARTS = Color3.fromRGB(214, 168, 60)

local function meshGrass(parent: Instance, at: CFrame, random: Random, piece: string, size: number, dry: boolean)
	local color = if dry then Color3.fromRGB(150, 132, 84) else GREENS[random:NextInteger(1, #GREENS)]
	NatureMeshes.place(parent, piece, at, size * random:NextNumber(0.8, 1.3), color, M.Grass)
end

local function meshFlowers(parent: Instance, at: CFrame, random: Random, petal: Color3, size: number)
	local kind = if random:NextNumber() < 0.5 then "Daisy" else "Poppy"
	NatureMeshes.place(parent, kind .. "Stems", at, size, Color3.fromRGB(86, 118, 56), M.Grass)
	NatureMeshes.place(parent, kind .. "Petals", at, size, petal, M.SmoothPlastic)
	NatureMeshes.place(parent, kind .. "Hearts", at, size, HEARTS, M.SmoothPlastic)
end

local function meshStones(parent: Instance, at: CFrame, random: Random, color: Color3, most: number)
	for _ = 1, random:NextInteger(1, most) do
		local spot = at
			* CFrame.new(random:NextNumber(-2.4, 2.4), -0.08, random:NextNumber(-2.4, 2.4))
			* CFrame.Angles(0, random:NextNumber(0, 6.28), 0)
		local shade = color:Lerp(BLACK, random:NextNumber(0, 0.3))
		-- Mostly small ones, now and then a bigger one.
		local size = 0.25 + random:NextNumber() ^ 3 * 0.95
		NatureMeshes.place(parent, "Stone" .. random:NextInteger(1, 2), spot, size, shade, M.Slate)
	end
end

-- Dead sticks, fallen leaves, clover and toadstools: what lies between the grass.
local LITTER = {
	Color3.fromRGB(122, 86, 48),
	Color3.fromRGB(98, 74, 46),
	Color3.fromRGB(146, 104, 50),
	Color3.fromRGB(112, 104, 52),
}

local function meshTwigs(parent: Instance, at: CFrame, random: Random)
	local bark = Color3.fromRGB(98, 80, 62):Lerp(BLACK, random:NextNumber(0, 0.35))
	local size = random:NextNumber(0.8, 1.25)
	if NatureMeshes.place(parent, "Twigs" .. random:NextInteger(1, 2), at, size, bark, M.Wood) == nil then
		twig(parent, at, random)
	end
end

local function meshLitter(parent: Instance, at: CFrame, random: Random, size: number)
	local color = LITTER[random:NextInteger(1, #LITTER)]:Lerp(BLACK, random:NextNumber(0, 0.2))
	NatureMeshes.place(parent, "Litter" .. random:NextInteger(1, 2), at, size, color, M.SmoothPlastic)
end

local function meshToadstools(parent: Instance, at: CFrame, random: Random)
	local kind = "Mushrooms" .. random:NextInteger(1, 2)
	local size = random:NextNumber(0.28, 0.45)
	-- Mostly brown ones; the red ones are the rare find.
	local cap = if random:NextNumber() < 0.25 then Color3.fromRGB(158, 46, 34) else Color3.fromRGB(142, 104, 70)
	if NatureMeshes.place(parent, kind .. "Caps", at, size, cap, M.SmoothPlastic) then
		NatureMeshes.place(parent, kind .. "Stems", at, size, Color3.fromRGB(214, 202, 180), M.SmoothPlastic)
	end
end

local function growMeshes(model: Model, at: CFrame, ground: Enum.Material, random: Random): boolean
	local roll = random:NextNumber()
	local function near(): CFrame
		return at
			* CFrame.new(random:NextNumber(-2.2, 2.2), 0, random:NextNumber(-2.2, 2.2))
			* CFrame.Angles(0, random:NextNumber(0, 6.28), 0)
	end
	local lush = ground == M.LeafyGrass
	if ground == M.Grass or lush then
		meshGrass(model, at, random, if roll < 0.35 then "Grass1" else "Grass2", 1.1, false)
		if roll < 0.45 then
			meshGrass(model, near(), random, "Grass3", 0.8, random:NextNumber() < 0.15)
		end
		local field = if lush then nil else fieldAt(at.X, at.Z)
		if field then
			for _ = 1, 2 do
				local petal = field.Petal:Lerp(Color3.new(1, 1, 1), random:NextNumber(0, 0.15))
				meshFlowers(model, near(), random, petal, field.Tall * 0.42)
			end
		elseif roll > 0.93 then
			meshFlowers(model, near(), random, FLOWERS[random:NextInteger(1, #FLOWERS)], 0.6)
		elseif roll > 0.85 then
			meshStones(model, at, random, Color3.fromRGB(134, 130, 122), 2)
		elseif lush and roll > 0.7 then
			NatureMeshes.place(model, "Fern1", near(), 0.8, GREENS[3], M.Grass)
		elseif lush and roll > 0.62 then
			meshTwigs(model, near(), random)
		end
		if lush and random:NextNumber() < 0.5 then
			meshLitter(model, near(), random, random:NextNumber(0.8, 1.2))
		elseif not lush and field == nil and random:NextNumber() < 0.22 then
			local green = GREENS[1]:Lerp(Color3.fromRGB(70, 116, 52), 0.6)
			NatureMeshes.place(model, "Clover" .. random:NextInteger(1, 2), near(), 1.2, green, M.Grass)
		end
	elseif ground == M.Mud then
		if roll < 0.3 then
			meshTwigs(model, near(), random)
		elseif roll < 0.6 then
			meshGrass(model, near(), random, "Grass2", 0.8, true)
		elseif roll < 0.72 then
			meshToadstools(model, near(), random)
		else
			meshStones(model, at, random, Color3.fromRGB(116, 110, 102), 3)
		end
		meshLitter(model, near(), random, random:NextNumber(0.7, 1.1))
	elseif ground == M.Sand or ground == M.Limestone or ground == M.Sandstone then
		if roll < 0.24 then
			meshGrass(model, near(), random, if roll < 0.08 then "Grass3" else "Grass1", 0.8, true)
		elseif roll < 0.6 then
			meshStones(model, at, random, Color3.fromRGB(178, 128, 94), 4)
		end
	elseif ground == M.Ground then
		-- Trails: stones trodden into the dirt, loose gravel, and weeds.
		if roll < 0.34 then
			local stone = Color3.fromRGB(142, 134, 122):Lerp(BLACK, random:NextNumber(0, 0.2))
			local sunk = at * CFrame.new(0, -0.06, 0)
			NatureMeshes.place(model, "Paving" .. random:NextInteger(1, 2), sunk, 0.8, stone, M.Slate)
		elseif roll < 0.8 then
			meshStones(model, at, random, Color3.fromRGB(140, 126, 108), 5)
		else
			meshGrass(model, near(), random, "Grass2", 0.6, random:NextNumber() < 0.5)
		end
	elseif ground == M.Rock or ground == M.Basalt then
		if roll < 0.5 then
			meshStones(model, at, random, Color3.fromRGB(118, 114, 108), 4)
		end
	else
		return false
	end
	return true
end

-- Grows whatever suits the ground here. Returns nil for a bare square.
local function grow(at: CFrame, ground: Enum.Material, random: Random): Model?
	local roll = random:NextNumber()
	local model = Instance.new("Model")
	model.Name = "Cover"
	if NatureMeshes.has("Grass1") then
		return if growMeshes(model, at, ground, random) then model else nil
	end
	local field = if ground == M.Grass then fieldAt(at.X, at.Z) else nil
	if field and roll < 0.92 then
		fieldFlowers(model, at, random, field)
	elseif ground == M.Grass then
		if roll < 0.5 then
			tuft(model, at, random, Color3.fromRGB(104, 160, 74), 1.5)
		elseif roll < 0.72 then
			flowers(model, at, random)
		elseif roll < 0.8 then
			pebbles(model, at, random, Color3.fromRGB(148, 144, 136))
		else
			return nil
		end
	elseif ground == M.LeafyGrass or ground == M.Mud then
		if roll < 0.38 then
			tuft(model, at, random, Color3.fromRGB(70, 122, 60), 1.8)
		elseif roll < 0.58 then
			twig(model, at, random)
		elseif roll < 0.7 then
			toadstools(model, at, random)
		elseif roll < 0.8 then
			pebbles(model, at, random, Color3.fromRGB(120, 118, 112))
		else
			return nil
		end
	elseif ground == M.Sand or ground == M.Limestone or ground == M.Sandstone then
		if roll < 0.2 then
			tuft(model, at, random, Color3.fromRGB(186, 160, 96), 1.3) -- dry scrub
		elseif roll < 0.5 then
			pebbles(model, at, random, Color3.fromRGB(196, 132, 92))
		else
			return nil
		end
	elseif ground == M.Ground or ground == M.Rock then
		if roll > 0.3 then
			return nil
		end
		pebbles(model, at, random, Color3.fromRGB(150, 138, 122))
	else
		return nil
	end
	return model
end

-- The planet --------------------------------------------------------------------------

local planetPieces: Instance? = nil

-- One small piece, copied from the ones the server shares (PlanetBuilder).
local function planetPiece(
	parent: Instance,
	piece: string,
	at: CFrame,
	scale: number,
	color: Color3,
	material: Enum.Material
)
	local shared = planetPieces or ReplicatedStorage:FindFirstChild("PlanetCover")
	planetPieces = shared
	local original = shared and shared:FindFirstChild(piece)
	if original and original:IsA("BasePart") then
		local copy = original:Clone()
		local from = original.CFrame
		copy.Size = original.Size * scale
		copy.CFrame = at * (from.Rotation + from.Position * scale)
		copy.Color = color
		copy.Material = material
		copy.Parent = parent
	end
end

local TEAL, VIOLET, ROSE = Color3.fromRGB(116, 148, 108), Color3.fromRGB(142, 128, 150), Color3.fromRGB(186, 128, 120)
local CAP = Color3.fromRGB(206, 178, 160)
local GLOWS = { Color3.fromRGB(56, 136, 146), Color3.fromRGB(98, 88, 146), Color3.fromRGB(150, 82, 116) }

-- What grows on each kind of ground there. The materials are set in PlanetTerrain.
local function growPlanet(at: CFrame, ground: Enum.Material, random: Random): Model?
	local roll = random:NextNumber()
	local size = random:NextNumber(0.75, 1.3)
	local model = Instance.new("Model")
	model.Name = "Cover"
	local function near(): CFrame
		return at
			* CFrame.new(random:NextNumber(-1.6, 1.6), 0, random:NextNumber(-1.6, 1.6))
			* CFrame.Angles(0, random:NextNumber(0, 6.28), 0)
	end
	local function pebble(color: Color3)
		local shade = color:Lerp(BLACK, random:NextNumber(0, 0.35))
		planetPiece(model, `Pebbles{random:NextInteger(1, 2)}`, at, size, shade, M.Slate)
	end
	local function tendrils(color: Color3)
		planetPiece(model, `Tufts{random:NextInteger(1, 2)}`, near(), size * 1.2, color, M.Sand)
	end
	local function sliver()
		local glow = GLOWS[random:NextInteger(1, #GLOWS)]
		planetPiece(model, `Slivers{random:NextInteger(1, 2)}`, near(), size, glow, M.Neon)
	end
	if ground == M.Asphalt then -- moss
		if roll < 0.5 then
			local green = TEAL:Lerp(Color3.fromRGB(88, 118, 84), random:NextNumber())
			planetPiece(model, `Moss{random:NextInteger(1, 2)}`, at, size, green, M.Sand)
		end
		if roll < 0.2 or roll > 0.78 then
			tendrils(TEAL:Lerp(Color3.fromRGB(168, 178, 122), random:NextNumber(0, 0.6)))
		elseif roll > 0.6 then
			local spot = near()
			planetPiece(model, "CapsStems", spot, size, Color3.fromRGB(190, 178, 166), M.SmoothPlastic)
			local color = GLOWS[random:NextInteger(1, #GLOWS)]
			if random:NextNumber() < 0.25 then -- only a few of them glow
				planetPiece(model, "CapsTops", spot, size, color, M.Neon)
			else
				planetPiece(model, "CapsTops", spot, size, color:Lerp(CAP, 0.55), M.SmoothPlastic)
			end
		end
	elseif ground == M.Ice then -- coral sand
		if roll < 0.4 then
			local coral = ROSE:Lerp(Color3.fromRGB(202, 158, 116), random:NextNumber())
			planetPiece(model, "Buttons", at, size, coral, M.SmoothPlastic)
		elseif roll < 0.6 then
			tendrils(ROSE)
		elseif roll < 0.85 then
			pebble(Color3.fromRGB(206, 178, 164))
		end
	elseif ground == M.Slate then -- dust
		if roll < 0.42 then
			pebble(Color3.fromRGB(160, 148, 150))
		elseif roll < 0.72 then
			tendrils(VIOLET:Lerp(TEAL, random:NextNumber()))
		elseif roll > 0.92 then
			sliver()
		end
	elseif ground == M.Concrete then -- dark rock
		if roll < 0.5 then
			pebble(Color3.fromRGB(136, 126, 134))
		elseif roll > 0.78 then
			sliver()
		end
	elseif ground == M.Salt then -- pale ground and trails
		if roll < 0.55 then
			pebble(Color3.fromRGB(176, 162, 156))
		elseif roll > 0.94 then
			sliver()
		end
	elseif ground == M.Glacier then -- crystal floors
		if roll < 0.4 then
			sliver()
		end
	elseif ground == M.Brick then -- the floor of the ruins
		if roll < 0.25 then
			pebble(Color3.fromRGB(150, 140, 136))
		elseif roll < 0.4 then
			tendrils(TEAL)
		end
	end
	if #model:GetChildren() == 0 then
		return nil
	end
	return model
end

local function makePatch(cx: number, cz: number, nearY: number): Patch?
	-- The seed depends only on the square, so it regrows the same every time.
	local random = Random.new((cx * 7919 + cz * 104729) % 2147483647)
	local x = (cx + random:NextNumber(0.15, 0.85)) * SQUARE
	local z = (cz + random:NextNumber(0.15, 0.85)) * SQUARE
	local patch: Patch = { X = x, Z = z, Y = -math.huge, Model = nil }
	local onPlanet = Planet.isAt(Vector3.new(x, 0, z))
	if onPlanet then
		local middle = Config.Planet.Center
		if random:NextNumber() > Config.Planet.GroundCover or Planet.flatDistance(x - middle.X, z - middle.Z) < 1 then
			return patch
		end
	elseif x * x + z * z < (Config.Map.HubRadius + 4) ^ 2 or PlotSpots.distance(x, z) < 6 then
		return patch
	end
	local hit = castDown(x, z, nearY)
	if hit == nil then
		return nil -- not loaded yet: try again later
	end
	patch.Y = hit.Position.Y
	if hit.Normal.Y > 0.75 and not isCovered(x, patch.Y, z) then
		local at = CFrame.lookAt(hit.Position, hit.Position + hit.Normal)
			* CFrame.Angles(math.rad(-90), 0, 0)
			* CFrame.Angles(0, random:NextNumber(0, 6.28), 0)
		local model = if onPlanet then growPlanet(at, hit.Material, random) else grow(at, hit.Material, random)
		if model then
			model.Parent = folder
			patch.Model = model
		end
	end
	return patch
end

local function drop(key: string)
	local model = patches[key].Model
	if model then
		model:Destroy()
	end
	patches[key] = nil
end

function GroundCoverController.init()
	if Config.Map.World ~= "Earth" or Config.Earth.GroundCoverRange <= 0 then
		return
	end
	folder = Instance.new("Folder")
	folder.Name = "GroundCover"
	folder.Parent = Workspace

	-- Every square in reach, nearest first.
	local reach = math.ceil(Config.Earth.GroundCoverRange / SQUARE)
	type Offset = { X: number, Z: number, Distance: number }
	local offsets: { Offset } = {}
	for x = -reach, reach do
		for z = -reach, reach do
			local distance = math.sqrt(x * x + z * z) * SQUARE
			if distance <= Config.Earth.GroundCoverRange then
				table.insert(offsets, { X = x, Z = z, Distance = distance })
			end
		end
	end
	table.sort(offsets, function(a: Offset, b: Offset)
		return a.Distance < b.Distance
	end)

	local elapsed, sinceLook = 0, math.huge
	local lastKey: string? = nil -- where the crater check left off
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < 0.1 then
			return
		end
		sinceLook += elapsed
		elapsed = 0
		if sinceLook > 5 then
			sinceLook = 0
			findBuilt()
		end
		local camera = Workspace.CurrentCamera
		if camera == nil then
			return
		end
		local focus = camera.Focus.Position
		local cx, cz = math.floor(focus.X / SQUARE), math.floor(focus.Z / SQUARE)
		local range = Config.Earth.GroundCoverRange * math.sqrt(NatureController.quality())

		-- Grow a few missing squares each time, so walking stays smooth.
		local budget = 9
		for _, offset in offsets do
			if budget == 0 or offset.Distance > range then
				break
			end
			local x, z = cx + offset.X, cz + offset.Z
			local key = `{x},{z}`
			if patches[key] == nil then
				local patch = makePatch(x, z, focus.Y)
				if patch then
					patches[key] = patch
				end
				budget -= 1
			end
		end

		for key, patch in patches do
			if (patch.X - focus.X) ^ 2 + (patch.Z - focus.Z) ^ 2 > (range + SQUARE * 2) ^ 2 then
				drop(key)
			end
		end

		-- Meteors dig craters: check a few squares each time and regrow any
		-- whose ground has moved, so nothing floats over a hole. The same goes for squares
		-- that were built on since (the rocket site grows piece by piece).
		if lastKey and patches[lastKey] == nil then
			lastKey = nil
		end
		for _ = 1, 14 do
			local key, patch = next(patches, lastKey)
			lastKey = key
			if key == nil or patch == nil then
				break
			end
			if patch.Model then
				local hit = castDown(patch.X, patch.Z, patch.Y)
				if hit == nil or math.abs(hit.Position.Y - patch.Y) > 0.5 or isCovered(patch.X, patch.Y, patch.Z) then
					lastKey = nil
					drop(key)
					break
				end
			end
		end
	end)
end

return GroundCoverController
