--!strict
--[[
	OfficeBuilder: the control office along the left wall of the warehouse,
	with a break room behind it. Its roof is part of the upper walkway.
]]

local MeshKit = require(script.Parent.MeshKit)
local WorldParts = require(script.Parent.WorldParts)

local OfficeBuilder = {}

local add = WorldParts.detail
local place = MeshKit.place

local METAL = Enum.Material.Metal
local PAINT = Enum.Material.SmoothPlastic
local NEON = Enum.Material.Neon
local GLASS = Enum.Material.Glass

local PANEL = Color3.fromRGB(176, 180, 176)
local TRIM = Color3.fromRGB(58, 64, 72)
local INSIDE = Color3.fromRGB(214, 210, 198)
local DARK = Color3.fromRGB(34, 36, 40)
local DESK = Color3.fromRGB(134, 98, 66)
local PALE = Color3.fromRGB(150, 155, 160)
local PAPER = Color3.fromRGB(236, 234, 226)
local LAMP = Color3.fromRGB(255, 244, 220)

local SOLID: WorldParts.DetailOptions = { Solid = true }
local CYLINDER: WorldParts.DetailOptions = { Shape = Enum.PartType.Cylinder }
local SHEET: MeshKit.Options = { Solid = true, Shadow = true }
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90))

-- The room, in studs from the middle of the plot.
local FRONT, BACK = -36, -6.5 -- along the belt
local EAST, WEST = -35, -46.1 -- window side and wall side
local ROOF = 14
local MIDDLE_X = (EAST + WEST) / 2
local MIDDLE_Z = (FRONT + BACK) / 2
local DOOR_Z = -19
local PARTITION_Z = -15.4

local function turned(degrees: number): CFrame
	return CFrame.Angles(0, math.rad(degrees), 0)
end

-- A wall with a band of windows. It runs along X at `at` and is `width` long.
local function windowWall(parent: Instance, at: CFrame, width: number)
	add(parent, "OfficeWall", Vector3.new(width, 3.4, 0.4), at * CFrame.new(0, 1.7, 0), PANEL, METAL, SOLID)
	add(parent, "OfficeWall", Vector3.new(width, 4.8, 0.4), at * CFrame.new(0, 11.4, 0), PANEL, METAL, SOLID)
	add(
		parent,
		"OfficeGlass",
		Vector3.new(width, 5.6, 0.14),
		at * CFrame.new(0, 6.2, 0),
		Color3.fromRGB(170, 205, 215),
		GLASS,
		{ Solid = true, Transparency = 0.72, Shadow = false }
	)
	for _, y in { 3.45, 8.95 } do
		add(parent, "WindowRail", Vector3.new(width, 0.3, 0.6), at * CFrame.new(0, y, 0), TRIM, METAL)
	end
	local panes = math.max(1, math.round(width / 3.6))
	for i = 0, panes do
		add(
			parent,
			"WindowPost",
			Vector3.new(0.24, 5.6, 0.5),
			at * CFrame.new((i / panes - 0.5) * (width - 0.24), 6.2, 0),
			TRIM,
			METAL
		)
	end
	-- Pressed grooves in the panels, and a scuffed kick plate.
	for i = 1, math.floor(width / 1.2) do
		local x = (i - 0.5) * 1.2 - width / 2
		add(parent, "PanelRib", Vector3.new(0.12, 4.4, 0.5), at * CFrame.new(x, 11.4, 0), PANEL, METAL)
	end
	add(parent, "KickPlate", Vector3.new(width, 0.8, 0.5), at * CFrame.new(0, 0.5, 0), TRIM, METAL)
end

