--!strict
--[[
	DetailBuilder: the small things that make a refinery look used.

	- belt: emergency-stop cords, cables and sensors along the conveyor.
	- machine: the power cabinet with its warning light, and the tools that
	  belong to each machine.
	- site: building materials on a plot whose warehouse isn't built yet. They
	  go away once the owner has bought what they are for.
	- power, safety, outside and packing come with warehouse pieces.

	RefineryBuilder calls these together with the piece they belong to.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Building = require(ReplicatedStorage.Shared.Building)
local Layout = require(ReplicatedStorage.Shared.RefineryLayout)
local MeshKit = require(script.Parent.MeshKit)
local WorldParts = require(script.Parent.WorldParts)

local DetailBuilder = {}

local add = WorldParts.detail
local place = MeshKit.place

local METAL = Enum.Material.Metal
local PAINT = Enum.Material.SmoothPlastic
local NEON = Enum.Material.Neon
local WOOD = Enum.Material.WoodPlanks

local DARK = Color3.fromRGB(46, 48, 53)
local STEEL = Color3.fromRGB(96, 102, 110)
local CABINET = Color3.fromRGB(150, 158, 164)
local GALVANIZED = Color3.fromRGB(150, 155, 160)
local RED = Color3.fromRGB(176, 40, 34)
local PRIMER = Color3.fromRGB(132, 62, 46)
local ORANGE = Color3.fromRGB(222, 110, 36)
local YELLOW = Color3.fromRGB(226, 176, 44)
local GREEN = Color3.fromRGB(40, 128, 84)
local TIMBER = Color3.fromRGB(150, 116, 78)
local GOLD = Color3.fromRGB(224, 172, 64)
local AMBER = Color3.fromRGB(255, 170, 40)
local WORK_OFF = Color3.fromRGB(80, 66, 56)

local SOLID: MeshKit.Options = { Solid = true, Shadow = true }
local SHADOW: MeshKit.Options = { Shadow = true }
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90))

local function turned(degrees: number): CFrame
	return CFrame.Angles(0, math.rad(degrees), 0)
end

-- A point on the floor beside the belt that faces the walkway. `side` is 1 for
-- the right of the belt and -1 for the left.
local function beside(base: CFrame, side: number, x: number, z: number): CFrame
	return base * CFrame.new(side * x, 0.15, z) * turned(side * -90)
end

-- Belt ------------------------------------------------------------------------------

-- One 11 stud stretch of belt. `at` and `scale` are the ones its frame uses.
function DetailBuilder.belt(parent: Instance, at: CFrame, scale: Vector3)
	place(parent, "BeltCord", at, RED, METAL, { Scale = scale })
	place(parent, "BeltConduit", at, STEEL, METAL, { Scale = scale })
end

-- Lids over the cable trenches in the floor.
function DetailBuilder.hatches(parent: Instance, base: CFrame)
	local spots = {
		Vector3.new(21, 0, -18),
		Vector3.new(-21, 0, -66),
		Vector3.new(21, 0, -112),
		Vector3.new(-14, 0, 49),
		Vector3.new(0, 0, Layout.FrontZ + 4.5),
	}
	for i, spot in spots do
		local at = base * CFrame.new(spot + Vector3.new(0, 0.15, 0)) * turned(if i % 2 == 0 then 90 else 0)
		place(parent, "FloorHatch", at, GALVANIZED, METAL)
	end
end

-- Machines ---------------------------------------------------------------------------

