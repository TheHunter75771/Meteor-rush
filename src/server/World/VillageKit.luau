--!strict
--[[
	VillageKit: the building blocks every village building is made from.

	Walls, roofs, timber beams, windows, doors, chimneys, barrels, trees and
	signs. Everything is placed relative to an `at` CFrame: the ground at the
	middle of the building, with -Z facing the street.

	Lamps and windows get the "NightLight" tag, so the day and night cycle can
	switch them on when it gets dark.
]]

local CollectionService = game:GetService("CollectionService")

local WorldParts = require(script.Parent.WorldParts)

local VillageKit = {}

VillageKit.Colors = {
	Timber = Color3.fromRGB(108, 73, 47),
	DarkTimber = Color3.fromRGB(78, 53, 38),
	Plank = Color3.fromRGB(150, 108, 68),
	Plaster = Color3.fromRGB(236, 222, 192),
	Stone = Color3.fromRGB(140, 136, 130),
	DarkStone = Color3.fromRGB(98, 95, 95),
	Iron = Color3.fromRGB(58, 58, 66),
	Glow = Color3.fromRGB(255, 200, 120),
	Leaf = Color3.fromRGB(86, 140, 62),
	DarkLeaf = Color3.fromRGB(62, 112, 52),
}
local C = VillageKit.Colors
local M = Enum.Material

-- Basic shapes ------------------------------------------------------------------

-- A solid block.
function VillageKit.block(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material
): Part
	return WorldParts.part({
		Name = name,
		Size = size,
		CFrame = cframe,
		Color = color,
		Material = material,
		Parent = parent,
	})
end
local block = VillageKit.block

-- A decoration: players and the camera pass through it, and small ones cast no
-- shadow, which keeps the village cheap to draw on phones.
function VillageKit.deco(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
): Part
	local p = WorldParts.part({
		Name = name,
		Size = size,
		CFrame = cframe,
		Color = color,
		Material = material,
		Shape = shape,
		CanCollide = false,
		Parent = parent,
	})
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = size.X * size.Y * size.Z > 12
	return p
end
local deco = VillageKit.deco

-- An upright cylinder. `cframe` is its middle.
function VillageKit.pillar(
	parent: Instance,
	name: string,
	height: number,
	width: number,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	solid: boolean?
): Part
	local p = deco(
		parent,
		name,
		Vector3.new(height, width, width),
		cframe * CFrame.Angles(0, 0, math.rad(90)),
		color,
		material,
		Enum.PartType.Cylinder
	)
	p.CanCollide = solid == true
	return p
end
local pillar = VillageKit.pillar

-- A beam from one point to another.
function VillageKit.beam(
	parent: Instance,
	name: string,
	from: Vector3,
	to: Vector3,
	thickness: number,
	color: Color3,
	material: Enum.Material
): Part
	local cframe = CFrame.lookAt(from, to)
	return deco(
		parent,
		name,
		Vector3.new(thickness, thickness, (to - from).Magnitude),
		cframe * CFrame.new(0, 0, -(to - from).Magnitude / 2),
		color,
		material
	)
end

-- A triangle wall under a roof. `cframe` is the middle of its bottom edge.
function VillageKit.gable(
	parent: Instance,
	width: number,
	height: number,
	thickness: number,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material
)
	for _, side in { -1, 1 } do
		local wedge = Instance.new("WedgePart")
		wedge.Name = "Gable"
		wedge.Anchored = true
		wedge.Size = Vector3.new(thickness, height, width / 2)
		-- A wedge is tallest at its +Z end, so turn that end to the middle.
		wedge.CFrame = cframe * CFrame.new(side * width / 4, height / 2, 0) * CFrame.Angles(0, math.rad(-90 * side), 0)
		wedge.Color = color
		wedge.Material = material
		wedge.TopSurface = Enum.SurfaceType.Smooth
		wedge.BottomSurface = Enum.SurfaceType.Smooth
		wedge.Parent = parent
	end
