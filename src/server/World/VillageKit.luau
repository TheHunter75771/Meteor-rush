--!strict
--[[
	VillageKit: the building blocks every village building is made from.

	Walls, roofs, timber beams, windows, doors, chimneys, barrels, trees and
	signs. Everything is placed relative to an `at` CFrame: the ground at the
	middle of the building, with -Z facing the street.

	Each piece uses the modeled meshes from VillageMeshes once they are uploaded,
	and plain parts until then.

	Lamps and windows get the "NightLight" tag, so the day and night cycle can
	switch them on when it gets dark.
]]

local CollectionService = game:GetService("CollectionService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MeshAssets = require(script.Parent.Parent.Services.MeshAssets)
local VillagerItems = require(ReplicatedStorage.Shared.VillagerItems)
local NatureKit = require(script.Parent.NatureKit)
local Age = require(script.Parent.VillageAge)
local Meshes = require(script.Parent.VillageMeshes)
local WorldParts = require(script.Parent.WorldParts)

local VillageKit = {}

VillageKit.Colors = {
	Timber = Color3.fromRGB(98, 74, 54),
	DarkTimber = Color3.fromRGB(70, 53, 41),
	Plank = Color3.fromRGB(134, 105, 76),
	Plaster = Color3.fromRGB(222, 211, 188),
	Stone = Color3.fromRGB(142, 135, 124),
	DarkStone = Color3.fromRGB(104, 99, 93),
	Mortar = Color3.fromRGB(116, 108, 96),
	Iron = Color3.fromRGB(46, 46, 50),
	Glow = Color3.fromRGB(255, 200, 120),
	Leaf = Color3.fromRGB(88, 122, 58),
	DarkLeaf = Color3.fromRGB(62, 92, 46),
}
local C = VillageKit.Colors
local M = Enum.Material

-- Paint and cloth fade in the sun. Takes some of the strength out of a color, so
-- a shop keeps its color without looking like plastic.
function VillageKit.faded(color: Color3, amount: number?): Color3
	local hue, saturation, value = color:ToHSV()
	local fade = amount or 0.35
	return Color3.fromHSV(hue, saturation * (1 - fade), value * (1 - fade * 0.3))
end
local faded = VillageKit.faded

-- Basic shapes ------------------------------------------------------------------

-- Puts a modeled beam or board wall where a plain wooden part would go: wood
-- that is long and thin becomes a hand-cut beam, and flat planks become boards.
-- Returns nil if the shape fits neither, or the meshes aren't uploaded.
local function woodMesh(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material
): MeshPart?
	local longest = math.max(size.X, size.Y, size.Z)
	local shortest = math.min(size.X, size.Y, size.Z)
	local middle = size.X + size.Y + size.Z - longest - shortest
	local mesh: MeshPart?
	if material == M.Wood and longest > middle * 1.8 and longest > 1.2 then
		-- The beam mesh runs along Z.
		local turn, across, up = CFrame.identity, size.X, size.Y
		if longest == size.X then
			turn, across, up = CFrame.Angles(0, math.pi / 2, 0), size.Z, size.Y
		elseif longest == size.Y then
			turn, across, up = CFrame.Angles(math.pi / 2, 0, 0), size.X, size.Z
		end
		mesh = Meshes.place(parent, "Timber", cframe * turn, color, material, Vector3.new(across, up, longest / 8))
	elseif material == M.WoodPlanks and shortest < 2.5 and middle > 1.2 then
		-- The boards run up Y, side by side along X, and are thin in Z.
		local along, thin = Vector3.yAxis, Vector3.zAxis
		if longest == size.X then
			along = Vector3.xAxis
		elseif longest == size.Z then
			along = Vector3.zAxis
		end
		if shortest == size.X then
			thin = Vector3.xAxis
		elseif shortest == size.Y then
			thin = Vector3.yAxis
		end
		local turn = CFrame.fromMatrix(Vector3.zero, along:Cross(thin), along, thin)
		local by = Vector3.new(middle / 8, longest / 8, shortest)
		-- Plain wood: the plank texture would draw a second set of gaps across the boards.
		mesh = Meshes.place(parent, "Boards", cframe * turn, color, M.Wood, by)
	end
	if mesh then
		mesh.Name = name
		if name == "Timber" then
			mesh.CastShadow = false -- framing that lies on a wall
		end
	end
	return mesh
end

-- A solid block. Under a modeled piece it stays as a hidden wall to walk against.
function VillageKit.block(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material
): Part
	local p = WorldParts.part({
		Name = name,
		Size = size,
		CFrame = cframe,
		Color = color,
		Material = material,
		Parent = parent,
	})
	if woodMesh(parent, name, size, cframe, color, material) then
		p.Transparency = 1
		p.CastShadow = false
	end
	return p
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
): BasePart
	local mesh = if shape == nil then woodMesh(parent, name, size, cframe, color, material) else nil
	if mesh then
		return mesh
	end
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
): BasePart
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
): BasePart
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

