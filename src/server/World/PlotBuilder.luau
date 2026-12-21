--!strict
--[[
	PlotBuilder: one player plot: floor, border, back gate, yard props, upgrade
	terminal and name sign. RefineryBuilder adds the refinery in the middle.
	Other services find these parts by name.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Layout = require(ReplicatedStorage.Shared.RefineryLayout)
local RefineryBuilder = require(script.Parent.RefineryBuilder)
local WorldParts = require(script.Parent.WorldParts)

local GROUND_TOP = WorldParts.GROUND_TOP
local light = WorldParts.light
local part = WorldParts.part
local polar = WorldParts.polar
local screenText = WorldParts.screenText
local surfaceScreen = WorldParts.surfaceScreen

local PlotBuilder = {}

function PlotBuilder.build(index: number, plotsFolder: Folder)
	local random = Random.new(index * 101)
	local angle = (index - 1) / Config.Map.PlotCount * math.pi * 2
	local center = polar(angle, Config.Map.PlotRingRadius)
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
		Color = Color3.fromRGB(70, 75, 90),
		Material = Enum.Material.Concrete,
		Parent = plot,
	})
	plot.PrimaryPart = floor

	RefineryBuilder.build(plot, floor, trimColor)

	-- Path from the entrance arch to the refinery.
	part({
		Name = "FrontPath",
		Size = Vector3.new(16, 0.2, 27),
		CFrame = facing * CFrame.new(0, GROUND_TOP + 1.05, -half + 14.5),
		Color = Color3.fromRGB(120, 115, 135),
		Material = Enum.Material.Pavement,
		Parent = plot,
	})

	-- Loading yard: crates on one side of the refinery, fuel barrels on the other.
	for k, spot in { { -40, -14 }, { -40, -9.5 }, { -40, -11.7 }, { -44.5, -12 } } do
		local crate = part({
			Name = "Crate",
			Size = Vector3.one * 4,
			CFrame = facing
				* CFrame.new(spot[1], GROUND_TOP + 3 + (if k == 3 then 4 else 0), spot[2])
				* CFrame.Angles(0, random:NextNumber(-0.08, 0.08), 0),
			Color = Color3.fromRGB(120, 95, 60),
			Material = Enum.Material.WoodPlanks,
			Parent = plot,
		})
		for _, y in { -1.6, 1.6 } do
			part({
				Name = "CrateBand",
				Size = Vector3.new(4.1, 0.35, 4.1),
				CFrame = crate.CFrame * CFrame.new(0, y, 0),
				Color = Color3.fromRGB(60, 60, 70),
				Material = Enum.Material.Metal,
				CanCollide = false,
				Parent = plot,
			})
		end
	end
	for k = 0, 4 do
		local barrel = part({
			Name = "Barrel",
			Size = Vector3.new(3.6, 2.6, 2.6),
			CFrame = facing
				* CFrame.new(38 + (k % 3) * 2.9, GROUND_TOP + 2.8, -14 + math.floor(k / 3) * 3)
				* CFrame.Angles(0, 0, math.rad(90)),
			Color = if k % 2 == 1 then Color3.fromRGB(200, 60, 60) else Color3.fromRGB(70, 140, 200),
			Material = Enum.Material.Metal,
			Shape = Enum.PartType.Cylinder,
			Parent = plot,
		})
		part({
			Name = "BarrelBand",
			Size = Vector3.new(0.3, 2.7, 2.7),
			CFrame = barrel.CFrame,
			Color = Color3.fromRGB(255, 200, 40),
			Material = Enum.Material.Neon,
			Shape = Enum.PartType.Cylinder,
			CanCollide = false,
			Parent = plot,
		})
	end

	-- Upgrade terminal: walk up and press E (or tap) to open the Upgrades panel.
	local terminal = part({
		Name = "UpgradeTerminal",
		Size = Vector3.new(5, 6, 2.5),
		CFrame = facing * CFrame.new(-20, GROUND_TOP + 4, -42) * CFrame.Angles(0, math.rad(30), 0),
		Color = Color3.fromRGB(55, 58, 75),
		Material = Enum.Material.Metal,
		Parent = plot,
	})
	local terminalScreen = part({
		Name = "TerminalScreen",
		Size = Vector3.new(4.2, 3.2, 0.2),
		CFrame = terminal.CFrame * CFrame.new(0, 0.9, -1.3) * CFrame.Angles(math.rad(-15), 0, 0),
		Color = Color3.fromRGB(15, 15, 22),
		Material = Enum.Material.SmoothPlastic,
		Parent = plot,
	})
	local terminalGui = surfaceScreen(terminalScreen, "Display", Enum.NormalId.Front)
	terminalGui.PixelsPerStud = 50
	screenText(
		terminalGui,
		"Title",
		"UPGRADES",
		UDim2.fromScale(0.05, 0.12),
		UDim2.fromScale(0.9, 0.4),
		Color3.fromRGB(120, 255, 170),
		Enum.Font.FredokaOne
	)
	screenText(
		terminalGui,
		"Hint",
		"Backpack - Refinery",
		UDim2.fromScale(0.05, 0.6),
		UDim2.fromScale(0.9, 0.25),
		Color3.fromRGB(200, 200, 215),
		Enum.Font.GothamBold
	)
	part({
		Name = "TerminalBase",
		Size = Vector3.new(6, 0.6, 3.5),
		CFrame = terminal.CFrame * CFrame.new(0, -2.9, 0),
		Color = Color3.fromRGB(120, 255, 170),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = plot,
	})
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "UpgradePrompt"
	prompt.ActionText = "Upgrades"
	prompt.ObjectText = "Terminal"
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = terminal

	-- Low border on three sides, trimmed in the plot's color. The back has a
	-- gap for the gate, so you can walk straight in from the wilds.
	local gate = Layout.BackGateWidth
	local backLength = (size - gate) / 2
	for _, edge in
		{
			{ X = half, Z = 0, Size = Vector3.new(1.2, 1.6, size) },
			{ X = -half, Z = 0, Size = Vector3.new(1.2, 1.6, size) },
			{ X = (gate + backLength) / 2, Z = half, Size = Vector3.new(backLength, 1.6, 1.2) },
			{ X = -(gate + backLength) / 2, Z = half, Size = Vector3.new(backLength, 1.6, 1.2) },
		}
	do
		part({
			Name = "Border",
			Size = edge.Size,
			CFrame = facing * CFrame.new(edge.X, GROUND_TOP + 1.8, edge.Z),
			Color = Color3.fromRGB(55, 58, 70),
			Material = Enum.Material.Concrete,
			Parent = plot,
		})
		part({
			Name = "Trim",
			Size = Vector3.new(edge.Size.X + 0.05, 0.25, edge.Size.Z + 0.05),
			CFrame = facing * CFrame.new(edge.X, GROUND_TOP + 2.7, edge.Z),
			Color = trimColor,
			Material = Enum.Material.Neon,
			CanCollide = false,
			Parent = plot,
		})
	end
	-- Gate posts, and a ramp so the plot's edge isn't a step.
	for _, side in { -1, 1 } do
		local post = part({
			Name = "GatePost",
			Size = Vector3.new(2, 8, 2),
			CFrame = facing * CFrame.new(side * (gate / 2 + 1), GROUND_TOP + 5, half),
			Color = Color3.fromRGB(60, 62, 75),
			Material = Enum.Material.Concrete,
			Parent = plot,
		})
		local lamp = part({
			Name = "GateLamp",
			Size = Vector3.new(2.2, 0.8, 2.2),
			CFrame = post.CFrame * CFrame.new(0, 4.4, 0),
			Color = trimColor,
			Material = Enum.Material.Neon,
			CanCollide = false,
			Parent = plot,
		})
		light(lamp, trimColor, 18, 1)
	end
	local ramp = Instance.new("WedgePart")
	ramp.Name = "GateRamp"
	ramp.Anchored = true
	ramp.Size = Vector3.new(gate, 1, 5)
	-- A wedge slopes up toward its +Z side, so turn it to climb toward the plot.
	ramp.CFrame = facing * CFrame.new(0, GROUND_TOP + 0.5, half + 2.5) * CFrame.Angles(0, math.pi, 0)
	ramp.Color = Color3.fromRGB(70, 75, 90)
	ramp.Material = Enum.Material.Concrete
	ramp.Parent = plot

	-- Lamp posts in the four corners.
	for _, corner in { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } } do
		local post = part({
			Name = "LampPost",
			Size = Vector3.new(0.8, 12, 0.8),
			CFrame = facing * CFrame.new(corner[1] * (half - 2), GROUND_TOP + 7, corner[2] * (half - 2)),
			Color = Color3.fromRGB(50, 50, 60),
			Material = Enum.Material.Metal,
			Parent = plot,
		})
		local bulb = part({
			Name = "Lamp",
			Size = Vector3.one * 1.8,
			CFrame = post.CFrame * CFrame.new(0, 6.6, 0),
			Color = trimColor,
			Material = Enum.Material.Neon,
			Shape = Enum.PartType.Ball,
			CanCollide = false,
			Parent = plot,
		})
		light(bulb, trimColor, 24, 1.3)
	end

	-- Entrance arch at the front with the owner's name.
	for _, side in { -1, 1 } do
		part({
			Name = "ArchPillar",
			Size = Vector3.new(2, 14, 2),
			CFrame = facing * CFrame.new(side * 9, GROUND_TOP + 8, -half + 1),
			Color = Color3.fromRGB(60, 62, 75),
			Material = Enum.Material.Concrete,
			Parent = plot,
		})
	end
	local sign = part({
		Name = "Sign",
		Size = Vector3.new(20, 3, 1.2),
		CFrame = facing * CFrame.new(0, GROUND_TOP + 15.5, -half + 1),
		Color = Color3.fromRGB(40, 40, 50),
		Material = Enum.Material.Metal,
		Parent = plot,
	})
	part({
		Name = "SignTrim",
		Size = Vector3.new(20.4, 0.3, 1.3),
		CFrame = sign.CFrame * CFrame.new(0, -1.6, 0),
		Color = trimColor,
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = plot,
	})
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = surfaceScreen(sign, if face == Enum.NormalId.Front then "Owner" else "OwnerBack", face)
		gui.PixelsPerStud = 30
		screenText(
			gui,
			"Label",
			"Free plot",
			UDim2.fromScale(0.04, 0.1),
			UDim2.fromScale(0.92, 0.8),
			trimColor,
			Enum.Font.FredokaOne
		)
	end

	-- Where the owner spawns (invisible, no collision).
	part({
		Name = "Spawn",
		Size = Vector3.new(4, 1, 4),
		CFrame = facing * CFrame.new(0, GROUND_TOP + 4, -half + 10),
		Color = Color3.new(1, 1, 1),
		Transparency = 1,
		CanCollide = false,
		Parent = plot,
	})

	plot.Parent = plotsFolder
end

return PlotBuilder