end

-- A pitched roof made of overlapping rows of shingles. The ridge runs front to
-- back; turn `cframe` a quarter turn for a ridge that runs left to right.
-- `cframe` is the middle of the building at the top of its walls.
function VillageKit.roof(
	parent: Instance,
	width: number,
	depth: number,
	rise: number,
	cframe: CFrame,
	color: Color3,
	overhang: number?
)
	local over = overhang or 1.6
	local slope = math.atan(rise / (width / 2))
	local length = math.sqrt((width / 2) ^ 2 + rise ^ 2) + over
	local rows = math.max(3, math.floor(length / 3))
	local rowLength = length / rows
	local ridge = cframe * CFrame.new(0, rise, 0)
	for _, side in { -1, 1 } do
		local down = ridge * CFrame.Angles(0, 0, -side * slope)
		block(
			parent,
			"Roof",
			Vector3.new(length, 0.5, depth + over * 2),
			down * CFrame.new(side * length / 2, 0.25, 0),
			color:Lerp(Color3.new(), 0.25),
			M.WoodPlanks
		)
		for i = 1, rows do
			-- Each row is tipped up a little so its lower edge sits over the next.
			local shade = if i % 2 == 0 then color else color:Lerp(Color3.new(1, 1, 1), 0.07)
			deco(
				parent,
				"Shingles",
				Vector3.new(rowLength + 0.5, 0.35, depth + over * 2 + 0.3),
				down * CFrame.new(side * (i - 0.5) * rowLength, 0.72, 0) * CFrame.Angles(0, 0, side * math.rad(3.5)),
				shade,
				M.RoofShingles
			)
		end
	end
	deco(
		parent,
		"RidgeBeam",
		Vector3.new(1, 0.8, depth + over * 2 + 0.8),
		ridge * CFrame.new(0, 0.8, 0),
		C.DarkTimber,
		M.Wood
	)
	-- Painted boards along the front and back edges of the roof.
	for _, face in { -1, 1 } do
		for _, side in { -1, 1 } do
			deco(
				parent,
				"BargeBoard",
				Vector3.new(length, 0.9, 0.35),
				ridge
					* CFrame.Angles(0, 0, -side * slope)
					* CFrame.new(side * length / 2, 0, face * (depth / 2 + over + 0.2)),
				C.Timber,
				M.Wood
			)
		end
	end
end

-- Lights ------------------------------------------------------------------------

-- Marks a part to be switched on at night. Its light starts off.
function VillageKit.nightLight(part: BasePart, range: number, brightness: number)
	local light = Instance.new("PointLight")
	light.Color = C.Glow
	light.Range = range
	light.Brightness = brightness
	light.Enabled = false
	light.Parent = part
	CollectionService:AddTag(part, "NightLight")
end

-- A small hanging lantern. `cframe` is the point it hangs from.
function VillageKit.lantern(parent: Instance, cframe: CFrame, alwaysOn: boolean?)
	deco(parent, "LanternChain", Vector3.new(0.12, 0.8, 0.12), cframe * CFrame.new(0, -0.4, 0), C.Iron, M.Metal)
	deco(parent, "LanternCap", Vector3.new(1, 0.25, 1), cframe * CFrame.new(0, -0.9, 0), C.Iron, M.Metal)
	local glass = deco(
		parent,
		"LanternGlass",
		Vector3.new(0.7, 0.9, 0.7),
		cframe * CFrame.new(0, -1.45, 0),
		C.Glow,
		if alwaysOn then M.Neon else M.Glass
	)
	deco(parent, "LanternBase", Vector3.new(0.9, 0.2, 0.9), cframe * CFrame.new(0, -2, 0), C.Iron, M.Metal)
	if alwaysOn then
		WorldParts.light(glass, C.Glow, 14, 0.9)
	else
		VillageKit.nightLight(glass, 18, 1.2)
	end
end

