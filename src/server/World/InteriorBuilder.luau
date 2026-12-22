--!strict
--[[
	InteriorBuilder: everything that makes the warehouse look used: pallet
	racks, floor stock, a forklift, the overhead crane, upper walkways, pipes,
	cables, workbenches and signs, plus dust and light in the air.

	RefineryBuilder calls one function per piece the owner has bought.
	Nothing here affects play. The way from the back door along the belt to
	the front doors stays clear.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Layout = require(ReplicatedStorage.Shared.RefineryLayout)
local MeshKit = require(script.Parent.MeshKit)
local WorldParts = require(script.Parent.WorldParts)

local InteriorBuilder = {}

local add = WorldParts.detail
local place = MeshKit.place

local METAL = Enum.Material.Metal
local PAINT = Enum.Material.SmoothPlastic
local WOOD = Enum.Material.WoodPlanks
local NEON = Enum.Material.Neon

local STEEL = Color3.fromRGB(88, 94, 102)
local DARK = Color3.fromRGB(38, 40, 46)
local PALE = Color3.fromRGB(158, 163, 170)
local YELLOW = Color3.fromRGB(226, 176, 44)
local ORANGE = Color3.fromRGB(214, 104, 38)
local RACK_BLUE = Color3.fromRGB(46, 78, 122)
local RED = Color3.fromRGB(176, 40, 36)
local TIMBER = Color3.fromRGB(150, 116, 78)
local CARDBOARD = Color3.fromRGB(172, 134, 92)
local ORE = Color3.fromRGB(150, 90, 215)
local GOLD = Color3.fromRGB(224, 172, 64)
local SILVER = Color3.fromRGB(186, 192, 200)
local COPPER = Color3.fromRGB(184, 108, 72)
local LAMP = Color3.fromRGB(255, 236, 200)

local CYLINDER: WorldParts.DetailOptions = { Shape = Enum.PartType.Cylinder }
local SHADOW: MeshKit.Options = { Shadow = true }
local SOLID: MeshKit.Options = { Solid = true, Shadow = true }
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90))

local WALK_Y = 14 -- top of the upper walkways
local WALK_X = 44
local BRIDGE_Z = -15.6 -- the walkway over the belt, between washer and sorter

local function turned(degrees: number): CFrame
	return CFrame.Angles(0, math.rad(degrees), 0)
end

-- Signs ------------------------------------------------------------------------------

local function sign(
	parent: Instance,
	at: CFrame,
	width: number,
	height: number,
	text: string,
	back: Color3,
	ink: Color3
)
	local board = add(parent, "SafetySign", Vector3.new(width, height, 0.12), at, back, PAINT)
	add(parent, "SafetySignEdge", Vector3.new(width + 0.2, height + 0.2, 0.08), at * CFrame.new(0, 0, 0.04), ink, METAL)
	local gui = WorldParts.surfaceScreen(board, "Print", Enum.NormalId.Front)
	gui.LightInfluence = 0.6
	WorldParts.screenText(
		gui,
		"Label",
		text,
		UDim2.fromScale(0.05, 0.08),
		UDim2.fromScale(0.9, 0.84),
		ink,
		Enum.Font.Oswald
	)
end

-- A sign over an aisle, on rods from the roof beams and readable from both sides.
local function hangingSign(parent: Instance, base: CFrame, x: number, z: number, text: string)
	for _, turn in { 0, 180 } do
		local spot = base * CFrame.new(x, 20.4, z) * turned(turn) * CFrame.new(0, 0, -0.1)
		sign(parent, spot, 9, 1.9, text, DARK, YELLOW)
	end
	for _, side in { -4, 4 } do
		add(parent, "SignRod", Vector3.new(0.1, 10.4, 0.1), base * CFrame.new(x + side, 26.5, z), DARK, METAL)
	end
end

-- Storage --------------------------------------------------------------------------

type Load = { Piece: string, Color: Color3, Material: Enum.Material, NoPallet: boolean? }
local LOADS: { Load } = {
	{ Piece = "IngotStack", Color = GOLD, Material = METAL },
	{ Piece = "Cartons", Color = CARDBOARD, Material = Enum.Material.Cardboard },
	{ Piece = "SteelBin", Color = Color3.fromRGB(70, 96, 116), Material = METAL, NoPallet = true },
	{ Piece = "Drums", Color = Color3.fromRGB(44, 92, 142), Material = METAL },
	{ Piece = "IngotStack", Color = SILVER, Material = METAL },
	{ Piece = "Crate", Color = TIMBER, Material = WOOD },
	{ Piece = "Sacks", Color = Color3.fromRGB(196, 184, 158), Material = Enum.Material.Fabric },
	{ Piece = "Cartons", Color = Color3.fromRGB(196, 164, 122), Material = Enum.Material.Cardboard },
	{ Piece = "SteelBin", Color = ORANGE, Material = METAL, NoPallet = true },
	{ Piece = "IngotStack", Color = COPPER, Material = METAL },
	{ Piece = "Drums", Color = Color3.fromRGB(168, 60, 40), Material = METAL },
}