-- Power cabinet with a light on top that glows while the refinery works.
local function cabinet(parent: Instance, base: CFrame, side: number, z: number, x: number?)
	local at = beside(base, side, x or 11.9, z)
	place(parent, "ControlCabinet", at, CABINET, METAL, SOLID)
	local lamp = at * CFrame.new(0.9, 6.76, -0.1)
	place(parent, "BeaconLamp", lamp, DARK, METAL)
	local lens = add(
		parent,
		"BeaconLens",
		Vector3.new(0.74, 0.5, 0.5),
		lamp * CFrame.new(0, 0.79, 0) * UPRIGHT,
		WORK_OFF,
		NEON,
		{ Shape = Enum.PartType.Cylinder }
	)
	lens:SetAttribute("WorkColor", AMBER)
	-- Colored lamps on its door.
	for i, color in { RED, YELLOW, GREEN } do
		add(
			parent,
			"CabinetLamp",
			Vector3.new(0.05, 0.17, 0.17),
			at * CFrame.new(-1.2 + (i - 1) * 0.37, 5.2, -1.0) * turned(90),
			color,
			NEON,
			{ Shape = Enum.PartType.Cylinder }
		)
	end
end

local MACHINES: { [string]: (parent: Instance, base: CFrame) -> () } = {
	RefinerySpeed = function(parent, base)
		cabinet(parent, base, 1, Layout.CrusherZ + 2.9)
		place(parent, "ToolChest", beside(base, -1, 12, Layout.CrusherZ + 2.9), RED, METAL, SOLID)
	end,
	Washer = function(parent, base)
		cabinet(parent, base, 1, Layout.WasherZ + 2.9)
		place(parent, "EyeWash", beside(base, -1, 11.6, Layout.WasherZ + 2.9), GREEN, METAL, SOLID)
	end,
	Smelter = function(parent, base)
		cabinet(parent, base, 1, Layout.SmelterZ + 2.9)
		place(
			parent,
			"FurnaceTools",
			beside(base, -1, 11.4, Layout.SmelterZ + 3),
			DARK,
			METAL,
			{ Solid = true, Shadow = true }
		)
		local ladle = beside(base, -1, 13.4, Layout.SmelterZ - 11)
		place(parent, "LadleCart", ladle, Color3.fromRGB(92, 78, 70), Enum.Material.CorrodedMetal, SOLID)
		local melt = add(
			parent,
			"LadleMelt",
			Vector3.new(0.1, 2.6, 2.6),
			ladle * CFrame.new(0, 4.56, 0) * UPRIGHT,
			WORK_OFF,
			NEON,
			{ Shape = Enum.PartType.Cylinder }
		)
		melt:SetAttribute("WorkColor", Color3.fromRGB(255, 140, 50))
	end,
	Polisher = function(parent, base)
		-- Behind the pumps.
		cabinet(parent, base, 1, Layout.PolisherZ + 4.7, 13.6)
		cabinet(parent, base, -1, Layout.PolisherZ + 4.7, 13.6)
	end,
	Press = function(parent, base)
		cabinet(parent, base, 1, Layout.PressZ + 2.9)
		-- The first bars off the press.
		local pallet = beside(base, -1, 13.2, Layout.PressZ + 2.9)
		place(parent, "Pallet", pallet, TIMBER, WOOD, SOLID)
		place(parent, "IngotStack", pallet * CFrame.new(0, 0.6, 0), GOLD, METAL, SOLID)
	end,
}

function DetailBuilder.machine(parent: Instance, base: CFrame, upgradeId: string)
	local make = MACHINES[upgradeId]
	if make then
		make(parent, base)
	end
end

-- Building site ------------------------------------------------------------------------

local function siteLight(parent: Instance, at: CFrame)
	place(parent, "SiteLight", at, YELLOW, METAL, SOLID)
	for _, x in { -1.25, 1.25 } do
		local face = add(
			parent,
			"SiteLightFace",
			Vector3.new(1.6, 1.0, 0.06),
			at * CFrame.new(x, 9.1, -0.72),
			Color3.fromRGB(255, 244, 214),
			NEON
		)
		if x > 0 then
			local light = Instance.new("SpotLight")
			light.Color = Color3.fromRGB(255, 240, 210)
			light.Face = Enum.NormalId.Front
			light.Range = 40
			light.Angle = 80
			light.Brightness = 1.5
			light.Shadows = false
			light.Parent = face
		end
	end
end