-- A street lamp with one lantern on an arm. `at` is the ground; the arm points -Z.
function VillageKit.lampPost(parent: Instance, at: CFrame)
	block(parent, "LampFoot", Vector3.new(1.8, 1, 1.8), at * CFrame.new(0, 0.5, 0), C.DarkStone, M.Cobblestone)
	block(parent, "LampPost", Vector3.new(0.6, 10, 0.6), at * CFrame.new(0, 6, 0), C.DarkTimber, M.Wood)
	deco(parent, "LampArm", Vector3.new(0.4, 0.4, 3), at * CFrame.new(0, 10.4, -1.1), C.DarkTimber, M.Wood)
	VillageKit.beam(
		parent,
		"LampBrace",
		(at * CFrame.new(0, 8.8, -0.2)).Position,
		(at * CFrame.new(0, 10.3, -1.6)).Position,
		0.3,
		C.DarkTimber,
		M.Wood
	)
	VillageKit.lantern(parent, at * CFrame.new(0, 10.2, -2.3))
end

-- Building details ------------------------------------------------------------------

-- A framed window with shutters and a flower box. `cframe` is the middle of the
-- window on the outside of the wall, with -Z pointing away from the wall.
function VillageKit.window(
	parent: Instance,
	cframe: CFrame,
	width: number,
	height: number,
	shutter: Color3,
	flowers: Color3?
)
	local glass =
		deco(parent, "Window", Vector3.new(width, height, 0.2), cframe, Color3.fromRGB(120, 150, 170), M.Glass)
	-- Sky-colored by day and glowing at night (see SkyController). It casts no
	-- light of its own: there are too many windows.
	CollectionService:AddTag(glass, "NightWindow")
	for _, side in { -1, 1 } do
		deco(
			parent,
			"WindowFrame",
			Vector3.new(0.35, height + 0.6, 0.4),
			cframe * CFrame.new(side * width / 2, 0, -0.1),
			C.DarkTimber,
			M.Wood
		)
		deco(
			parent,
			"WindowFrame",
			Vector3.new(width + 0.6, 0.35, 0.45),
			cframe * CFrame.new(0, side * height / 2, -0.1),
			C.DarkTimber,
			M.Wood
		)
		deco(
			parent,
			"Shutter",
			Vector3.new(width * 0.42, height + 0.3, 0.25),
			cframe * CFrame.new(side * (width * 0.71 + 0.2), 0, -0.15),
			shutter,
			M.WoodPlanks
		)
	end
	deco(parent, "WindowBar", Vector3.new(0.2, height, 0.3), cframe * CFrame.new(0, 0, -0.08), C.DarkTimber, M.Wood)
	deco(parent, "WindowBar", Vector3.new(width, 0.2, 0.3), cframe * CFrame.new(0, 0.1, -0.08), C.DarkTimber, M.Wood)
	if flowers then
		local sill = cframe * CFrame.new(0, -height / 2 - 0.6, -0.7)
		deco(parent, "FlowerBox", Vector3.new(width + 0.6, 0.8, 1), sill, C.Plank, M.WoodPlanks)
		deco(parent, "FlowerLeaves", Vector3.new(width + 0.3, 0.5, 0.9), sill * CFrame.new(0, 0.55, 0), C.Leaf, M.Grass)
		for i = -1, 1 do
			deco(
				parent,
				"Flower",
				Vector3.one * 0.55,
				sill * CFrame.new(i * width * 0.32, 0.95, (i % 2) * 0.2 - 0.1),
				if i == 0 then Color3.fromRGB(255, 245, 235) else flowers,
				M.SmoothPlastic,
				Enum.PartType.Ball
			)
		end
	end
end