local function buildShell(parent: Instance, base: CFrame, trim: Color3)
	local depth, length = EAST - WEST, BACK - FRONT
	add(
		parent,
		"OfficeFloor",
		Vector3.new(depth, 0.1, length),
		base * CFrame.new(MIDDLE_X, 0.2, MIDDLE_Z),
		Color3.fromRGB(104, 112, 110),
		PAINT
	)
	for i = 1, 11 do
		add(
			parent,
			"TileLine",
			Vector3.new(depth, 0.02, 0.06),
			base * CFrame.new(MIDDLE_X, 0.26, FRONT + i * length / 12),
			TRIM,
			PAINT
		)
	end
	for i = 1, 4 do
		add(
			parent,
			"TileLine",
			Vector3.new(0.06, 0.02, length),
			base * CFrame.new(WEST + i * depth / 5, 0.26, MIDDLE_Z),
			TRIM,
			PAINT
		)
	end

	local toEast = turned(-90)
	local left, right = DOOR_Z - 2.5, DOOR_Z + 2.5
	windowWall(parent, base * CFrame.new(EAST, 0.1, (FRONT + left) / 2) * toEast, left - FRONT)
	windowWall(parent, base * CFrame.new(EAST, 0.1, (right + BACK) / 2) * toEast, BACK - right)
	add(parent, "OfficeWall", Vector3.new(0.4, 4.8, 5), base * CFrame.new(EAST, 11.5, DOOR_Z), PANEL, METAL, SOLID)
	for _, z in { left, right } do
		add(parent, "DoorPost", Vector3.new(0.7, 9, 0.4), base * CFrame.new(EAST, 4.6, z), TRIM, METAL, SOLID)
	end
	-- The door stands open against the outside of the wall.
	add(
		parent,
		"OfficeDoor",
		Vector3.new(0.24, 8.4, 4.6),
		base * CFrame.new(EAST + 0.5, 4.4, left - 2.4),
		Color3.fromRGB(70, 92, 108),
		METAL
	)
	add(
		parent,
		"DoorGlass",
		Vector3.new(0.3, 3, 2.4),
		base * CFrame.new(EAST + 0.5, 6, left - 2.4),
		Color3.fromRGB(170, 205, 215),
		GLASS,
		{ Transparency = 0.4 }
	)
	windowWall(parent, base * CFrame.new(MIDDLE_X, 0.1, FRONT), depth)
	windowWall(parent, base * CFrame.new(MIDDLE_X, 0.1, BACK), depth)
	add(
		parent,
		"OfficeLining",
		Vector3.new(0.3, 11, length),
		base * CFrame.new(WEST, 5.6, MIDDLE_Z),
		INSIDE,
		PAINT,
		SOLID
	)
	add(
		parent,
		"OfficeCeiling",
		Vector3.new(depth, 0.2, length),
		base * CFrame.new(MIDDLE_X, 10.9, MIDDLE_Z),
		INSIDE,
		PAINT
	)

	-- The wall between the office and the break room, with an open doorway.
	add(
		parent,
		"Partition",
		Vector3.new(4.4, 10.7, 0.3),
		base * CFrame.new(WEST + 2.2, 5.5, PARTITION_Z),
		INSIDE,
		PAINT,
		SOLID
	)
	add(
		parent,
		"Partition",
		Vector3.new(3.4, 10.7, 0.3),
		base * CFrame.new(EAST - 1.7, 5.5, PARTITION_Z),
		INSIDE,
		PAINT,
		SOLID
	)
	add(parent, "Partition", Vector3.new(3.8, 2.4, 0.3), base * CFrame.new(-40.3, 9.7, PARTITION_Z), INSIDE, PAINT)

	add(
		parent,
		"OfficeRoof",
		Vector3.new(EAST - WEST + 2.6, 0.5, length + 0.6),
		base * CFrame.new(MIDDLE_X - 1, ROOF - 0.15, MIDDLE_Z),
		Color3.fromRGB(92, 98, 104),
		Enum.Material.DiamondPlate,
		SOLID
	)
	add(
		parent,
		"OfficeStripe",
		Vector3.new(0.5, 0.7, length + 0.7),
		base * CFrame.new(EAST + 0.1, 13.2, MIDDLE_Z),
		trim,
		PAINT
	)

	for _, z in { -31, -24, -11 } do
		local lamp =
			add(parent, "CeilingLight", Vector3.new(2.2, 0.12, 4.4), base * CFrame.new(MIDDLE_X, 10.76, z), LAMP, NEON)
		add(parent, "LightFrame", Vector3.new(2.5, 0.1, 4.7), base * CFrame.new(MIDDLE_X, 10.8, z), PALE, METAL)
		if z ~= -24 then
			WorldParts.light(lamp, LAMP, 18, 0.9)
		end
	end

	local sign = add(
		parent,
		"OfficeSign",
		Vector3.new(7, 1.5, 0.2),
		base * CFrame.new(EAST + 0.42, 10.4, DOOR_Z) * turned(-90),
		DARK,
		METAL
	)
	local gui = WorldParts.surfaceScreen(sign, "Paint", Enum.NormalId.Front)
	WorldParts.screenText(
		gui,
		"Label",
		"CONTROL OFFICE",
		UDim2.fromScale(0.06, 0.12),
		UDim2.fromScale(0.88, 0.76),
		PAPER,
		Enum.Font.Oswald
	)
end

