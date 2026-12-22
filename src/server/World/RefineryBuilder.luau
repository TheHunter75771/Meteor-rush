--!strict
--[[
	RefineryBuilder: the walk-in refinery on each plot.

	A plot starts almost empty. refresh() adds what the owner has bought: pieces
	of the warehouse and machines along the belt. Players come in from the wilds at the
	back, drop ore on the pad, follow it along the belt past each machine, and
	leave at the front. Positions come from Shared.RefineryLayout, which
	the client also uses to move ore along the belt.

	Names other code looks for (children of the plot model):
	  DepositPad   RefineryService checks who is standing on it
	  CoinVault    EffectsController shows "+Coins" above it
	  Factory      what every plot starts with: floor, belt, hopper, vault, screen
	  Building     one folder per warehouse piece the owner has bought
	  Machines     one folder per machine, rebuilt at every level
	  Site         building materials, until the building they are for stands
	  Buttons      step-on buttons and displays; TycoonService does the buying

	Moving parts carry the "RefinerySpin", "RefineryGlide" or "RefineryWork" tag. The client moves them, so they
	cost the server nothing.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Building = require(ReplicatedStorage.Shared.Building)
local Config = require(ReplicatedStorage.Shared.Config)
local Layout = require(ReplicatedStorage.Shared.RefineryLayout)
local Overdrive = require(ReplicatedStorage.Shared.Overdrive)
local Rebirths = require(ReplicatedStorage.Shared.Rebirths)
local Upgrades = require(ReplicatedStorage.Shared.Upgrades)
local WayLights = require(ReplicatedStorage.Shared.WayLights)
local ButtonBuilder = require(script.Parent.ButtonBuilder)
local DetailBuilder = require(script.Parent.DetailBuilder)
local ExteriorBuilder = require(script.Parent.ExteriorBuilder)
local InteriorBuilder = require(script.Parent.InteriorBuilder)
local MachineBuilder = require(script.Parent.MachineBuilder)
local MeshKit = require(script.Parent.MeshKit)
local OfficeBuilder = require(script.Parent.OfficeBuilder)
local WarehouseBuilder = require(script.Parent.WarehouseBuilder)
local WorkBuilder = require(script.Parent.WorkBuilder)
local WorldParts = require(script.Parent.WorldParts)
local YardBuilder = require(script.Parent.YardBuilder)

local RefineryBuilder = {}

local STEEL = Color3.fromRGB(74, 78, 94)
local DARK = Color3.fromRGB(38, 40, 50)
local PALE = Color3.fromRGB(158, 162, 178)
local ORANGE = Color3.fromRGB(230, 120, 40)
local YELLOW = Color3.fromRGB(255, 200, 60)
local ORE = Color3.fromRGB(190, 120, 255)
local FRESH_TIME = 5 -- seconds in which a new piece still drops in for players who load it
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
	local pad = add(plot, "DepositPad", Vector3.new(16, 1, 9), padCFrame, YELLOW, Enum.Material.DiamondPlate, SOLID)
	WayLights.mark(pad, "Carrying")
	-- Lit edges, so it is easy to find from the gate. For the owner they are only
	-- lit while there is ore to drop.
	for _, side in { -1, 1 } do
		for _, edge in
			{
				{ Size = Vector3.new(16.6, 0.2, 0.25), At = Vector3.new(0, 0.46, side * 4.75) },
				{ Size = Vector3.new(0.25, 0.2, 9.6), At = Vector3.new(side * 8.25, 0.46, 0) },
			}
		do
			local glow = add(parent, "PadGlow", edge.Size, padCFrame * CFrame.new(edge.At), YELLOW, Enum.Material.Neon)
			WayLights.mark(glow, "Carrying")
		end
	end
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
		DetailBuilder.belt(parent, at, stretch.Scale :: Vector3)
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

-- Status screen ---------------------------------------------------------------------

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
	-- It stands on two posts, because the vault is there before the roof is.
	for _, x in { -9.1, 9.1 } do
		add(
			parent,
			"ScreenPost",
			Vector3.new(0.8, 20.6, 0.8),
			base * CFrame.new(x, 10.4, Layout.VaultZ),
			STEEL,
			Enum.Material.Metal,
			SOLID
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

-- Switches smoke, sparks, lights and work-lamp colors in a folder on or off.
-- During Overdrive the lamps shine gold.
local function applyWorking(container: Instance, working: boolean, boosted: boolean)
	for _, child in container:GetDescendants() do
		if child:GetAttribute("WhileWorking") == true then
			if child:IsA("Smoke") or child:IsA("ParticleEmitter") or child:IsA("PointLight") or child:IsA("Fire") then
				child.Enabled = working
			elseif child:IsA("Sound") then
				child.Playing = working
			end
		end
		if child:GetAttribute("WhileBoosted") == true and child:IsA("Fire") then
			child.Enabled = boosted
		end
		local workColor = child:GetAttribute("WorkColor")
		if child:IsA("BasePart") and typeof(workColor) == "Color3" then
			child.Color = if not working
				then MachineBuilder.WORK_OFF
				elseif boosted then Config.Overdrive.Color
				else workColor
		end
	end
end

-- What can be bought --------------------------------------------------------------------

type Make = (parent: Instance, base: CFrame, plot: Model) -> ()

local function trimOf(plot: Model): Color3
	local trim = plot:GetAttribute("TrimColor")
	return if typeof(trim) == "Color3" then trim else STEEL
end

local function indexOf(plot: Model): number
	local index = plot:GetAttribute("Index")
	return if typeof(index) == "number" then index else 1
end

-- One entry per piece in Config.Building.
local PIECES: { [string]: Make } = {
	Fence = function(parent, base)
		YardBuilder.fence(parent, base)
		DetailBuilder.outside(parent, base)
	end,
	Frame = function(parent, base)
		WarehouseBuilder.frame(parent, base)
		MachineBuilder.chute(parent, base)
		InteriorBuilder.floorWear(parent, base)
	end,
	Walls = function(parent, base, plot)
		WarehouseBuilder.walls(parent, base, trimOf(plot), indexOf(plot))
		ExteriorBuilder.wallPaint(parent, base, `{indexOf(plot)}`)
		InteriorBuilder.wallSigns(parent, base)
		DetailBuilder.safety(parent, base)
	end,
	Doors = function(parent, base)
		WarehouseBuilder.doors(parent, base)
		ExteriorBuilder.canopies(parent, base)
	end,
	Roof = function(parent, base)
		WarehouseBuilder.roof(parent, base)
		InteriorBuilder.skylight(parent, base)
	end,
	Lights = function(parent, base)
		WarehouseBuilder.lights(parent, base)
	end,
	Racks = function(parent, base)
		InteriorBuilder.racks(parent, base)
	end,
	Stock = function(parent, base)
		InteriorBuilder.stock(parent, base)
	end,
	Pipes = function(parent, base)
		InteriorBuilder.pipes(parent, base)
		ExteriorBuilder.wallUnits(parent, base)
		DetailBuilder.power(parent, base)
	end,
	Workshop = function(parent, base)
		InteriorBuilder.workshop(parent, base)
	end,
	Crane = function(parent, base)
		InteriorBuilder.crane(parent, base)
	end,
	Office = function(parent, base, plot)
		OfficeBuilder.office(parent, base, trimOf(plot))
	end,
	BreakRoom = function(parent, base, plot)
		OfficeBuilder.breakRoom(parent, base, trimOf(plot))
	end,
	Walkways = function(parent, base)
		InteriorBuilder.walkways(parent, base)
	end,
	Loading = function(parent, base)
		InteriorBuilder.loading(parent, base)
		DetailBuilder.packing(parent, base)
	end,
	Rooftop = function(parent, base)
		ExteriorBuilder.roof(parent, base)
		ExteriorBuilder.yardPaint(parent, base)
	end,
}

-- Seen from outside, so clients keep drawing these when the plot is far away.
local OUTSIDE = { Fence = true, Frame = true, Walls = true, Doors = true, Roof = true, Rooftop = true }

-- One entry per machine. Level 1 means it isn't built yet.
local MACHINES: { [string]: (parent: Instance, base: CFrame, level: number) -> () } = {
	RefineryStorage = MachineBuilder.silos,
	RefinerySpeed = function(parent, base, level)
		MachineBuilder.crusher(parent, base)
		MachineBuilder.motors(parent, base, level)
	end,
	Washer = MachineBuilder.washer,
	Smelter = function(parent, base, level)
		MachineBuilder.smelter(parent, base)
		MachineBuilder.burners(parent, base, level)
		WarehouseBuilder.chimney(parent, base)
		ExteriorBuilder.stackBands(parent, base)
		-- The fire gets hotter with each level.
		for _, child in parent:GetChildren() do
			if child.Name == "SmelterGlow" then
				child:SetAttribute("WorkColor", MachineBuilder.heat(level))
			end
		end
	end,
	Polisher = function(parent, base, level)
		MachineBuilder.polisher(parent, base)
		MachineBuilder.crystals(parent, base, level)
	end,
	Press = MachineBuilder.press,
	BeltMotor = MachineBuilder.beltMotor,
	Sorter = MachineBuilder.sorter,
	OverdriveEngine = MachineBuilder.engine,
}

-- Public ---------------------------------------------------------------------------

export type State = { Levels: Upgrades.Levels, Owned: Building.Owned, Rebirths: number }

-- The bare plot that everyone starts with.
function RefineryBuilder.build(plot: Model, floor: BasePart, trim: Color3)
	local base = Layout.base(floor)
	-- Folders, not Models, so the plot stays the nearest Model of every part.
	local factory = Instance.new("Folder")
	factory.Name = "Factory"
	WarehouseBuilder.floor(factory, base)
	ExteriorBuilder.ramps(factory, base)
	buildDropPad(plot, factory, base)
	buildBelt(factory, base)
	MachineBuilder.hopper(factory, base)
	MachineBuilder.vault(plot, factory, base, trim)
	buildScreen(factory, base)
	DetailBuilder.hatches(factory, base)
	InteriorBuilder.hum(factory, base)
	factory.Parent = plot
	for _, name in { "Building", "Machines", "Buttons", "Site" } do
		local folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = plot
	end
end

local function baseOf(plot: Model): CFrame
	local floor = plot:FindFirstChild("Floor")
	assert(floor and floor:IsA("BasePart"), "plot has no floor")
	return Layout.base(floor)
end

-- The buttons and displays an owner should see right now. A button that is
-- already right is left alone.
local function refreshButtons(plot: Model, state: State?)
	local folder = plot:FindFirstChild("Buttons") :: Folder
	local base = baseOf(plot)
	local wanted: { [string]: (parent: Instance) -> () } = {}
	if state then
		for id, z in Layout.MachineZ do
			local upgrade = Upgrades.get(id)
			if upgrade == nil or not Upgrades.isUnlocked(state.Levels, id) then
				continue
			end
			local level = Upgrades.levelOf(state.Levels, id)
			local nextLevel = upgrade.Levels[level + 1]
			local times = if id == "RefinerySpeed" then Rebirths.speed(state.Rebirths) else 1
			-- The name changes with anything written on the button, so it is made again.
			wanted[`{id}_{level}_{state.Rebirths}`] = function(parent)
				parent:SetAttribute("UpgradeId", id)
				for _, side in { -1, 1 } do
					-- Faces away from the belt, toward whoever is on the walkway.
					local at = base
						* CFrame.new(side * Layout.BoardX, 0.1, z + Layout.BoardOffset)
						* CFrame.Angles(0, math.rad(side * -90), 0)
					ButtonBuilder.machine(parent, at, Layout.ButtonX - Layout.BoardX, {
						Title = upgrade.DisplayName,
						Color = upgrade.Color,
						Level = level,
						MaxLevel = #upgrade.Levels,
						Now = Upgrades.describe(id, level, times),
						Next = if nextLevel then Upgrades.describe(id, level + 1, times) else nil,
						Price = if nextLevel then Rebirths.price(nextLevel.Price, state.Rebirths) else nil,
					})
				end
			end
		end
		for _, piece in Building.available(state.Owned) do
			local spot = Layout.PieceButtons[piece.Id]
			wanted[`{piece.Id}_{state.Rebirths}`] = function(parent)
				parent:SetAttribute("PieceId", piece.Id)
				-- Reads right for someone who comes in from the ore drop.
				local at = base * CFrame.new(spot.X, 0.15, spot.Y) * CFrame.Angles(0, math.pi, 0)
				local price = Rebirths.price(piece.Price, state.Rebirths)
				ButtonBuilder.piece(parent, at, piece.DisplayName, price, `+{Config.Building.BonusPerPiece}% Coins`)
			end
		end
	end
	for _, old in folder:GetChildren() do
		if wanted[old.Name] then
			wanted[old.Name] = nil
		else
			old:Destroy()
		end
	end
	for name, make in wanted do
		local group = Instance.new("Folder")
		group.Name = name
		make(group)
		group.Parent = folder
	end
end

-- Counts up whenever a plot changes, so a slow rebuild knows it is out of date.
local changes: { [Model]: number } = {}

-- Makes the plot match what its owner has bought. Pass nil when it has no
-- owner. `bought` is the id of a piece or upgrade that was just paid for: it
-- appears at once, and clients drop it into place. The rest is spread out
-- over several frames, because a full warehouse is about 3,000 parts.
function RefineryBuilder.refresh(plot: Model, state: State?, bought: string?)
	local change = (changes[plot] or 0) + 1
	changes[plot] = change
	local base = baseOf(plot)
	local building = plot:FindFirstChild("Building") :: Folder
	local machines = plot:FindFirstChild("Machines") :: Folder

	for _, piece in building:GetChildren() do
		if state == nil or state.Owned[piece.Name] ~= true then
			piece:Destroy()
		end
	end
	for id in Layout.MachineZ do
		local level = if state then Upgrades.levelOf(state.Levels, id) else 1
		-- Clients read these to know what the ore on the belt turns into.
		plot:SetAttribute("Level" .. id, level)
		local old = machines:FindFirstChild(id)
		if old and old:GetAttribute("Level") ~= level then
			old:Destroy()
		end
	end
	DetailBuilder.site(plot:FindFirstChild("Site") :: Folder, base, if state then state.Owned else {})
	refreshButtons(plot, state)
	if state == nil then
		return
	end

	local working = plot:GetAttribute("Working") == true
	local boosted = plot:GetAttribute("Boosted") == true
	local function make(parent: Folder, id: string, fill: (group: Instance) -> ())
		if parent:FindFirstChild(id) then
			return
		end
		local group = Instance.new("Folder")
		group.Name = id
		fill(group)
		applyWorking(group, working, boosted)
		if id == bought then
			-- Players who see it now watch it drop in. Players who only come near later don't.
			group:SetAttribute("Fresh", true)
			task.delay(FRESH_TIME, function()
				group:SetAttribute("Fresh", nil)
			end)
		end
		group.Parent = parent
	end
	local function makePiece(id: string)
		make(building, id, function(group)
			group:SetAttribute("Inside", OUTSIDE[id] ~= true)
			PIECES[id](group, base, plot)
		end)
	end
	local function makeMachine(id: string)
		local level = Upgrades.levelOf(state.Levels, id)
		if level > 1 then
			make(machines, id, function(group)
				group:SetAttribute("Level", level)
				MACHINES[id](group, base, level)
				WorkBuilder.build(group, base, id)
				InteriorBuilder.machineSigns(group, base, id)
				DetailBuilder.machine(group, base, id)
			end)
		end
	end

	if bought then
		if PIECES[bought] then
			makePiece(bought)
		elseif MACHINES[bought] then
			makeMachine(bought)
		end
	end
	local function outOfDate(): boolean
		task.wait()
		return changes[plot] ~= change or plot.Parent == nil
	end
	for id in MACHINES do
		if machines:FindFirstChild(id) == nil then
			makeMachine(id)
			if outOfDate() then
				return
			end
		end
	end
	for _, piece in Config.Building.Pieces do
		if state.Owned[piece.Id] == true and building:FindFirstChild(piece.Id) == nil then
			makePiece(piece.Id)
			if outOfDate() then
				return
			end
		end
	end
end

-- Turns smoke, sparks and work lights on or off, and gold during Overdrive.
function RefineryBuilder.setWorking(plot: Model, working: boolean, boosted: boolean)
	if plot:GetAttribute("Working") == working and plot:GetAttribute("Boosted") == boosted then
		return
	end
	plot:SetAttribute("Working", working)
	plot:SetAttribute("Boosted", boosted)
	local factory = plot:FindFirstChild("Factory")
	if factory == nil then
		return
	end
	applyWorking(plot, working, boosted)
	-- The belt carries players along too.
	local belt = factory:FindFirstChild("Belt")
	if belt and belt:IsA("BasePart") then
		belt.AssemblyLinearVelocity = if working
			then belt.CFrame.LookVector * Config.Refinery.BeltSpeed * Overdrive.belt(boosted)
			else Vector3.zero
	end
end

return RefineryBuilder