-- A closed plank door with a stone step. `cframe` is the ground at the wall,
-- with -Z pointing away from the wall.
function VillageKit.door(parent: Instance, cframe: CFrame, color: Color3)
	block(parent, "DoorStep", Vector3.new(6, 0.6, 2.6), cframe * CFrame.new(0, 0.3, -1.2), C.Stone, M.Cobblestone)
	deco(parent, "Door", Vector3.new(3.8, 7, 0.4), cframe * CFrame.new(0, 4.3, -0.1), color, M.WoodPlanks)
	for _, side in { -1, 1 } do
		deco(
			parent,
			"DoorFrame",
			Vector3.new(0.6, 7.6, 0.8),
			cframe * CFrame.new(side * 2.2, 4.4, -0.2),
			C.DarkTimber,
			M.Wood
		)
	end
	deco(parent, "DoorTop", Vector3.new(5.4, 0.7, 1), cframe * CFrame.new(0, 8.2, -0.25), C.DarkTimber, M.Wood)
	for _, y in { 2.6, 6.2 } do
		deco(parent, "DoorHinge", Vector3.new(2.6, 0.35, 0.15), cframe * CFrame.new(-0.5, y, -0.36), C.Iron, M.Metal)
	end
	deco(
		parent,
		"DoorKnob",
		Vector3.one * 0.45,
		cframe * CFrame.new(1.3, 4.2, -0.45),
		Color3.fromRGB(220, 180, 80),
		M.Metal,
		Enum.PartType.Ball
	)
end

-- A stone chimney with smoke. `cframe` is the middle of its bottom.
function VillageKit.chimney(parent: Instance, cframe: CFrame, height: number, smoke: Color3?)
	block(
		parent,
		"Chimney",
		Vector3.new(2.6, height, 2.6),
		cframe * CFrame.new(0, height / 2, 0),
		C.Stone,
		M.Cobblestone
	)
	deco(parent, "ChimneyCap", Vector3.new(3.4, 0.7, 3.4), cframe * CFrame.new(0, height, 0), C.DarkStone, M.Slate)
	local pot = pillar(
		parent,
		"ChimneyPot",
		1.2,
		1.4,
		cframe * CFrame.new(0, height + 0.9, 0),
		Color3.fromRGB(165, 88, 60),
		M.Slate
	)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Smoke"
	emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
	emitter.Color = ColorSequence.new(smoke or Color3.fromRGB(205, 205, 210))
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, 4.5),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(4, 6)
	emitter.Rate = 3
	emitter.Speed = NumberRange.new(2, 3)
	emitter.SpreadAngle = Vector2.new(8, 8)
	emitter.Acceleration = Vector3.new(0.6, 0.3, 0)
	-- The pot is a cylinder on its end, so its +X side is the top.
	emitter.EmissionDirection = Enum.NormalId.Right
	emitter.Parent = pot
end

-- A painted wooden sign, readable from the front (-Z). `cframe` is its middle.
function VillageKit.sign(
	parent: Instance,
	cframe: CFrame,
	width: number,
	height: number,
	text: string,
	color: Color3,
	maxDistance: number?
): Part
	deco(
		parent,
		"SignFrame",
		Vector3.new(width + 0.8, height + 0.8, 0.5),
		cframe * CFrame.new(0, 0, 0.2),
		C.DarkTimber,
		M.Wood
	)
	local board = deco(parent, "Sign", Vector3.new(width, height, 0.5), cframe, color, M.WoodPlanks)
	local gui = WorldParts.surfaceScreen(board, "SignText", Enum.NormalId.Front)
	gui.LightInfluence = 0.3
	gui.MaxDistance = maxDistance or 220
	local label = WorldParts.screenText(
		gui,
		"Label",
		text,
		UDim2.fromScale(0.05, 0.12),
		UDim2.fromScale(0.9, 0.76),
		Color3.fromRGB(255, 250, 235),
		Enum.Font.FredokaOne
	)
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(45, 30, 20)
	stroke.Thickness = 3
	stroke.Parent = label
	return board
end

