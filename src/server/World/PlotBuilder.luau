--!strict
--[[
	PlotBuilder: one player plot: floor, back gate, upgrade terminal and name
	sign. RefineryBuilder adds the refinery in the middle and YardBuilder the
	grounds around it.
	Other services find these parts by name.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Layout = require(ReplicatedStorage.Shared.RefineryLayout)
local RefineryBuilder = require(script.Parent.RefineryBuilder)
local WorldParts = require(script.Parent.WorldParts)
local YardBuilder = require(script.Parent.YardBuilder)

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

	YardBuilder.build(plot, floor, trimColor, random)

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

	local gate = Layout.BackGateWidth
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

	-- Name sign under the entrance arch's beam (the arch is in YardBuilder).
	local sign = part({
		Name = "Sign",
		Size = Vector3.new(18.6, 3, 1.2),
		CFrame = facing * CFrame.new(0, GROUND_TOP + 17.9, -half + 1.2),
		Color = Color3.fromRGB(40, 40, 50),
		Material = Enum.Material.Metal,
		Parent = plot,
	})
	part({
		Name = "SignTrim",
		Size = Vector3.new(18.6, 0.3, 1.3),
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
