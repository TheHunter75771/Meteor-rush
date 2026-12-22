--!strict
--[[
	WarehouseBuilder: the big steel building around each refinery.

	Ribbed steel walls on a block base, a band of windows, a sloped roof with
	skylights, steel frames inside and roll-up doors that stay open: one at the
	back (the wilds) and two at the front (the village).

	RefineryBuilder calls one function per piece the owner has bought.

	Simple solid parts keep players and cameras from passing through. The kit
	pieces on top of them (MeshKit) carry the detail.
]]

local CollectionService = game:GetService("CollectionService")

local Layout = require(game:GetService("ReplicatedStorage").Shared.RefineryLayout)
local MeshKit = require(script.Parent.MeshKit)
local PlotSigns = require(script.Parent.PlotSigns)
local WorldParts = require(script.Parent.WorldParts)

local WarehouseBuilder = {}

local add = WorldParts.detail
local place = MeshKit.place

local METAL = Enum.Material.Metal
local PAINT = Enum.Material.SmoothPlastic
local RUST = Enum.Material.CorrodedMetal
local CONCRETE = Enum.Material.Concrete

local WALL = Color3.fromRGB(146, 156, 164)
local WALL_DARK = Color3.fromRGB(92, 102, 112)
local ROOF = Color3.fromRGB(104, 110, 116)
local BLOCK = Color3.fromRGB(150, 147, 140)
local FRAME = Color3.fromRGB(132, 62, 46) -- red primer on the main steel
local GALVANIZED = Color3.fromRGB(150, 155, 160)
local DARK = Color3.fromRGB(46, 48, 53)
local YELLOW = Color3.fromRGB(226, 176, 44)
local GLASS = Color3.fromRGB(178, 206, 220)
local RUSTY = Color3.fromRGB(128, 86, 62)
local FLOOR = Color3.fromRGB(126, 131, 138)
local LAMP = Color3.fromRGB(255, 236, 200)

local SOLID: WorldParts.DetailOptions = { Solid = true }
local CYLINDER: WorldParts.DetailOptions = { Shape = Enum.PartType.Cylinder }
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90))

local HALF = Layout.Width / 2
local LENGTH = Layout.BackZ - Layout.FrontZ
local MIDDLE = (Layout.BackZ + Layout.FrontZ) / 2
local BAYS = LENGTH / Layout.Bay
local EAVE = Layout.WallHeight
local RISE = Layout.RidgeHeight - EAVE
local SLOPE = math.atan2(RISE, HALF)
local BLOCK_HEIGHT = 6
local DOOR = Layout.DoorHeight
local WINDOW_TOP = 26

local function bayZ(bay: number): number
	return Layout.FrontZ + (bay - 0.5) * Layout.Bay
end

local function turned(degrees: number): CFrame
	return CFrame.Angles(0, math.rad(degrees), 0)
end

-- A stretch of wall, `width` wide, from one height to another. `at` is the
-- middle of the stretch on the floor and the wall runs along its X axis.
local function wall(parent: Instance, at: CFrame, width: number, from: number, to: number)
	if from < BLOCK_HEIGHT then
		add(
			parent,
			"WallBlock",
			Vector3.new(width, BLOCK_HEIGHT, 1),
			at * CFrame.new(0, BLOCK_HEIGHT / 2, 0),
			BLOCK,
			Enum.Material.Brick,
			SOLID
		)
		for _, z in { -0.56, 0.56 } do
			add(parent, "WallKick", Vector3.new(width, 0.9, 0.14), at * CFrame.new(0, 0.45, z), WALL_DARK, CONCRETE)
		end
		add(
			parent,
			"WallSill",
			Vector3.new(width, 0.25, 1.3),
			at * CFrame.new(0, BLOCK_HEIGHT + 0.05, 0),
			WALL_DARK,
			METAL
		)
		from = BLOCK_HEIGHT
	end
	local height = to - from
	local y = (from + to) / 2
	add(parent, "WallCore", Vector3.new(width, height, 0.2), at * CFrame.new(0, y, 0), WALL, METAL, SOLID)
	local sheets = math.max(1, math.round(width / 10))
	for i = 1, sheets do
		local x = (i - 0.5) * width / sheets - width / 2
		-- A few sheets have rusted.
		local seed = (i * 7 + math.floor(at.X * 3 + at.Z * 5) + from * 3) % 9
		if seed == 4 then
			add(
				parent,
				"RustPatch",
				Vector3.new(width / sheets, height, 0.24),
				at * CFrame.new(x, y, 0),
				WALL:Lerp(RUSTY, 0.45),
				RUST
			)
		end
		place(
			parent,
			"WallSheet",
			at * CFrame.new(x, y, 0),
			-- No two sheets have faded quite the same.
			if seed == 4
				then WALL:Lerp(RUSTY, 0.45)
				elseif seed == 7 then WALL:Lerp(WALL_DARK, 0.35)
				else WALL:Lerp(WALL_DARK, (seed * 5 % 4) * 0.055),
			if seed == 4 then RUST else METAL,
			{ Scale = Vector3.new(width / sheets / 10, height / 14, 1) }
		)
	end
