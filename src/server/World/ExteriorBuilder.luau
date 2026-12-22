--!strict
--[[
	ExteriorBuilder: what is fixed to the outside of each warehouse: roofs over
	the doors, ramps, painted hall numbers, air units, pipes and the
	markings on the front yard. Working equipment only, no decorations.
]]

local Layout = require(game:GetService("ReplicatedStorage").Shared.RefineryLayout)
local MeshKit = require(script.Parent.MeshKit)
local WorldParts = require(script.Parent.WorldParts)

local ExteriorBuilder = {}

local add = WorldParts.detail
local place = MeshKit.place

local METAL = Enum.Material.Metal
local PAINT = Enum.Material.SmoothPlastic
local NEON = Enum.Material.Neon

local STEEL = Color3.fromRGB(72, 80, 88)
local PALE = Color3.fromRGB(172, 176, 178)
local DARK = Color3.fromRGB(40, 42, 46)
local YELLOW = Color3.fromRGB(222, 172, 44)
local WHITE = Color3.fromRGB(226, 224, 214)
local RED = Color3.fromRGB(176, 44, 38)
local LAMP = Color3.fromRGB(255, 232, 190)
local PLATE = Color3.fromRGB(112, 118, 126)

local CYLINDER: WorldParts.DetailOptions = { Shape = Enum.PartType.Cylinder }
local SHADOW: MeshKit.Options = { Shadow = true }
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90))

local HALF = Layout.Width / 2
local YARD = -Layout.YardFrontZ -- from the layout's zero point to the front edge

local function turned(degrees: number): CFrame
	return CFrame.Angles(0, math.rad(degrees), 0)
end

-- Words painted on a wall or floor: an unseen part that carries the letters.
local function painted(
	parent: Instance,
	at: CFrame,
	width: number,
	height: number,
	face: Enum.NormalId,
	text: string,
	color: Color3
)
	local size = if face == Enum.NormalId.Top
		then Vector3.new(width, 0.05, height)
		else Vector3.new(width, height, 0.05)
	local sheet = add(parent, "PaintedWords", size, at, color, PAINT, { Transparency = 1 })
	local gui = WorldParts.surfaceScreen(sheet, "Paint", face)
	gui.PixelsPerStud = 20
	gui.MaxDistance = 500
	gui.LightInfluence = 1
	local label =
		WorldParts.screenText(gui, "Label", text, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), color, Enum.Font.Oswald)
	label.TextTransparency = 0.12
	return label
end

-- A steel roof over a door. `at` is on the wall above the door, looking out.
local function canopy(parent: Instance, at: CFrame, width: number)
	place(parent, "Canopy", at, STEEL, METAL, { Scale = Vector3.new(width / 24, 1, 1), Shadow = true })
	for i = -1, 1 do
		local lens = add(
			parent,
			"CanopyLamp",
			Vector3.new(0.12, 1.6, 1.6),
			at * CFrame.new(i * 7.5 * width / 24, -1.5, -3.5) * UPRIGHT,
			LAMP,
			NEON,
			CYLINDER
		)
		if i == 0 then
			WorldParts.light(lens, LAMP, 26, 1)
		end
	end
	for i = 1, 12 do
		add(
			parent,
			"CanopyEdge",
			Vector3.new(width / 12, 0.6, 0.06),
			at * CFrame.new((i - 6.5) * width / 12, -1.24, -7.9),
			if i % 2 == 0 then YELLOW else DARK,
			PAINT
		)
	end
end

-- Ramps from the village side up to the yard. They are there from the start.
function ExteriorBuilder.ramps(parent: Instance, base: CFrame)
	for _, x in { -Layout.FrontDoorX, Layout.FrontDoorX } do
		local ramp = Instance.new("WedgePart")
		ramp.Name = "FrontRamp"
		ramp.Anchored = true
		ramp.CanTouch = false
		ramp.Size = Vector3.new(Layout.FrontDoorWidth, 1, 5)
		ramp.CFrame = base * CFrame.new(x, -0.5, -YARD - 2.5)
		ramp.Color = PLATE
		ramp.Material = Enum.Material.DiamondPlate
		ramp.Parent = parent
		for _, side in { -1, 1 } do
			add(
				parent,
				"RampEdge",
				Vector3.new(0.5, 0.05, 5.1),
				ramp.CFrame
					* CFrame.new(side * (Layout.FrontDoorWidth / 2 - 0.4), 0.02, 0)
					* CFrame.Angles(-math.atan2(1, 5), 0, 0),
				YELLOW,
				PAINT
			)
		end
	end