-- An unseen solid block that players walk against, under a mesh.
local function stopper(parent: Instance, size: Vector3, cframe: CFrame)
	local p = VillageKit.block(parent, "Stopper", size, cframe, C.Stone, M.SmoothPlastic)
	p.Transparency = 1
	p.CastShadow = false
end
VillageKit.stopper = stopper

-- Dresses the sides of a stone block with modeled stones. `at` is the middle of
-- its bottom. The block itself shows between the stones, as mortar.
function VillageKit.stonework(parent: Instance, at: CFrame, size: Vector3, color: Color3)
	if not Meshes.has("StoneFace") then
		return
	end
	local low = size.Y < 2.5 -- one row of big footing stones
	for i = 0, 3 do
		local wide = if i % 2 == 0 then size.X else size.Z
		local deep = if i % 2 == 0 then size.Z else size.X
		local face = at * CFrame.Angles(0, i * math.pi / 2, 0) * CFrame.new(0, 0, -deep / 2)
		local across = math.max(1, math.round(wide / 8))
		local up = if low then 1 else math.max(1, math.round(size.Y / 8))
		for x = 1, across do
			for y = 1, up do
				local spot = face * CFrame.new((x - (across + 1) / 2) * wide / across, (y - 1) * size.Y / up, 0.22)
				local shade = color:Lerp(Color3.new(), ((x * 3 + y * 5 + i * 2) % 4) * 0.03)
				if low then
					Meshes.place(parent, "StoneBase", spot, shade, M.Slate, Vector3.new(wide / across / 8, size.Y, 1))
				else
					local by = Vector3.new(wide / across / 8, size.Y / up / 8, 1)
					Meshes.place(parent, "StoneFace", spot, shade, M.Slate, by)
				end
			end
		end
	end
end