end

-- The steel floor. It is there from the start and shows where the hall will be.
function WarehouseBuilder.floor(parent: Instance, base: CFrame)
	add(
		parent,
		"FactoryFloor",
		Vector3.new(Layout.Width - 1, 0.2, LENGTH),
		base * CFrame.new(0, 0.05, MIDDLE),
		FLOOR,
		METAL,
		SOLID
	)
	-- Seams between the steel plates.
	for i = 1, BAYS - 1 do
		add(
			parent,
			"FloorJoint",
			Vector3.new(Layout.Width - 1, 0.04, 0.12),
			base * CFrame.new(0, 0.15, Layout.FrontZ + i * Layout.Bay),
			DARK,
			PAINT
		)
	end
	for _, x in { -36, -18, 18, 36 } do
		add(parent, "FloorJoint", Vector3.new(0.12, 0.04, LENGTH), base * CFrame.new(x, 0.15, MIDDLE), DARK, PAINT)
	end
	-- Dark sealed floor under the machines, with a warning edge.
	local bayLength = Layout.BeltStartZ - Layout.BeltEndZ + 9
	local bayMiddle = (Layout.BeltStartZ + Layout.BeltEndZ) / 2 - 3
	local bay = add(
		parent,
		"MachineBay",
		Vector3.new(20.6, 0.04, bayLength),
		base * CFrame.new(0, 0.16, bayMiddle),
		Color3.fromRGB(70, 80, 88),
		PAINT
	)
	bay.Reflectance = 0.04
	local dashes = math.floor(bayLength / 2.5)
	for _, side in { -1, 1 } do
		for i = 1, dashes do
			add(
				parent,
				"BayEdge",
				Vector3.new(0.5, 0.05, bayLength / dashes),
				base * CFrame.new(side * 10.4, 0.17, bayMiddle + (i - (dashes + 1) / 2) * bayLength / dashes),
				if i % 2 == 0 then YELLOW else DARK,
				PAINT
			)
		end
	end
end

-- Paint and wear on the floor.
local function buildFloorPaint(parent: Instance, base: CFrame)
	-- Painted walkways on both sides of the belt, and one along each wall.
	for _, side in { -1, 1 } do
		for _, x in { 18.4, 41 } do
			add(
				parent,
				"WalkLine",
				Vector3.new(0.5, 0.05, LENGTH - 16),
				base * CFrame.new(side * x, 0.17, MIDDLE - 2),
				YELLOW,
				PAINT
			)
		end
	end
	for i, spot in
		{
			CFrame.new(-28, 0.15, 30),
			CFrame.new(30, 0.15, 8) * turned(70),
			CFrame.new(-13, 0.15, -12) * turned(150),
			CFrame.new(26, 0.15, -30) * turned(220),
			CFrame.new(-26, 0.15, -72) * turned(100),
			CFrame.new(13, 0.15, -84) * turned(310),
			CFrame.new(-28, 0.15, -118) * turned(200),
			CFrame.new(13, 0.15, 24) * turned(20),
		}
	do
		local size = 0.6 + (i * 5 % 4) * 0.25
		place(parent, "Stain", base * spot, Color3.fromRGB(38, 36, 36), PAINT, {
			Scale = Vector3.new(size, 1, size),
			Transparency = 0.55,
		})
	end
	for _, x in { -Layout.FrontDoorX, Layout.FrontDoorX } do
		place(
			parent,
			"TireMarks",
			base * CFrame.new(x, 0.15, Layout.FrontZ + 8),
			Color3.fromRGB(45, 44, 44),
			PAINT,
			{ Transparency = 0.6 }
		)
	end
end