-- A desk by the window, looking out over the machines.
local function workplace(parent: Instance, at: CFrame, trim: Color3, seed: number)
	place(parent, "OfficeDesk", at, DESK, Enum.Material.Wood, SHEET)
	place(
		parent,
		"OfficeChair",
		at * CFrame.new(0.4, 0, -2.9) * turned(seed * 25 - 40),
		Color3.fromRGB(42, 46, 54),
		Enum.Material.Fabric
	)
	for i = -1, 1 do
		local screen = at * CFrame.new(i * 2.2, 4.5, 0.75) * turned(i * 14)
		add(parent, "Monitor", Vector3.new(2.1, 1.4, 0.16), screen, DARK, PAINT)
		add(
			parent,
			"MonitorGlass",
			Vector3.new(1.94, 1.22, 0.04),
			screen * CFrame.new(0, 0, -0.09),
			Color3.fromRGB(20, 38, 54),
			PAINT
		)
		add(parent, "MonitorNeck", Vector3.new(0.18, 0.9, 0.12), screen * CFrame.new(0, -1, 0.12), DARK, METAL)
		add(parent, "MonitorFoot", Vector3.new(0.9, 0.06, 0.6), screen * CFrame.new(0, -1.46, 0.1), DARK, METAL)
		-- A little chart on each one.
		for k = 0, 5 do
			local height = 0.2 + ((k * 7 + i * 3 + seed * 5) % 6) * 0.13
			add(
				parent,
				"MonitorBar",
				Vector3.new(0.2, height, 0.03),
				screen * CFrame.new(0.75 - k * 0.3, -0.5 + height / 2, -0.12),
				if (k + seed) % 3 == 0 then trim else Color3.fromRGB(110, 230, 170),
				NEON
			)
		end
	end
	add(parent, "Keyboard", Vector3.new(1.7, 0.08, 0.6), at * CFrame.new(0, 3.06, -0.9), DARK, PAINT)
	for row = 0, 2 do
		add(parent, "KeyRow", Vector3.new(1.56, 0.04, 0.13), at * CFrame.new(0, 3.11, -1.08 + row * 0.18), PALE, PAINT)
	end
	add(parent, "Mouse", Vector3.new(0.22, 0.12, 0.36), at * CFrame.new(-1.2, 3.07, -0.9), DARK, PAINT)
	add(
		parent,
		"Mug",
		Vector3.new(0.42, 0.34, 0.34),
		at * CFrame.new(1.7, 3.22, -0.6) * UPRIGHT,
		if seed == 1 then trim else Color3.fromRGB(190, 60, 50),
		PAINT,
		CYLINDER
	)
	for k = 0, 2 do
		add(
			parent,
			"Papers",
			Vector3.new(0.85, 0.05, 1.1),
			at * CFrame.new(2.6, 3.05 + k * 0.05, -0.7) * turned(k * 11 - 8),
			PAPER,
			PAINT
		)
	end
	add(parent, "Clipboard", Vector3.new(0.9, 0.05, 1.3), at * CFrame.new(-2.7, 3.05, -0.7) * turned(18), DESK, PAINT)
	add(parent, "Sheet", Vector3.new(0.78, 0.04, 1.1), at * CFrame.new(-2.7, 3.08, -0.68) * turned(18), PAPER, PAINT)
end

local function board(parent: Instance, at: CFrame, size: Vector3, color: Color3, text: string, ink: Color3)
	add(parent, "BoardFrame", size + Vector3.new(0.3, 0.3, -0.04), at * CFrame.new(0, 0, 0.05), PALE, METAL)
	local face = add(parent, "Board", size, at, color, PAINT)
	local gui = WorldParts.surfaceScreen(face, "Writing", Enum.NormalId.Front)
	WorldParts.screenText(
		gui,
		"Label",
		text,
		UDim2.fromScale(0.05, 0.08),
		UDim2.fromScale(0.9, 0.84),
		ink,
		Enum.Font.PatrickHand
	)
end