end

function ExteriorBuilder.canopies(parent: Instance, base: CFrame)
	for _, x in { -Layout.FrontDoorX, Layout.FrontDoorX } do
		canopy(parent, base * CFrame.new(x, 21.6, Layout.FrontZ - 0.5), Layout.FrontDoorWidth + 2.4)
	end
	canopy(parent, base * CFrame.new(0, 21.6, Layout.BackZ + 0.5) * turned(180), Layout.BackDoorWidth + 2.6)
end

function ExteriorBuilder.yardPaint(parent: Instance, base: CFrame)
	local y = 0.03
	-- Striped box between the doors that must stay clear.
	local left, right, near, far = -11, 11, Layout.FrontZ - 5, -YARD + 2.4
	local middle, depth = (near + far) / 2, near - far
	for _, z in { near, far } do
		add(parent, "YardLine", Vector3.new(right - left, 0.04, 0.4), base * CFrame.new(0, y, z), YELLOW, PAINT)
	end
	for _, x in { left, right } do
		add(parent, "YardLine", Vector3.new(0.4, 0.04, depth), base * CFrame.new(x, y, middle), YELLOW, PAINT)
	end
	for i = -4, 4 do
		add(
			parent,
			"YardHatch",
			Vector3.new(0.4, 0.04, depth * 1.38),
			base * CFrame.new(i * 2, y, middle) * turned(43),
			YELLOW,
			PAINT
		)
	end
	-- An arrow into each door.
	for _, x in { -Layout.FrontDoorX, Layout.FrontDoorX } do
		local at = base * CFrame.new(x, y + 0.01, -YARD + 5)
		add(parent, "YardArrow", Vector3.new(0.7, 0.04, 4.6), at, WHITE, PAINT)
		for _, side in { -1, 1 } do
			add(
				parent,
				"YardArrow",
				Vector3.new(0.7, 0.04, 2.6),
				at * CFrame.new(side * 0.75, 0, 1.6) * turned(side * -45),
				WHITE,
				PAINT
			)
		end
	end
	-- White edge line along the open front.
	for i = -4, 4 do
		if math.abs(i) <= 1 then
			add(parent, "YardEdge", Vector3.new(6, 0.04, 0.35), base * CFrame.new(i * 8, y, -YARD + 0.9), WHITE, PAINT)
		end
	end
end

-- Words painted on the walls.
function ExteriorBuilder.wallPaint(parent: Instance, base: CFrame, number: string)
	-- Hall numbers beside the front doors, and big words on both long walls.
	for _, x in { -43.6, 43.6 } do
		painted(parent, base * CFrame.new(x, 13.4, Layout.FrontZ - 0.42), 8, 9, Enum.NormalId.Front, number, WHITE)
	end
	for _, side in { -1, 1 } do
		painted(
			parent,
			base * CFrame.new(side * (HALF + 0.42), 13, if side > 0 then -86 else 28) * turned(side * -90),
			30,
			7,
			Enum.NormalId.Front,
			`PLOT {number}`,
			WHITE
		)
	end
end