-- A stone block with modeled stones on its sides. `at` is the middle of its bottom.
function VillageKit.masonry(parent: Instance, name: string, size: Vector3, at: CFrame, color: Color3)
	local dressed = Meshes.has("StoneFace")
	block(
		parent,
		name,
		size,
		at * CFrame.new(0, size.Y / 2, 0),
		if dressed then C.Mortar else color,
		if dressed then M.Concrete else M.Cobblestone
	)
	VillageKit.stonework(parent, at, size, color)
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
	paint: Color3,
	overhang: number?
)
	local color = faded(paint, 0.4)
	local over = overhang or 1.6
	local slope = math.atan(rise / (width / 2))
	local length = math.sqrt((width / 2) ^ 2 + rise ^ 2) + over
	local rows = math.max(3, math.floor(length / 3))
	local rowLength = length / rows
	local ridge = cframe * CFrame.new(0, rise, 0)
	for _, side in { -1, 1 } do
		local down = ridge * CFrame.Angles(0, 0, -side * slope)
		local boards = block(
			parent,
			"Roof",
			Vector3.new(length, 0.5, depth + over * 2),
			down * CFrame.new(side * length / 2, 0.25, 0),
			color:Lerp(Color3.new(), 0.25),
			M.WoodPlanks
		)
		CollectionService:AddTag(boards, "DripRoof") -- rain runs off its lower edge (AtmosphereController)
		-- Patches of modeled tiles, each a slightly different shade.
		local span = depth + over * 2 + 0.3
		local down8, across8 = math.max(1, math.round(length / 8)), math.max(1, math.round(span / 8))
		local uphill = down * CFrame.Angles(0, if side < 0 then math.pi else 0, 0)
		local tiled = false
		for i = 1, down8 do
			for j = 1, across8 do
				local shade = color:Lerp(
					if (i + j) % 2 == 0 then Color3.new() else Color3.new(1, 1, 1),
					((i * 3 + j * 7) % 5) * 0.016
				)
				local tiles = Meshes.place(
					parent,
					if (i + j) % 2 == 0 then "RoofTiles" else "RoofTilesB",
					uphill * CFrame.new((i - 1) * length / down8, 0.5, (j - (across8 + 1) / 2) * span / across8),
					shade,
					M.Slate,
					Vector3.new(length / down8 / 8, 1, span / across8 / 8)
				)
				tiled = tiles ~= nil
			end
		end
		if length > 7 then
			Age.moss(parent, uphill * CFrame.new(0, 0.72, 0), length, span)
		end
		for i = 1, if tiled then 0 else rows do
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
	local caps = math.max(1, math.round((depth + over * 2) / 8))
	local capLength = (depth + over * 2 + 0.5) / caps
	local capped = false
	for i = 1, caps do
		local spot = ridge * CFrame.new(0, 0.55, (i - (caps + 1) / 2) * capLength)
		local shade = color:Lerp(Color3.new(), 0.16)
		capped = Meshes.place(parent, "RidgeTiles", spot, shade, M.Slate, Vector3.new(1, 1, capLength / 8)) ~= nil
	end
	if not capped then
		deco(
			parent,
			"RidgeBeam",
			Vector3.new(1, 0.8, depth + over * 2 + 0.8),
			ridge * CFrame.new(0, 0.8, 0),
			C.DarkTimber,
			M.Wood
		)
	end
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
	if Meshes.place(parent, "Lantern", cframe, C.Iron, M.Metal) then
		local pane = Meshes.place(parent, "LanternGlass", cframe, C.Glow, if alwaysOn then M.Neon else M.Glass)
		if pane and alwaysOn then
			WorldParts.light(pane, C.Glow, 20, 0.9)
		elseif pane then
			VillageKit.nightLight(pane, 18, 1.2)
		end
		return
	end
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
		WorldParts.light(glass, C.Glow, 20, 0.9)
	else
		VillageKit.nightLight(glass, 18, 1.2)
	end
end