local function buildOffice(parent: Instance, base: CFrame, trim: Color3)
	for i, z in { -32, -25 } do
		workplace(parent, base * CFrame.new(-37.2, 0.2, z) * turned(90), trim, i)
	end
	local wall = base * CFrame.new(WEST + 0.2, 0.2, 0) * turned(-90)
	for i = 0, 2 do
		place(
			parent,
			"FileCabinet",
			wall * CFrame.new(-34.4 + i * 2, 0, -1.3),
			if i == 1 then Color3.fromRGB(96, 104, 96) else Color3.fromRGB(120, 126, 120),
			METAL,
			SHEET
		)
	end
	for k = 0, 3 do
		add(
			parent,
			"Binder",
			Vector3.new(0.34, 1.3, 1),
			wall * CFrame.new(-34.8 + k * 0.4, 5.45, -1.2),
			({ trim, DARK, Color3.fromRGB(170, 60, 50), Color3.fromRGB(60, 100, 140) })[k + 1],
			PAINT
		)
	end
	place(parent, "Lockers", wall * CFrame.new(-19.4, 0, -1.1), Color3.fromRGB(74, 104, 124), METAL, SHEET)
	board(
		parent,
		wall * CFrame.new(-26, 6, -0.1),
		Vector3.new(5.6, 3.4, 0.12),
		PAPER,
		"SHIFT PLAN\n1. Haul ore\n2. Feed the hopper\n3. Stay off the belt",
		Color3.fromRGB(40, 60, 120)
	)
	-- Clock over the doorway.
	local clock = base * CFrame.new(-40.3, 9.6, PARTITION_Z - 0.2) * turned(90)
	add(parent, "Clock", Vector3.new(0.12, 1.5, 1.5), clock, PAPER, PAINT, CYLINDER)
	add(parent, "ClockRim", Vector3.new(0.08, 1.7, 1.7), clock * CFrame.new(-0.05, 0, 0), DARK, METAL, CYLINDER)
	add(parent, "ClockHand", Vector3.new(0.05, 0.6, 0.07), clock * CFrame.new(0.1, 0.24, 0), DARK, PAINT)
	add(parent, "ClockHand", Vector3.new(0.05, 0.07, 0.45), clock * CFrame.new(0.1, 0, 0.2), DARK, PAINT)
end