function WarehouseBuilder.roof(parent: Instance, base: CFrame)
	for _, side in { -1, 1 } do
		-- A point `along` studs down the slope from the ridge, `lift` above it.
		local function onRoof(along: number, lift: number, z: number): CFrame
			return base
				* CFrame.new(0, Layout.RidgeHeight, z)
				* CFrame.Angles(0, 0, -side * SLOPE)
				* CFrame.new(side * along, lift, 0)
		end
		for bay = 1, BAYS do
			for row, along in { 12.9, 38.2 } do
				local at = onRoof(along, 0.7, bayZ(bay))
				if (bay + row) % 2 == 0 then
					place(parent, "RoofSkylight", at, ROOF, METAL, { Solid = true, Shadow = true })
					add(
						parent,
						"SkylightGlass",
						Vector3.new(16, 0.12, 12),
						at * CFrame.new(0, 0.45, 0),
						GLASS,
						Enum.Material.Glass,
						{ Transparency = 0.5, Solid = true, Shadow = false }
					)
				else
					local worn = (bay * 3 + row + side) % 4 == 0
					place(
						parent,
						"RoofPanel",
						at,
						if worn
							then ROOF:Lerp(RUSTY, 0.4)
							else ROOF:Lerp(WALL_DARK, (bay * 3 + row * 2 + side) % 4 * 0.12),
						if worn then RUST else METAL,
						{ Solid = true, Shadow = true }
					)
				end
			end
			for _, along in { 2.5, 11, 20, 29, 38, 47.5 } do
				place(parent, "Purlin", onRoof(along, 0.1, bayZ(bay)), GALVANIZED, METAL)
			end
			place(
				parent,
				"Gutter",
				base * CFrame.new(side * (HALF + 1.5), EAVE - 0.1, bayZ(bay)) * turned(if side > 0 then 0 else 180),
				WALL_DARK,
				METAL
			)
		end
		-- Ventilators that turn while the refinery works.
		for _, bay in { 1, 3, 4, 6, 7, 8, 10 } do
			local at = onRoof(27, 0.75, bayZ(bay) + 5)
			place(parent, "VentBase", at, GALVANIZED, METAL)
			local ball = at * CFrame.new(0, 3.1, 0)
			local turbine = place(parent, "VentTurbine", ball, GALVANIZED, METAL)
			if turbine then
				MeshKit.spin(turbine, ball * UPRIGHT, 3 + bay * 0.4)
			end
		end
	end
	for bay = 1, BAYS do
		place(parent, "RidgeVent", base * CFrame.new(0, Layout.RidgeHeight + 0.8, bayZ(bay)), WALL_DARK, METAL)
	end
end

function WarehouseBuilder.frame(parent: Instance, base: CFrame)
	buildFloorPaint(parent, base)
	for i = 0, BAYS do
		-- The end frames stand just inside the end walls.
		local z = Layout.FrontZ + i * Layout.Bay
		if i == 0 then
			z += 1.6
		elseif i == BAYS then
			z -= 1.6
		end
		place(parent, "Truss", base * CFrame.new(0, EAVE, z), FRAME, METAL, { Shadow = true })
		for _, side in { -1, 1 } do
			place(
				parent,
				"Column",
				base * CFrame.new(side * (HALF - 2.1), 0.1, z),
				FRAME,
				METAL,
				{ Solid = true, Shadow = true }
			)
			-- Yellow and black guards where trucks would hit the columns.
			for k = 0, 3 do
				add(
					parent,
					"ColumnGuard",
					Vector3.new(1.86, 0.9, 1.66),
					base * CFrame.new(side * (HALF - 2.1), 1.6 + k * 0.9, z),
					if k % 2 == 0 then YELLOW else DARK,
					PAINT
				)
			end
		end
	end
	for _, side in { -1, 1 } do
		for bay = 1, BAYS do
			local at = base * CFrame.new(side * (HALF - 0.8), 0, bayZ(bay)) * turned(if side > 0 then 180 else 0)
			for _, y in { 7, 13, 19.4, 26.6, 33 } do
				place(parent, "Girt", at * CFrame.new(0, y, 0), GALVANIZED, METAL)
			end
		end
		for _, bay in { 1, BAYS } do
			place(parent, "CrossBrace", base * CFrame.new(side * (HALF - 1.5), 13, bayZ(bay)), GALVANIZED, METAL)
		end
	end
	-- Posts in the end walls, beside the doors.
	local short: MeshKit.Options = { Scale = Vector3.new(0.85, 0.94, 0.85), Solid = true }
	for _, x in { -39, -13.4, 13.4, 39 } do
		place(parent, "Column", base * CFrame.new(x, 0.1, Layout.FrontZ + 1.8) * turned(90), FRAME, METAL, short)
	end
	for _, x in { -33, -17.2, 17.2, 33 } do
		place(parent, "Column", base * CFrame.new(x, 0.1, Layout.BackZ - 1.8) * turned(90), FRAME, METAL, short)
	end
