--!strict
--[[
	SnowController: the snow that lies on the land, on this device only.

	The server says how much snow there is (SkyService, attribute SnowCover).
	StormController whitens the ground itself. This does the rest:
	- Trees, bushes, grass, roads, fences and roofs turn white bit by bit.
	- Roofs get a real layer of snow that grows thicker.
	- Heaps of snow rise in the grass near you.
	- Everyone who walks through it leaves footprints, which fill in again.
	- The village children build snowmen when it is deep.

	Nothing here is solid, and everything gets its own color back when it melts.
	A part that changes color meanwhile (a tree that lightning burns black) keeps
	its new one.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Planet = require(ReplicatedStorage.Shared.Planet)
local PlotSpots = require(ReplicatedStorage.Shared.PlotSpots)
local NatureController = require(script.Parent.NatureController)
local WeatherController = require(script.Parent.WeatherController)

local SnowController = {}

local M = Enum.Material
local settings = Config.Weather.Snow
local WHITE = Color3.fromRGB(242, 246, 252)
local DEEP = 0.35 -- from this much snow on, steps crunch and leave prints

local folder: Folder

local function piece(name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	return part
end

-- Whitening ---------------------------------------------------------------------------------

-- How much snow sticks to a part, by name. Only things that are always outdoors. The
-- boards of a roof keep their color, because you see them from below; capRoof covers them.
local HOLDS: { [string]: number } = {
	RoofTiles = 0.9,
	RoofTilesB = 0.9,
	RidgeTiles = 0.95,
	Shingles = 0.9,
	SpireTiles = 0.85,
	ConeTiles = 0.85,
	ChimneyTop = 0.5,
	WellRim = 0.5,
	HutRoof = 0.9,
	MillCap = 0.75,
	MillGallery = 0.6,
	SiloDome = 0.85,
	AwningStripe = 0.75,
	StallStripe = 0.75,
	TentSide = 0.6,
	Square = 0.75,
	Road = 0.75,
	RoadStones = 0.6,
	RoadStonesB = 0.6,
	EdgeStones = 0.65,
	PavingRing = 0.6,
	Terrace = 0.6,
	TerraceEdge = 0.6,
	CampGround = 0.7,
	Steps = 0.6,
	RuinFloor = 0.6,
	StoneWall = 0.45,
	FountainRim = 0.45,
	MonumentStep = 0.5,
	VegetableBed = 0.75,
	FieldRow = 0.8,
	Soil = 0.8,
	HayBale = 0.65,
	Pumpkin = 0.45,
	Fence = 0.4,
	FenceRail = 0.6,
	BridgePlank = 0.6,
	DockEnd = 0.6,
	Plank = 0.5,
	CutLog = 0.5,
	LogSeat = 0.5,
	Log1Wood = 0.5,
	Log2Wood = 0.5,
	Stump = 0.5,
	DeadTree1 = 0.35,
	DeadTree2 = 0.35,
	TableTop = 0.6,
	Bench = 0.5,
	WagonBed = 0.5,
	Rock1 = 0.65,
	Block1 = 0.65,
	Block2 = 0.65,
	Block3 = 0.65,
	Block4 = 0.65,
	RockMoss1 = 0.85,
	RockMoss2 = 0.85,
	RockMoss3 = 0.85,
	RockMoss4 = 0.85,
	Rock2 = 0.65,
	Rock3 = 0.65,
	Rock4 = 0.65,
	StandingStone = 0.35,
	FallenColumn = 0.5,
	Hoodoo1Pale = 0.5,
	Hoodoo2Pale = 0.5,
	Hoodoo3Pale = 0.5,
	Hoodoo1Red = 0.2,
	Hoodoo2Red = 0.2,
	Hoodoo3Red = 0.2,
	DaisyPetals = 0.55,
	PoppyPetals = 0.55,
	FlowerHeads = 0.5,
	BoxBlooms = 0.4,
	TroughBlooms = 0.4,
	Litter1 = 0.85,
	Litter2 = 0.85,
	Twigs1 = 0.6,
	Twigs2 = 0.6,
	Mushrooms1Caps = 0.5,
	Mushrooms2Caps = 0.5,
	-- The sunlit top of a tree holds the snow, the leaves in its shade stay darker.
	Cactus1 = 0.3,
	Cactus2 = 0.3,
	Cactus3 = 0.3,
	Leaves = 0.7,
}
-- On the plots, where most things stand indoors.
local PLOT_HOLDS: { [string]: number } = {
	RoofPanel = 0.88,
	RoofUnit = 0.6,
	Floor = 0.6,
	GateRamp = 0.6,
	FrontRamp = 0.6,
	DroneDeck = 0.6,
	WayCap = 0.7,
}
local PLANTS: { [Enum.Material]: boolean } = { [M.Grass] = true, [M.LeafyGrass] = true }
local LEAVES = { "^%a+%dSun$", "Moss$", "Blades$", "Pads$", "Stems$", "^Fern%d", "^FarPine%d", "^Clover%d", "^Grass%d" }

local function holdOf(part: BasePart, onPlot: boolean): number
	if onPlot then
		return PLOT_HOLDS[part.Name] or 0
	end
	local named = HOLDS[part.Name]
	if named then
		return named
	elseif string.sub(part.Name, -5) == "Shade" then
		return 0.42
	elseif PLANTS[part.Material] then
		return 0.8
	end
	-- Leaves of the nature kit are known by name, without the number at the end.
	for _, leaf in LEAVES do
		if string.find(part.Name, leaf) then
			return 0.8
		end
	end
	return 0
end

type Coat = { Part: BasePart, Own: Color3, Shown: Color3, Hold: number }

local coats: { Coat } = {}
local coated: { [BasePart]: boolean } = {}
local lying = 0 -- the snow on show here, 0 to 1
local active = false -- true from the first flakes on the ground until all of it has melted
local COAT_STEPS = 16

local function paint(coat: Coat)
	local part = coat.Part
	local now = part.Color
	if now ~= coat.Shown then
		coat.Own = now -- something else gave it another color
	end
	local share = math.round(lying * COAT_STEPS) / COAT_STEPS * coat.Hold * settings.Whiteness
	local want = if share > 0 then coat.Own:Lerp(WHITE, share) else coat.Own
	if now ~= want then
		part.Color = want
	end
	coat.Shown = part.Color -- as Roblox rounds it
end

local function cover(item: Instance, onPlot: boolean)
	if not item:IsA("BasePart") or coated[item] or item.Transparency >= 1 then
		return
	end
	local hold = holdOf(item, onPlot)
	if hold > 0 then
		local coat = { Part = item, Own = item.Color, Shown = item.Color, Hold = hold }
		coated[item] = true
		table.insert(coats, coat)
		paint(coat)
	end
end

local place = 0 -- how far along the list we are

-- Goes round the list, a few parts each frame, so a whole map costs next to nothing.
local function paintSome(count: number)
	for _ = 1, math.min(count, #coats) do
		place = place % #coats + 1
		local coat = coats[place]
		if coat.Part.Parent == nil then
			-- Gone, or unloaded because it is far away. It may come back, so clean it.
			coat.Part.Color = coat.Own
			coated[coat.Part] = nil
			coats[place] = coats[#coats]
			table.remove(coats)
			if #coats == 0 then
				return
			end
		else
			paint(coat)
		end
	end
end

-- Snow on roofs -----------------------------------------------------------------------------

type Cap = { Part: Part, Roof: BasePart }
local caps: { [BasePart]: Cap } = {}
local capStep = -1

local function sizeCap(cap: Cap)
	local roof = cap.Roof
	-- Grows up from between the tiles, which lie up to half a stud above the boards.
	local top = roof.Size.Y / 2 - 0.05 + (settings.RoofDepth + 0.2) * lying
	local bottom = -0.1
	cap.Part.Size = Vector3.new(roof.Size.X - 0.3, top - bottom, roof.Size.Z - 0.2)
	cap.Part.CFrame = roof.CFrame * CFrame.new(0, (top + bottom) / 2, 0)
end

local function capRoof(roof: Instance)
	if not roof:IsA("BasePart") or caps[roof] or settings.RoofDepth <= 0 then
		return
	end
	local cap = { Part = piece("RoofSnow", Vector3.one, roof.CFrame, WHITE, M.Snow), Roof = roof }
	caps[roof] = cap
	sizeCap(cap)
	cap.Part.Parent = folder
end

local function updateCaps()
	for roof, cap in caps do
		if roof.Parent == nil then
			cap.Part:Destroy()
			caps[roof] = nil
		end
	end
	local step = math.round(lying * 40)
	if step ~= capStep then
		capStep = step
		for _, cap in caps do
			sizeCap(cap)
		end
	end
end

-- Finding it all ----------------------------------------------------------------------------

local function look(item: Instance, onPlot: boolean)
	cover(item, onPlot)
	-- Only the plain boards: a modeled copy of them can lie turned another way.
	if not onPlot and item:IsA("Part") and (item.Name == "Roof" or item.Name == "PorchRoof") then
		capRoof(item)
	end
end

local scan = 0 -- goes up when a new search starts, which ends the old one

local function lookAround()
	scan += 1
	local mine = scan
	task.spawn(function()
		local map = Workspace:FindFirstChild("Map")
		local plots = map and map:FindFirstChild("Plots")
		for _, root in { map, Workspace:FindFirstChild("GroundCover") } :: { Instance? } do
			if root == nil then
				continue
			end
			for i, item in root:GetDescendants() do
				if i % 1200 == 0 then
					task.wait()
					if mine ~= scan or not active then
						return
					end
				end
				if item.Parent and item:IsA("BasePart") then
					look(item, plots ~= nil and item:IsDescendantOf(plots))
				end
			end
		end
	end)
end

local function watch(root: Instance)
	root.DescendantAdded:Connect(function(item)
		if active and item:IsA("BasePart") then
			local plots = root:FindFirstChild("Plots")
			look(item, plots ~= nil and item:IsDescendantOf(plots))
		end
	end)
end

-- Heaps -------------------------------------------------------------------------------------

local GRID = 15 -- studs between places where a heap may rise
type Heap = { Part: Part?, Mesh: SpecialMesh?, Ground: Vector3, Full: Vector3 }
local heaps: { [string]: Heap } = {}
local heapCount = 0
local heapKey: string? = nil -- where the crater check left off

local groundRay = RaycastParams.new()
groundRay.RespectCanCollide = true
local HEAP_ON: { [Enum.Material]: boolean } =
	{ [M.Grass] = true, [M.LeafyGrass] = true, [M.Rock] = true, [M.Sand] = true }

-- The same spot always gives the same heap. Paths stay clear, and so do plots.
local function findHeap(gridX: number, gridZ: number, eye: Vector3): Heap
	local random = Random.new(gridX * 15731 + gridZ * 78923)
	local none: Heap = { Part = nil, Mesh = nil, Ground = Vector3.zero, Full = Vector3.zero }
	local x = (gridX + random:NextNumber(-0.45, 0.45)) * GRID
	local z = (gridZ + random:NextNumber(-0.45, 0.45)) * GRID
	if random:NextNumber() > 0.5 or PlotSpots.distance(x, z) < 8 then
		return none
	end
	local hit = Workspace:Raycast(Vector3.new(x, eye.Y + 70, z), Vector3.new(0, -160, 0), groundRay)
	if hit == nil or hit.Instance ~= Workspace.Terrain or not HEAP_ON[hit.Material] or hit.Normal.Y < 0.86 then
		return none
	end
	local side = hit.Normal:Cross(Vector3.zAxis).Unit
	local at = CFrame.fromMatrix(hit.Position, side, hit.Normal) * CFrame.Angles(0, random:NextNumber(0, 6.28), 0)
	local part = piece("SnowHeap", Vector3.one, at, WHITE, M.Snow)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Scale = Vector3.zero
	mesh.Parent = part
	part.Parent = folder
	return {
		Part = part,
		Mesh = mesh,
		Ground = hit.Position,
		Full = Vector3.new(random:NextNumber(5, 12), random:NextNumber(1, 2.6), random:NextNumber(4, 8)),
	}
end

local function dropHeap(key: string)
	local part = heaps[key].Part
	if part then
		part:Destroy()
		heapCount -= 1
	end
	heaps[key] = nil
	if heapKey == key then
		heapKey = nil
	end
end

local function updateHeaps(eye: Vector3)
	local quality = NatureController.quality()
	local steps = math.floor(settings.DriftRange * math.sqrt(quality) / GRID)
	local middleX, middleZ = math.round(eye.X / GRID), math.round(eye.Z / GRID)
	local most = settings.Drifts * quality
	local looked = 0
	for x = middleX - steps, middleX + steps do
		for z = middleZ - steps, middleZ + steps do
			local key = x .. "," .. z
			if heaps[key] == nil and looked < 12 and heapCount < most then
				looked += 1
				local heap = findHeap(x, z, eye)
				heaps[key] = heap
				if heap.Part then
					heapCount += 1
				end
			end
		end
	end
	local size = math.clamp((lying - 0.15) / 0.85, 0, 1)
	for key, heap in heaps do
		local where = string.split(key, ",")
		local gone =
			math.max(math.abs(tonumber(where[1]) :: number - middleX), math.abs(tonumber(where[2]) :: number - middleZ))
		if gone > steps + 1 then
			dropHeap(key)
		elseif heap.Mesh then
			heap.Mesh.Scale = heap.Full * Vector3.new(0.4 + 0.6 * size, size, 0.4 + 0.6 * size)
		end
	end
	-- Meteors dig craters: a heap whose ground is gone goes too.
	local key, heap = next(heaps, heapKey)
	heapKey = key
	if key and heap and heap.Part then
		local hit = Workspace:Raycast(heap.Ground + Vector3.yAxis * 4, Vector3.new(0, -12, 0), groundRay)
		if hit == nil or math.abs(hit.Position.Y - heap.Ground.Y) > 0.6 then
			dropHeap(key)
		end
	end
end

-- Footprints --------------------------------------------------------------------------------

type Print = { Part: Part, Left: number }
local prints: { Print } = {}
local nextPrint = 0
local PRINT_COLOR = Color3.fromRGB(150, 168, 200)
local roofRay = RaycastParams.new()
roofRay.RespectCanCollide = true

-- True when there is deep snow on this floor: outdoors, with no roof above it.
function SnowController.lies(floor: RaycastResult): boolean
	if lying < DEEP or Planet.isAt(floor.Position) then
		return false
	end
	local above = Workspace:Raycast(floor.Position + Vector3.yAxis * 7, Vector3.yAxis * 80, roofRay)
	return above == nil or above.Instance == Workspace.Terrain
end

-- Presses a foot into the snow under this character.
function SnowController.footprint(root: BasePart, left: boolean)
	local most = math.floor(settings.Footprints * NatureController.quality())
	if most < 1 then
		return
	end
	roofRay.FilterDescendantsInstances = if root.Parent then { root.Parent } else {}
	local ahead = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	if ahead.Magnitude < 0.1 then
		return
	end
	local side = root.CFrame.RightVector * (if left then -0.55 else 0.55)
	local hit = Workspace:Raycast(root.Position + side, Vector3.new(0, -8, 0), roofRay)
	if hit == nil then
		return
	end
	nextPrint = nextPrint % most + 1
	local mark = prints[nextPrint]
	if mark == nil then
		local part = piece("Footprint", Vector3.new(0.8, 0.12, 1.5), CFrame.identity, PRINT_COLOR, M.Snow)
		local mesh = Instance.new("SpecialMesh") -- round, like a shoe
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = part
		mark = { Part = part, Left = 0 }
		prints[nextPrint] = mark
	end
	local across = ahead:Cross(hit.Normal).Unit
	mark.Left = settings.FootprintTime
	mark.Part.CFrame = CFrame.fromMatrix(hit.Position + hit.Normal * 0.02, across, hit.Normal)
	mark.Part.Transparency = 0.35
	mark.Part.Parent = folder
end

local function updatePrints(step: number)
	-- Falling snow fills them in; without it they last twice as long.
	local pace = if lying < DEEP * 0.6 then 4 else 0.5 + 0.5 * math.min(1, WeatherController.snow() * 1.5)
	for _, mark in prints do
		if mark.Left > 0 then
			mark.Left -= step * pace
			if mark.Left <= 0 then
				mark.Part.Parent = nil
			else
				mark.Part.Transparency = 1 - 0.65 * math.min(1, mark.Left / settings.FootprintTime * 1.5)
			end
		end
	end
end

-- Snowmen -------------------------------------------------------------------------------------

type Snowman = { Spot: Vector3, Facing: Vector3, Hat: Color3, Scarf: Color3, Scale: number }
-- On the grass beside the ring road, looking at whoever walks there.
local SNOWMEN: { Snowman } = {
	{
		Spot = Vector3.new(-10, 0, 113),
		Facing = Vector3.new(-14, 0, 130),
		Hat = Color3.fromRGB(44, 42, 50),
		Scarf = Color3.fromRGB(196, 52, 48),
		Scale = 1,
	},
	{
		Spot = Vector3.new(-15, 0, 113.5),
		Facing = Vector3.new(-14, 0, 130),
		Hat = Color3.fromRGB(58, 92, 156),
		Scarf = Color3.fromRGB(240, 186, 66),
		Scale = 0.62,
	},
	{
		Spot = Vector3.new(20, 0, -112),
		Facing = Vector3.new(24, 0, -130),
		Hat = Color3.fromRGB(94, 66, 44),
		Scarf = Color3.fromRGB(70, 140, 96),
		Scale = 0.9,
	},
}
local snowmen: { Model } = {}

local function buildSnowman(plan: Snowman, ground: Vector3): Model
	local model = Instance.new("Model")
	model.Name = "Snowman"
	local foot = CFrame.lookAt(ground, Vector3.new(plan.Facing.X, ground.Y, plan.Facing.Z))
	local s = plan.Scale
	local coal, wood, carrot = Color3.fromRGB(34, 34, 38), Color3.fromRGB(92, 66, 46), Color3.fromRGB(240, 132, 44)
	local function add(size: Vector3, at: CFrame, color: Color3, material: Enum.Material, shape: Enum.PartType?)
		local at2 = foot * CFrame.new(at.Position * s) * at.Rotation
		local part = piece("Snowman", size * s, at2, color, material)
		part.Shape = shape or Enum.PartType.Block
		part.CastShadow = true
		part.Parent = model
	end
	local ball, rod = Enum.PartType.Ball, Enum.PartType.Cylinder
	local upright = CFrame.Angles(0, 0, math.pi / 2)
	add(Vector3.one * 3.8, CFrame.new(0, 1.5, 0), WHITE, M.Snow, ball)
	add(Vector3.one * 2.8, CFrame.new(0, 4, 0), WHITE, M.Snow, ball)
	add(Vector3.one * 2, CFrame.new(0, 5.9, 0), WHITE, M.Snow, ball)
	-- Face: two eyes, a carrot and a smile of coal.
	for _, side in { -1, 1 } do
		add(Vector3.one * 0.28, CFrame.new(side * 0.36, 6.2, -0.88), coal, M.Slate, ball)
		-- Arms are bent twigs.
		local arm = CFrame.new(side * 2.1, 4.7, -0.2) * CFrame.Angles(0, 0, side * 0.55)
		add(Vector3.new(2.4, 0.18, 0.18), arm, wood, M.Wood, rod)
		local finger = CFrame.new(side * 2.95, 5.45, -0.2) * CFrame.Angles(0, 0, side * 1.3)
		add(Vector3.new(0.8, 0.13, 0.13), finger, wood, M.Wood, rod)
	end
	add(Vector3.new(1.1, 0.3, 0.3), CFrame.new(0, 5.9, -1.4) * CFrame.Angles(0, math.pi / 2, 0), carrot, M.Sand, rod)
	for k = -2, 2 do
		local lift = 5.42 + math.abs(k) * 0.09
		add(Vector3.one * 0.17, CFrame.new(k * 0.2, lift, -0.9 + math.abs(k) * 0.05), coal, M.Slate, ball)
	end
	for k = 0, 2 do
		add(Vector3.one * 0.3, CFrame.new(0, 3.4 + k * 0.6, -1.32 - (if k == 1 then 0.08 else 0)), coal, M.Slate, ball)
	end
	-- Scarf with one end hanging down, and a hat.
	add(Vector3.new(0.5, 2.15, 2.15), CFrame.new(0, 5.08, 0) * upright, plan.Scarf, M.Fabric, rod)
	add(Vector3.new(0.55, 1.7, 0.2), CFrame.new(0.62, 4.35, -1.3) * CFrame.Angles(0.12, 0, 0.12), plan.Scarf, M.Fabric)
	add(Vector3.new(0.18, 2.5, 2.5), CFrame.new(0, 6.72, 0) * upright, plan.Hat, M.Fabric, rod)
	add(Vector3.new(1.3, 1.6, 1.6), CFrame.new(0, 7.4, 0) * upright, plan.Hat, M.Fabric, rod)
	add(Vector3.new(0.3, 1.66, 1.66), CFrame.new(0, 6.96, 0) * upright, plan.Scarf, M.Fabric, rod)
	return model
end

local function updateSnowmen(eye: Vector3)
	local standing = #snowmen > 0
	-- They outlast the thin snow around them, as snowmen do.
	local wanted = settings.Snowmen and lying > (if standing then 0.15 else 0.75)
	if wanted == standing then
		return
	end
	-- They come and go while nobody is looking closely.
	if (eye - SNOWMEN[1].Spot).Magnitude < 45 and lying > 0.05 then
		return
	end
	for _, model in snowmen do
		model:Destroy()
	end
	table.clear(snowmen)
	if wanted then
		for _, plan in SNOWMEN do
			local hit = Workspace:Raycast(plan.Spot + Vector3.yAxis * 12, Vector3.new(0, -30, 0), groundRay)
			if hit and hit.Instance == Workspace.Terrain then
				local model = buildSnowman(plan, hit.Position)
				model.Parent = folder
				table.insert(snowmen, model)
			end
		end
	end
end

---------------------------------------------------------------------------------------------

local function start()
	active = true
	folder.Parent = Workspace
	capStep = -1
	for _, roof in CollectionService:GetTagged("DripRoof") do
		capRoof(roof)
	end
	lookAround()
end

-- All melted: every part has its own color again, and nothing of this is left.
local function stop()
	active = false
	for _, coat in coats do
		paint(coat)
	end
	table.clear(coats)
	table.clear(coated)
	table.clear(caps)
	table.clear(heaps)
	table.clear(prints)
	table.clear(snowmen)
	heapCount, heapKey, nextPrint, place = 0, nil, 0, 0
	folder:ClearAllChildren()
	folder.Parent = nil
end

function SnowController.init()
	if Config.Map.World ~= "Earth" then
		return
	end
	folder = Instance.new("Folder")
	folder.Name = "Snow"
	task.spawn(function()
		watch(Workspace:WaitForChild("Map"))
		local ground = Workspace:WaitForChild("GroundCover", 30)
		if ground then
			watch(ground)
		end
	end)
	CollectionService:GetInstanceAddedSignal("DripRoof"):Connect(function(roof)
		if active then
			capRoof(roof)
		end
	end)

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		if active then
			paintSome(220)
		end
		elapsed += dt
		local camera = Workspace.CurrentCamera
		if elapsed < 0.2 or camera == nil then
			return
		end
		local step = elapsed
		elapsed = 0
		lying = WeatherController.snowCover()
		if lying < 0.01 then
			lying = 0
			if active then
				stop()
			end
			return
		end
		if not active then
			start()
		end
		local eye = camera.CFrame.Position
		updateCaps()
		updateHeaps(eye)
		updatePrints(step)
		updateSnowmen(eye)
	end)
end

return SnowController