-- A vending machine with drinks and snacks behind glass. Its front faces -Z of `at`.
local function buildVending(parent: Instance, at: CFrame)
	place(parent, "VendingBody", at, Color3.fromRGB(112, 30, 34), METAL, SHEET)
	place(parent, "VendingTrays", at, PALE, METAL)
	place(parent, "VendingTrim", at, DARK, METAL)
	add(parent, "VendingLiner", Vector3.new(2.6, 4.4, 0.06), at * CFrame.new(0.5, 4.3, 1.1), INSIDE, PAINT)
	-- Muted package colors, one kind per spiral. Snacks on top, drinks below.
	local snacks = { { 176, 128, 48 }, { 122, 44, 40 }, { 60, 92, 70 }, { 58, 74, 112 } }
	local drinks = { { 140, 36, 34 }, { 196, 194, 188 }, { 44, 84, 66 }, { 42, 62, 104 } }
	for row = 0, 4 do
		local snack = row >= 3
		for k = 0, 3 do
			local pick = (if snack then snacks else drinks)[(k + row * 2 + row // 2) % 4 + 1]
			local color = Color3.fromRGB(pick[1], pick[2], pick[3])
			-- Some spirals have sold a few, so the front one stands further back.
			local sold = (row * 3 + k * 5) % 7 % 3
			for deep = sold, 2 do
				local spot = at * CFrame.new(-0.43 + k * 0.62, 2.35 + row * 0.84, -0.7 + deep * 0.5)
				if snack then
					place(parent, "SnackBag", spot * CFrame.Angles(math.rad(-4), 0, 0), color, PAINT)
				else
					place(parent, "SodaCan", spot, color, METAL)
				end
			end
		end
	end
	add(
		parent,
		"VendingGlass",
		Vector3.new(2.6, 4.4, 0.05),
		at * CFrame.new(0.5, 4.3, -1.17),
		Color3.fromRGB(190, 208, 212),
		GLASS,
		{ Transparency = 0.85 }
	)
	local tube = add(parent, "VendingTube", Vector3.new(2.4, 0.08, 0.1), at * CFrame.new(0.5, 6.42, -0.95), LAMP, PAINT)
	WorldParts.light(tube, LAMP, 5, 0.7)
	local sign = add(
		parent,
		"VendingSign",
		Vector3.new(3.5, 0.66, 0.06),
		at * CFrame.new(0, 7.0, -1.27),
		Color3.fromRGB(226, 214, 186),
		PAINT
	)
	local gui = WorldParts.surfaceScreen(sign, "Text", Enum.NormalId.Front)
	gui.PixelsPerStud = 60
	WorldParts.screenText(
		gui,
		"Label",
		"COLD DRINKS & SNACKS",
		UDim2.fromScale(0.05, 0.15),
		UDim2.fromScale(0.9, 0.7),
		Color3.fromRGB(112, 30, 34),
		Enum.Font.Oswald
	)
	add(
		parent,
		"VendingScreen",
		Vector3.new(0.68, 0.3, 0.04),
		at * CFrame.new(-1.4, 4.9, -1.32),
		Color3.fromRGB(64, 120, 92),
		PAINT
	)
end

local function buildBreakRoom(parent: Instance, base: CFrame, trim: Color3)
	place(
		parent,
		"Sofa",
		base * CFrame.new(WEST + 1.7, 0.2, -11) * turned(-90),
		Color3.fromRGB(112, 74, 54),
		Enum.Material.Fabric,
		SHEET
	)
	-- Round table with mugs.
	local table_ = base * CFrame.new(-41.6, 0, -11.6)
	add(
		parent,
		"TableTop",
		Vector3.new(0.16, 2.6, 2.6),
		table_ * CFrame.new(0, 2.2, 0) * UPRIGHT,
		DESK,
		PAINT,
		CYLINDER
	)
	add(parent, "TableLeg", Vector3.new(2, 0.3, 0.3), table_ * CFrame.new(0, 1.2, 0) * UPRIGHT, DARK, METAL, CYLINDER)
	add(
		parent,
		"TableFoot",
		Vector3.new(0.1, 1.5, 1.5),
		table_ * CFrame.new(0, 0.3, 0) * UPRIGHT,
		DARK,
		METAL,
		CYLINDER
	)
	for k, color in { PAPER, trim } do
		add(
			parent,
			"Mug",
			Vector3.new(0.42, 0.34, 0.34),
			table_ * CFrame.new(k - 1.5, 2.5, k * 0.4 - 0.6) * UPRIGHT,
			color,
			PAINT,
			CYLINDER
		)
	end
	buildVending(parent, base * CFrame.new(-37.4, 0.2, BACK - 1.6))
	-- Counter with a sink, a microwave and a coffee pot.
	local counter = base * CFrame.new(-42.6, 0.2, BACK - 1.4)
	add(parent, "Counter", Vector3.new(5.6, 3, 2), counter * CFrame.new(0, 1.5, 0), INSIDE, PAINT, SOLID)
	add(parent, "CounterTop", Vector3.new(5.8, 0.2, 2.2), counter * CFrame.new(0, 3.05, 0), DARK, Enum.Material.Marble)
	for k = 0, 3 do
		add(
			parent,
			"CupboardDoor",
			Vector3.new(1.3, 2.5, 0.08),
			counter * CFrame.new(-2.05 + k * 1.37, 1.5, -1.03),
			Color3.fromRGB(196, 190, 174),
			PAINT
		)
		add(
			parent,
			"CupboardPull",
			Vector3.new(0.08, 0.5, 0.1),
			counter * CFrame.new(-1.6 + k * 1.37, 2.1, -1.1),
			PALE,
			METAL
		)
	end
	add(parent, "Sink", Vector3.new(1.4, 0.06, 1.2), counter * CFrame.new(1.7, 3.16, 0), PALE, METAL)
	add(parent, "Tap", Vector3.new(0.1, 0.9, 0.1), counter * CFrame.new(1.7, 3.6, 0.7), PALE, METAL)
	add(parent, "Tap", Vector3.new(0.1, 0.1, 0.6), counter * CFrame.new(1.7, 4, 0.45), PALE, METAL)
	add(parent, "Microwave", Vector3.new(1.8, 1.1, 1.3), counter * CFrame.new(-1.7, 3.7, 0.1), PALE, METAL)
	add(parent, "MicrowaveDoor", Vector3.new(1.2, 0.8, 0.06), counter * CFrame.new(-1.5, 3.7, -0.57), DARK, GLASS)
	add(parent, "CoffeeMaker", Vector3.new(0.7, 1.3, 0.8), counter * CFrame.new(0, 3.8, 0.2), DARK, PAINT)
	add(
		parent,
		"CoffeePot",
		Vector3.new(0.6, 0.55, 0.55),
		counter * CFrame.new(0, 3.5, -0.5) * UPRIGHT,
		Color3.fromRGB(70, 40, 24),
		GLASS,
		{ Shape = Enum.PartType.Cylinder, Transparency = 0.2 }
	)
end

function OfficeBuilder.office(parent: Instance, base: CFrame, trim: Color3)
	buildShell(parent, base, trim)
	buildOffice(parent, base, trim)
end

OfficeBuilder.breakRoom = buildBreakRoom

return OfficeBuilder