end

function WarehouseBuilder.doors(parent: Instance, base: CFrame)
	local function door(at: CFrame, width: number)
		local stretch = Vector3.new(width / 22, 1, 1)
		place(parent, "DoorFrame", at, WALL_DARK, METAL, { Scale = stretch, Shadow = true })
		place(parent, "DoorCurtain", at * CFrame.new(0, DOOR, 0.2), GALVANIZED, METAL, { Scale = stretch })
		-- Hazard paint on the door posts and across the sill.
		for _, side in { -1, 1 } do
			for k = 0, 5 do
				add(
					parent,
					"DoorStripe",
					Vector3.new(0.95, 0.8, 1.5),
					at * CFrame.new(side * (width / 2 + 0.36), 0.6 + k * 0.8, 0),
					if k % 2 == 0 then YELLOW else DARK,
					PAINT
				)
			end
			place(
				parent,
				"Bollard",
				at * CFrame.new(side * (width / 2 + 1.8), 0, -2.4),
				YELLOW,
				METAL,
				{ Solid = true, Shadow = true }
			)
		end
		add(
			parent,
			"DoorSill",
			Vector3.new(width, 0.1, 1.4),
			at * CFrame.new(0, 0.13, 0),
			DARK,
			Enum.Material.DiamondPlate
		)
	end
	for _, side in { -1, 1 } do
		door(base * CFrame.new(side * Layout.FrontDoorX, 0, Layout.FrontZ), Layout.FrontDoorWidth)
		-- Small staff doors in the long walls.
		place(
			parent,
			"ManDoor",
			base * CFrame.new(side * HALF, 0, if side > 0 then 29 else -41) * turned(side * -90),
			Color3.fromRGB(70, 92, 108),
			METAL,
			{ Scale = Vector3.new(1, 1, 1.6) }
		)
	end
	door(base * CFrame.new(0, 0, Layout.BackZ) * turned(180), Layout.BackDoorWidth)
end

-- Pipes, power and fans on the outside of the walls.
local function buildOutside(parent: Instance, base: CFrame)
	for _, side in { -1, 1 } do
		local out = base * CFrame.new(side * HALF, 0, 0) * turned(if side > 0 then 0 else 180)
		for _, z in { -143, -104, -64, -24, 14, 51 } do
			-- Measured along the wall, so flip it on the turned side.
			place(parent, "Downpipe", out * CFrame.new(1.2, 0, z * side), GALVANIZED, METAL)
		end
	end
	-- Power comes in on the right, next to the roof ladder.
	local right = base * CFrame.new(HALF + 0.5, 0, 0) * turned(-90)
	for i, z in { -36, -30.2 } do
		place(
			parent,
			"PowerBox",
			right * CFrame.new(z, 0, -0.9),
			if i == 1 then Color3.fromRGB(108, 122, 112) else GALVANIZED,
			METAL,
			{ Solid = true }
		)
		add(
			parent,
			"WarningPlate",
			Vector3.new(0.9, 0.9, 0.06),
			right * CFrame.new(z + 1.2, 5, -1.9) * CFrame.Angles(0, 0, math.rad(45)),
			YELLOW,
			PAINT
		)
	end
	place(parent, "CageLadder", right * CFrame.new(24, 0, -1), YELLOW, METAL)

	-- Exhaust fans high in the back wall.
	for _, x in { -36, -27, 27, 36 } do
		local at = base * CFrame.new(x, 27, Layout.BackZ) * turned(180)
		place(parent, "ExhaustFan", at, GALVANIZED, METAL)
		add(parent, "FanHole", Vector3.new(4.6, 4.6, 0.8), at, DARK, PAINT)
		local blades = place(parent, "FanBlades", at * CFrame.new(0, 0, 0.66), WALL_DARK, METAL, {
			Scale = Vector3.new(1, 1, 0.5),
		})
		if blades then
			MeshKit.spin(blades, at * turned(90), 7)
		end
	end
end