-- A striped cloth awning. `cframe` is the middle of its top edge, at the wall.
function VillageKit.awning(parent: Instance, cframe: CFrame, width: number, color: Color3)
	local count = math.floor(width / 2.6)
	local stripe = width / count
	-- Short and high, so it doesn't hide the goods from a camera above the player.
	local reach = 3.6
	local tilt = cframe * CFrame.Angles(math.rad(-15), 0, 0)
	for i = 1, count do
		local x = -width / 2 + (i - 0.5) * stripe
		local shade = if i % 2 == 0 then Color3.fromRGB(250, 243, 228) else color
		deco(parent, "Awning", Vector3.new(stripe, 0.25, reach), tilt * CFrame.new(x, 0, -reach / 2), shade, M.Fabric)
		-- A little flap hangs off the front of each stripe.
		deco(
			parent,
			"AwningFlap",
			Vector3.new(stripe * 0.94, 0.8, 0.2),
			CFrame.new((tilt * CFrame.new(x, -0.05, -reach + 0.05)).Position)
				* cframe.Rotation
				* CFrame.new(0, -0.35, 0),
			shade,
			M.Fabric
		)
	end
end

-- Props -----------------------------------------------------------------------------

function VillageKit.barrel(parent: Instance, at: CFrame, filling: Color3?)
	pillar(parent, "Barrel", 3, 2.4, at * CFrame.new(0, 1.5, 0), C.Plank, M.WoodPlanks, true)
	for _, y in { 0.6, 2.4 } do
		pillar(parent, "BarrelHoop", 0.3, 2.55, at * CFrame.new(0, y, 0), C.Iron, M.Metal)
	end
	if filling then
		pillar(parent, "BarrelTop", 0.3, 2.1, at * CFrame.new(0, 3, 0), filling, M.Neon)
	end
end

function VillageKit.crate(parent: Instance, at: CFrame, size: number)
	block(parent, "Crate", Vector3.one * size, at * CFrame.new(0, size / 2, 0), C.Plank, M.WoodPlanks)
	for _, y in { 0.12, size - 0.12 } do
		deco(parent, "CrateTrim", Vector3.new(size + 0.2, 0.35, size + 0.2), at * CFrame.new(0, y, 0), C.Timber, M.Wood)
	end
end

-- A broad tree with a round canopy.
function VillageKit.tree(parent: Instance, at: CFrame, scale: number, leaves: Color3?)
	local color = leaves or C.Leaf
	pillar(parent, "Trunk", 9 * scale, 1.8 * scale, at * CFrame.new(0, 4.5 * scale, 0), C.Timber, M.Wood, true)
	-- Two roots and a branch, then the canopy: dark underneath, light on top.
	for _, root in { { 1, 0.6 }, { -0.8, 2.9 } } do
		deco(
			parent,
			"Root",
			Vector3.new(0.9, 0.8, 2.6) * scale,
			at * CFrame.Angles(0, root[2], 0) * CFrame.new(0, 0.25 * scale, -1.2 * scale) * CFrame.Angles(-0.3, 0, 0),
			C.Timber,
			M.Wood
		)
	end
	for _, blob in
		{
			{ 0, 10.4, 0, 8.6, 0 },
			{ 3.2, 9, 1.4, 6.2, -0.16 },
			{ -3, 9.2, -1.5, 6.6, -0.12 },
			{ -0.8, 8.8, 3.2, 5.8, -0.16 },
			{ 1.2, 9, -3.1, 5.6, -0.08 },
			{ -0.9, 13.2, 0.4, 5.6, 0.12 },
			{ 1.9, 12, -0.6, 5, 0.18 },
		}
	do
		deco(
			parent,
			"Leaves",
			Vector3.one * blob[4] * scale,
			at * CFrame.new(blob[1] * scale, blob[2] * scale, blob[3] * scale),
			if blob[5] < 0
				then color:Lerp(Color3.new(), -blob[5])
				else color:Lerp(Color3.fromRGB(255, 250, 190), blob[5]),
			M.LeafyGrass,
			Enum.PartType.Ball
		)
	end
end

