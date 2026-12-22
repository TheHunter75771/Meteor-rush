--!strict
--[[
	NatureKit: trees, bushes, ferns and rocks for any world builder to place.

	The real shapes are meshes made by scripts/make-nature-kit.py and uploaded
	with upload-meshes.cmd. A mesh has no texture: it gets a Roblox material and
	a color here. Until a piece is uploaded, a simpler version built from parts
	stands in, so builders can always call these.

	Trees are Models tagged "SwayTree", so clients can move them in the wind.
	Only the trunk is solid and blocks taps, the camera and meteor landings.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local NaturePieces = require(ReplicatedStorage.Shared.NaturePieces)
local MeshAssets = require(script.Parent.Parent.Services.MeshAssets)
local WorldParts = require(script.Parent.WorldParts)

local NatureKit = {}

export type TreeKind = "Oak" | "Autumn" | "Blossom" | "Apple" | "Birch" | "Pine"

local part = WorldParts.part
local BLACK = Color3.new(0, 0, 0)

-- A part that is only for looks: no collisions, taps or shadows.
function NatureKit.trim(props: {
	Name: string,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3,
	Material: Enum.Material?,
	Shape: Enum.PartType?,
	Transparency: number?,
	Parent: Instance,
}): Part
	local p = part({
		Name = props.Name,
		Size = props.Size,
		CFrame = props.CFrame,
		Color = props.Color,
		Material = props.Material,
		Shape = props.Shape,
		Transparency = props.Transparency,
		CanCollide = false,
		Parent = props.Parent,
	})
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	return p
end

local trim = NatureKit.trim

local function shade(random: Random, color: Color3, amount: number): Color3
	return color:Lerp(BLACK, random:NextNumber(0, amount))
end

local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- stands a cylinder on its end

-- Placing meshes ------------------------------------------------------------------

local TURN = CFrame.Angles(0, math.rad(Config.Refinery.MeshTurn), 0) -- same fix as the warehouse pieces

function NatureKit.has(piece: string): boolean
	return MeshAssets.naturePiece(piece) ~= nil
end

-- Players' feet step on these although they are not solid (see StepStones on the client).
-- Copies made on a player's device keep the tag.
local STONES: { [string]: boolean } = { Stone = true, Block = true, Rock = true }
local STEP_STONE = 4 -- studs: anything larger is too tall to step on

-- Places a mesh so that its foot is at `cframe`, `scale` times its made size.
function NatureKit.place(
	parent: Instance,
	piece: string,
	cframe: CFrame,
	scale: Vector3,
	color: Color3,
	material: Enum.Material,
	shadow: boolean?
): MeshPart?
	local original = MeshAssets.naturePiece(piece)
	local info = NaturePieces[piece]
	if original == nil or info == nil then
		return nil
	end
	local p = original:Clone()
	MeshAssets.clearTexture(p)
	p.Name = piece
	p.Size = info.Size * scale
	p.CFrame = cframe * CFrame.new(info.Middle * scale) * TURN
	p.Color = color
	-- Roblox's grass textures turn leaves nearly black, so leaves get a matte, even surface.
	local leafy = material == Enum.Material.Grass or material == Enum.Material.LeafyGrass
	p.Material = if leafy then Enum.Material.Plaster else material
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = shadow == true
	if STONES[piece:match("^%a+") or ""] and math.max(p.Size.X, p.Size.Y, p.Size.Z) < STEP_STONE then
		CollectionService:AddTag(p, "StepStone")
	end
	p.Parent = parent
	return p
end

local mesh = NatureKit.place

-- Makes a rock or crystal solid in its own shape, unless it is lower than a player's shin:
-- feet simply step onto those.
local SHIN = 1 -- studs above the ground
function NatureKit.harden(rock: BasePart?, ground: number)
	if rock and rock.CFrame.Y + rock.Size.Y / 2 - ground >= SHIN then
		rock.CanCollide = true
		rock.CanQuery = true
	end
end

-- A hidden solid shape to bump into, because the meshes themselves are not solid.
-- It also keeps meteors from landing there. `cframe` is its middle.
function NatureKit.solid(parent: Instance, size: Vector3, cframe: CFrame, shape: Enum.PartType?): Part
	local p = part({
		Name = "Solid",
		Size = size,
		CFrame = cframe,
		Color = BLACK,
		Shape = shape,
		Transparency = 1,
		Parent = parent,
	})
	p.CastShadow = false
	return p
end

-- Copies the small pieces to where every player's device can clone them
-- (grass, flowers, stones and birds are drawn on the device).
function NatureKit.share()
	local old = ReplicatedStorage:FindFirstChild("NatureKit")
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "NatureKit"
	for _, prefix in
		{
			"Grass",
			"Daisy",
			"Poppy",
			"Stone",
			"Paving",
			"Fern",
			"Songbird",
			"Hawk",
			"FoamStream",
			"Puddle",
			"Drift",
			"Twigs",
			"Litter",
			"Clover",
			"Mushrooms",
			"Sandbag",
			"Board",
		}
	do
		for piece in NaturePieces do
			if piece:sub(1, #prefix) == prefix then
				mesh(folder, piece, CFrame.identity, Vector3.one, Color3.new(1, 1, 1), Enum.Material.SmoothPlastic)
			end
		end
	end
	folder.Parent = ReplicatedStorage
end

local LEAF_COLORS = {
	Color3.fromRGB(86, 148, 62),
	Color3.fromRGB(70, 132, 58),
	Color3.fromRGB(110, 160, 66),
}

local function leafColor(kind: TreeKind, random: Random): Color3
	if kind == "Blossom" then
		return Color3.fromRGB(240, 170, 196)
	elseif kind == "Autumn" then
		return Color3.fromRGB(206, random:NextInteger(104, 150), 48)
	elseif kind == "Birch" then
		return Color3.fromRGB(random:NextInteger(116, 136), 158, 72)
	end
	return LEAF_COLORS[random:NextInteger(1, #LEAF_COLORS)]
end

-- Trees ---------------------------------------------------------------------------

local function newTree(folder: Instance): Model
	local tree = Instance.new("Model")
	tree.Name = "Tree"
	tree.Parent = folder
	CollectionService:AddTag(tree, "SwayTree")
	return tree
end

function NatureKit.trunk(tree: Model, ground: Vector3, lean: CFrame, height: number, width: number, color: Color3): Part
	local p = part({
		Name = "Trunk",
		Size = Vector3.new(height, width, width),
		CFrame = CFrame.new(ground) * lean * CFrame.new(0, height / 2 - 0.6, 0) * UPRIGHT,
		Color = color,
		Material = Enum.Material.Wood,
		Shape = Enum.PartType.Cylinder,
		Parent = tree,
	})
	tree.PrimaryPart = p
	return p
end

function NatureKit.lean(random: Random, amount: number): CFrame
	return CFrame.Angles(
		random:NextNumber(-amount, amount),
		random:NextNumber(0, 6.28),
		random:NextNumber(-amount, amount)
	)
end

local function buildPine(folder: Instance, random: Random, ground: Vector3, height: number)
	local tree = newTree(folder)
	local lean = NatureKit.lean(random, 0.03)
	NatureKit.trunk(tree, ground, lean, height * 0.9, height * 0.055, Color3.fromRGB(88, 64, 46))
	-- Square skirts, each turned from the one below, so the edges look jagged like needles.
	local green = Color3.fromRGB(random:NextInteger(34, 52), random:NextInteger(84, 108), random:NextInteger(50, 62))
	local layers = 8
	local spin = random:NextNumber(0, 6.28)
	for k = 0, layers - 1 do
		local t = k / (layers - 1)
		local width = height * (0.43 - t * 0.37) * random:NextNumber(0.92, 1.08)
		local leaves = part({
			Name = "Leaves",
			Size = Vector3.new(width, height * 0.13, width),
			CFrame = CFrame.new(ground) * lean * CFrame.new(0, height * (0.22 + t * 0.77), 0) * CFrame.Angles(
				0,
				spin + k * 0.7,
				0
			) * CFrame.Angles(random:NextNumber(-0.08, 0.08), 0, random:NextNumber(-0.08, 0.08)),
			-- Dark underneath, lighter towards the tip.
			Color = green:Lerp(BLACK, 0.24 * (1 - t)):Lerp(Color3.fromRGB(150, 190, 120), t * 0.3 + k % 2 * 0.06),
			Material = Enum.Material.LeafyGrass,
			CanCollide = false,
			Parent = tree,
		})
		leaves.CastShadow = k < 3
	end
end

local function buildLeafy(folder: Instance, random: Random, ground: Vector3, kind: TreeKind, full: number)
	local tree = newTree(folder)
	local height = full * 0.68 -- of the trunk; the crown sticks out above it
	local lean = NatureKit.lean(random, 0.07)
	local birch = kind == "Birch"
	NatureKit.trunk(
		tree,
		ground,
		lean,
		height,
		height * (if birch then 0.055 else 0.09),
		if birch then Color3.fromRGB(222, 218, 206) else Color3.fromRGB(105, 75, 50)
	)
	local base = leafColor(kind, random)
	local top = (CFrame.new(ground) * lean * CFrame.new(0, height, 0)).Position
	-- The crown: a shaded ring below, a big middle, and sunlit clumps on top.
	type Clump = { Out: number, Up: number, Size: number, Shade: number }
	local clumps: { Clump } = {}
	local low, high = if birch then 2 else 4, if birch then 2 else 3
	table.insert(clumps, { Out = 0, Up = 0.05, Size = 0.6, Shade = 0 })
	for _ = 1, low do
		table.insert(clumps, { Out = 0.25, Up = random:NextNumber(-0.12, -0.02), Size = 0.44, Shade = -0.2 })
	end
	for _ = 1, high do
		table.insert(clumps, { Out = 0.15, Up = random:NextNumber(0.16, 0.26), Size = 0.36, Shade = 0.16 })
	end
	local spin = random:NextNumber(0, 6.28)
	for k, clump in clumps do
		local size = height * clump.Size * random:NextNumber(0.88, 1.12) * (if birch then 0.8 else 1)
		-- The golden angle, so clumps never line up.
		local a = spin + k * 2.4
		local out = height * clump.Out
		local color = if clump.Shade < 0
			then base:Lerp(BLACK, -clump.Shade)
			else base:Lerp(Color3.fromRGB(255, 246, 180), clump.Shade)
		local leaves = part({
			Name = "Leaves",
			Size = Vector3.one * size,
			CFrame = CFrame.new(top + Vector3.new(math.cos(a) * out, height * clump.Up, math.sin(a) * out)),
			Color = shade(random, color, 0.08),
			Material = Enum.Material.Grass,
			Shape = Enum.PartType.Ball,
			CanCollide = false,
			Parent = tree,
		})
		leaves.CastShadow = k <= 3
		if kind == "Apple" then
			local direction = Vector3.new(math.cos(a * 2.3), -0.35, math.sin(a * 2.3)).Unit
			trim({
				Name = "Apple",
				Size = Vector3.one * 0.9,
				CFrame = CFrame.new(leaves.Position + direction * size * 0.5),
				Color = Color3.fromRGB(214, 50, 46),
				Shape = Enum.PartType.Ball,
				Parent = tree,
			})
		end
	end
	if not birch then
		-- Roots that spread into the ground, and a branch reaching into the leaves.
		local bark = Color3.fromRGB(94, 67, 45)
		for k = 1, 3 do
			trim({
				Name = "Root",
				Size = Vector3.new(height * 0.17, height * 0.05, height * 0.05),
				CFrame = CFrame.new(ground)
					* CFrame.Angles(0, spin + k * 2.1, 0)
					* CFrame.new(height * 0.07, 0.15, 0)
					* CFrame.Angles(0, 0, math.rad(-28)),
				Color = bark,
				Material = Enum.Material.Wood,
				Parent = tree,
			})
		end
		trim({
			Name = "Branch",
			Size = Vector3.new(height * 0.34, height * 0.04, height * 0.04),
			CFrame = CFrame.new(ground)
				* lean
				* CFrame.new(0, height * 0.6, 0)
				* CFrame.Angles(0, spin, math.rad(42))
				* CFrame.new(height * 0.15, 0, 0),
			Color = bark,
			Material = Enum.Material.Wood,
			Shape = Enum.PartType.Cylinder,
			Parent = tree,
		})
	end
	if birch then
		-- Dark bands on the white bark.
		for k = 1, 3 do
			trim({
				Name = "Bark",
				Size = Vector3.new(0.3, height * 0.058, height * 0.058),
				CFrame = CFrame.new(ground) * lean * CFrame.new(0, height * (0.12 + k * 0.17), 0) * UPRIGHT,
				Color = Color3.fromRGB(60, 56, 52),
				Shape = Enum.PartType.Cylinder,
				Parent = tree,
			})
		end
	end
end

-- Total height of each kind, and how big the meshes were made.
type TreeLook = { Low: number, High: number, Made: number, Piece: string, Kinds: number, Trunk: number, Wood: Color3 }
local BROWN = Color3.fromRGB(104, 80, 58)
local OAK: TreeLook = { Low = 18, High = 32, Made = 18, Piece = "Oak", Kinds = 3, Trunk = 1.7, Wood = BROWN }
local LOOKS: { [string]: TreeLook } = {
	Oak = OAK,
	Autumn = OAK,
	Apple = { Low = 14, High = 21, Made = 18, Piece = "Oak", Kinds = 3, Trunk = 1.7, Wood = BROWN },
	Blossom = {
		Low = 15,
		High = 23,
		Made = 18,
		Piece = "Oak",
		Kinds = 3,
		Trunk = 1.7,
		Wood = Color3.fromRGB(92, 70, 62),
	},
	Birch = {
		Low = 18,
		High = 30,
		Made = 20,
		Piece = "Birch",
		Kinds = 2,
		Trunk = 0.9,
		Wood = Color3.fromRGB(214, 208, 194),
	},
	Pine = { Low = 24, High = 46, Made = 26, Piece = "Pine", Kinds = 3, Trunk = 1.2, Wood = Color3.fromRGB(92, 70, 52) },
}

-- The versions of a tree that have all three pieces. If one piece failed to
-- upload, that version is left out, so no tree stands there without a trunk.
local function wholeTrees(look: TreeLook): { string }
	local whole: { string } = {}
	for k = 1, look.Kinds do
		local piece = look.Piece .. k
		if NatureKit.has(piece .. "Wood") and NatureKit.has(piece .. "Shade") and NatureKit.has(piece .. "Sun") then
			table.insert(whole, piece)
		end
	end
	return whole
end

local function meshTree(
	folder: Instance,
	random: Random,
	ground: Vector3,
	kind: TreeKind,
	look: TreeLook,
	piece: string,
	height: number
)
	local tree = newTree(folder)
	local size = height / look.Made
	-- A little wider or narrower than the last one, and turned, so no two look the same.
	local wide = size * random:NextNumber(0.88, 1.14)
	local scale = Vector3.new(wide, size, wide)
	local at = CFrame.new(ground) * NatureKit.lean(random, 0.03)
	local wood = shade(random, look.Wood, 0.2)
	-- Players bump into a plain hidden cylinder, not the detailed mesh.
	local stem = NatureKit.trunk(tree, ground, CFrame.identity, height * 0.45, look.Trunk * wide, wood)
	stem.Transparency = 1
	stem.CastShadow = false
	mesh(tree, piece .. "Wood", at, scale, wood, Enum.Material.Wood, true)
	local sunny: Color3
	local shady: Color3
	if kind == "Pine" then
		sunny = Color3.fromRGB(random:NextInteger(84, 106), random:NextInteger(124, 144), random:NextInteger(72, 88))
		shady = Color3.fromRGB(88, 122, 82) -- Studio shows shaded needles far darker than this
	else
		local base = leafColor(kind, random)
		sunny = base:Lerp(Color3.fromRGB(255, 240, 160), 0.1)
		shady = base:Lerp(Color3.fromRGB(24, 44, 26), 0.42)
	end
	mesh(tree, piece .. "Shade", at, scale, shady, Enum.Material.Grass, true)
	-- The outer needles of a pine let the light through, or the woods get black.
	-- The two halves of a crown have nearly the same outline, so one shadow is enough.
	mesh(tree, piece .. "Sun", at, scale, shade(random, sunny, 0.1), Enum.Material.Grass, false)
	if kind == "Apple" then
		for k = 1, 9 do
			local a = k * 2.4
			local out = Vector3.new(math.cos(a), random:NextNumber(-0.25, 0.3), math.sin(a)) * height * 0.33
			trim({
				Name = "Apple",
				Size = Vector3.one * 0.8,
				CFrame = CFrame.new(ground + Vector3.yAxis * height * 0.62 + out),
				Color = Color3.fromRGB(196, 44, 38),
				Shape = Enum.PartType.Ball,
				Parent = tree,
			})
		end
	end
end

-- Grows a tree with its foot at `ground`. Leave `height` out for a natural size.
function NatureKit.tree(parent: Instance, kind: TreeKind, ground: Vector3, height: number?, random: Random)
	local look = LOOKS[kind]
	local tall = height or random:NextNumber(look.Low, look.High)
	if height == nil and kind == "Pine" and random:NextNumber() < 0.08 then
		tall *= 1.4 -- a few old giants
	end
	local whole = wholeTrees(look)
	if #whole > 0 then
		meshTree(parent, random, ground, kind, look, whole[random:NextInteger(1, #whole)], tall)
	elseif kind == "Pine" then
		buildPine(parent, random, ground, tall)
	else
		buildLeafy(parent, random, ground, kind, tall)
	end
end

-- A pine on a mountainside, out of reach: one light piece, without a shadow.
function NatureKit.farPine(parent: Instance, ground: Vector3, height: number, random: Random)
	local green = Color3.fromRGB(46, 76, 50):Lerp(Color3.fromRGB(74, 98, 58), random:NextNumber())
	local at = CFrame.new(ground) * CFrame.Angles(0, random:NextNumber(0, 6.28), 0)
	mesh(
		parent,
		"FarPine" .. random:NextInteger(1, 2),
		at,
		Vector3.one * height / 26,
		green,
		Enum.Material.Grass,
		false
	)
end

-- Small plants and rocks -----------------------------------------------------------

local function buildBush(folder: Instance, random: Random, ground: Vector3, wide: number)
	local green = Color3.fromRGB(random:NextInteger(55, 85), random:NextInteger(115, 148), 55)
	local berries = random:NextNumber() < 0.3
	for k = 1, random:NextInteger(2, 4) do
		local size = wide * random:NextNumber(0.45, 0.85)
		local bush = trim({
			Name = "Bush",
			Size = Vector3.one * size,
			CFrame = CFrame.new(ground + Vector3.new(random:NextNumber(-2, 2), size * 0.3, random:NextNumber(-2, 2))),
			Color = shade(random, green, 0.12),
			Material = Enum.Material.Grass,
			Shape = Enum.PartType.Ball,
			Parent = folder,
		})
		if berries and k <= 2 then
			for _ = 1, 3 do
				local direction = (random:NextUnitVector() + Vector3.yAxis).Unit
				trim({
					Name = "Berry",
					Size = Vector3.one * 0.4,
					CFrame = CFrame.new(bush.Position + direction * size * 0.5),
					Color = Color3.fromRGB(200, 40, 70),
					Shape = Enum.PartType.Ball,
					Parent = folder,
				})
			end
		end
	end
end

local function buildFern(folder: Instance, random: Random, ground: Vector3)
	local turn = random:NextNumber(0, 6.28)
	local color = Color3.fromRGB(random:NextInteger(64, 88), random:NextInteger(128, 150), 62)
	for k = 1, 5 do
		trim({
			Name = "Fern",
			Size = Vector3.new(0.7, 0.12, random:NextNumber(2.4, 3.6)),
			CFrame = CFrame.new(ground)
				* CFrame.Angles(0, turn + k / 5 * math.pi * 2, 0)
				* CFrame.Angles(math.rad(32), 0, 0)
				* CFrame.new(0, 0.2, -1.4),
			Color = shade(random, color, 0.2),
			Material = Enum.Material.Grass,
			Parent = folder,
		})
	end
end

local function buildRock(
	folder: Instance,
	random: Random,
	ground: Vector3,
	scale: number,
	color: Color3,
	material: Enum.Material
)
	local middle = CFrame.new(ground + Vector3.yAxis * scale * 0.18) * CFrame.Angles(0, random:NextNumber(0, 6.28), 0)
	-- Three blocks pushed through each other give a rough, many-sided rock.
	for side = 1, 3 do
		local flat = 1 - side * 0.12
		part({
			Name = "Rock",
			Size = Vector3.new(
				scale * flat * random:NextNumber(0.9, 1.2),
				scale * random:NextNumber(0.55, 0.85),
				scale * flat * random:NextNumber(0.75, 1)
			),
			CFrame = middle
				* CFrame.Angles(random:NextNumber(-0.45, 0.45), side * 0.95, random:NextNumber(-0.45, 0.45)),
			Color = shade(random, color, 0.16),
			Material = material,
			Parent = folder,
		})
	end
end

-- A leafy bush about `size` studs wide (leave out for a natural size).
function NatureKit.bush(parent: Instance, ground: Vector3, size: number?, random: Random)
	local wide = size or random:NextNumber(5, 9)
	local piece = "Bush" .. random:NextInteger(1, 2)
	if not NatureKit.has(piece .. "Sun") then
		buildBush(parent, random, ground, wide * 0.72)
		return
	end
	local green = Color3.fromRGB(random:NextInteger(76, 106), random:NextInteger(124, 146), 62)
	local at = CFrame.new(ground) * CFrame.Angles(0, random:NextNumber(0, 6.28), 0)
	local scale = Vector3.new(wide, wide * random:NextNumber(0.85, 1.25), wide) / 5.2
	mesh(parent, piece .. "Shade", at, scale, green:Lerp(BLACK, 0.42), Enum.Material.Grass, true)
	mesh(parent, piece .. "Sun", at, scale, green, Enum.Material.Grass, false)
end

function NatureKit.fern(parent: Instance, ground: Vector3, random: Random)
	local piece = "Fern" .. random:NextInteger(1, 2)
	if not NatureKit.has(piece) then
		buildFern(parent, random, ground)
		return
	end
	local color = Color3.fromRGB(random:NextInteger(70, 94), random:NextInteger(118, 140), 60)
	local at = CFrame.new(ground) * CFrame.Angles(0, random:NextNumber(0, 6.28), 0)
	mesh(parent, piece, at, Vector3.one * random:NextNumber(0.9, 1.7), color, Enum.Material.Grass, false)
end

-- A boulder about `size` studs wide, sunk a little into the ground.
-- `mossy` = how likely moss grows on top of it (0 to 1).
function NatureKit.rock(
	parent: Instance,
	ground: Vector3,
	size: number,
	color: Color3,
	material: Enum.Material,
	random: Random,
	mossy: number?
)
	local kind = random:NextInteger(1, 4)
	-- Small stones are smooth and light to draw, big ones have ledges and cracks.
	local piece = (if size < 3 and NatureKit.has("Block" .. kind) then "Block" else "Rock") .. kind
	if not NatureKit.has(piece) then
		buildRock(parent, random, ground, size, color, material)
		return
	end
	local info = NaturePieces[piece]
	local scale = size / math.max(info.Size.X, info.Size.Z)
	local at = CFrame.new(ground - Vector3.yAxis * size * 0.05)
		* CFrame.Angles(random:NextNumber(-0.15, 0.15), random:NextNumber(0, 6.28), random:NextNumber(-0.15, 0.15))
	local rock = mesh(parent, piece, at, Vector3.one * scale, color, material, true)
	if rock then
		rock.CanCollide = true
		rock.CanQuery = true
	end
	if mossy and size >= 3 and random:NextNumber() < mossy then
		local green = Color3.fromRGB(84, 100, 50):Lerp(Color3.fromRGB(112, 114, 62), random:NextNumber())
		mesh(parent, "RockMoss" .. kind, at, Vector3.one * scale, green, Enum.Material.LeafyGrass, false)
	end
end

return NatureKit