-- Materials for the building, stacked where they are needed. Each group goes
-- away as soon as any of the pieces in `Until` is built.
type SiteGroup = { Name: string, Until: { string }, Make: (parent: Instance, base: CFrame) -> () }
local SITE: { SiteGroup } = {
	{
		Name = "Footings",
		Until = { "Frame" },
		Make = function(parent, base)
			-- Where the steel columns will stand.
			local side = Layout.Width / 2 - 2.1
			for z = Layout.FrontZ, Layout.BackZ, Layout.Bay do
				local at = math.clamp(z, Layout.FrontZ + 1.6, Layout.BackZ - 1.6)
				for _, x in { -side, side } do
					place(parent, "AnchorPlate", base * CFrame.new(x, 0.15, at), STEEL, METAL)
				end
			end
		end,
	},
	{
		Name = "FrontSteel",
		Until = { "Frame", "Loading" },
		Make = function(parent, base)
			local ground = base * CFrame.new(0, 0.15, 0)
			place(parent, "BeamStack", ground * CFrame.new(36, 0, -64), PRIMER, METAL, SOLID)
			place(parent, "BeamStack", ground * CFrame.new(-36, 0, -72) * turned(4), PRIMER, METAL, SOLID)
			for i, x in { 32, 38.6, 45.2 } do
				place(
					parent,
					"Barricade",
					ground * CFrame.new(x, 0, -52 + (i % 2) * 0.6) * turned(i * 4 - 8),
					ORANGE,
					PAINT,
					SOLID
				)
			end
			siteLight(parent, ground * CFrame.new(-33.5, 0, -59) * turned(35))
		end,
	},
	{
		Name = "BackSteel",
		Until = { "Frame", "Stock", "Walkways" },
		Make = function(parent, base)
			local ground = base * CFrame.new(0, 0.15, 0)
			place(parent, "BeamStack", ground * CFrame.new(38.5, 0, 12) * turned(-3), PRIMER, METAL, SOLID)
			siteLight(parent, ground * CFrame.new(41, 0, 40) * turned(50))
			local reel = ground * CFrame.new(36.5, 0, 30) * turned(20)
			place(parent, "CableReel", reel, TIMBER, WOOD, SOLID)
			place(parent, "CableWound", reel, DARK, Enum.Material.Rubber)
			place(parent, "Barricade", ground * CFrame.new(34, 0, 23.6) * turned(8), ORANGE, PAINT, SOLID)
		end,
	},
	{
		Name = "Sheets",
		Until = { "Walls", "Racks", "Office" },
		Make = function(parent, base)
			-- Wall sheets and bags of cement on pallets.
			local ground = base * CFrame.new(0, 0.15, 0)
			local stack = ground * CFrame.new(-39, 0, 14)
			for _, z in { -5, 0, 5 } do
				add(parent, "SheetTimber", Vector3.new(10.4, 0.5, 0.6), stack * CFrame.new(0, 0.25, z), TIMBER, WOOD)
			end
			for i = 0, 6 do
				place(
					parent,
					"WallSheet",
					stack
						* CFrame.new((i % 3 - 1) * 0.12, 0.85 + i * 0.3, (i % 2) * 0.24)
						* turned(i % 3 - 1)
						* CFrame.Angles(math.rad(90), 0, 0),
					GALVANIZED:Lerp(STEEL, (i % 3) * 0.2),
					METAL,
					SHADOW
				)
			end
			for i, spot in { Vector3.new(-37, 0, 1), Vector3.new(-42.5, 0, 0.4) } do
				local pallet = ground * CFrame.new(spot) * turned(i * 9 - 14)
				place(parent, "Pallet", pallet, TIMBER, WOOD, SOLID)
				place(
					parent,
					"Sacks",
					pallet * CFrame.new(0, 0.6, 0),
					Color3.fromRGB(196, 184, 158),
					Enum.Material.Fabric,
					SOLID
				)
			end
			place(parent, "Barricade", ground * CFrame.new(-31, 0, 14) * turned(90), ORANGE, PAINT, SOLID)
		end,
	},
}

