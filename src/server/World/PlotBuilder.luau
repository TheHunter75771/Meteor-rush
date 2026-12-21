--!strict
--[[
	PlotBuilder: one player plot: floor, back gate and name sign.
	RefineryBuilder adds the warehouse and machines, YardBuilder the steel
	yard and fence around it.
	Other services find these parts by name.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Layout = require(ReplicatedStorage.Shared.RefineryLayout)
local PlotSigns = require(script.Parent.PlotSigns)
local PlotSpots = require(ReplicatedStorage.Shared.PlotSpots)
local RefineryBuilder = require(script.Parent.RefineryBuilder)
local WorldParts = require(script.Parent.WorldParts)
local YardBuilder = require(script.Parent.YardBuilder)

local GROUND_TOP = WorldParts.GROUND_TOP
local part = WorldParts.part

local PLATE = Color3.fromRGB(112, 118, 126) -- the steel ground
local STEEL = Color3.fromRGB(58, 62, 68)

local PlotBuilder = {}

function PlotBuilder.build(index: number, plotsFolder: Folder)
	local random = Random.new(index * 101)
	local center = PlotSpots.center(index)
	-- Local -Z faces the hub center (the plot's open front).
	local facing = CFrame.lookAt(center, Vector3.zero)
	local size = Config.Map.PlotSize
	local half = size / 2
	local trimColor = Color3.fromHSV((index - 1) / Config.Map.PlotCount, 0.6, 1)

	local plot = Instance.new("Model")
	plot.Name = "Plot" .. index
	plot:SetAttribute("Index", index)
	plot:SetAttribute("OwnerUserId", 0)
	plot:SetAttribute("TrimColor", trimColor)

	local floor = part({
		Name = "Floor",
		Size = Vector3.new(size, 1, size),
		CFrame = facing * CFrame.new(0, GROUND_TOP + 0.5, 0),
		Color = PLATE,
		Material = Enum.Material.DiamondPlate,
		Parent = plot,
	})
	plot.PrimaryPart = floor

	RefineryBuilder.build(plot, floor, trimColor)

	YardBuilder.build(plot, floor, random)

	local gate = Layout.BackGateWidth
	-- Gate posts, and a ramp so the plot's edge isn't a step.
	for _, side in { -1, 1 } do
		part({
			Name = "GatePost",
			Size = Vector3.new(1.2, 8.6, 1.2),
			CFrame = facing * CFrame.new(side * (gate / 2 + 0.9), GROUND_TOP + 5.3, half - 0.8),
			Color = STEEL,
			Material = Enum.Material.Metal,
			Parent = plot,
		})
	end
	local ramp = Instance.new("WedgePart")
	ramp.Name = "GateRamp"
	ramp.Anchored = true
	ramp.Size = Vector3.new(gate, 1, 5)
	-- A wedge slopes up toward its +Z side, so turn it to climb toward the plot.
	ramp.CFrame = facing * CFrame.new(0, GROUND_TOP + 0.5, half + 2.5) * CFrame.Angles(0, math.pi, 0)
	ramp.Color = PLATE
	ramp.Material = Enum.Material.DiamondPlate
	ramp.Parent = plot

	-- The plot number and owner, on a sign that stands between the two front doors.
	local sign = part({
		Name = "Sign",
		Size = Vector3.new(22, 7, 0.4),
		CFrame = facing * CFrame.new(0, GROUND_TOP + 13.6, Layout.FrontZ - 1.6),
		Color = Color3.fromRGB(38, 40, 44),
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = plot,
	})
	part({
		Name = "SignFrame",
		Size = Vector3.new(22.8, 7.8, 0.3),
		CFrame = sign.CFrame * CFrame.new(0, 0, 0.1),
		Color = trimColor,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = plot,
	})
	for _, side in { -1, 1 } do
		part({
			Name = "SignPost",
			Size = Vector3.new(0.7, 17, 0.4),
			CFrame = facing * CFrame.new(side * 9, GROUND_TOP + 9.5, Layout.FrontZ - 1.15),
			Color = STEEL,
			Material = Enum.Material.Metal,
			Parent = plot,
		})
	end
	PlotSigns.mark(sign, index, Color3.fromRGB(240, 236, 224), Enum.Font.Oswald, 400)

	-- Where the owner spawns (invisible, no collision).
	part({
		Name = "Spawn",
		Size = Vector3.new(4, 1, 4),
		CFrame = facing * CFrame.new(0, GROUND_TOP + 4, -half + 7),
		Color = Color3.new(1, 1, 1),
		Transparency = 1,
		CanCollide = false,
		Parent = plot,
	})

	plot.Parent = plotsFolder
end

return PlotBuilder