-- A street lamp with one lantern on an arm. `at` is the ground; the arm points -Z.
function VillageKit.lampPost(parent: Instance, at: CFrame)
	if Meshes.place(parent, "LampPost", at, C.Iron, M.Metal) then
		stopper(parent, Vector3.new(1, 11, 1), at * CFrame.new(0, 5.5, 0))
		VillageKit.lantern(parent, at * CFrame.new(0, 10.2, -2.3))
		return
	end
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
	paint: Color3,
	flowers: Color3?
)
	local shutter = faded(paint)
	local glass =
		deco(parent, "Window", Vector3.new(width, height, 0.2), cframe, Color3.fromRGB(120, 150, 170), M.Glass)
	-- Sky-colored by day and glowing at night (see SkyController). It casts no
	-- light of its own: there are too many windows.
	CollectionService:AddTag(glass, "NightWindow")
	if flowers == nil and height > 3 then
		Age.streaks(parent, cframe * CFrame.new(0, -height / 2 - 0.35, 0.14), width + 0.8)
		Age.windowCrack(parent, cframe * CFrame.new(0, 0, 0.14), width, height)
	end
	local by = Vector3.new(width / 3.6, height / 3.6, 1)
	if Meshes.place(parent, "WindowFrame", cframe, C.DarkTimber, M.Wood, by) then
		local leaf = width * 0.42
		for _, side in { -1, 1 } do
			Meshes.place(
				parent,
				"Shutter",
				cframe * CFrame.new(side * (width * 0.6 + leaf / 2), 0, 0),
				shutter,
				M.Wood,
				Vector3.new(leaf / 1.5, (height + 0.4) / 4, 1)
			)
		end
		if flowers then
			local box = cframe * CFrame.new(0, -height / 2 - 0.55, 0)
			local wide = Vector3.new((width + 0.6) / 4.4, 1, 1)
			Meshes.place(parent, "FlowerBox", box, C.Plank, M.Wood, wide)
			Meshes.place(parent, "BoxLeaves", box, C.Leaf, M.Plaster, wide)
			Meshes.place(parent, "BoxBlooms", box, faded(flowers, 0.15), M.Plaster, wide)
		end
		return
	end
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
		deco(
			parent,
			"FlowerLeaves",
			Vector3.new(width + 0.3, 0.5, 0.9),
			sill * CFrame.new(0, 0.55, 0),
			C.Leaf,
			M.Plaster
		)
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
function VillageKit.door(parent: Instance, cframe: CFrame, paint: Color3)
	local color = faded(paint)
	local step =
		block(parent, "DoorStep", Vector3.new(6, 0.6, 2.6), cframe * CFrame.new(0, 0.3, -1.2), C.Stone, M.Cobblestone)
	CollectionService:AddTag(step, "Sandbags") -- piled along its front before a storm
	local sill = cframe * CFrame.new(0, 0.6, 0)
	if Meshes.place(parent, "DoorLeaf", sill, color, M.Wood) then
		Meshes.place(parent, "DoorFrame", sill, C.Stone, M.Slate)
		Meshes.place(parent, "DoorIron", sill, C.Iron, M.Metal)
		return
	end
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

-- A square stack of cut stones. `cframe` is the middle of its bottom.
function VillageKit.stoneStack(parent: Instance, cframe: CFrame, size: Vector3)
	local pieces = math.max(1, math.round(size.Y / 7))
	local by = Vector3.new(size.X / 2.6, size.Y / pieces / 8, size.Z / 2.6)
	local modeled = false
	for i = 0, pieces - 1 do
		local spot = cframe * CFrame.new(0, i * size.Y / pieces, 0) * CFrame.Angles(0, i * math.pi, 0)
		modeled = Meshes.place(parent, "ChimneyStack", spot, C.Stone, M.Slate, by) ~= nil
	end
	local core = if modeled then size - Vector3.new(0.25, 0, 0.25) else size
	local color, material = if modeled then C.Mortar else C.Stone, if modeled then M.Concrete else M.Cobblestone
	block(parent, "Chimney", core, cframe * CFrame.new(0, size.Y / 2, 0), color, material)
end