-- The furnace stack, outside the left wall. It comes with the smelter.
function WarehouseBuilder.chimney(parent: Instance, base: CFrame)
	local stack = base * CFrame.new(-HALF - 5, 0, Layout.SmelterZ)
	place(parent, "Chimney", stack, Color3.fromRGB(120, 112, 106), RUST, { Solid = true, Shadow = true })
	add(parent, "ChimneyDuct", Vector3.new(6, 2.6, 2.6), stack * CFrame.new(2.6, 29.4, 0), GALVANIZED, METAL, CYLINDER)
	local top = add(
		parent,
		"ChimneyTop",
		Vector3.new(2, 0.4, 2),
		stack * CFrame.new(0, 48.9, 0),
		DARK,
		PAINT,
		{ Transparency = 1 }
	)
	local smoke = Instance.new("Smoke")
	smoke.Name = "Smoke"
	smoke.Color = Color3.fromRGB(190, 188, 190)
	smoke.Opacity = 0.18
	smoke.RiseVelocity = 8
	smoke.Size = 5
	smoke.Enabled = false
	smoke:SetAttribute("WhileWorking", true)
	smoke.Parent = top
end

function WarehouseBuilder.lights(parent: Instance, base: CFrame)
	-- Lamps along the outside of the long walls.
	for _, side in { -1, 1 } do
		local out = base * CFrame.new(side * HALF, 0, 0) * turned(if side > 0 then 0 else 180)
		for bay = 1, BAYS, 2 do
			local lamp = out * CFrame.new(0.4, 16, bayZ(bay) * side)
			place(parent, "WallLamp", lamp, DARK, METAL)
			local bulb = add(
				parent,
				"LampBulb",
				Vector3.new(0.25, 1.3, 1.3),
				lamp * CFrame.new(3, 0, 0) * UPRIGHT,
				LAMP,
				Enum.Material.Neon,
				CYLINDER
			)
			WorldParts.light(bulb, LAMP, 22, 0.7)
		end
	end
	for bay = 1, BAYS do
		for column, x in { -36, -16, 16, 36 } do
			local at = base * CFrame.new(x, EAVE - 2.7, bayZ(bay))
			place(parent, "HighBay", at, GALVANIZED, METAL)
			local bulb = add(
				parent,
				"LampBulb",
				Vector3.new(0.12, 3.8, 3.8),
				at * CFrame.new(0, -3.96, 0) * UPRIGHT,
				LAMP,
				Enum.Material.Neon,
				CYLINDER
			)
			-- Every other lamp is a real light. The rest only glow.
			if (bay + column) % 2 == 0 then
				WorldParts.light(bulb, LAMP, 48, 0.9)
				-- A soft cone of light under the lamp. The client makes it stronger at night.
				local from = Instance.new("Attachment")
				from.Position = Vector3.new(0, 0, 0)
				from.Parent = bulb
				local to = Instance.new("Attachment")
				to.Position = Vector3.new(-22, 0, 0)
				to.Parent = bulb
				local cone = Instance.new("Beam")
				cone.Name = "LampCone"
				cone.Attachment0 = from
				cone.Attachment1 = to
				cone.FaceCamera = true
				cone.Segments = 1
				cone.Width0 = 3.4
				cone.Width1 = 15
				cone.LightEmission = 1
				cone.LightInfluence = 0
				cone.Color = ColorSequence.new(LAMP)
				cone.Transparency = NumberSequence.new(0.9, 1)
				cone.Parent = bulb
				CollectionService:AddTag(cone, "RefineryLampCone")
			end
		end
	end
end

-- The owner over the front doors and "ORE DROP" over the back one.
local function buildSigns(parent: Instance, base: CFrame, trim: Color3, index: number)
	for _, spot in
		{
			-- The front says whose plot it is.
			{ Z = Layout.FrontZ - 0.8, Text = nil, Face = Enum.NormalId.Front, Turn = 90 },
			{ Z = Layout.BackZ + 0.8, Text = "ORE DROP", Face = Enum.NormalId.Back, Turn = -90 },
		}
	do
		local sign = add(parent, "HallSign", Vector3.new(34, 5.4, 0.5), base * CFrame.new(0, 28.2, spot.Z), DARK, METAL)
		add(parent, "HallSignFrame", Vector3.new(35, 6.4, 0.3), sign.CFrame, trim, METAL)
		if spot.Text then
			local gui = WorldParts.surfaceScreen(sign, "Paint", spot.Face)
			gui.PixelsPerStud = 25
			gui.MaxDistance = 450
			gui.LightInfluence = 0.4
			WorldParts.screenText(
				gui,
				"Label",
				spot.Text,
				UDim2.fromScale(0.04, 0.08),
				UDim2.fromScale(0.92, 0.84),
				Color3.fromRGB(240, 236, 224),
				Enum.Font.Oswald
			)
		else
			PlotSigns.mark(sign, index, Color3.fromRGB(240, 236, 224), Enum.Font.Oswald, 450, true)
		end
		for _, x in { -11, 0, 11 } do
			local out = if spot.Z < 0 then -0.3 else 0.3
			place(parent, "WallLamp", sign.CFrame * CFrame.new(x, 3.2, out) * turned(spot.Turn), DARK, METAL)
		end
	end
