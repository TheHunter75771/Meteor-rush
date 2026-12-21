--!strict
--[[
	PlotBuilder: one player plot with its refinery, ore pad, upgrade terminal,
	props and name sign. Other services find these parts by name.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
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

	-- Faint build grid (10-stud tiles) marking space for future base items.
	for offset = -half + 10, half - 10, 10 do
		for _, alongX in { true, false } do
			part({
				Name = "GridLine",
				Size = if alongX then Vector3.new(size - 2, 0.05, 0.2) else Vector3.new(0.2, 0.05, size - 2),
				CFrame = facing
					* CFrame.new(if alongX then 0 else offset, GROUND_TOP + 1.03, if alongX then offset else 0),
				Color = Color3.fromRGB(95, 100, 118),
				Material = Enum.Material.SmoothPlastic,
				CanCollide = false,
				Parent = plot,
			})
		end
	end

	-- Refinery complex at the back of the plot -------------------------------
	local back = half - 12
	local refinery = part({
		Name = "Refinery",
		Size = Vector3.new(22, 16, 14),
		CFrame = facing * CFrame.new(0, GROUND_TOP + 9, back),
		Color = Color3.fromRGB(230, 120, 40),
		Material = Enum.Material.DiamondPlate,
		Parent = plot,
	})
	part({
		Name = "Roof",
		Size = Vector3.new(24, 1.2, 16),
		CFrame = refinery.CFrame * CFrame.new(0, 8.6, 0),
		Color = Color3.fromRGB(60, 60, 72),
		Material = Enum.Material.Metal,
		Parent = plot,
	})
	for _, side in { -1, 1 } do
		-- Side tanks with glowing bands.
		local tank = part({
			Name = "Tank",
			Size = Vector3.new(12, 6, 6),
			CFrame = refinery.CFrame * CFrame.new(side * 14.5, -2, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(150, 150, 165),
			Material = Enum.Material.Metal,
			Shape = Enum.PartType.Cylinder,
			Parent = plot,
		})
		for _, y in { -3, 3 } do
			part({
				Name = "TankBand",
				Size = Vector3.new(0.6, 6.3, 6.3),
				CFrame = tank.CFrame * CFrame.new(y, 0, 0),
				Color = trimColor,
				Material = Enum.Material.Neon,
				Shape = Enum.PartType.Cylinder,
				CanCollide = false,
				Parent = plot,
			})
		end
		part({
			Name = "Pipe",
			Size = Vector3.new(4, 1.2, 1.2),
			CFrame = refinery.CFrame * CFrame.new(side * 11.5, 4, 0),
			Color = Color3.fromRGB(110, 110, 125),
			Material = Enum.Material.Metal,
			Parent = plot,
		})
	end

	local chimney = part({
		Name = "Chimney",
		Size = Vector3.new(3.5, 12, 3.5),
		CFrame = refinery.CFrame * CFrame.new(6, 14, 2),
		Color = Color3.fromRGB(90, 90, 100),
		Material = Enum.Material.Metal,
		Parent = plot,
	})
	part({
		Name = "ChimneyCap",
		Size = Vector3.new(4.5, 0.8, 4.5),
		CFrame = chimney.CFrame * CFrame.new(0, 6.2, 0),
		Color = trimColor,
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = plot,
	})
	-- Turned on by RefineryService while ore is being refined.
	local smoke = Instance.new("Smoke")
	smoke.Name = "Smoke"
	smoke.Color = Color3.fromRGB(200, 190, 210)
	smoke.Opacity = 0.25
	smoke.RiseVelocity = 7
	smoke.Size = 4
	smoke.Enabled = false
	smoke.Parent = chimney

	-- Glowing window strip that lights up with the smoke.
	part({
		Name = "Window",
		Size = Vector3.new(16, 1.6, 0.2),
		CFrame = refinery.CFrame * CFrame.new(0, 3, -7.05),
		Color = Color3.fromRGB(90, 70, 60),
		Material = Enum.Material.Glass,
		CanCollide = false,
		Parent = plot,
	})
	-- Hopper and conveyor from the deposit pad up into the refinery.
	part({
		Name = "Hopper",
		Size = Vector3.new(8, 4, 4),
		CFrame = refinery.CFrame * CFrame.new(0, -4, -9),
		Color = Color3.fromRGB(70, 70, 82),
		Material = Enum.Material.Metal,
		Parent = plot,
	})
	part({
		Name = "Conveyor",
		Size = Vector3.new(4, 0.6, 10),
		CFrame = facing * CFrame.new(0, GROUND_TOP + 2.5, back - 15) * CFrame.Angles(math.rad(12), 0, 0),
		Color = Color3.fromRGB(40, 40, 48),
		Material = Enum.Material.Rubber,
		Parent = plot,
	})
	-- Status screen on the front of the refinery, above the hopper.
	local screen = part({
		Name = "Screen",
		Size = Vector3.new(14, 5.5, 0.4),
		CFrame = refinery.CFrame * CFrame.new(0, 3.2, -7.2),
		Color = Color3.fromRGB(15, 15, 22),
		Material = Enum.Material.SmoothPlastic,
		Parent = plot,
	})
	part({
		Name = "ScreenFrame",
		Size = Vector3.new(14.8, 6.3, 0.3),
		CFrame = screen.CFrame * CFrame.new(0, 0, 0.2),
		Color = Color3.fromRGB(50, 50, 60),
		Material = Enum.Material.Metal,
		Parent = plot,
	})
	local display = surfaceScreen(screen, "Display", Enum.NormalId.Front)
	screenText(
		display,
		"Title",
		"REFINERY",
		UDim2.fromScale(0.04, 0.04),
		UDim2.fromScale(0.6, 0.26),
		Color3.fromRGB(255, 170, 60),
		Enum.Font.FredokaOne
	).TextXAlignment =
		Enum.TextXAlignment.Left
	screenText(
		display,
		"Owner",
		"Free plot",
		UDim2.fromScale(0.5, 0.06),
		UDim2.fromScale(0.46, 0.2),
		Color3.fromRGB(200, 200, 215),
		Enum.Font.GothamBold
	).TextXAlignment =
		Enum.TextXAlignment.Right
	screenText(
		display,
		"Status",
		"Idle",
		UDim2.fromScale(0.04, 0.34),
		UDim2.fromScale(0.92, 0.26),
		Color3.new(1, 1, 1),
		Enum.Font.GothamBold
	).TextXAlignment =
		Enum.TextXAlignment.Left
	local barBack = Instance.new("Frame")
	barBack.Name = "BarBack"
	barBack.Position = UDim2.fromScale(0.04, 0.68)
	barBack.Size = UDim2.fromScale(0.92, 0.12)
	barBack.BackgroundColor3 = Color3.fromRGB(45, 45, 60)
	barBack.Parent = display
	local barCorner = Instance.new("UICorner")
	barCorner.CornerRadius = UDim.new(0.5, 0)
	barCorner.Parent = barBack
	local barFill = Instance.new("Frame")
	barFill.Name = "Fill"
	barFill.Size = UDim2.fromScale(0, 1)
	barFill.BackgroundColor3 = Color3.fromRGB(190, 120, 255)
	barFill.Parent = barBack
	barCorner:Clone().Parent = barFill
	screenText(
		display,
		"Rate",
		"",
		UDim2.fromScale(0.04, 0.84),
		UDim2.fromScale(0.92, 0.13),
		Color3.fromRGB(150, 220, 150),
		Enum.Font.Gotham
	)

	-- Deposit pad in front of the conveyor. Step on it to unload ore.
	local pad = part({
		Name = "DepositPad",
		Size = Vector3.new(12, 1, 10),
		CFrame = facing * CFrame.new(0, GROUND_TOP + 1.1, back - 24),
		Color = Color3.fromRGB(255, 200, 60),
		Material = Enum.Material.Neon,
		Parent = plot,
	})
	part({
		Name = "PadFrame",
		Size = Vector3.new(13.5, 0.9, 11.5),
		CFrame = pad.CFrame * CFrame.new(0, -0.1, 0),
		Color = Color3.fromRGB(45, 45, 55),
		Material = Enum.Material.Metal,
		Parent = plot,
	})
	-- Painted on the pad itself, readable as you walk up.
	local padText = surfaceScreen(pad, "Paint", Enum.NormalId.Top)
	padText.PixelsPerStud = 30
	screenText(
		padText,
		"Label",
		"DROP ORE",
		UDim2.fromScale(0.1, 0.3),
		UDim2.fromScale(0.8, 0.4),
		Color3.fromRGB(60, 40, 10),
		Enum.Font.FredokaOne
	)
	-- Hazard stripes around the pad.
	for i = -5, 5 do
		part({
			Name = "Stripe",
			Size = Vector3.new(0.8, 0.06, 1.4),
			CFrame = pad.CFrame * CFrame.new(i * 1.2, -0.07, -6.3) * CFrame.Angles(0, math.rad(35), 0),
			Color = if i % 2 == 0 then Color3.fromRGB(255, 200, 40) else Color3.fromRGB(30, 30, 30),
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			Parent = plot,
		})
	end

	-- Props: an ore pile by the hopper, crates, fuel barrels, a roof dish.
	for _ = 1, 9 do
		part({
			Name = "OrePile",
			Size = Vector3.one * random:NextNumber(0.8, 1.6),
			CFrame = refinery.CFrame * CFrame.new(
				random:NextNumber(-5, 5),
				-7.6 + random:NextNumber(0, 0.8),
				-9 + random:NextNumber(-1.5, 1.5)
			),
			Color = Color3.fromRGB(190, 120, 255),
			Material = Enum.Material.Neon,
			Shape = Enum.PartType.Ball,
			CanCollide = false,
			Parent = plot,
		})
	end
	for k, spot in { { -16, 6 }, { -16, 10 }, { -13, 8 } } do
		local crate = part({
			Name = "Crate",
			Size = Vector3.one * 3.5,
			CFrame = facing
				* CFrame.new(spot[1], GROUND_TOP + 1 + 1.75 + (if k == 3 then 3.5 else 0), spot[2] + 12)
				* CFrame.Angles(0, random:NextNumber(-0.3, 0.3), 0),
			Color = Color3.fromRGB(120, 95, 60),
			Material = Enum.Material.WoodPlanks,
			Parent = plot,
		})
		for _, y in { -1.5, 1.5 } do
			part({
				Name = "CrateBand",
				Size = Vector3.new(3.6, 0.3, 3.6),
				CFrame = crate.CFrame * CFrame.new(0, y, 0),
				Color = Color3.fromRGB(60, 60, 70),
				Material = Enum.Material.Metal,
				CanCollide = false,
				Parent = plot,
			})
		end
	end
	for k = 0, 2 do
		local barrel = part({
			Name = "Barrel",
			Size = Vector3.new(3.4, 2.2, 2.2),
			CFrame = facing * CFrame.new(16 - k * 2.6, GROUND_TOP + 2.7, 18) * CFrame.Angles(0, 0, math.rad(90)),
			Color = if k == 1 then Color3.fromRGB(200, 60, 60) else Color3.fromRGB(70, 140, 200),
			Material = Enum.Material.Metal,
			Shape = Enum.PartType.Cylinder,
			Parent = plot,
		})
		part({
			Name = "BarrelBand",
			Size = Vector3.new(0.3, 2.3, 2.3),
			CFrame = barrel.CFrame,
			Color = Color3.fromRGB(255, 200, 40),
			Material = Enum.Material.Neon,
			Shape = Enum.PartType.Cylinder,
			CanCollide = false,
			Parent = plot,
		})
	end
	local mast = part({
		Name = "DishMast",
		Size = Vector3.new(0.6, 5, 0.6),
		CFrame = refinery.CFrame * CFrame.new(-7, 11.5, 3),
		Color = Color3.fromRGB(60, 60, 70),
		Material = Enum.Material.Metal,
		Parent = plot,
	})
	local dish = part({
		Name = "Dish",
		Size = Vector3.new(0.5, 5, 5),
		CFrame = mast.CFrame * CFrame.new(0, 2.8, 0) * CFrame.Angles(0, math.rad(-90), math.rad(-60)),
		Color = Color3.fromRGB(210, 210, 220),
		Material = Enum.Material.SmoothPlastic,
		Shape = Enum.PartType.Cylinder,
		Parent = plot,
	})
	local dishTip = part({
		Name = "DishTip",
		Size = Vector3.one * 0.6,
		CFrame = dish.CFrame * CFrame.new(-1.6, 0, 0),
		Color = Color3.fromRGB(255, 60, 60),
		Material = Enum.Material.Neon,
		Shape = Enum.PartType.Ball,
		CanCollide = false,
		Parent = plot,
	})
	light(dishTip, Color3.fromRGB(255, 60, 60), 8, 1)

	-- Upgrade terminal: walk up and press E (or tap) to open the Upgrades panel.
	local terminal = part({
		Name = "UpgradeTerminal",
		Size = Vector3.new(5, 6, 2.5),
		CFrame = facing * CFrame.new(-14, GROUND_TOP + 4, -8) * CFrame.Angles(0, math.rad(30), 0),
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

	-- Low border on three sides, trimmed in the plot's color.
	for _, edge in { { 0, half }, { half, 0 }, { -half, 0 } } do
		local x, z = edge[1], edge[2]
		local alongX = z ~= 0
		part({
			Name = "Border",
			Size = if alongX then Vector3.new(size, 1.6, 1.2) else Vector3.new(1.2, 1.6, size),
			CFrame = facing * CFrame.new(x, GROUND_TOP + 1.8, z),
			Color = Color3.fromRGB(55, 58, 70),
			Material = Enum.Material.Concrete,
			Parent = plot,
		})
		part({
			Name = "Trim",
			Size = if alongX then Vector3.new(size, 0.25, 1.25) else Vector3.new(1.25, 0.25, size),
			CFrame = facing * CFrame.new(x, GROUND_TOP + 2.7, z),
			Color = trimColor,
			Material = Enum.Material.Neon,
			CanCollide = false,
			Parent = plot,
		})
	end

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