-- A stone chimney with smoke. `cframe` is the middle of its bottom.
function VillageKit.chimney(parent: Instance, cframe: CFrame, height: number, smoke: Color3?)
	local clay = Color3.fromRGB(150, 92, 68)
	local pot: BasePart? =
		Meshes.place(parent, "ChimneyPot", cframe * CFrame.new(-0.6, height + 1, 0), clay, M.Concrete)
	local modeled = pot ~= nil
	if modeled then
		VillageKit.stoneStack(parent, cframe, Vector3.new(2.6, height, 2.6))
		Meshes.place(parent, "ChimneyTop", cframe * CFrame.new(0, height - 0.1, 0), C.DarkStone, M.Slate)
		local short = Vector3.new(0.85, 0.7, 0.85)
		Meshes.place(parent, "ChimneyPot", cframe * CFrame.new(0.85, height + 1, 0.2), clay, M.Concrete, short)
	else
		block(
			parent,
			"Chimney",
			Vector3.new(2.6, height, 2.6),
			cframe * CFrame.new(0, height / 2, 0),
			C.Stone,
			M.Cobblestone
		)
		deco(parent, "ChimneyCap", Vector3.new(3.4, 0.7, 3.4), cframe * CFrame.new(0, height, 0), C.DarkStone, M.Slate)
		pot = pillar(
			parent,
			"ChimneyPot",
			1.2,
			1.4,
			cframe * CFrame.new(0, height + 0.9, 0),
			Color3.fromRGB(165, 88, 60),
			M.Slate
		)
	end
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
	emitter.EmissionDirection = if modeled then Enum.NormalId.Top else Enum.NormalId.Right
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
): BasePart
	local rim = Vector3.new((width + 0.3) / 10, (height + 0.3) / 4, 1)
	if not Meshes.place(parent, "SignFrame", cframe * CFrame.new(0, 0, -0.12), C.DarkTimber, M.Wood, rim) then
		deco(
			parent,
			"SignFrame",
			Vector3.new(width + 0.8, height + 0.8, 0.5),
			cframe * CFrame.new(0, 0, 0.2),
			C.DarkTimber,
			M.SmoothPlastic
		)
	end
	-- A plain part, because the words are drawn on its flat front.
	local board =
		deco(parent, "Sign", Vector3.new(width, height, 0.5), cframe, faded(color), M.Wood, Enum.PartType.Block)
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
function VillageKit.awning(parent: Instance, cframe: CFrame, width: number, paint: Color3)
	local color = faded(paint, 0.25)
	local count = math.floor(width / 2.6)
	local stripe = width / count
	-- Short and high, so it doesn't hide the goods from a camera above the player.
	local reach = 3.6
	local tilt = cframe * CFrame.Angles(math.rad(-15), 0, 0)
	for i = 1, count do
		local x = -width / 2 + (i - 0.5) * stripe
		local shade = if i % 2 == 0 then Color3.fromRGB(228, 218, 196) else color
		local by = Vector3.new(stripe / 2.6, 0.85, 1)
		if Meshes.place(parent, "AwningStripe", cframe * CFrame.new(x, 0, 0), shade, M.Plaster, by) then
			continue
		end
		deco(parent, "Awning", Vector3.new(stripe, 0.25, reach), tilt * CFrame.new(x, 0, -reach / 2), shade, M.Plaster)
		-- A little flap hangs off the front of each stripe.
		deco(
			parent,
			"AwningFlap",
			Vector3.new(stripe * 0.94, 0.8, 0.2),
			CFrame.new((tilt * CFrame.new(x, -0.05, -reach + 0.05)).Position)
				* cframe.Rotation
				* CFrame.new(0, -0.35, 0),
			shade,
			M.Plaster
		)
	end
end

-- Props -----------------------------------------------------------------------------

function VillageKit.barrel(parent: Instance, at: CFrame, filling: Color3?)
	if Meshes.place(parent, "Barrel", at, C.Plank, M.Wood) then
		Meshes.place(parent, "BarrelHoops", at, C.Iron, M.Metal)
		stopper(parent, Vector3.new(2, 3, 2), at * CFrame.new(0, 1.5, 0))
		return
	end
	pillar(parent, "Barrel", 3, 2.4, at * CFrame.new(0, 1.5, 0), C.Plank, M.WoodPlanks, true)
	for _, y in { 0.6, 2.4 } do
		pillar(parent, "BarrelHoop", 0.3, 2.55, at * CFrame.new(0, y, 0), C.Iron, M.Metal)
	end
	if filling then
		pillar(parent, "BarrelTop", 0.3, 2.1, at * CFrame.new(0, 3, 0), filling, M.Neon)
	end