end

function WarehouseBuilder.walls(parent: Instance, base: CFrame, trim: Color3, index: number)
	buildOutside(parent, base)
	buildSigns(parent, base, trim, index)
	-- Long sides: block, steel, windows, then steel up to the roof.
	for _, side in { -1, 1 } do
		local at = base * CFrame.new(side * HALF, 0, MIDDLE) * turned(90)
		wall(parent, at, LENGTH, 0, DOOR)
		wall(parent, at, LENGTH, WINDOW_TOP, EAVE)
		for bay = 1, BAYS do
			local window = base * CFrame.new(side * HALF, (DOOR + WINDOW_TOP) / 2, bayZ(bay)) * turned(90)
			place(parent, "WindowBay", window, WALL_DARK, METAL, { Shadow = true })
			local glass = add(
				parent,
				"WindowGlass",
				Vector3.new(19.4, 5.2, 0.12),
				window,
				GLASS,
				Enum.Material.Glass,
				{ Transparency = 0.45, Solid = true, Shadow = false }
			)
			glass.Reflectance = 0.08
		end
		add(
			parent,
			"PaintStripe",
			Vector3.new(0.12, 1.6, LENGTH + 0.6),
			base * CFrame.new(side * (HALF + 0.4), 29.5, MIDDLE),
			trim,
			METAL
		)
	end

	-- Ends: walls around the doors, one row above them, then the gable.
	local frontIn, frontOut =
		Layout.FrontDoorX - Layout.FrontDoorWidth / 2, Layout.FrontDoorX + Layout.FrontDoorWidth / 2
	local back = Layout.BackDoorWidth / 2
	local front = base * CFrame.new(0, 0, Layout.FrontZ)
	local rear = base * CFrame.new(0, 0, Layout.BackZ)
	wall(parent, front, frontIn * 2, 0, DOOR)
	for _, side in { -1, 1 } do
		wall(parent, front * CFrame.new(side * (frontOut + HALF) / 2, 0, 0), HALF - frontOut, 0, DOOR)
		wall(parent, rear * CFrame.new(side * (back + HALF) / 2, 0, 0), HALF - back, 0, DOOR)
	end
	for _, at in { front, rear } do
		wall(parent, at, Layout.Width, DOOR, EAVE)
		place(parent, "GableSheet", at * CFrame.new(0, EAVE, 0), WALL, METAL)
		for _, side in { -1, 1 } do
			local wedge = Instance.new("WedgePart")
			wedge.Name = "GableCore"
			wedge.Anchored = true
			wedge.Size = Vector3.new(0.2, RISE, HALF)
			-- A wedge is tall at its +Z end, so point that at the middle.
			wedge.CFrame = at * CFrame.new(side * HALF / 2, EAVE + RISE / 2, 0) * turned(side * -90)
			wedge.Color = WALL
			wedge.Material = METAL
			wedge.CanTouch = false
			wedge.Parent = parent
			-- Trim that covers the end of the roof.
			add(
				parent,
				"RakeTrim",
				Vector3.new(HALF / math.cos(SLOPE) + 1.2, 1.5, 0.3),
				at
					* CFrame.new(side * HALF / 2, EAVE + RISE / 2 + 0.45, if at == front then -0.6 else 0.6)
					* CFrame.Angles(0, 0, -side * SLOPE),
				WALL_DARK,
				METAL
			)
		end
	end
	for _, z in { Layout.FrontZ, Layout.BackZ } do
		for _, side in { -1, 1 } do
			add(
				parent,
				"CornerTrim",
				Vector3.new(1.3, EAVE - 0.2, 1.3),
				base * CFrame.new(side * HALF, EAVE / 2, z),
				WALL_DARK,
				METAL,
				SOLID
			)
		end
		local out = if z < 0 then -1 else 1
		add(
			parent,
			"PaintStripe",
			Vector3.new(Layout.Width + 0.6, 1.6, 0.12),
			base * CFrame.new(0, 32.4, z + out * 0.4),
			trim,
			METAL
		)
	end
end

return WarehouseBuilder