-- Air units, vents and pipes on the outside walls.
function ExteriorBuilder.wallUnits(parent: Instance, base: CFrame)
	local right = base * CFrame.new(HALF + 0.3, 0, 0) * turned(-90)
	for _, z in { 34.8, 41.4 } do
		place(parent, "WallUnit", right * CFrame.new(z, 11.5, 0), PALE, METAL, SHADOW)
	end
	place(parent, "VentPipes", right * CFrame.new(-33.2, 0, 0), PALE, METAL, { Scale = Vector3.new(1, 1.4, 1) })
	place(parent, "ExhaustFan", right * CFrame.new(46.6, 13, 0), PALE, METAL)

	local left = base * CFrame.new(-HALF - 0.3, 0, 0) * turned(90)
	for _, z in { -70, -63, -92, -124 } do
		place(parent, "WallUnit", left * CFrame.new(-z, 11.5, 0), PALE, METAL, SHADOW)
	end
	-- Two pipes run along the left wall to the furnace.
	for i, color in { Color3.fromRGB(60, 108, 84), YELLOW } do
		for k = 0, 1 do
			place(
				parent,
				"PipeRun",
				base * CFrame.new(-HALF - 1.7, 3.2 + i * 1.7, 16 + k * 20),
				color:Lerp(DARK, 0.12),
				METAL
			)
		end
		place(
			parent,
			"PipeDrop",
			base * CFrame.new(-HALF - 1.7, 3.2 + i * 1.7, 46),
			color:Lerp(DARK, 0.12),
			METAL,
			{ Scale = Vector3.new(1, (3.2 + i * 1.7) / 11.2, 0.5 + i * 0.35) }
		)
	end
end

-- Paint and a light for the furnace stack.
function ExteriorBuilder.stackBands(parent: Instance, base: CFrame)
	-- Red and white bands and a warning light at the top of the stack.
	local stack = base * CFrame.new(-HALF - 5, 0, Layout.SmelterZ)
	for i = 0, 3 do
		add(
			parent,
			"StackBand",
			Vector3.new(1.5, 4.34, 4.34),
			stack * CFrame.new(0, 42.4 + i * 1.5, 0) * UPRIGHT,
			if i % 2 == 0 then RED else WHITE,
			METAL,
			CYLINDER
		)
	end
	local beacon = add(
		parent,
		"StackLight",
		Vector3.new(0.9, 0.9, 0.9),
		stack * CFrame.new(0, 51, 0),
		Color3.fromRGB(255, 60, 50),
		NEON,
		{ Shape = Enum.PartType.Ball }
	)
	WorldParts.light(beacon, Color3.fromRGB(255, 60, 50), 14, 1)
end

function ExteriorBuilder.roof(parent: Instance, base: CFrame)
	local function roofY(x: number): number
		return Layout.RidgeHeight + 0.9 - math.abs(x) / HALF * (Layout.RidgeHeight - Layout.WallHeight)
	end
	for i, spot in
		{
			Vector3.new(38, 0, 4),
			Vector3.new(-38, 0, 4),
			Vector3.new(13, 0, 24),
			Vector3.new(-13, 0, -16),
			Vector3.new(38, 0, -56),
			Vector3.new(-13, 0, -76),
			Vector3.new(38, 0, -116),
		}
	do
		place(
			parent,
			"RoofUnit",
			base * CFrame.new(spot.X, roofY(spot.X), spot.Z) * turned(if i % 2 == 0 then 90 else -90),
			if i % 2 == 0 then PALE else PALE:Lerp(STEEL, 0.25),
			METAL,
			SHADOW
		)
	end
	-- Radio mast on the ridge by the front.
	local mast = base * CFrame.new(0, Layout.RidgeHeight + 1, Layout.FrontZ + 14)
	add(parent, "Mast", Vector3.new(16, 0.35, 0.35), mast * CFrame.new(0, 8, 0) * UPRIGHT, PALE, METAL, CYLINDER)
	for k = 0, 3 do
		add(
			parent,
			"MastArm",
			Vector3.new(3.4 - k * 0.6, 0.14, 0.14),
			mast * CFrame.new(0, 10.5 + k * 1.4, 0) * turned(k * 45),
			PALE,
			METAL
		)
	end
	add(
		parent,
		"MastLight",
		Vector3.new(0.6, 0.6, 0.6),
		mast * CFrame.new(0, 16.2, 0),
		Color3.fromRGB(255, 60, 50),
		NEON,
		{ Shape = Enum.PartType.Ball }
	)
end

return ExteriorBuilder