end

-- Stands one of the painted items on the ground at `at`, or returns false if it
-- isn't uploaded. `size` stretches it evenly (1 = as listed in VillagerItems).
function VillageKit.item(parent: Instance, name: string, at: CFrame, size: number?): boolean
	local original = MeshAssets.kitPiece(name, "Items")
	if original == nil then
		return false
	end
	local by = size or 1
	local part = original:Clone()
	local offset = VillagerItems.fit(name, part)
	part.Size *= by
	part.Name = name
	part.CFrame = at * CFrame.new(offset.Position * by) * offset.Rotation
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Parent = parent
	return true
end

function VillageKit.crate(parent: Instance, at: CFrame, size: number)
	if Meshes.place(parent, "WoodCrate", at, C.Plank, M.Wood, Vector3.one * size / 2) then
		stopper(parent, Vector3.one * size, at * CFrame.new(0, size / 2, 0))
		return
	end
	block(parent, "Crate", Vector3.one * size, at * CFrame.new(0, size / 2, 0), C.Plank, M.WoodPlanks)
	for _, y in { 0.12, size - 0.12 } do
		deco(parent, "CrateTrim", Vector3.new(size + 0.2, 0.35, size + 0.2), at * CFrame.new(0, y, 0), C.Timber, M.Wood)
	end
end

-- A woven basket, open at the top.
function VillageKit.basket(parent: Instance, at: CFrame)
	if not Meshes.place(parent, "Basket", at, C.Plank, M.Plaster) then
		pillar(parent, "Basket", 1.6, 2.3, at * CFrame.new(0, 0.8, 0), C.Plank, M.WoodPlanks)
	end
end

local TREE_HEIGHT = 15 -- studs, at scale 1

-- Random numbers that depend only on the spot, so every server grows the same plants.
local function seeded(at: CFrame): Random
	return Random.new(math.floor(math.abs(at.X * 31 + at.Z * 17)))
end

-- A broad tree with a round canopy.
function VillageKit.tree(parent: Instance, at: CFrame, scale: number, kind: NatureKit.TreeKind?)
	NatureKit.tree(parent, kind or "Oak", at.Position, TREE_HEIGHT * scale, seeded(at))
end

-- A leafy bush, sometimes with flowers on it.
function VillageKit.bush(parent: Instance, at: CFrame, size: number, flowers: Color3?)
	NatureKit.bush(parent, at.Position, size * 1.5, seeded(at))
	if flowers then
		local top = at * CFrame.new(0, size * 0.72 - 1.35, 0)
		local wide = Vector3.new(size * 0.38, 1, size * 0.38)
		Meshes.place(parent, "FlowerHeads", top, faded(flowers, 0.15), M.Plaster, wide)
	end
end

-- A low clump of flowers.
function VillageKit.flowers(parent: Instance, at: CFrame, color: Color3, random: Random)
	local turn = at * CFrame.Angles(0, random:NextNumber(0, 6), 0)
	local size = Vector3.one * random:NextNumber(0.8, 1.15)
	if Meshes.place(parent, "FlowerStems", turn, C.Leaf, M.Plaster, size) then
		Meshes.place(parent, "FlowerHeads", turn, faded(color, 0.15), M.Plaster, size)
		return
	end
	for i, clump in { { 0, 0, 1.9 }, { 1, 0.6, 1.4 } } do
		deco(
			parent,
			"FlowerLeaves",
			Vector3.one * clump[3],
			turn * CFrame.new(clump[1], -0.1, clump[2]),
			if i == 1 then C.DarkLeaf else C.Leaf,
			M.Plaster,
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
function VillageKit.rock(parent: Instance, at: CFrame, size: number, color: Color3?)
	NatureKit.rock(parent, at.Position, size * 1.4, color or C.Stone:Lerp(C.DarkStone, 0.4), M.Slate, seeded(at))
end

-- Ivy climbing one side of a wall. `cframe` is the wall's bottom corner on the
-- outside, with -Z pointing away from the wall. The ivy spreads toward +X.
function VillageKit.ivy(parent: Instance, cframe: CFrame, width: number, height: number, random: Random)
	local by = Vector3.new(width / 6, height / 8.4 * random:NextNumber(0.85, 1), 1)
	if Meshes.place(parent, "Ivy", cframe * CFrame.new(width / 2, 0, 0), C.DarkLeaf, M.Plaster, by) then
		return
	end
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
				M.Plaster
			)
		end
	end