-- Puts building materials on the plot, or clears the ones that are used up.
function DetailBuilder.site(folder: Instance, base: CFrame, owned: Building.Owned)
	for _, group in SITE do
		local needed = true
		for _, id in group.Until do
			if owned[id] == true then
				needed = false
			end
		end
		local old = folder:FindFirstChild(group.Name)
		if old and not needed then
			old:Destroy()
		elseif needed and old == nil then
			local made = Instance.new("Folder")
			made.Name = group.Name
			group.Make(made, base)
			made.Parent = folder
		end
	end
end

-- With warehouse pieces -----------------------------------------------------------------

-- Pipes and power: breaker boxes, sockets and hoses on the columns.
function DetailBuilder.power(parent: Instance, base: CFrame)
	for side, list in { [1] = { -126, -106, -86, -46, -26, 14 }, [-1] = { -126, -106, -86, -66, -46, 14, 34 } } do
		for _, z in list do
			local at = base * CFrame.new(side * 46.9, 0.1, z) * turned(side * 90)
			place(parent, "ColumnKit", at, CABINET, METAL)
		end
	end
	-- Gas bottles in a cage by the left wall.
	local cage = base * CFrame.new(-Layout.Width / 2 - 2.6, 0, -20) * turned(90)
	place(parent, "GasCage", cage, STEEL, METAL, SOLID)
	place(parent, "GasBottles", cage, Color3.fromRGB(58, 108, 150), METAL)
end

-- Walls: fire hoses.
function DetailBuilder.safety(parent: Instance, base: CFrame)
	for _, z in { -56, -98, -138 } do
		local at = base * CFrame.new(48.4, 5.6, z) * turned(90)
		place(parent, "HoseReel", at, RED, METAL)
	end
	place(parent, "HoseReel", base * CFrame.new(-48.4, 5.6, -138) * turned(-90), RED, METAL)
end

-- Fence: a waste skip and spare pallets along the right side.
function DetailBuilder.outside(parent: Instance, base: CFrame)
	local skip = base * CFrame.new(57, 0, -36) * turned(90)
	place(parent, "Dumpster", skip, GREEN:Lerp(DARK, 0.35), METAL, SOLID)
	for i = 0, 6 do
		local at = base * CFrame.new(57, i * 0.6, -27 + (i % 3) * 0.12) * turned((i * 7) % 5 - 2)
		place(parent, "Pallet", at, TIMBER, WOOD, SOLID)
	end
end

-- Loading hall: a machine that wraps pallets in film, and a pallet truck.
function DetailBuilder.packing(parent: Instance, base: CFrame)
	local ground = base * CFrame.new(0, 0.15, 0)
	local wrapper = ground * CFrame.new(26.6, 0, -127) * turned(180)
	place(parent, "WrapMachine", wrapper, YELLOW, METAL, SHADOW)
	add(
		parent,
		"WrapStop",
		Vector3.new(2.6, 9, 2),
		wrapper * CFrame.new(0, 4.5, 4),
		YELLOW,
		METAL,
		{ Solid = true, Transparency = 1, Shadow = false }
	)
	local load = wrapper * CFrame.new(0, 0.42, 0) * turned(12)
	place(parent, "Pallet", load, TIMBER, WOOD, SOLID)
	local cartons = load * CFrame.new(0, 0.6, 0)
	place(parent, "Cartons", cartons, Color3.fromRGB(186, 146, 100), Enum.Material.Cardboard, SOLID)
	-- Film around the lower half of the load.
	add(
		parent,
		"Film",
		Vector3.new(4.1, 2.4, 3.9),
		cartons * CFrame.new(0, 1.2, 0),
		Color3.fromRGB(214, 228, 236),
		Enum.Material.Glass,
		{ Transparency = 0.6 }
	)
	place(parent, "PalletJack", ground * CFrame.new(26, 0, -116.4) * turned(200), RED, METAL, SOLID)
end

return DetailBuilder