-- A round bush made of a few overlapping balls, sometimes with flowers on it.
function VillageKit.bush(parent: Instance, at: CFrame, size: number, flowers: Color3?)
	for i, blob in { { 0, 0.3, 0, 1 }, { 0.55, 0.2, 0.2, 0.75 }, { -0.5, 0.22, -0.15, 0.8 } } do
		deco(
			parent,
			"Bush",
			Vector3.one * size * blob[4],
			at * CFrame.new(blob[1] * size, blob[2] * size, blob[3] * size),
			if i == 2 then C.Leaf else C.DarkLeaf,
			M.Grass,
			Enum.PartType.Ball
		)
	end
	if flowers then
		for i = 0, 4 do
			local a = i * 1.257
			deco(
				parent,
				"Flower",
				Vector3.one * 0.5,
				at * CFrame.new(math.cos(a) * size * 0.4, size * 0.62, math.sin(a) * size * 0.36),
				flowers,
				M.SmoothPlastic,
				Enum.PartType.Ball
			)
		end
	end
end

-- A low clump of flowers.
function VillageKit.flowers(parent: Instance, at: CFrame, color: Color3, random: Random)
	local turn = at * CFrame.Angles(0, random:NextNumber(0, 6), 0)
	for i, clump in { { 0, 0, 1.9 }, { 1, 0.6, 1.4 } } do
		deco(
			parent,
			"FlowerLeaves",
			Vector3.one * clump[3],
			turn * CFrame.new(clump[1], -0.1, clump[2]),
			if i == 1 then C.DarkLeaf else C.Leaf,
			M.LeafyGrass,
			Enum.PartType.Ball
		)
	end
	for i, flower in { { 0.2, 0.95, -0.4, 0.75 }, { -0.7, 0.7, 0.3, 0.65 }, { 1.2, 0.75, 0.5, 0.7 } } do
		deco(
			parent,
			"Flower",
			Vector3.one * flower[4],
			turn * CFrame.new(flower[1], flower[2], flower[3]),
			if i == 2 then Color3.fromRGB(255, 248, 235) else color,
			M.SmoothPlastic,
			Enum.PartType.Ball
		)
	end
end

-- A mossy boulder, mostly sunk into the grass.
function VillageKit.rock(parent: Instance, at: CFrame, size: number, turn: number)
	local spun = at * CFrame.Angles(0, turn, 0)
	for i, lump in { { 0, 0.05, 0, 1 }, { 0.5, -0.05, 0.2, 0.72 }, { -0.35, -0.08, 0.35, 0.6 } } do
		local p = deco(
			parent,
			"Rock",
			Vector3.one * size * lump[4],
			spun * CFrame.new(lump[1] * size, lump[2] * size, lump[3] * size),
			if i == 3 then C.DarkStone:Lerp(C.DarkLeaf, 0.45) else C.Stone:Lerp(C.DarkStone, (i - 1) * 0.6),
			M.Slate,
			Enum.PartType.Ball
		)
		p.CanCollide = i == 1
	end
end

-- Ivy climbing one side of a wall. `cframe` is the wall's bottom corner on the
-- outside, with -Z pointing away from the wall. The ivy spreads toward +X.
function VillageKit.ivy(parent: Instance, cframe: CFrame, width: number, height: number, random: Random)
	local rows = math.floor(height / 1.9)
	for row = 0, rows do
		-- Thinner toward the top.
		local reach = width * (1 - row / (rows + 1)) * random:NextNumber(0.75, 1.1)
		for i = 0, math.floor(reach / 2.3) do
			deco(
				parent,
				"Ivy",
				Vector3.new(random:NextNumber(2.2, 3), random:NextNumber(1.9, 2.6), 0.5),
				cframe
					* CFrame.new(i * 2.2 + random:NextNumber(-0.2, 0.2), 1 + row * 1.9, -0.35)
					* CFrame.Angles(0, 0, random:NextNumber(-0.5, 0.5)),
				C.DarkLeaf:Lerp(C.Leaf, random:NextNumber()),
				M.LeafyGrass
			)
		end
	end