end

-- Big stones up the four corners of a building. `at` is the ground in the middle.
function VillageKit.cornerStones(parent: Instance, at: CFrame, width: number, depth: number, height: number)
	if Meshes.has("Quoins") then
		local pieces = math.max(1, math.round(height / 6))
		for i = 0, 3 do
			local x, z = if i % 2 == 0 then width else depth, if i % 2 == 0 then depth else width
			local corner = at * CFrame.Angles(0, i * math.pi / 2, 0) * CFrame.new(x / 2, 0, -z / 2)
			for y = 0, pieces - 1 do
				local spot = corner * CFrame.new(0, y * height / pieces, 0)
				local shade = C.Stone:Lerp(C.DarkStone, ((i + y) % 3) * 0.2)
				Meshes.place(parent, "Quoins", spot, shade, M.Slate, Vector3.new(1, height / pieces / 6, 1))
			end
		end
		return
	end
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
	local by = Vector3.new(width / 8, 1, 1)
	if Meshes.place(parent, "Trough", at, C.Stone, M.Slate, by) then
		stopper(parent, Vector3.new(width, 1.5, 2.4), at * CFrame.new(0, 0.75, 0))
		Meshes.place(parent, "TroughLeaves", at, C.Leaf, M.Plaster, by)
		Meshes.place(parent, "TroughBlooms", at, faded(flowers, 0.15), M.Plaster, by)
		return
	end
	block(parent, "Planter", Vector3.new(width, 1.5, 2.4), at * CFrame.new(0, 0.75, 0), C.Stone, M.Cobblestone)
	deco(parent, "PlanterLeaves", Vector3.new(width - 0.5, 0.8, 1.9), at * CFrame.new(0, 1.7, 0), C.Leaf, M.Plaster)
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
-- VillageController for the jobs). -Z is the way they face. `giver` is an Id from
-- Shared/Quests, for the villagers who give quests.
function VillageKit.villagerSpot(parent: Instance, at: CFrame, job: string, giver: string?)
	local p = deco(parent, "VillagerSpot", Vector3.one, at, C.Plank, M.SmoothPlastic)
	p.Transparency = 1
	p.CastShadow = false
	p:SetAttribute("Job", job)
	p:SetAttribute("Giver", giver)
	CollectionService:AddTag(p, "VillagerSpot")
end

-- A picket fence between two ground points.
function VillageKit.fence(parent: Instance, from: Vector3, to: Vector3)
	local length = (to - from).Magnitude
	local along = CFrame.lookAt(from, to)
	if Meshes.has("Fence") then
		local pieces = math.max(1, math.round(length / 6))
		for i = 0, pieces - 1 do
			local spot = along * CFrame.new(0, 0, -i * length / pieces)
			local shade = C.Timber:Lerp(C.Stone, 0.25 + (i % 3) * 0.12) -- silvered by the weather
			Meshes.place(parent, "Fence", spot, shade, M.Wood, Vector3.new(1, 1, length / pieces / 6))
		end
		deco(
			parent,
			"FencePost",
			Vector3.new(0.55, 3.5, 0.6),
			CFrame.new(to) * CFrame.new(0, 1.75, 0),
			C.Timber,
			M.Wood
		)
		stopper(parent, Vector3.new(0.4, 3, length), along * CFrame.new(0, 1.5, -length / 2))
		return
	end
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
