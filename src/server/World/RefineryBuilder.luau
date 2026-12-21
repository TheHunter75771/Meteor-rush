--!strict
--[[
	RefineryBuilder: the walk-in refinery on each plot.

	WarehouseBuilder makes the building. Players come in from the wilds at the
	back, drop ore on the pad, follow it along the belt past each machine, and
	leave at the front. Positions come from Shared.RefineryLayout, which
	the client also uses to move ore along the belt.

	Names other code looks for (children of the plot model):
	  DepositPad   RefineryService checks who is standing on it
	  CoinVault    EffectsController shows "+Coins" above it
	  Factory      everything else, with one Console per side of each machine
	  Machines     parts that change with upgrade levels, rebuilt on purchase

	Moving parts carry the "RefinerySpin" tag. The client turns them, so they
	cost the server nothing.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Layout = require(ReplicatedStorage.Shared.RefineryLayout)
local Upgrades = require(ReplicatedStorage.Shared.Upgrades)
local MachineBuilder = require(script.Parent.MachineBuilder)
local MeshKit = require(script.Parent.MeshKit)
local WarehouseBuilder = require(script.Parent.WarehouseBuilder)
local WorldParts = require(script.Parent.WorldParts)

local RefineryBuilder = {}

local STEEL = Color3.fromRGB(74, 78, 94)
local DARK = Color3.fromRGB(38, 40, 50)
local PALE = Color3.fromRGB(158, 162, 178)
local ORANGE = Color3.fromRGB(230, 120, 40)
local YELLOW = Color3.fromRGB(255, 200, 60)
local ORE = Color3.fromRGB(190, 120, 255)
local BELT_PAINT = Color3.fromRGB(58, 84, 104)

type Options = WorldParts.DetailOptions
local add = WorldParts.detail
local place = MeshKit.place

local SOLID: Options = { Solid = true }

-- Ore drop ----------------------------------------------------------------------

local function buildDropPad(plot: Model, parent: Instance, base: CFrame)
	local padCFrame = base * CFrame.new(0, 0.1, Layout.PadZ)
	add(
		parent,
		"PadFrame",
		Vector3.new(18, 0.9, 11),
		padCFrame * CFrame.new(0, -0.1, 0),
		DARK,
		Enum.Material.Metal,
		SOLID
	)
	local pad = add(plot, "DepositPad", Vector3.new(16, 1, 9), padCFrame, YELLOW, Enum.Material.Neon, SOLID)
	local paint = WorldParts.surfaceScreen(pad, "Paint", Enum.NormalId.Top)
	paint.PixelsPerStud = 30
	local label = WorldParts.screenText(
		paint,
		"Label",
		"DROP ORE",
		UDim2.fromScale(0.1, 0.25),
		UDim2.fromScale(0.8, 0.5),
		Color3.fromRGB(60, 40, 10),
		Enum.Font.FredokaOne
	)
	-- Reads the right way up when you walk in from the wilds.
	label.Rotation = 180

	for i = -7, 7 do
		add(
			parent,
			"Stripe",
			Vector3.new(0.8, 0.06, 1.6),
			base * CFrame.new(i * 1.2, 0.18, Layout.PadZ + 6.6) * CFrame.Angles(0, math.rad(35), 0),
			if i % 2 == 0 then YELLOW else Color3.fromRGB(30, 30, 30),
			Enum.Material.SmoothPlastic
		)
	end
	for _, x in { -10.4, 10.4 } do
		for _, z in { -5, 5 } do
			place(
				parent,
				"Bollard",
				padCFrame * CFrame.new(x, 0, z),
				YELLOW,
				Enum.Material.Metal,
				{ Solid = true, Shadow = true }
			)
		end
	end
end

-- Belt ----------------------------------------------------------------------------

local function buildBelt(parent: Instance, base: CFrame)
	local length = Layout.BeltStartZ - Layout.BeltEndZ
	local middle = (Layout.BeltStartZ + Layout.BeltEndZ) / 2
	local belt = add(
		parent,
		"Belt",
		Vector3.new(Layout.BeltWidth, 0.4, length),
		base * CFrame.new(0, Layout.BeltTop - 0.2, middle),
		Color3.fromRGB(32, 32, 34),
		Enum.Material.Rubber,
		SOLID
	)
	belt.CanTouch = true
	-- The belt coming back underneath.
	add(
		parent,
		"BeltReturn",
		Vector3.new(Layout.BeltWidth - 0.2, 0.15, length),
		base * CFrame.new(0, 1.45, middle),
		Color3.fromRGB(26, 26, 28),
		Enum.Material.Rubber
	)
	for _, side in { -1, 1 } do
		-- Keeps players from walking through the frame.
		add(
			parent,
			"BeltStop",
			Vector3.new(0.5, 3.5, length),
			base * CFrame.new(side * 3.45, 1.75, middle),
			STEEL,
			Enum.Material.Metal,
			{ Solid = true, Transparency = 1, Shadow = false }
		)
	end
	local stretches = math.round(length / 11)
	for i = 1, stretches do
		local at = base * CFrame.new(0, 0.12, Layout.BeltEndZ + (i - 0.5) * length / stretches)
		local stretch: MeshKit.Options = { Scale = Vector3.new(1, 1, length / stretches / 11) }
		place(parent, "BeltFrame", at, BELT_PAINT, Enum.Material.Metal, stretch)
		place(parent, "BeltRollers", at, PALE, Enum.Material.Metal, stretch)
	end
	local drum = Layout.BeltTop - 0.75
	place(parent, "BeltDrive", base * CFrame.new(0, drum, Layout.BeltEndZ), STEEL, Enum.Material.Metal)
	place(
		parent,
		"BeltDrive",
		base * CFrame.new(0, drum, Layout.BeltStartZ) * CFrame.Angles(0, math.pi, 0),
		STEEL,
		Enum.Material.Metal
	)
end

-- Machines --------------------------------------------------------------------------

-- Buy consoles for an upgrade, one on each side of the belt.
local function buildConsoles(parent: Instance, base: CFrame, z: number, upgradeId: string)
	local upgrade = Upgrades.get(upgradeId)
	assert(upgrade, `Unknown upgrade {upgradeId}`)
	for _, side in { -1, 1 } do
		-- Faces away from the belt, toward whoever is on the walkway.
		local at = base * CFrame.new(side * Layout.ConsoleX, 0.1, z) * CFrame.Angles(0, math.rad(side * -90), 0)
		place(parent, "Console", at, Color3.fromRGB(88, 94, 102), Enum.Material.Metal, { Shadow = true })
		-- The solid core. Players buy from this part, so it keeps the upgrade id.
		local console = add(
			parent,
			"Console",
			Vector3.new(4.6, 2.6, 1.3),
			at * CFrame.new(0, 1.7, 0.35),
			DARK,
			Enum.Material.Metal,
			SOLID
		)
		console:SetAttribute("UpgradeId", upgradeId)
		add(
			parent,
			"ConsoleTrim",
			Vector3.new(5.3, 0.16, 0.1),
			at * CFrame.new(0, 7.55, -0.03),
			upgrade.Color,
			Enum.Material.Neon
		)
		-- Painted box on the floor that shows where to stand.
		for _, edge in
			{
				{ Vector3.new(5.4, 0.05, 0.3), Vector3.new(0, 0.09, -4.6) },
				{ Vector3.new(0.3, 0.05, 3), Vector3.new(-2.55, 0.09, -3.2) },
				{ Vector3.new(0.3, 0.05, 3), Vector3.new(2.55, 0.09, -3.2) },
			}
		do
			add(parent, "ConsoleMat", edge[1], at * CFrame.new(edge[2]), upgrade.Color, Enum.Material.SmoothPlastic)
		end
		local screen = add(
			parent,
			"ConsoleScreen",
			Vector3.new(4.4, 3.1, 0.14),
			at * CFrame.new(0, 5.5, 0.62) * CFrame.Angles(math.rad(-3.7), 0, 0),
			Color3.fromRGB(12, 14, 18),
			Enum.Material.SmoothPlastic
		)
		screen:SetAttribute("UpgradeId", upgradeId)
		local gui = WorldParts.surfaceScreen(screen, "Display", Enum.NormalId.Front)
		gui.PixelsPerStud = 60
		gui.MaxDistance = 60
		WorldParts.screenText(
			gui,
			"Title",
			upgrade.DisplayName,
			UDim2.fromScale(0.05, 0.04),
			UDim2.fromScale(0.9, 0.25),
			upgrade.Color,
			Enum.Font.FredokaOne
		)
		WorldParts.screenText(
			gui,
			"Level",
			"",
			UDim2.fromScale(0.05, 0.3),
			UDim2.fromScale(0.9, 0.15),
			Color3.fromRGB(200, 200, 215),
			Enum.Font.GothamBold
		)
		WorldParts.screenText(
			gui,
			"Change",
			"",
			UDim2.fromScale(0.05, 0.47),
			UDim2.fromScale(0.9, 0.2),
			Color3.new(1, 1, 1),
			Enum.Font.GothamBold
		)
		WorldParts.screenText(
			gui,
			"Price",
			"",
			UDim2.fromScale(0.05, 0.71),
			UDim2.fromScale(0.9, 0.24),
			YELLOW,
			Enum.Font.FredokaOne
		)
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "MachinePrompt"
		prompt.ObjectText = upgrade.DisplayName
		prompt.ActionText = "Upgrade"
		prompt.KeyboardKeyCode = Enum.KeyCode.F
		prompt.MaxActivationDistance = 9
		prompt.RequiresLineOfSight = false
		prompt:SetAttribute("UpgradeId", upgradeId)
		prompt.Parent = console
		-- Clients switch these on for the owner only.
		CollectionService:AddTag(prompt, "MachinePrompt")
	end
end

local function buildScreen(parent: Instance, base: CFrame)
	local screen = add(
		parent,
		"Screen",
		Vector3.new(18, 6.5, 0.6),
		base * CFrame.new(0, 17, Layout.VaultZ),
		Color3.fromRGB(15, 15, 22),
		Enum.Material.SmoothPlastic
	)
	add(parent, "ScreenFrame", Vector3.new(19, 7.5, 0.4), screen.CFrame, ORANGE, Enum.Material.Metal)
	for _, x in { -7, 7 } do
		add(
			parent,
			"ScreenHanger",
			Vector3.new(0.2, 18, 0.2),
			screen.CFrame * CFrame.new(x, 12.4, 0),
			STEEL,
			Enum.Material.Metal
		)
	end
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local display = WorldParts.surfaceScreen(screen, "Display" .. face.Name, face)
		local title = WorldParts.screenText(
			display,
			"Title",
			"REFINERY",
			UDim2.fromScale(0.04, 0.04),
			UDim2.fromScale(0.5, 0.26),
			Color3.fromRGB(255, 170, 60),
			Enum.Font.FredokaOne
		)
		title.TextXAlignment = Enum.TextXAlignment.Left
		local owner = WorldParts.screenText(
			display,
			"Owner",
			"Free plot",
			UDim2.fromScale(0.56, 0.07),
			UDim2.fromScale(0.4, 0.18),
			Color3.fromRGB(200, 200, 215),
			Enum.Font.GothamBold
		)
		owner.TextXAlignment = Enum.TextXAlignment.Right
		local status = WorldParts.screenText(
			display,
			"Status",
			"Idle",
			UDim2.fromScale(0.04, 0.34),
			UDim2.fromScale(0.92, 0.26),
			Color3.new(1, 1, 1),
			Enum.Font.GothamBold
		)
		status.TextXAlignment = Enum.TextXAlignment.Left
		local barBack = Instance.new("Frame")
		barBack.Name = "BarBack"
		barBack.Position = UDim2.fromScale(0.04, 0.67)
		barBack.Size = UDim2.fromScale(0.92, 0.12)
		barBack.BackgroundColor3 = Color3.fromRGB(45, 45, 60)
		barBack.Parent = display
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = barBack
		local fill = Instance.new("Frame")
		fill.Name = "Fill"
		fill.Size = UDim2.fromScale(0, 1)
		fill.BackgroundColor3 = ORE
		fill.Parent = barBack
		corner:Clone().Parent = fill
		WorldParts.screenText(
			display,
			"Rate",
			"",
			UDim2.fromScale(0.04, 0.83),
			UDim2.fromScale(0.92, 0.13),
			Color3.fromRGB(150, 220, 150),
			Enum.Font.Gotham
		)
	end
end

-- Extras ------------------------------------------------------------------------------

-- A raised walkway along the right wall with a ladder, for a view of the belt.
local function buildCatwalk(parent: Instance, base: CFrame)
	local x = 44
	local y = 14
	local from, to = -38, 32
	local middle = (from + to) / 2
	add(
		parent,
		"Catwalk",
		Vector3.new(5.6, 0.5, to - from),
		base * CFrame.new(x, y, middle),
		STEEL,
		Enum.Material.DiamondPlate,
		SOLID
	)
	for _, height in { 1.6, 3.2 } do
		add(
			parent,
			"CatwalkRail",
			Vector3.new(0.3, 0.3, to - from),
			base * CFrame.new(x - 2.7, y + height, middle),
			YELLOW,
			Enum.Material.Metal,
			SOLID
		)
	end
	for z = from, to, 10 do
		add(
			parent,
			"CatwalkPost",
			Vector3.new(0.35, 3.2, 0.35),
			base * CFrame.new(x - 2.7, y + 1.7, z),
			YELLOW,
			Enum.Material.Metal
		)
		add(
			parent,
			"CatwalkBracket",
			Vector3.new(0.5, 5, 0.5),
			base * CFrame.new(x + 1, y - 2, z) * CFrame.Angles(0, 0, math.rad(48)),
			STEEL,
			Enum.Material.Metal
		)
	end
	local ladder = Instance.new("TrussPart")
	ladder.Name = "Ladder"
	ladder.Anchored = true
	ladder.Size = Vector3.new(2, 16, 2)
	ladder.CFrame = base * CFrame.new(x, 8, to + 1.2)
	ladder.Color = YELLOW
	ladder.Material = Enum.Material.Metal
	ladder.Parent = parent
end

-- A desk with monitors in the front left corner.
local function buildControlDesk(parent: Instance, base: CFrame, trim: Color3)
	local at = base * CFrame.new(-44, 0, -30) * CFrame.Angles(0, math.rad(-90), 0)
	add(parent, "Desk", Vector3.new(12, 3, 2.6), at * CFrame.new(0, 1.6, 0), STEEL, Enum.Material.Metal, SOLID)
	add(parent, "DeskTop", Vector3.new(12.6, 0.4, 3.4), at * CFrame.new(0, 3.2, -0.3), DARK, Enum.Material.Metal, SOLID)
	for i = -1, 1 do
		local monitor = add(
			parent,
			"Monitor",
			Vector3.new(3.4, 2.2, 0.25),
			at * CFrame.new(i * 3.8, 5, 0.6),
			Color3.fromRGB(14, 18, 26),
			Enum.Material.SmoothPlastic
		)
		add(
			parent,
			"MonitorStand",
			Vector3.new(0.4, 1.2, 0.4),
			at * CFrame.new(i * 3.8, 3.7, 0.8),
			DARK,
			Enum.Material.Metal
		)
		-- A little bar graph on each monitor.
		for k = 0, 4 do
			local height = 0.4 + ((k * 7 + i * 3) % 5) * 0.28
			add(
				parent,
				"MonitorBar",
				Vector3.new(0.38, height, 0.05),
				monitor.CFrame * CFrame.new(-1.2 + k * 0.6, -0.9 + height / 2, -0.15),
				if k % 2 == 0 then trim else Color3.fromRGB(120, 255, 170),
				Enum.Material.Neon
			)
		end
	end
	for k = 0, 5 do
		add(
			parent,
			"DeskButton",
			Vector3.new(0.6, 0.25, 0.6),
			at * CFrame.new(-4.5 + k * 1.8, 3.5, -1.3),
			({ Color3.fromRGB(255, 80, 80), YELLOW, Color3.fromRGB(120, 255, 170) })[k % 3 + 1],
			Enum.Material.Neon
		)
	end
end

-- Switches smoke, sparks, lights and work-lamp colors in a folder on or off.
local function applyWorking(container: Instance, working: boolean)
	for _, child in container:GetDescendants() do
		if child:GetAttribute("WhileWorking") == true then
			if child:IsA("Smoke") or child:IsA("ParticleEmitter") or child:IsA("PointLight") or child:IsA("Fire") then
				child.Enabled = working
			end
		end
		local workColor = child:GetAttribute("WorkColor")
		if child:IsA("BasePart") and typeof(workColor) == "Color3" then
			child.Color = if working then workColor else MachineBuilder.WORK_OFF
		end
	end
end

-- Public ---------------------------------------------------------------------------

function RefineryBuilder.build(plot: Model, floor: BasePart, trim: Color3)
	local base = Layout.base(floor)
	-- A Folder, not a Model, so the plot stays the nearest Model of every part.
	local factory = Instance.new("Folder")
	factory.Name = "Factory"

	WarehouseBuilder.build(factory, base, trim)
	buildDropPad(plot, factory, base)
	buildBelt(factory, base)
	MachineBuilder.hopper(factory, base)
	MachineBuilder.crusher(factory, base)
	MachineBuilder.smelter(factory, base)
	MachineBuilder.polisher(factory, base)
	MachineBuilder.vault(plot, factory, base, trim)
	local consoleSpots: { [string]: number } = {
		RefineryStorage = Layout.HopperZ,
		RefinerySpeed = Layout.CrusherZ,
		Smelter = Layout.SmelterZ,
		Polisher = Layout.PolisherZ,
	}
	for id, z in consoleSpots do
		buildConsoles(factory, base, z + Layout.ConsoleOffset, id)
	end
	buildScreen(factory, base)
	buildCatwalk(factory, base)
	buildControlDesk(factory, base, trim)

	factory.Parent = plot
end

-- Rebuilds the level-based machinery and updates every buy console.
-- Pass nil when the plot has no owner.
function RefineryBuilder.setLevels(plot: Model, levels: Upgrades.Levels?)
	local old = plot:FindFirstChild("Machines")
	if old then
		old:Destroy()
	end
	local floor = plot:FindFirstChild("Floor")
	local factory = plot:FindFirstChild("Factory")
	if floor == nil or not floor:IsA("BasePart") or factory == nil then
		return
	end

	if levels then
		local base = Layout.base(floor)
		local machines = Instance.new("Folder")
		machines.Name = "Machines"
		MachineBuilder.silos(machines, base, Upgrades.levelOf(levels, "RefineryStorage"))
		MachineBuilder.motors(machines, base, Upgrades.levelOf(levels, "RefinerySpeed"))
		MachineBuilder.burners(machines, base, Upgrades.levelOf(levels, "Smelter"))
		MachineBuilder.crystals(machines, base, Upgrades.levelOf(levels, "Polisher"))
		machines.Parent = plot
	end

	-- Clients turn ingots into gems on the belt once the Polisher is bought.
	plot:SetAttribute("PolisherLevel", if levels then Upgrades.levelOf(levels, "Polisher") else 1)
	local heat = MachineBuilder.heat(if levels then Upgrades.levelOf(levels, "Smelter") else 1)
	for _, child in factory:GetChildren() do
		if child.Name == "SmelterGlow" then
			child:SetAttribute("WorkColor", heat)
		end
	end
	applyWorking(plot, plot:GetAttribute("Working") == true)

	for _, child in factory:GetChildren() do
		local id = child:GetAttribute("UpgradeId")
		if typeof(id) ~= "string" then
			continue
		end
		local upgrade = Upgrades.get(id)
		if upgrade == nil then
			continue
		end
		local level = if levels then Upgrades.levelOf(levels, id) else 1
		local current = upgrade.Levels[level].Value
		local nextLevel = upgrade.Levels[level + 1]
		local prompt = child:FindFirstChild("MachinePrompt")
		if prompt and prompt:IsA("ProximityPrompt") then
			prompt.ActionText = if nextLevel then `Upgrade for {nextLevel.Price} Coins` else "Maxed out"
		end
		local display = child:FindFirstChild("Display")
		if display then
			local function set(name: string, text: string)
				local label = display:FindFirstChild(name)
				if label and label:IsA("TextLabel") then
					label.Text = text
				end
			end
			set("Level", if levels then `Level {level} of {#upgrade.Levels}` else "No owner yet")
			set(
				"Change",
				if nextLevel then `{current} -> {nextLevel.Value} {upgrade.Unit}` else `{current} {upgrade.Unit}`
			)
			set("Price", if nextLevel then `{nextLevel.Price} Coins` else "MAX")
		end
	end
end

-- Turns smoke, sparks and work lights on or off.
function RefineryBuilder.setWorking(plot: Model, working: boolean)
	if plot:GetAttribute("Working") == working then
		return
	end
	plot:SetAttribute("Working", working)
	local factory = plot:FindFirstChild("Factory")
	if factory == nil then
		return
	end
	applyWorking(plot, working)
	-- The belt carries players along too.
	local belt = factory:FindFirstChild("Belt")
	if belt and belt:IsA("BasePart") then
		belt.AssemblyLinearVelocity = if working
			then belt.CFrame.LookVector * Config.Refinery.BeltSpeed
			else Vector3.zero
	end
end

return RefineryBuilder