end

-- Big stones up the four corners of a building. `at` is the ground in the middle.
function VillageKit.cornerStones(parent: Instance, at: CFrame, width: number, depth: number, height: number)
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			for i = 0, math.floor(height / 1.5) - 1 do
				local long = i % 2 == 0
				deco(
					parent,
					"CornerStone",
					Vector3.new(if long then 2.6 else 1.7, 1.4, if long then 1.7 else 2.6),
					at * CFrame.new(x * (width / 2 - 0.5), 0.75 + i * 1.5, z * (depth / 2 - 0.5)),
					if (i + x) % 3 == 0 then C.DarkStone else C.Stone,
					M.Slate
				)
			end
		end
	end
end

-- A stone trough of flowers.
function VillageKit.planter(parent: Instance, at: CFrame, width: number, flowers: Color3)
	block(parent, "Planter", Vector3.new(width, 1.5, 2.4), at * CFrame.new(0, 0.75, 0), C.Stone, M.Cobblestone)
	deco(parent, "PlanterLeaves", Vector3.new(width - 0.5, 0.8, 1.9), at * CFrame.new(0, 1.7, 0), C.Leaf, M.Grass)
	local count = math.floor(width / 1.7)
	for i = 0, count - 1 do
		deco(
			parent,
			"Flower",
			Vector3.one * 0.95,
			at * CFrame.new((i - (count - 1) / 2) * 1.6, 2.3, (i % 2) * 0.8 - 0.4),
			if i % 3 == 0 then Color3.fromRGB(255, 248, 235) else flowers,
			M.SmoothPlastic,
			Enum.PartType.Ball
		)
	end
end

-- A weathervane. `at` is the ridge it stands on.
function VillageKit.weathervane(parent: Instance, at: CFrame, turn: number)
	deco(parent, "Vane", Vector3.new(0.25, 4, 0.25), at * CFrame.new(0, 2, 0), C.Iron, M.Metal)
	local arrow = at * CFrame.new(0, 3.6, 0) * CFrame.Angles(0, turn, 0)
	deco(parent, "Vane", Vector3.new(0.2, 0.25, 3.6), arrow, C.Iron, M.Metal)
	deco(parent, "Vane", Vector3.new(0.2, 1.2, 0.9), arrow * CFrame.new(0, 0, 1.6), C.Iron, M.Metal)
	deco(
		parent,
		"Vane",
		Vector3.new(0.2, 0.8, 0.8),
		arrow * CFrame.new(0, 0, -1.8) * CFrame.Angles(math.rad(45), 0, 0),
		Color3.fromRGB(240, 190, 70),
		M.Metal
	)
end

-- An invisible spot where the client puts a villager at work (see
-- VillageController for the jobs). -Z is the way they face.
function VillageKit.villagerSpot(parent: Instance, at: CFrame, job: string)
	local p = deco(parent, "VillagerSpot", Vector3.one, at, C.Plank, M.SmoothPlastic)
	p.Transparency = 1
	p.CastShadow = false
	p:SetAttribute("Job", job)
	CollectionService:AddTag(p, "VillagerSpot")
end

-- A picket fence between two ground points.
function VillageKit.fence(parent: Instance, from: Vector3, to: Vector3)
	local length = (to - from).Magnitude
	local along = CFrame.lookAt(from, to)
	for _, y in { 1, 2.2 } do
		local rail = block(
			parent,
			"FenceRail",
			Vector3.new(0.3, 0.35, length),
			along * CFrame.new(0, y, -length / 2),
			C.Plank,
			M.Wood
		)
		rail.CastShadow = false
	end
	local count = math.max(2, math.floor(length / 4))
	for i = 0, count do
		deco(
			parent,
			"FencePost",
			Vector3.new(0.6, 3.2, 0.6),
			along * CFrame.new(0, 1.6, -length * i / count),
			C.Timber,
			M.Wood
		)
	end
end

return VillageKit
