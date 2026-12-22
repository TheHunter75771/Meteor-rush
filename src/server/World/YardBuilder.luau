--!strict
--[[
	YardBuilder: the plain steel yard around each warehouse.
	Plate seams, drains, stains, tire marks and a chain-link fence
	with a sliding gate at the back. No decorations.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Layout = require(ReplicatedStorage.Shared.RefineryLayout)
local MeshKit = require(script.Parent.MeshKit)
local WorldParts = require(script.Parent.WorldParts)

local YardBuilder = {}

local add = WorldParts.detail
local place = MeshKit.place

local METAL = Enum.Material.Metal
local PAINT = Enum.Material.SmoothPlastic
local GALVANIZED = Color3.fromRGB(150, 155, 160)
local DARK = Color3.fromRGB(58, 58, 58)
local CURB = Color3.fromRGB(84, 90, 98)

local HALF = Config.Map.PlotSize / 2
local EDGE = HALF - 0.8 -- the fence line at the sides
local FRONT, BACK = Layout.YardFrontZ + 0.8, Layout.YardBackZ - 0.8 -- and at the ends
local GATE = Layout.BackGateWidth / 2

function YardBuilder.fence(parent: Instance, base: CFrame)
	-- `at` is the middle of a run and the fence follows its X axis.
	local function run(at: CFrame, length: number)
		local panels = math.max(1, math.round(length / 10))
		for i = 1, panels do
			local x = (i - 0.5) * length / panels - length / 2
			place(
				parent,
				"FencePanel",
				at * CFrame.new(x, 0.4, 0),
				GALVANIZED,
				METAL,
				{ Scale = Vector3.new(length / panels / 10, 1, 1) }
			)
		end
		add(parent, "Curb", Vector3.new(length, 0.5, 0.9), at * CFrame.new(0, 0.25, 0), CURB, METAL, { Solid = true })
		-- Stops players without hiding the view through the wire.
		add(
			parent,
			"FenceStop",
			Vector3.new(length, 7.2, 0.3),
			at * CFrame.new(0, 4, 0),
			GALVANIZED,
			PAINT,
			{ Solid = true, Transparency = 1, Shadow = false }
		)
	end
	for _, side in { -1, 1 } do
		run(base * CFrame.new(side * EDGE, 0, Layout.CenterZ) * CFrame.Angles(0, math.rad(90), 0), BACK - FRONT)
		local back = EDGE - GATE - 1.8
		run(base * CFrame.new(side * (EDGE - back / 2), 0, BACK), back)
		run(base * CFrame.new(side * (EDGE - 9), 0, FRONT), 18)
		-- The gate, slid open behind the fence.
		place(parent, "GateLeaf", base * CFrame.new(side * (GATE + 9.4), 0.05, BACK - 0.9), GALVANIZED, METAL)
	end
	for _, side in { -1, 1 } do
		add(
			parent,
			"GatePost",
			Vector3.new(1.2, 8.6, 1.2),
			base * CFrame.new(side * (GATE + 0.9), 4.3, BACK),
			Color3.fromRGB(58, 62, 68),
			METAL,
			{ Solid = true }
		)
	end
	add(parent, "GateTrack", Vector3.new(GATE * 2 + 34, 0.06, 0.3), base * CFrame.new(0, 0.03, BACK - 0.9), DARK, METAL)
end

local function buildGround(parent: Instance, base: CFrame, random: Random)
	for i = -3, 3 do
		add(
			parent,
			"SlabJoint",
			Vector3.new(0.14, 0.04, Config.Map.PlotLength),
			base * CFrame.new(i * 15, 0.01, Layout.CenterZ),
			DARK,
			PAINT
		)
	end
	for z = Layout.YardFrontZ + 15, Layout.YardBackZ - 15, 15 do
		add(parent, "SlabJoint", Vector3.new(HALF * 2, 0.04, 0.14), base * CFrame.new(0, 0.01, z), DARK, PAINT)
	end
	for _, z in { Layout.FrontZ - 3.5, Layout.BackZ + 1.6 } do
		for i = -4, 4 do
			if z < 0 or math.abs(i) > 1 then
				place(parent, "DrainGrate", base * CFrame.new(i * 10, 0.02, z), DARK, METAL)
			end
		end
	end
	-- Wear only goes where it can be seen: in front of and beside the hall.
	for i = 1, 14 do
		local front = i <= 8
		local x = if front
			then random:NextNumber(-50, 50)
			else (if i % 2 == 0 then -1 else 1) * random:NextNumber(53, 56)
		local z = if front then Layout.FrontZ - random:NextNumber(5, 10) else random:NextNumber(Layout.FrontZ + 6, 45)
		local at = base * CFrame.new(x, 0.02 + i * 0.002, z) * CFrame.Angles(0, random:NextNumber(0, 6), 0)
		local size = random:NextNumber(0.35, 0.75)
		-- Oil, with a patch of rust here and there.
		local rust = i % 3 == 0
		place(
			parent,
			"Stain",
			at,
			if rust then Color3.fromRGB(116, 78, 56) else Color3.fromRGB(44, 42, 40),
			if rust then Enum.Material.CorrodedMetal else PAINT,
			{ Scale = Vector3.new(size, 1, size), Transparency = if rust then 0.35 else 0.6 }
		)
	end
	for _, x in { -Layout.FrontDoorX, Layout.FrontDoorX } do
		place(
			parent,
			"TireMarks",
			base * CFrame.new(x, 0.03, Layout.FrontZ - 7),
			Color3.fromRGB(50, 49, 48),
			PAINT,
			{ Transparency = 0.55, Scale = Vector3.new(1, 1, 0.75) }
		)
	end
end

function YardBuilder.build(plot: Model, floor: BasePart, random: Random)
	local base = Layout.base(floor)
	-- The fence is bought later; see RefineryBuilder.
	local yard = Instance.new("Folder")
	yard.Name = "Yard"
	buildGround(yard, base, random)
	yard.Parent = plot
end

return YardBuilder