-- One pallet or bin of goods. Returns how tall it is.
local function putLoad(parent: Instance, at: CFrame, number: number, solid: boolean)
	local load = LOADS[(number - 1) % #LOADS + 1]
	local options: MeshKit.Options = { Solid = solid, Shadow = true }
	local lift = 0
	if not load.NoPallet then
		place(parent, "Pallet", at, TIMBER:Lerp(DARK, (number % 3) * 0.1), WOOD, options)
		lift = 0.61
	end
	place(parent, load.Piece, at * CFrame.new(0, lift, 0), load.Color, load.Material, options)
	if load.Piece == "SteelBin" then
		place(parent, "OreHeap", at, ORE, Enum.Material.Slate)
	end
end

-- One bay of racking, 10 long along X, with loads on all four levels.
local function rack(parent: Instance, at: CFrame, seed: number)
	place(parent, "RackFrame", at, RACK_BLUE, METAL, SHADOW)
	place(parent, "RackBeams", at, ORANGE, METAL, SHADOW)
	for _, x in { -5, 5 } do
		MeshKit.stopper(parent, "RackFrame", RACK_BLUE, Vector3.new(0.4, 18, 4.4), at * CFrame.new(x, 9, 0))
		-- Bent yellow guard at the foot of each frame.
		add(parent, "RackGuard", Vector3.new(0.6, 1.4, 0.2), at * CFrame.new(x, 0.7, -2.4), YELLOW, METAL)
	end
	for level, y in { 0, 5.98, 11.58, 17.18 } do
		for column, x in { -2.4, 2.4 } do
			local number = seed * 5 + level * 3 + column * 7
			-- A few empty places, so it looks used.
			if number % 9 ~= 4 then
				local wobble = ((number * 37) % 7 - 3) * 0.9
				putLoad(parent, at * CFrame.new(x, y, 0) * turned(wobble), number, level == 1)
			end
		end
		if level > 1 then
			local tag = at * CFrame.new(if seed % 2 == 0 then -2.4 else 2.4, y - 0.38, -2.14)
			add(parent, "RackLabel", Vector3.new(0.9, 0.34, 0.04), tag, Color3.fromRGB(236, 234, 224), PAINT)
			add(parent, "RackLabelBar", Vector3.new(0.6, 0.14, 0.05), tag, DARK, PAINT)
		end
	end
end

function InteriorBuilder.racks(parent: Instance, base: CFrame)
	hangingSign(parent, base, -37.5, 22, "STORAGE A")
	for i = 0, 4 do
		rack(parent, base * CFrame.new(-44.4, 0.15, i * 10) * turned(-90), i + 1)
	end
	for i = 0, 1 do
		rack(parent, base * CFrame.new(-31, 0.15, 3 + i * 10) * turned(90), i + 7)
	end
end

-- Painted box on the floor around a storage spot.
local function floorBox(parent: Instance, base: CFrame, x: number, z: number, width: number, length: number)
	for _, side in { -1, 1 } do
		add(
			parent,
			"FloorBox",
			Vector3.new(0.3, 0.04, length),
			base * CFrame.new(x + side * width / 2, 0.17, z),
			YELLOW,
			PAINT
		)
		add(
			parent,
			"FloorBox",
			Vector3.new(width, 0.04, 0.3),
			base * CFrame.new(x, 0.17, z + side * length / 2),
			YELLOW,
			PAINT
		)
	end
end

local function forklift(parent: Instance, lift: CFrame, load: number)
	place(parent, "ForkliftBody", lift, YELLOW, METAL, SOLID)
	place(parent, "ForkliftCage", lift, DARK, METAL, SHADOW)
	place(parent, "ForkliftWheels", lift, Color3.fromRGB(28, 28, 30), Enum.Material.Rubber, SHADOW)
	putLoad(parent, lift * CFrame.new(0, 0.42, -4.95), load, true)
	for _, side in { -1, 1 } do
		local lamp = lift * CFrame.new(side * 1.2, 6.3, -1.35)
		add(parent, "ForkliftLamp", Vector3.new(0.5, 0.4, 0.3), lamp, LAMP, NEON)
		add(parent, "TailLamp", Vector3.new(0.5, 0.2, 0.1), lift * CFrame.new(side * 1.2, 2.9, 3.52), RED, NEON)
	end
	add(
		parent,
		"ForkliftBeacon",
		Vector3.new(0.5, 0.5, 0.5),
		lift * CFrame.new(0, 6.95, 1.4) * UPRIGHT,
		Color3.fromRGB(255, 150, 30),
		NEON,
		CYLINDER
	)
end

function InteriorBuilder.stock(parent: Instance, base: CFrame)
	hangingSign(parent, base, 34.6, 28, "FINISHED BARS")
	floorBox(parent, base, 34.6, 11, 11, 30)
	local ground = base * CFrame.new(0, 0.15, 0)
	-- Finished bars, stacked two high, then bins of raw ore.
	for row, z in { -1, 4.4, 9.8 } do
		for column, x in { 32, 37.2 } do
			local number = if (row + column) % 3 == 0 then 10 elseif (row + column) % 3 == 1 then 1 else 5
			local at = ground * CFrame.new(x, 0, z) * turned((row * 5 + column * 3) % 5 - 2)
			putLoad(parent, at, number, true)
			if (row + column) % 2 == 0 then
				putLoad(parent, at * CFrame.new(0, 2.63, 0) * turned(3), number, true)
			end
		end
	end
	for row, z in { 15.8, 21.6 } do
		for column, x in { 32, 37.2 } do
			putLoad(
				parent,
				ground * CFrame.new(x, 0, z) * turned(row * 4 - column * 3),
				if column == 1 then 9 else 3,
				true
			)
		end
	end
	for _, spot in
		{
			{ X = 37.6, Z = -15, Turn = 8, Load = 4 },
			{ X = 32.6, Z = -15.6, Turn = -6, Load = 11 },
			{ X = 37.4, Z = -21, Turn = 3, Load = 6 },
			{ X = 32.2, Z = -21.4, Turn = 12, Load = 6 },
			{ X = -29.8, Z = -31, Turn = 5, Load = 7 },
			{ X = -30, Z = -25.6, Turn = -8, Load = 2 },
			{ X = -30.4, Z = -11, Turn = 4, Load = 8 },
		}
	do
		putLoad(parent, ground * CFrame.new(spot.X, 0, spot.Z) * turned(spot.Turn), spot.Load, true)
	end
	putLoad(parent, ground * CFrame.new(37.4, 3.82, -21) * turned(14), 6, true)
	for i, spot in { CFrame.new(37, 0, -28) * turned(20), CFrame.new(32.4, 0, -28.6) * turned(75) } do
		local at = ground * spot
		place(parent, "CableReel", at, TIMBER, WOOD, SOLID)
		place(parent, "CableWound", at, if i == 1 then DARK else ORANGE, Enum.Material.Rubber)
	end

	-- One forklift, carrying bars to the front doors.
	forklift(parent, ground * CFrame.new(24.4, 0, 14) * turned(-14), 1)

	-- Traffic cones by the vault and the back door.
	for _, spot in
		{
			Vector3.new(-14, 0, Layout.VaultZ - 6),
			Vector3.new(14, 0, Layout.VaultZ - 6),
			Vector3.new(19.5, 0, 49),
			Vector3.new(-19.5, 0, 49),
		}
	do
		local at = ground * CFrame.new(spot)
		add(parent, "ConeBase", Vector3.new(1.5, 0.14, 1.5), at * CFrame.new(0, 0.07, 0), ORANGE, PAINT)
		for k = 0, 5 do
			local width = 1 - k * 0.15
			add(
				parent,
				"Cone",
				Vector3.new(0.4, width, width),
				at * CFrame.new(0, 0.32 + k * 0.38, 0) * UPRIGHT,
				if k == 2 or k == 4 then Color3.new(0.95, 0.95, 0.95) else ORANGE,
				PAINT,
				CYLINDER
			)
		end
	end
end

-- The front half of the hall: more racks, and goods packed for the village.
function InteriorBuilder.loading(parent: Instance, base: CFrame)
	local ground = base * CFrame.new(0, 0.15, 0)
	hangingSign(parent, base, -37.5, -44, "STORAGE B")
	hangingSign(parent, base, 34.6, -48, "LOADING")
	for i = 0, 8 do
		rack(parent, base * CFrame.new(-44.4, 0.15, -50 - i * 10) * turned(-90), i + 11)
	end
	for i = 0, 4 do
		rack(parent, base * CFrame.new(-31.4, 0.15, -64 - i * 10) * turned(90), i + 20)
	end
	-- Painted lanes of finished goods, waiting for a truck.
	for lane, z in { -56.5, -68, -79.5, -91, -102.5, -114 } do
		floorBox(parent, base, 34.6, z, 11, 10.4)
		for row = 0, 1 do
			for column, x in { 32, 37.2 } do
				local number = ({ 1, 2, 5, 10, 6, 8 })[(lane * 2 + row + column) % 6 + 1]
				local at = ground * CFrame.new(x, 0, z - 2.6 + row * 5.2) * turned((lane * 5 + column * 3) % 5 - 2)
				putLoad(parent, at, number, true)
				if (lane + row + column) % 3 == 0 and number ~= 6 then
					putLoad(
						parent,
						at * CFrame.new(0, if number == 2 or number == 8 then 4.49 else 2.63, 0),
						number,
						true
					)
				end
			end
		end
	end
	for _, spot in { { X = 33.4, Z = -132, Turn = 24, Load = 6 }, { X = -31, Z = -122, Turn = -10, Load = 4 } } do
		putLoad(parent, ground * CFrame.new(spot.X, 0, spot.Z) * turned(spot.Turn), spot.Load, true)
	end
	forklift(parent, ground * CFrame.new(-25, 0, -128) * turned(166), 5)
end

-- Crane ------------------------------------------------------------------------------

function InteriorBuilder.crane(parent: Instance, base: CFrame)
	local railTop = 23.9
	local from, to = Layout.FrontZ + 4, 34
	local count = 9
	local piece = (to - from) / count
	for _, x in { 16, 46 } do
		for i = 1, count do
			place(
				parent,
				"CraneRail",
				base * CFrame.new(x, railTop, from + (i - 0.5) * piece),
				YELLOW:Lerp(DARK, 0.25),
				METAL,
				{ Scale = Vector3.new(1, 1, piece / 20), Shadow = true }
			)
		end
		for _, z in { from + 0.6, -126, -106, -86, -66, -46, -26, -6, 14, 33.4 } do
			if x == 16 then
				add(parent, "RailHanger", Vector3.new(0.4, 8.6, 0.6), base * CFrame.new(x, 26.9, z), STEEL, METAL)
			else
				add(parent, "RailBracket", Vector3.new(2, 0.7, 1.3), base * CFrame.new(47, 22, z), STEEL, METAL)
			end
		end
	end

	-- The bridge rolls along the hall while the hoist rides across it.
	local move = Config.Refinery.Crane
	local bridge = base * CFrame.new(31, railTop + 1.25, -54)
	local function rides(part: BasePart?, withHoist: boolean)
		if part then
			MeshKit.glide(
				part,
				base,
				Vector3.new(if withHoist then move.Across else 0, 0, move.Along),
				Vector3.new(move.AcrossTime, 0, move.AlongTime)
			)
		end
	end
	rides(place(parent, "CraneGirder", bridge, YELLOW, METAL, SHADOW), false)
	rides(place(parent, "CraneTrolley", bridge, Color3.fromRGB(150, 52, 40), METAL), true)
	if MeshKit.has("CraneHook") then
		local hook = bridge * CFrame.new(0, -0.4, 0)
		rides(place(parent, "CraneHook", hook, DARK, METAL), true)
		rides(place(parent, "IngotStack", hook * CFrame.new(0, -6.7, 0), GOLD, METAL, SHADOW), true)
	end
	local plate = add(parent, "CranePlate", Vector3.new(9, 1.2, 0.1), bridge * CFrame.new(-7, 0, -1.6), DARK, METAL)
	local gui = WorldParts.surfaceScreen(plate, "Paint", Enum.NormalId.Front)
	WorldParts.screenText(
		gui,
		"Label",
		"MAX LOAD 10 T",
		UDim2.fromScale(0.05, 0.08),
		UDim2.fromScale(0.9, 0.84),
		YELLOW,
		Enum.Font.Oswald
	)
	rides(plate, false)
end

-- Upper walkways ------------------------------------------------------------------------

-- A safety rail between two points at walkway height.
local function railing(parent: Instance, base: CFrame, a: Vector3, b: Vector3)
	local length = (b - a).Magnitude
	local alongX = math.abs(b.X - a.X) > 1
	local at = base * CFrame.new((a + b) / 2) * turned(if alongX then 90 else 0)
	local pieces = math.max(1, math.round(length / 10))
	for i = 1, pieces do
		place(
			parent,
			"WalkRail",
			at * CFrame.new(0, 0, (i - 0.5) * length / pieces - length / 2),
			YELLOW,
			METAL,
			{ Scale = Vector3.new(1, 1, length / pieces / 10.1) }
		)
	end
	MeshKit.stopper(parent, "WalkRail", YELLOW, Vector3.new(0.2, 0.3, length), at * CFrame.new(0, 3.3, 0))
	add(
		parent,
		"RailStop",
		Vector3.new(0.2, 3.4, length),
		at * CFrame.new(0, 1.7, 0),
		YELLOW,
		PAINT,
		{ Solid = true, Transparency = 1, Shadow = false }
	)
end

-- A strip of grating `width` wide that runs along Z of `at`, which is the middle of its top.
local function walkway(parent: Instance, at: CFrame, width: number, length: number)
	MeshKit.stopper(parent, "WalkGrating", STEEL, Vector3.new(width, 0.4, length), at * CFrame.new(0, -0.2, 0))
	local pieces = math.round(length / 10)
	for i = 1, pieces do
		place(
			parent,
			"WalkGrating",
			at * CFrame.new(0, 0.02, (i - 0.5) * length / pieces - length / 2),
			STEEL,
			METAL,
			{ Scale = Vector3.new(width / 5, 1, length / pieces / 10), Shadow = true }
		)
	end
end

function InteriorBuilder.walkways(parent: Instance, base: CFrame)
	local from, to = Layout.FrontZ + 8, 32
	local inner = WALK_X - 2.4
	walkway(parent, base * CFrame.new(WALK_X, WALK_Y, (from + to) / 2), 5, to - from)
	for z = from + 2, to, 10 do
		place(parent, "WalkBracket", base * CFrame.new(WALK_X, WALK_Y - 0.6, z), STEEL, METAL)
	end
	railing(parent, base, Vector3.new(inner, WALK_Y, from), Vector3.new(inner, WALK_Y, BRIDGE_Z - 1.9))
	railing(parent, base, Vector3.new(inner, WALK_Y, BRIDGE_Z + 1.9), Vector3.new(inner, WALK_Y, to))
	railing(parent, base, Vector3.new(inner, WALK_Y, from), Vector3.new(WALK_X + 2.4, WALK_Y, from))

	-- Stairs down to the back of the hall. A hidden ramp makes them easy to climb.
	local top = base * CFrame.new(WALK_X, WALK_Y, to)
	place(parent, "Stairs", top, STEEL, METAL, SHADOW)
	local ramp = Instance.new("WedgePart")
	ramp.Name = "StairRamp"
	ramp.Anchored = true
	ramp.CanTouch = false
	ramp.Size = Vector3.new(4.6, WALK_Y, 18)
	ramp.CFrame = top * CFrame.new(0, -WALK_Y / 2, 9) * turned(180)
	ramp.Color = STEEL
	ramp.Material = Enum.Material.DiamondPlate
	ramp.Transparency = if MeshKit.has("Stairs") then 1 else 0
	ramp.CastShadow = false
	ramp.Parent = parent

	-- The bridge over the belt to the office roof, right by the ladle.
	local left, right = -35, inner
	local middle = (left + right) / 2
	walkway(parent, base * CFrame.new(middle, WALK_Y, BRIDGE_Z) * turned(90), 3.8, right - left)
	for _, side in { -1, 1 } do
		local z = BRIDGE_Z + side * 1.85
		railing(parent, base, Vector3.new(left, WALK_Y, z), Vector3.new(right, WALK_Y, z))
		for _, x in { -22.4, 22.4, 40 } do
			local foot = base * CFrame.new(x, 0.1, BRIDGE_Z + side * 1.5)
			add(
				parent,
				"BridgePost",
				Vector3.new(0.6, 13.6, 0.6),
				foot * CFrame.new(0, 6.8, 0),
				STEEL,
				METAL,
				{ Solid = true }
			)
			add(parent, "PostPlate", Vector3.new(1.3, 0.16, 1.3), foot * CFrame.new(0, 0.1, 0), DARK, METAL)
			for k = 0, 2 do
				add(parent, "PostStripe", Vector3.new(0.66, 0.5, 0.66), foot * CFrame.new(0, 1 + k, 0), YELLOW, PAINT)
			end
		end
	end
	-- Rails around the office roof.
	railing(parent, base, Vector3.new(-35, WALK_Y, BRIDGE_Z + 1.9), Vector3.new(-35, WALK_Y, -6.5))
	railing(parent, base, Vector3.new(-35, WALK_Y, -36), Vector3.new(-35, WALK_Y, BRIDGE_Z - 1.9))
	railing(parent, base, Vector3.new(-47, WALK_Y, -36), Vector3.new(-35, WALK_Y, -36))
	railing(parent, base, Vector3.new(-47, WALK_Y, -6.5), Vector3.new(-35, WALK_Y, -6.5))
	-- Things kept on the office roof: a cooling unit and spare parts.
	local unit = base * CFrame.new(-43, WALK_Y + 0.1, -30)
	add(parent, "CoolingUnit", Vector3.new(5, 3.4, 5), unit * CFrame.new(0, 1.9, 0), PALE, METAL, { Solid = true })
	for k = 0, 6 do
		add(parent, "CoolingSlat", Vector3.new(0.1, 0.16, 4.4), unit * CFrame.new(2.54, 0.8 + k * 0.36, 0), DARK, METAL)
	end
	local fanAt = unit * CFrame.new(0, 3.75, 0) * CFrame.Angles(math.rad(90), 0, 0)
	local fan = place(parent, "FanBlades", fanAt, DARK, METAL)
	if fan then
		MeshKit.spin(fan, fanAt * turned(90), 9)
	end
	putLoad(parent, base * CFrame.new(-43, WALK_Y + 0.1, -22) * turned(6), 6, true)
	putLoad(parent, base * CFrame.new(-43, WALK_Y + 0.1, -16.6) * turned(-4), 2, true)
end

-- Pipes, ducts and cables ------------------------------------------------------------------

function InteriorBuilder.pipes(parent: Instance, base: CFrame)
	-- Three pipes along the right wall: water, gas and hot oil.
	for i, pipe in
		{
			{ Y = 11.2, Color = Color3.fromRGB(58, 112, 84) },
			{ Y = 9.4, Color = YELLOW:Lerp(DARK, 0.1) },
			{ Y = 7.6, Color = Color3.fromRGB(124, 72, 60) },
		}
	do
		for k = 0, 1 do
			place(
				parent,
				"PipeRun",
				base * CFrame.new(45.8, pipe.Y, 3.4 + k * 19),
				pipe.Color,
				METAL,
				{ Scale = Vector3.new(1, 1, 0.95) }
			)
		end
		local valveAt = base * CFrame.new(45.8, pipe.Y, 1 + i * 7)
		place(parent, "ValveBody", valveAt, pipe.Color:Lerp(DARK, 0.35), METAL)
		place(parent, "ValveWheel", valveAt * CFrame.new(-1.7, 0, 0) * CFrame.Angles(i, 0, 0), RED, METAL)
		-- Bands that show which way it flows.
		for k = 0, 2 do
			add(
				parent,
				"PipeBand",
				Vector3.new(0.6, 0.92, 0.92),
				base * CFrame.new(45.8, pipe.Y, -3 + k * 13) * turned(90),
				Color3.fromRGB(230, 228, 220),
				PAINT,
				CYLINDER
			)
		end
		if i < 3 then
			place(
				parent,
				"PipeDrop",
				base * CFrame.new(45.8, pipe.Y, -6) * turned(180),
				pipe.Color,
				METAL,
				{ Scale = Vector3.new(1, pipe.Y / 11.2, if i == 1 then 1.3 else 0.75) }
			)
		end
	end
	-- A little steam escapes from the hot pipe.
	local leak = add(
		parent,
		"SteamLeak",
		Vector3.new(0.4, 0.4, 0.4),
		base * CFrame.new(45, 8, 22),
		PALE,
		PAINT,
		{ Transparency = 1 }
	)
	local steam = Instance.new("ParticleEmitter")
	steam.Name = "Steam"
	steam.Texture = "rbxasset://textures/particles/smoke_main.dds"
	steam.Color = ColorSequence.new(Color3.fromRGB(230, 235, 238))
	steam.Size = NumberSequence.new(0.5, 3)
	steam.Transparency = NumberSequence.new(0.7, 1)
	steam.Lifetime = NumberRange.new(1.2, 2)
	steam.Rate = 6
	steam.Speed = NumberRange.new(2, 4)
	steam.SpreadAngle = Vector2.new(14, 14)
	steam.LightInfluence = 1
	steam.Parent = leak

	-- The big ventilation duct under the roof.
	local length = Layout.BackZ - Layout.FrontZ - 2
	local start = Layout.FrontZ + 1
	for i = 1, 20 do
		local z = start + (i - 0.5) * length / 20
		place(
			parent,
			"DuctStraight",
			base * CFrame.new(26, 28.9, z),
			PALE,
			METAL,
			{ Scale = Vector3.new(1, 1, length / 200), Shadow = true }
		)
		if i % 2 == 0 then
			place(parent, "DuctGrille", base * CFrame.new(26, 27.25, z), STEEL, METAL)
			add(parent, "DuctStrap", Vector3.new(0.3, 4.4, 0.1), base * CFrame.new(24.6, 30.6, z + 3), DARK, METAL)
			add(parent, "DuctStrap", Vector3.new(0.3, 4.4, 0.1), base * CFrame.new(27.4, 30.6, z + 3), DARK, METAL)
		end
	end
	for i = 0, 9 do
		local z = Layout.FrontZ + 10 + i * 20
		for _, side in { -1, 1 } do
			local tray = base
				* CFrame.new(side * 45.6, if side < 0 then 24.6 else 20.6, z)
				* turned(if side > 0 then 0 else 180)
			place(parent, "CableTray", tray, PALE, METAL)
			place(
				parent,
				"CableBundle",
				tray,
				if (i + side) % 2 == 0 then DARK else Color3.fromRGB(46, 50, 60),
				Enum.Material.Rubber
			)
		end
	end
	-- Electrical cabinets by the back door.
	for i = 0, 2 do
		local at = base * CFrame.new(-39.6 + i * 5.4, 0.15, 52.2)
		if i < 2 then
			place(parent, "PowerBox", at, Color3.fromRGB(110, 124, 118), METAL, SOLID)
			place(parent, "VentPipes", at * CFrame.new(0, 6.4, 0.6), PALE, METAL)
			for k, color in { Color3.fromRGB(90, 230, 120), RED, LAMP } do
				add(
					parent,
					"CabinetLamp",
					Vector3.new(0.2, 0.2, 0.1),
					at * CFrame.new(-0.8 + k * 0.4, 5.6, -1.35),
					color,
					NEON
				)
			end
		end
	end
end

-- Workshop -------------------------------------------------------------------------------------

function InteriorBuilder.workshop(parent: Instance, base: CFrame)
	hangingSign(parent, base, 37, -40, "WORKSHOP")
	local wall = base * CFrame.new(46.4, 0.15, 0) * turned(90)
	-- X of `wall` points to the front of the plot, so positions use -z.
	for i, z in { -20.7, -36.6 } do
		local at = wall * CFrame.new(-z, 0, 0)
		place(parent, "Workbench", at, if i == 1 then TIMBER else STEEL, if i == 1 then WOOD else METAL, SOLID)
		place(parent, "BenchTools", at, Color3.fromRGB(150, 58, 46), METAL)
		add(
			parent,
			"PegBoard",
			Vector3.new(8.8, 4, 0.16),
			at * CFrame.new(0, 6.2, 1.5),
			Color3.fromRGB(120, 112, 96),
			PAINT
		)
		add(parent, "PegBoardFrame", Vector3.new(9.1, 4.3, 0.1), at * CFrame.new(0, 6.2, 1.56), DARK, METAL)
		place(parent, "ToolWall", at * CFrame.new(0, 6.1, 1.3), PALE, METAL)
		-- Strip light over the bench.
		local lamp = add(parent, "BenchLight", Vector3.new(6, 0.16, 0.5), at * CFrame.new(0, 8.8, 0.6), LAMP, NEON)
		add(parent, "BenchHood", Vector3.new(6.4, 0.24, 0.9), at * CFrame.new(0, 9, 0.6), DARK, METAL)
		WorldParts.light(lamp, LAMP, 16, 1)
	end
	place(parent, "ToolChest", wall * CFrame.new(30.1, 0, 0.3), RED, METAL, SOLID)
	place(parent, "AirTank", wall * CFrame.new(12.9, 0, 0), Color3.fromRGB(48, 92, 130), METAL, {
		Scale = Vector3.new(0.9, 0.95, 0.95),
		Solid = true,
		Shadow = true,
	})
	-- A stool, a bucket and a mop.
	local stool = base * CFrame.new(42.4, 0.15, -20)
	add(parent, "StoolSeat", Vector3.new(0.3, 1.4, 1.4), stool * CFrame.new(0, 2.2, 0) * UPRIGHT, RED, PAINT, CYLINDER)
	add(parent, "StoolLeg", Vector3.new(2, 0.24, 0.24), stool * CFrame.new(0, 1.1, 0) * UPRIGHT, PALE, METAL, CYLINDER)
	add(
		parent,
		"StoolFoot",
		Vector3.new(0.12, 1.3, 1.3),
		stool * CFrame.new(0, 0.1, 0) * UPRIGHT,
		DARK,
		METAL,
		CYLINDER
	)
	local bucket = base * CFrame.new(43.4, 0.15, -29.6)
	add(parent, "Bucket", Vector3.new(1.2, 1.2, 1.2), bucket * CFrame.new(0, 0.6, 0) * UPRIGHT, YELLOW, PAINT, CYLINDER)
	add(
		parent,
		"MopHandle",
		Vector3.new(5, 0.14, 0.14),
		bucket * CFrame.new(0.6, 2.7, 0) * CFrame.Angles(0, 0, math.rad(76)),
		TIMBER,
		PAINT,
		CYLINDER
	)
end

-- Signs ------------------------------------------------------------------------------------------

-- Signs that come with the walls.
function InteriorBuilder.wallSigns(parent: Instance, base: CFrame)
	local white = Color3.fromRGB(238, 236, 228)
	local green = Color3.fromRGB(24, 120, 72)
	local blue = Color3.fromRGB(30, 80, 150)
	local toLeft, toRight = turned(90), turned(-90) -- which way the sign looks
	-- On the front wall, seen from inside.
	local front = base * CFrame.new(0, 0, Layout.FrontZ + 1.4) * turned(180)
	sign(parent, front * CFrame.new(0, 17, 0), 13, 3, "SAFETY FIRST", green, white)
	sign(parent, front * CFrame.new(-6, 12.6, 0), 5.6, 3.4, "0 DAYS WITHOUT\nA METEOR STRIKE", white, RED)
	sign(parent, front * CFrame.new(6, 12.6, 0), 5.6, 3.4, "HARD HATS\nREQUIRED", YELLOW, DARK)
	for _, x in { -Layout.FrontDoorX, Layout.FrontDoorX } do
		sign(parent, front * CFrame.new(-x, 24.2, -1.6), 7, 1.7, "EXIT", green, white)
	end
	-- On the columns.
	for _, z in { -126, -106, -86, -66, -46, -26, -6, 14, 34 } do
		sign(
			parent,
			base * CFrame.new(46.9, 19, z) * toLeft,
			1.6,
			1.6,
			`B{(z - Layout.FrontZ) // Layout.Bay}`,
			blue,
			white
		)
		sign(
			parent,
			base * CFrame.new(-46.9, 23, z) * toRight,
			1.6,
			1.6,
			`A{(z - Layout.FrontZ) // Layout.Bay}`,
			blue,
			white
		)
	end
	for _, z in { -126, -66, -6, 34 } do
		local hook = base * CFrame.new(46.2, 3.4, z) * toLeft
		sign(parent, hook * CFrame.new(0, 3.2, -0.3), 1.3, 1.3, "FIRE", RED, white)
		place(parent, "Extinguisher", hook * CFrame.new(0, -1, 0), RED, PAINT)
	end
end

-- Warnings that come with the crusher and the smelter.
function InteriorBuilder.machineSigns(parent: Instance, base: CFrame, upgradeId: string)
	for _, side in { -1, 1 } do
		local out = turned(side * -90)
		if upgradeId == "RefinerySpeed" then
			local spot = base * CFrame.new(side * 8.7, 4, Layout.CrusherZ + 3.4) * out
			sign(parent, spot, 1.6, 1.6, "KEEP\nHANDS\nCLEAR", YELLOW, DARK)
		elseif upgradeId == "Smelter" then
			local spot = base * CFrame.new(side * 8.95, 9.2, Layout.SmelterZ + 3.4) * out
			sign(parent, spot, 1.7, 1.1, "HOT", RED, Color3.fromRGB(238, 236, 228))
		end
	end
end

-- Wear, dust and light ----------------------------------------------------------------------------

-- Puddles, oil and tire marks on the floor.
function InteriorBuilder.floorWear(parent: Instance, base: CFrame)
	-- Puddles under the roof leaks, and more oil where machines are fixed.
	for i, spot in
		{ CFrame.new(-24, 0.16, 22), CFrame.new(22, 0.16, -26) * turned(80), CFrame.new(-25, 0.16, -40) * turned(200) }
	do
		place(
			parent,
			"Stain",
			base * spot,
			Color3.fromRGB(70, 82, 90),
			Enum.Material.Glass,
			{ Scale = Vector3.new(0.9 + i * 0.15, 1, 0.8), Transparency = 0.45 }
		)
	end
	for i, spot in
		{
			Vector3.new(42.4, 0.16, -18),
			Vector3.new(24, 0.16, 8),
			Vector3.new(-38, 0.16, 26),
			Vector3.new(29, 0.16, 27),
		}
	do
		place(
			parent,
			"Stain",
			base * CFrame.new(spot) * turned(i * 77),
			Color3.fromRGB(32, 30, 30),
			PAINT,
			{ Scale = Vector3.new(0.7, 1, 0.6 + i * 0.1), Transparency = 0.5 }
		)
	end
	for i, spot in { Vector3.new(-24, 0.16, -20), Vector3.new(25, 0.16, 0), Vector3.new(-37.6, 0.16, 12) } do
		place(
			parent,
			"TireMarks",
			base * CFrame.new(spot) * turned(i * 6 - 10),
			Color3.fromRGB(52, 51, 50),
			PAINT,
			{ Transparency = 0.7 }
		)
	end
end

-- Dust and sunlight under the roof.
function InteriorBuilder.skylight(parent: Instance, base: CFrame)
	-- Dust hanging in the light.
	local air = add(
		parent,
		"HallAir",
		Vector3.new(Layout.Width - 10, 22, Layout.BackZ - Layout.FrontZ - 8),
		base * CFrame.new(0, 14, (Layout.BackZ + Layout.FrontZ) / 2),
		PALE,
		PAINT,
		{ Transparency = 1 }
	)
	local dust = Instance.new("ParticleEmitter")
	dust.Name = "Dust"
	dust.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	dust.Color = ColorSequence.new(Color3.fromRGB(255, 240, 214))
	dust.LightInfluence = 1
	dust.Size = NumberSequence.new(0.09, 0.14)
	dust.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.3, 0.5),
		NumberSequenceKeypoint.new(0.7, 0.5),
		NumberSequenceKeypoint.new(1, 1),
	})
	dust.Lifetime = NumberRange.new(8, 13)
	dust.Rate = Config.Refinery.DustRate
	dust.Speed = NumberRange.new(0.1, 0.5)
	dust.SpreadAngle = Vector2.new(180, 180)
	dust.Acceleration = Vector3.new(0.02, -0.03, 0)
	dust.Parent = air

	-- Sunlight falling through the skylights. The client fades it at night.
	for bay = 1, (Layout.BackZ - Layout.FrontZ) / Layout.Bay do
		for _, side in { -1, 1 } do
			local x = if bay % 2 == 0 then side * 38 else side * 13
			local z = Layout.FrontZ + (bay - 0.5) * Layout.Bay
			for k, width in { 13, 8, 4 } do
				local top = Instance.new("Attachment")
				top.Position = air.CFrame:PointToObjectSpace(base * Vector3.new(x, 36, z))
				top.Parent = air
				local bottom = Instance.new("Attachment")
				bottom.Position = air.CFrame:PointToObjectSpace(base * Vector3.new(x * 0.8 + 4, 0.5, z + 9))
				bottom.Parent = air
				local shaft = Instance.new("Beam")
				shaft.Name = "SunShaft"
				shaft.Attachment0 = top
				shaft.Attachment1 = bottom
				shaft.FaceCamera = true
				shaft.Segments = 1
				shaft.Width0 = width
				shaft.Width1 = width * 1.35
				shaft.LightEmission = 1
				shaft.LightInfluence = 0
				shaft.Color = ColorSequence.new(Color3.fromRGB(255, 238, 205))
				shaft.Transparency = NumberSequence.new(0.95 - k * 0.005, 1)
				shaft.Parent = air
				CollectionService:AddTag(shaft, "RefinerySun")
			end
		end
	end
end

-- A low rumble while the machines run.
function InteriorBuilder.hum(parent: Instance, base: CFrame)
	local heart = add(
		parent,
		"MachineHum",
		Vector3.new(1, 1, 1),
		base * CFrame.new(0, 6, Layout.SmelterZ + 6),
		DARK,
		PAINT,
		{ Transparency = 1 }
	)
	local hum = Instance.new("Sound")
	hum.Name = "Hum"
	hum.SoundId = Config.Sounds.RefineryHum
	hum.Looped = true
	hum.PlaybackSpeed = Config.Refinery.HumSpeed
	hum.Volume = Config.Refinery.HumVolume
	hum.RollOffMode = Enum.RollOffMode.InverseTapered
	hum.RollOffMinDistance = 14
	hum.RollOffMaxDistance = 90
	hum:SetAttribute("WhileWorking", true)
	hum.Parent = heart
end

return InteriorBuilder
