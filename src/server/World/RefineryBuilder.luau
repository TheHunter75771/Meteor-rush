--!strict
--[[
	RefineryBuilder: the walk-in refinery on each plot.

	A steel hall that is open at both ends. Players come in from the wilds at
	the back, drop ore on the pad, follow it along the belt past each machine,
	and leave at the front. Positions come from Shared.RefineryLayout, which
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
local WorldParts = require(script.Parent.WorldParts)

local RefineryBuilder = {}

local STEEL = Color3.fromRGB(74, 78, 94)
local DARK = Color3.fromRGB(38, 40, 50)
local PALE = Color3.fromRGB(158, 162, 178)
local ORANGE = Color3.fromRGB(230, 120, 40)
local YELLOW = Color3.fromRGB(255, 200, 60)
local ORE = Color3.fromRGB(190, 120, 255)
local WARM = Color3.fromRGB(255, 190, 110)

local WORK_OFF = Color3.fromRGB(80, 66, 56)

type Options = {
	Shape: Enum.PartType?,
	Solid: boolean?, -- can players bump into it? (default: no)
	Transparency: number?,
	Shadow: boolean?, -- casts a shadow (default: only solid parts do)
}

-- Shorthand for WorldParts.part. Decoration is non-solid and casts no shadow
-- unless asked, which keeps a detailed refinery cheap on phones.
local function add(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	options: Options?
): Part
	local o: Options = options or {}
	local solid = o.Solid == true
	local p = WorldParts.part({
		Name = name,
		Size = size,
		CFrame = cframe,
		Color = color,
		Material = material,
		Shape = o.Shape,
		CanCollide = solid,
		Transparency = o.Transparency,
		Parent = parent,
	})
	p.CastShadow = if o.Shadow == nil then solid else o.Shadow
	p.CanTouch = false
	return p
end

local CYLINDER: Options = { Shape = Enum.PartType.Cylinder }
local SOLID: Options = { Solid = true }
local SOLID_CYLINDER: Options = { Shape = Enum.PartType.Cylinder, Solid = true }
-- Cylinders point along X. This stands one upright.
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90))

-- Lets clients turn `p` around the X axis of `pivot`, in radians per second.
local function spin(p: Part, pivot: CFrame, speed: number)
	p:SetAttribute("SpinPivot", pivot)
	p:SetAttribute("SpinSpeed", speed)
	CollectionService:AddTag(p, "RefinerySpin")
end

-- Marks something to be switched on only while the refinery has ore.
local function onlyWhileWorking(instance: Instance)
	instance:SetAttribute("WhileWorking", true)
end

local function smokeAt(parent: BasePart, name: string, color: Color3, size: number, rise: number)
	local smoke = Instance.new("Smoke")
	smoke.Name = name
	smoke.Color = color
	smoke.Opacity = 0.2
	smoke.RiseVelocity = rise
	smoke.Size = size
	smoke.Enabled = false
	smoke.Parent = parent
	onlyWhileWorking(smoke)
end

-- Building ---------------------------------------------------------------------

local function buildHall(parent: Instance, base: CFrame, trim: Color3)
	local halfWidth = Layout.Width / 2
	local length = Layout.BackZ - Layout.FrontZ
	local middle = (Layout.BackZ + Layout.FrontZ) / 2
	local wall = Layout.WallHeight
	local rise = Layout.RidgeHeight - wall
	local slope = math.atan2(rise, halfWidth)
	local rafterLength = math.sqrt(rise * rise + halfWidth * halfWidth)
	local bays = 4
	local bay = length / bays

	add(
		parent,
		"FactoryFloor",
		Vector3.new(Layout.Width, 0.2, length),
		base * CFrame.new(0, 0.05, middle),
		Color3.fromRGB(82, 86, 102),
		Enum.Material.DiamondPlate,
		SOLID
	)
	-- Painted walkway lines on both sides of the belt.
	for _, side in { -1, 1 } do
		for _, x in { 8.6, 19 } do
			add(
				parent,
				"WalkLine",
				Vector3.new(0.5, 0.06, length - 4),
				base * CFrame.new(side * x, 0.17, middle),
				YELLOW,
				Enum.Material.SmoothPlastic
			)
		end
	end

	-- Steel frames across the hall.
	for i = 0, bays do
		local z = Layout.FrontZ + i * bay
		for _, side in { -1, 1 } do
			local x = side * (halfWidth - 0.8)
			add(
				parent,
				"Column",
				Vector3.new(1.6, wall, 1.6),
				base * CFrame.new(x, wall / 2, z),
				ORANGE,
				Enum.Material.Metal,
				SOLID
			)
			add(
				parent,
				"ColumnFoot",
				Vector3.new(3, 1, 3),
				base * CFrame.new(x, 0.5, z),
				DARK,
				Enum.Material.Metal,
				SOLID
			)
			-- Diagonal brace under the roof.
			add(
				parent,
				"Brace",
				Vector3.new(0.7, 7, 0.7),
				base * CFrame.new(side * (halfWidth - 3.6), wall - 2, z) * CFrame.Angles(0, 0, math.rad(side * -48)),
				STEEL,
				Enum.Material.Metal
			)
			add(
				parent,
				"Rafter",
				Vector3.new(rafterLength + 0.8, 1.1, 1),
				base * CFrame.new(side * halfWidth / 2, wall + rise / 2, z) * CFrame.Angles(0, 0, -side * slope),
				ORANGE,
				Enum.Material.Metal
			)
		end
		-- Tie beam, so the frame reads as a truss.
		add(
			parent,
			"TieBeam",
			Vector3.new(Layout.Width - 2, 0.6, 0.6),
			base * CFrame.new(0, wall, z),
			STEEL,
			Enum.Material.Metal
		)
		add(
			parent,
			"KingPost",
			Vector3.new(0.6, rise, 0.6),
			base * CFrame.new(0, wall + rise / 2, z),
			STEEL,
			Enum.Material.Metal
		)
	end

	-- Roof: metal along the edges, glass above the belt so it stays bright.
	for _, side in { -1, 1 } do
		local slab = base
			* CFrame.new(side * halfWidth / 2, wall + rise / 2 + 0.75, middle)
			* CFrame.Angles(0, 0, -side * slope)
		local metalWidth = rafterLength * 0.4
		add(
			parent,
			"RoofMetal",
			Vector3.new(metalWidth + 1.5, 0.3, length + 2),
			slab * CFrame.new(side * (rafterLength / 2 - metalWidth / 2 + 0.75), 0, 0),
			Color3.fromRGB(62, 66, 82),
			Enum.Material.CorrodedMetal,
			SOLID
		)
		local glassWidth = rafterLength - metalWidth
		for i = 1, bays do
			local glass = add(
				parent,
				"RoofGlass",
				Vector3.new(glassWidth - 0.4, 0.2, bay - 0.6),
				slab * CFrame.new(-side * (rafterLength / 2 - glassWidth / 2), 0, -length / 2 + (i - 0.5) * bay),
				Color3.fromRGB(170, 215, 240),
				Enum.Material.Glass,
				{ Transparency = 0.65 }
			)
			glass.CastShadow = false
		end
		for _, along in { -0.32, 0.12 } do
			add(
				parent,
				"Purlin",
				Vector3.new(0.5, 0.5, length + 2),
				slab * CFrame.new(side * along * rafterLength, -0.35, 0),
				STEEL,
				Enum.Material.Metal
			)
		end
		-- Glowing edge in the plot's color.
		add(
			parent,
			"EaveTrim",
			Vector3.new(0.4, 0.5, length + 2),
			base * CFrame.new(side * (halfWidth + 1.4), wall + 0.6, middle),
			trim,
			Enum.Material.Neon
		)
	end
	add(
		parent,
		"RidgeCap",
		Vector3.new(2.4, 0.7, length + 2),
		base * CFrame.new(0, Layout.RidgeHeight + 1, middle),
		DARK,
		Enum.Material.Metal,
		SOLID
	)

	-- Side walls. The second bay from the front is left open as a side door.
	for _, side in { -1, 1 } do
		for i = 1, bays do
			if i == 2 then
				continue
			end
			local z = Layout.FrontZ + (i - 0.5) * bay
			local x = side * (halfWidth - 0.4)
			add(
				parent,
				"WallPanel",
				Vector3.new(0.8, 6, bay - 1.6),
				base * CFrame.new(x, 3, z),
				Color3.fromRGB(92, 97, 116),
				Enum.Material.CorrodedMetal,
				SOLID
			)
			add(
				parent,
				"WallTrim",
				Vector3.new(1, 0.4, bay - 1.6),
				base * CFrame.new(x, 6.2, z),
				trim,
				Enum.Material.Neon
			)
			add(
				parent,
				"WallGlass",
				Vector3.new(0.3, 9, bay - 1.6),
				base * CFrame.new(x, 10.9, z),
				Color3.fromRGB(150, 205, 235),
				Enum.Material.Glass,
				{ Transparency = 0.6, Solid = true, Shadow = false }
			)
			for _, offset in { -bay / 6, bay / 6 } do
				add(
					parent,
					"Mullion",
					Vector3.new(0.5, 9, 0.4),
					base * CFrame.new(x, 10.9, z + offset),
					STEEL,
					Enum.Material.Metal
				)
			end
			add(
				parent,
				"WallRail",
				Vector3.new(0.9, 0.6, bay - 1.6),
				base * CFrame.new(x, 15.6, z),
				STEEL,
				Enum.Material.Metal
			)
		end
		-- Pipes running the length of the hall, high on the wall.
		for k, y in { 17, 18.6 } do
			add(
				parent,
				"WallPipe",
				Vector3.new(length - 3, 0.9, 0.9),
				base * CFrame.new(side * (halfWidth - 2.2), y, middle) * CFrame.Angles(0, math.rad(90), 0),
				if k == 1 then PALE else Color3.fromRGB(190, 95, 50),
				Enum.Material.Metal,
				CYLINDER
			)
			for i = 0, bays - 1 do
				add(
					parent,
					"PipeCollar",
					Vector3.new(0.6, 1.3, 1.3),
					base
						* CFrame.new(side * (halfWidth - 2.2), y, Layout.FrontZ + (i + 0.5) * bay)
						* CFrame.Angles(0, math.rad(90), 0),
					DARK,
					Enum.Material.Metal,
					CYLINDER
				)
			end
		end
	end

	-- Hanging lamps over the walkways. Every other one carries a real light.
	for i = 1, bays do
		local z = Layout.FrontZ + (i - 0.5) * bay
		for _, side in { -1, 1 } do
			local lampY = wall - 4
			add(
				parent,
				"LampRod",
				Vector3.new(0.2, 6, 0.2),
				base * CFrame.new(side * 14, lampY + 3.6, z),
				DARK,
				Enum.Material.Metal
			)
			add(
				parent,
				"LampShade",
				Vector3.new(0.8, 3, 3),
				base * CFrame.new(side * 14, lampY + 0.7, z) * UPRIGHT,
				DARK,
				Enum.Material.Metal,
				CYLINDER
			)
			local bulb = add(
				parent,
				"LampBulb",
				Vector3.new(0.4, 2.2, 2.2),
				base * CFrame.new(side * 14, lampY + 0.2, z) * UPRIGHT,
				WARM,
				Enum.Material.Neon,
				CYLINDER
			)
			if (i + side) % 2 == 0 then
				WorldParts.light(bulb, WARM, 26, 1.1)
			end
		end
	end
end

-- Signs at each end of the hall.
local function buildSigns(parent: Instance, base: CFrame, trim: Color3)
	for _, spot in
		{
			{ Z = Layout.FrontZ - 1, Text = "REFINERY", Face = Enum.NormalId.Front },
			{ Z = Layout.BackZ + 1, Text = "ORE DROP", Face = Enum.NormalId.Back },
		}
	do
		local sign = add(
			parent,
			"HallSign",
			Vector3.new(24, 4.4, 0.8),
			base * CFrame.new(0, Layout.WallHeight + 0.4, spot.Z),
			DARK,
			Enum.Material.Metal,
			SOLID
		)
		for _, y in { -2.4, 2.4 } do
			add(
				parent,
				"HallSignTrim",
				Vector3.new(24.6, 0.35, 1),
				sign.CFrame * CFrame.new(0, y, 0),
				trim,
				Enum.Material.Neon
			)
		end
		local gui = WorldParts.surfaceScreen(sign, "Paint", spot.Face)
		gui.PixelsPerStud = 30
		gui.MaxDistance = 300
		WorldParts.screenText(
			gui,
			"Label",
			spot.Text,
			UDim2.fromScale(0.05, 0.1),
			UDim2.fromScale(0.9, 0.8),
			Color3.fromRGB(255, 170, 60),
			Enum.Font.FredokaOne
		)
	end
end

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
			base * CFrame.new(i * 1.2, 0.05, Layout.PadZ + 6.6) * CFrame.Angles(0, math.rad(35), 0),
			if i % 2 == 0 then YELLOW else Color3.fromRGB(30, 30, 30),
			Enum.Material.SmoothPlastic
		)
	end
	-- Bollards with lights at the pad's corners.
	for _, x in { -10, 10 } do
		for _, z in { -5, 5 } do
			add(
				parent,
				"Bollard",
				Vector3.new(3, 1, 1),
				padCFrame * CFrame.new(x, 1.4, z) * UPRIGHT,
				YELLOW,
				Enum.Material.Metal,
				SOLID_CYLINDER
			)
			add(
				parent,
				"BollardLight",
				Vector3.new(0.4, 1.1, 1.1),
				padCFrame * CFrame.new(x, 3.1, z) * UPRIGHT,
				ORANGE,
				Enum.Material.Neon,
				CYLINDER
			)
		end
	end
end

-- Belt ----------------------------------------------------------------------------

local function buildBelt(parent: Instance, base: CFrame, trim: Color3)
	local length = Layout.BeltStartZ - Layout.BeltEndZ
	local middle = (Layout.BeltStartZ + Layout.BeltEndZ) / 2
	local belt = add(
		parent,
		"Belt",
		Vector3.new(Layout.BeltWidth, 0.8, length),
		base * CFrame.new(0, Layout.BeltTop - 0.4, middle),
		Color3.fromRGB(32, 32, 38),
		Enum.Material.Rubber,
		SOLID
	)
	belt.CanTouch = true
	for _, z in { Layout.BeltStartZ, Layout.BeltEndZ } do
		add(
			parent,
			"BeltDrum",
			Vector3.new(Layout.BeltWidth + 0.6, 1.1, 1.1),
			base * CFrame.new(0, Layout.BeltTop - 0.5, z),
			PALE,
			Enum.Material.Metal,
			CYLINDER
		)
	end
	for _, side in { -1, 1 } do
		local x = side * (Layout.BeltWidth / 2 + 0.35)
		add(
			parent,
			"BeltRail",
			Vector3.new(0.7, 1.3, length + 1),
			base * CFrame.new(x, Layout.BeltTop - 0.25, middle),
			ORANGE,
			Enum.Material.Metal,
			SOLID
		)
		add(
			parent,
			"BeltTrim",
			Vector3.new(0.15, 0.3, length),
			base * CFrame.new(x + side * 0.4, Layout.BeltTop - 0.2, middle),
			trim,
			Enum.Material.Neon
		)
		for z = Layout.BeltEndZ + 2, Layout.BeltStartZ - 2, 9 do
			add(
				parent,
				"BeltLeg",
				Vector3.new(0.6, Layout.BeltTop - 0.8, 0.8),
				base * CFrame.new(x, (Layout.BeltTop - 0.8) / 2, z),
				STEEL,
				Enum.Material.Metal
			)
		end
	end
	-- Shadowed underside, so you can't see straight through.
	add(
		parent,
		"BeltReturn",
		Vector3.new(Layout.BeltWidth - 0.6, 0.3, length - 1),
		base * CFrame.new(0, 1.2, middle),
		Color3.fromRGB(24, 24, 28),
		Enum.Material.Rubber
	)
end

-- Machines --------------------------------------------------------------------------

-- A name board above a machine, readable from both ends of the hall.
local function machineSign(parent: Instance, base: CFrame, z: number, y: number, text: string, color: Color3)
	local board =
		add(parent, "MachineSign", Vector3.new(11, 2.4, 0.5), base * CFrame.new(0, y, z), DARK, Enum.Material.Metal)
	add(
		parent,
		"MachineSignTrim",
		Vector3.new(11.4, 0.25, 0.7),
		board.CFrame * CFrame.new(0, -1.3, 0),
		color,
		Enum.Material.Neon
	)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = WorldParts.surfaceScreen(board, "Sign" .. face.Name, face)
		gui.PixelsPerStud = 30
		WorldParts.screenText(
			gui,
			"Label",
			text,
			UDim2.fromScale(0.05, 0.1),
			UDim2.fromScale(0.9, 0.8),
			color,
			Enum.Font.FredokaOne
		)
	end
end

-- Buy consoles for an upgrade, one on each side of the belt.
local function buildConsoles(parent: Instance, base: CFrame, z: number, upgradeId: string)
	local upgrade = Upgrades.get(upgradeId)
	assert(upgrade, `Unknown upgrade {upgradeId}`)
	for _, side in { -1, 1 } do
		-- Faces away from the belt, toward whoever is on the walkway.
		local at = base * CFrame.new(side * Layout.ConsoleX, 0, z) * CFrame.Angles(0, math.rad(side * -90), 0)
		add(
			parent,
			"ConsoleFoot",
			Vector3.new(4.6, 0.5, 2.6),
			at * CFrame.new(0, 0.35, 0),
			DARK,
			Enum.Material.Metal,
			SOLID
		)
		local console =
			add(parent, "Console", Vector3.new(4, 3, 1.6), at * CFrame.new(0, 2, 0), STEEL, Enum.Material.Metal, SOLID)
		console:SetAttribute("UpgradeId", upgradeId)
		add(
			parent,
			"ConsoleTrim",
			Vector3.new(4.1, 0.25, 1.7),
			at * CFrame.new(0, 3.5, 0),
			upgrade.Color,
			Enum.Material.Neon
		)
		-- The glowing step in front shows where to stand.
		add(
			parent,
			"ConsoleMat",
			Vector3.new(4.6, 0.08, 2.4),
			at * CFrame.new(0, 0.2, -2.6),
			upgrade.Color,
			Enum.Material.Neon,
			{ Transparency = 0.45 }
		)
		local screen = add(
			parent,
			"ConsoleScreen",
			Vector3.new(4.8, 3.2, 0.3),
			at * CFrame.new(0, 5.3, -0.1) * CFrame.Angles(math.rad(8), 0, 0),
			Color3.fromRGB(15, 15, 22),
			Enum.Material.SmoothPlastic
		)
		screen:SetAttribute("UpgradeId", upgradeId)
		add(
			parent,
			"ConsoleFrame",
			Vector3.new(5.3, 3.7, 0.25),
			screen.CFrame * CFrame.new(0, 0, 0.2),
			DARK,
			Enum.Material.Metal
		)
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

local function buildHopper(parent: Instance, base: CFrame)
	local z = Layout.HopperZ
	local mouth = Layout.HopperMouthY
	-- Four sloped plates make the funnel.
	for turn = 0, 3 do
		local face = base * CFrame.new(0, mouth - 2.5, z) * CFrame.Angles(0, turn * math.pi / 2, 0)
		add(
			parent,
			"HopperPlate",
			Vector3.new(9, 5.6, 0.5),
			face * CFrame.new(0, 0, 3.4) * CFrame.Angles(math.rad(25), 0, 0),
			ORANGE,
			Enum.Material.Metal,
			{ Solid = true }
		)
		add(parent, "HopperLip", Vector3.new(10.4, 0.7, 0.8), face * CFrame.new(0, 2.7, 4.8), DARK, Enum.Material.Metal)
	end
	add(
		parent,
		"HopperSpout",
		Vector3.new(4.2, 1.8, 4.2),
		base * CFrame.new(0, mouth - 5.6, z),
		DARK,
		Enum.Material.Metal
	)
	-- Ore heaped inside. The client raises it as storage fills up.
	add(
		parent,
		"HopperFill",
		Vector3.new(6, 0.6, 6),
		base * CFrame.new(0, mouth - 3, z),
		ORE,
		Enum.Material.Neon,
		{ Transparency = 0.1 }
	)
	for _, x in { -5, 5 } do
		for _, dz in { -4, 4 } do
			add(
				parent,
				"HopperLeg",
				Vector3.new(0.9, mouth - 0.6, 0.9),
				base * CFrame.new(x, (mouth - 0.6) / 2, z + dz),
				STEEL,
				Enum.Material.Metal,
				SOLID
			)
		end
	end
	-- The ring that beacon ore drops through.
	local ring = base * CFrame.new(0, Layout.PortalY, z)
	for i = 1, 12 do
		local angle = i / 12 * math.pi * 2
		local segment = add(
			parent,
			"PortalRing",
			Vector3.new(2, 0.6, 0.7),
			ring * CFrame.Angles(0, angle, 0) * CFrame.new(0, 0, 3.6),
			Color3.fromRGB(120, 220, 255),
			Enum.Material.Neon
		)
		segment.Transparency = 0.15
	end
	for _, side in { -1, 1 } do
		add(
			parent,
			"PortalArm",
			Vector3.new(0.6, Layout.PortalY - mouth + 1, 0.6),
			base * CFrame.new(side * 4.6, (Layout.PortalY + mouth) / 2 - 0.3, z),
			STEEL,
			Enum.Material.Metal
		)
	end
	machineSign(parent, base, z - 5.6, 14.6, "INTAKE", Config.Upgrades.RefineryStorage.Color)
	buildConsoles(parent, base, z - 3, "RefineryStorage")
end

-- The two housings on either side of the belt that every machine sits on.
local function machineHousing(parent: Instance, at: CFrame, depth: number, height: number, color: Color3)
	for _, side in { -1, 1 } do
		add(
			parent,
			"Housing",
			Vector3.new(3.6, height, depth),
			at * CFrame.new(side * 5.6, height / 2, 0),
			color,
			Enum.Material.Metal,
			SOLID
		)
		add(
			parent,
			"HousingFoot",
			Vector3.new(4.2, 0.8, depth + 0.8),
			at * CFrame.new(side * 5.6, 0.4, 0),
			DARK,
			Enum.Material.Metal,
			SOLID
		)
		-- Vents and a gauge on the walkway side.
		for k = -1, 1 do
			add(
				parent,
				"Vent",
				Vector3.new(0.15, 0.35, depth * 0.5),
				at * CFrame.new(side * 7.45, height - 1.6 + k * 0.7, 0),
				DARK,
				Enum.Material.Metal
			)
		end
	end
end

local function buildCrusher(parent: Instance, base: CFrame)
	local at = base * CFrame.new(0, 0, Layout.CrusherZ)
	machineHousing(parent, at, 9, 9, ORANGE)
	add(
		parent,
		"CrusherTop",
		Vector3.new(15.6, 2.4, 10),
		at * CFrame.new(0, 10.2, 0),
		STEEL,
		Enum.Material.DiamondPlate,
		SOLID
	)
	-- Toothed rollers over the belt.
	for k, dz in { -2.2, 2.2 } do
		local pivot = at * CFrame.new(0, 6.7, dz)
		add(parent, "Roller", Vector3.new(7.4, 2.2, 2.2), pivot, PALE, Enum.Material.Metal, CYLINDER)
		for turn = 0, 2 do
			local tooth = add(
				parent,
				"RollerTooth",
				Vector3.new(7, 3.2, 0.5),
				pivot * CFrame.Angles(turn * math.pi / 3, 0, 0),
				DARK,
				Enum.Material.Metal
			)
			spin(tooth, pivot, if k == 1 then -4 else 4)
		end
	end
	-- Hazard stripes on the crusher's mouths.
	for _, dz in { -5.05, 5.05 } do
		for i = -3, 3 do
			add(
				parent,
				"CrusherStripe",
				Vector3.new(1.1, 1.9, 0.12),
				at * CFrame.new(i * 2, 10.2, dz) * CFrame.Angles(0, 0, math.rad(25)),
				if i % 2 == 0 then YELLOW else Color3.fromRGB(30, 30, 30),
				Enum.Material.SmoothPlastic
			)
		end
	end
	local dust = add(
		parent,
		"CrusherDust",
		Vector3.new(4, 0.4, 4),
		at * CFrame.new(0, 4, 0),
		DARK,
		Enum.Material.SmoothPlastic,
		{ Transparency = 1 }
	)
	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "Sparks"
	sparks.Texture = "rbxasset://textures/particles/fire_sparks_main.dds"
	sparks.Color = ColorSequence.new(ORE)
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new(0.35, 0)
	sparks.Lifetime = NumberRange.new(0.3, 0.6)
	sparks.Rate = 14
	sparks.Speed = NumberRange.new(4, 9)
	sparks.SpreadAngle = Vector2.new(60, 60)
	sparks.Acceleration = Vector3.new(0, -25, 0)
	sparks.Enabled = false
	sparks.Parent = dust
	onlyWhileWorking(sparks)

	machineSign(parent, base, Layout.CrusherZ, 15.6, "CRUSHER", Config.Upgrades.RefinerySpeed.Color)
	buildConsoles(parent, base, Layout.CrusherZ, "RefinerySpeed")
end

local function sparkle(parent: BasePart, name: string, color: Color3, rate: number, rise: number)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = name
	emitter.Texture = "rbxasset://textures/particles/fire_sparks_main.dds"
	emitter.Color = ColorSequence.new(color)
	emitter.LightEmission = 1
	emitter.Size = NumberSequence.new(0.4, 0)
	emitter.Lifetime = NumberRange.new(0.5, 1.1)
	emitter.Rate = rate
	emitter.Speed = NumberRange.new(2, 5)
	emitter.SpreadAngle = Vector2.new(50, 50)
	emitter.Acceleration = Vector3.new(0, rise, 0)
	emitter.Enabled = false
	emitter.Parent = parent
	onlyWhileWorking(emitter)
end

local function buildSmelter(parent: Instance, base: CFrame)
	local at = base * CFrame.new(0, 0, Layout.SmelterZ)
	local brick = Color3.fromRGB(128, 66, 54)
	machineHousing(parent, at, 9, 8.6, brick)
	add(
		parent,
		"SmelterTop",
		Vector3.new(15.4, 2.6, 9.6),
		at * CFrame.new(0, 9.9, 0),
		brick,
		Enum.Material.Brick,
		SOLID
	)
	add(parent, "SmelterCap", Vector3.new(16, 0.7, 10.2), at * CFrame.new(0, 11.5, 0), DARK, Enum.Material.Metal, SOLID)
	-- Hot mouths at both ends of the tunnel.
	for _, dz in { -4.7, 4.7 } do
		add(parent, "SmelterLip", Vector3.new(8.4, 0.8, 0.6), at * CFrame.new(0, 8.4, dz), DARK, Enum.Material.Metal)
		add(
			parent,
			"SmelterGlow",
			Vector3.new(7.4, 0.35, 0.5),
			at * CFrame.new(0, 7.8, dz),
			WORK_OFF,
			Enum.Material.Neon
		)
	end
	-- Furnace doors facing each walkway, clear of the console in front.
	for _, side in { -1, 1 } do
		local door = at * CFrame.new(side * 7.5, 6, 0)
		add(parent, "FurnaceRim", Vector3.new(0.5, 4, 4), door, DARK, Enum.Material.Metal, CYLINDER)
		add(parent, "SmelterGlow", Vector3.new(0.7, 3, 3), door, WORK_OFF, Enum.Material.Neon, CYLINDER)
		for i = -1, 1 do
			add(
				parent,
				"FurnaceGrate",
				Vector3.new(0.9, 3.2, 0.25),
				door * CFrame.new(0, 0, i * 0.9),
				DARK,
				Enum.Material.Metal
			)
		end
	end
	-- Crucible of molten metal on top.
	add(
		parent,
		"Crucible",
		Vector3.new(2.6, 5, 5),
		at * CFrame.new(0, 13.1, 0) * UPRIGHT,
		STEEL,
		Enum.Material.Metal,
		CYLINDER
	)
	add(
		parent,
		"CrucibleRim",
		Vector3.new(0.5, 5.6, 5.6),
		at * CFrame.new(0, 14.3, 0) * UPRIGHT,
		DARK,
		Enum.Material.Metal,
		CYLINDER
	)
	local melt = add(
		parent,
		"SmelterGlow",
		Vector3.new(0.3, 4.6, 4.6),
		at * CFrame.new(0, 14.5, 0) * UPRIGHT,
		WORK_OFF,
		Enum.Material.Neon,
		CYLINDER
	)
	sparkle(melt, "Embers", Color3.fromRGB(255, 170, 70), 10, 3)
	local heart = add(
		parent,
		"SmelterHeart",
		Vector3.new(1, 1, 1),
		at * CFrame.new(0, 6.5, 0),
		DARK,
		Enum.Material.SmoothPlastic,
		{ Transparency = 1 }
	)
	local glow = Instance.new("PointLight")
	glow.Name = "FurnaceLight"
	glow.Color = Color3.fromRGB(255, 130, 60)
	glow.Range = 18
	glow.Brightness = 2
	glow.Enabled = false
	glow.Parent = heart
	onlyWhileWorking(glow)

	machineSign(parent, base, Layout.SmelterZ, 17.2, "SMELTER", Config.Upgrades.Smelter.Color)
	buildConsoles(parent, base, Layout.SmelterZ, "Smelter")
end

local function buildPolisher(parent: Instance, base: CFrame)
	local at = base * CFrame.new(0, 0, Layout.PolisherZ)
	local color = Config.Upgrades.Polisher.Color
	machineHousing(parent, at, 7.5, 7.6, Color3.fromRGB(196, 204, 216))
	add(
		parent,
		"PolisherTop",
		Vector3.new(15.4, 1.6, 8.2),
		at * CFrame.new(0, 8.4, 0),
		Color3.fromRGB(70, 110, 124),
		Enum.Material.Metal,
		SOLID
	)
	add(parent, "PolisherTrim", Vector3.new(15.6, 0.3, 8.4), at * CFrame.new(0, 7.5, 0), color, Enum.Material.Neon)
	-- Two spinning brushes hang over the belt.
	for k, dz in { -2, 2 } do
		add(parent, "BrushShaft", Vector3.new(0.7, 1.6, 0.7), at * CFrame.new(0, 7, dz), DARK, Enum.Material.Metal)
		local pivot = at * CFrame.new(0, 5.9, dz) * UPRIGHT
		add(parent, "BrushPlate", Vector3.new(0.4, 3.4, 3.4), pivot, PALE, Enum.Material.Metal, CYLINDER)
		for turn = 0, 1 do
			local brush = add(
				parent,
				"Brush",
				Vector3.new(0.9, 3.6, 0.8),
				pivot * CFrame.new(-0.5, 0, 0) * CFrame.Angles(turn * math.pi / 2, 0, 0),
				color,
				Enum.Material.Fabric
			)
			spin(brush, pivot, if k == 1 then -10 else 10)
		end
	end
	-- Water tanks on top, one on each side.
	for _, side in { -1, 1 } do
		local tank = at * CFrame.new(side * 5.6, 11, 0) * UPRIGHT
		add(
			parent,
			"WaterTank",
			Vector3.new(3.4, 3.4, 3.4),
			tank,
			Color3.fromRGB(150, 225, 245),
			Enum.Material.Glass,
			{ Shape = Enum.PartType.Cylinder, Transparency = 0.5 }
		)
		add(parent, "Water", Vector3.new(2.4, 3, 3), tank * CFrame.new(-0.4, 0, 0), color, Enum.Material.Neon, CYLINDER)
		add(
			parent,
			"TankLid",
			Vector3.new(0.4, 3.8, 3.8),
			tank * CFrame.new(1.8, 0, 0),
			DARK,
			Enum.Material.Metal,
			CYLINDER
		)
	end
	local mist = add(
		parent,
		"PolisherMist",
		Vector3.new(4, 0.4, 5),
		at * CFrame.new(0, 4, 0),
		DARK,
		Enum.Material.SmoothPlastic,
		{ Transparency = 1 }
	)
	sparkle(mist, "Glitter", color, 12, 0)

	machineSign(parent, base, Layout.PolisherZ, 15, "POLISHER", color)
	buildConsoles(parent, base, Layout.PolisherZ, "Polisher")
end

local function buildScreen(parent: Instance, base: CFrame)
	local screen = add(
		parent,
		"Screen",
		Vector3.new(18, 6.5, 0.6),
		base * CFrame.new(0, 15.6, Layout.VaultZ),
		Color3.fromRGB(15, 15, 22),
		Enum.Material.SmoothPlastic
	)
	add(parent, "ScreenFrame", Vector3.new(19, 7.5, 0.4), screen.CFrame, ORANGE, Enum.Material.Metal)
	for _, x in { -7, 7 } do
		add(
			parent,
			"ScreenHanger",
			Vector3.new(0.4, 4.5, 0.4),
			screen.CFrame * CFrame.new(x, 5.4, 0),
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

local function buildVault(plot: Model, parent: Instance, base: CFrame, trim: Color3)
	local at = base * CFrame.new(0, 0, Layout.VaultZ)
	local vault = add(
		plot,
		"CoinVault",
		Vector3.new(14, 9, 7),
		at * CFrame.new(0, 4.6, 0),
		Color3.fromRGB(96, 100, 118),
		Enum.Material.Metal,
		SOLID
	)
	for _, y in { 0.5, 9.2 } do
		add(
			parent,
			"VaultBand",
			Vector3.new(14.8, 0.9, 7.8),
			at * CFrame.new(0, y, 0),
			DARK,
			Enum.Material.Metal,
			SOLID
		)
	end
	-- The mouth where the belt ends.
	add(
		parent,
		"VaultMouth",
		Vector3.new(6.4, 3.6, 0.3),
		vault.CFrame * CFrame.new(0, 0.2, 3.5),
		Color3.fromRGB(12, 12, 16),
		Enum.Material.SmoothPlastic
	)
	for _, side in { -1, 1 } do
		add(
			parent,
			"VaultMouthFrame",
			Vector3.new(0.6, 4.4, 0.8),
			vault.CFrame * CFrame.new(side * 3.5, 0.2, 3.6),
			YELLOW,
			Enum.Material.Metal
		)
	end
	add(
		parent,
		"VaultMouthFrame",
		Vector3.new(7.6, 0.6, 0.8),
		vault.CFrame * CFrame.new(0, 2.3, 3.6),
		YELLOW,
		Enum.Material.Metal
	)
	-- Round safe door on the front, with a wheel and bolts.
	local door = vault.CFrame * CFrame.new(0, 0, -3.7) * CFrame.Angles(0, math.rad(90), 0)
	add(parent, "VaultDoorRim", Vector3.new(0.6, 7.6, 7.6), door, DARK, Enum.Material.Metal, CYLINDER)
	add(
		parent,
		"VaultDoor",
		Vector3.new(0.9, 6.6, 6.6),
		door,
		Color3.fromRGB(235, 185, 70),
		Enum.Material.Metal,
		CYLINDER
	)
	add(parent, "VaultHub", Vector3.new(1.6, 1.4, 1.4), door, DARK, Enum.Material.Metal, CYLINDER)
	for turn = 0, 2 do
		add(
			parent,
			"VaultSpoke",
			Vector3.new(0.35, 4, 0.35),
			door * CFrame.new(0.6, 0, 0) * CFrame.Angles(turn * math.pi / 3, 0, 0),
			DARK,
			Enum.Material.Metal
		)
	end
	for i = 1, 8 do
		add(
			parent,
			"VaultBolt",
			Vector3.new(0.5, 0.6, 0.6),
			door * CFrame.Angles(i * math.pi / 4, 0, 0) * CFrame.new(0.25, 2.8, 0),
			PALE,
			Enum.Material.Metal,
			CYLINDER
		)
	end
	-- Coin stacks in front of the vault.
	local random = Random.new(11)
	for i = 1, 12 do
		local side = if i % 2 == 0 then -1 else 1
		local height = random:NextNumber(0.6, 2.4)
		add(
			parent,
			"CoinStack",
			Vector3.new(height, 1.3, 1.3),
			at
				* CFrame.new(side * random:NextNumber(4.6, 7), height / 2 + 0.15, -4.6 - random:NextNumber(0, 2))
				* UPRIGHT,
			Color3.fromRGB(255, 205, 70),
			Enum.Material.Metal,
			CYLINDER
		)
	end
	-- Lights up while coins come in.
	local lamp = add(
		parent,
		"WorkLamp",
		Vector3.new(12, 0.5, 0.3),
		vault.CFrame * CFrame.new(0, 3.9, -3.6),
		WORK_OFF,
		Enum.Material.Neon
	)
	lamp:SetAttribute("WorkColor", YELLOW)
	WorldParts.light(lamp, trim, 14, 0.8)
end

-- Extras ------------------------------------------------------------------------------

-- A raised walkway along the right wall with a ladder, for a view of the belt.
local function buildCatwalk(parent: Instance, base: CFrame)
	local x = 23.4
	local y = 11
	local from, to = -29, 9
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
	for z = from, to, 9.5 do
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
	ladder.Size = Vector3.new(2, 14, 2)
	ladder.CFrame = base * CFrame.new(x, 7, to + 1.2)
	ladder.Color = YELLOW
	ladder.Material = Enum.Material.Metal
	ladder.Parent = parent
end

-- A desk with monitors in the front left corner.
local function buildControlDesk(parent: Instance, base: CFrame, trim: Color3)
	local at = base * CFrame.new(-23.5, 0, -22) * CFrame.Angles(0, math.rad(-90), 0)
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

local function buildChimney(parent: Instance, base: CFrame, trim: Color3)
	local x, z = -31.5, 26
	local height = 34
	local chimney = add(
		parent,
		"Chimney",
		Vector3.new(height, 4, 4),
		base * CFrame.new(x, height / 2, z) * UPRIGHT,
		Color3.fromRGB(110, 78, 66),
		Enum.Material.Brick,
		SOLID_CYLINDER
	)
	add(parent, "ChimneyFoot", Vector3.new(6, 3, 6), base * CFrame.new(x, 1.5, z), DARK, Enum.Material.Concrete, SOLID)
	for _, y in { 12, 24, height - 0.6 } do
		add(
			parent,
			"ChimneyBand",
			Vector3.new(0.7, 4.5, 4.5),
			base * CFrame.new(x, y, z) * UPRIGHT,
			if y > 30 then trim else DARK,
			if y > 30 then Enum.Material.Neon else Enum.Material.Metal,
			CYLINDER
		)
	end
	-- Smoke has to come from the top, not the middle of the stack.
	local top = add(
		parent,
		"ChimneyTop",
		Vector3.new(2, 0.4, 2),
		chimney.CFrame * CFrame.new(height / 2, 0, 0) * UPRIGHT:Inverse(),
		DARK,
		Enum.Material.SmoothPlastic
	)
	smokeAt(top, "Smoke", Color3.fromRGB(200, 190, 210), 5, 8)
	add(
		parent,
		"ChimneyDuct",
		Vector3.new(6, 2.2, 2.2),
		base * CFrame.new(x + 3.5, 17.6, z),
		PALE,
		Enum.Material.Metal,
		CYLINDER
	)
end

-- Machinery that grows with levels ---------------------------------------------------

local function buildSilos(parent: Instance, base: CFrame, level: number)
	local color = Config.Upgrades.RefineryStorage.Color
	-- One silo per level above 1, along both walls near the intake.
	local spots = {
		Vector3.new(-23.4, 0, 39.5),
		Vector3.new(23.4, 0, 39.5),
		Vector3.new(-23.4, 0, 31.5),
		Vector3.new(23.4, 0, 31.5),
		Vector3.new(-23.4, 0, 23.5),
	}
	for i = 1, math.min(level - 1, #spots) do
		local at = base * CFrame.new(spots[i])
		add(
			parent,
			"Silo",
			Vector3.new(11, 6.4, 6.4),
			at * CFrame.new(0, 6.7, 0) * UPRIGHT,
			PALE,
			Enum.Material.Metal,
			SOLID_CYLINDER
		)
		add(
			parent,
			"SiloBase",
			Vector3.new(1.2, 7, 7),
			at * CFrame.new(0, 0.7, 0) * UPRIGHT,
			DARK,
			Enum.Material.Metal,
			SOLID_CYLINDER
		)
		for _, y in { 3.4, 10 } do
			add(
				parent,
				"SiloBand",
				Vector3.new(0.5, 6.7, 6.7),
				at * CFrame.new(0, y, 0) * UPRIGHT,
				color,
				Enum.Material.Neon,
				CYLINDER
			)
		end
		add(
			parent,
			"SiloCap",
			Vector3.new(0.8, 5, 5),
			at * CFrame.new(0, 12.6, 0) * UPRIGHT,
			STEEL,
			Enum.Material.DiamondPlate,
			CYLINDER
		)
		-- Glowing ore window facing the walkway.
		local inward = if spots[i].X < 0 then 1 else -1
		add(
			parent,
			"SiloWindow",
			Vector3.new(0.4, 5, 1.2),
			at * CFrame.new(inward * 3.1, 6.7, 0),
			ORE,
			Enum.Material.Neon
		)
	end
	-- Overhead feed pipes, once there is a silo to feed.
	for _, side in { -1, 1 } do
		if level >= (if side < 0 then 2 else 3) then
			add(
				parent,
				"SiloPipe",
				Vector3.new(18, 1.1, 1.1),
				base * CFrame.new(side * 14.2, 13.4, Layout.HopperZ + 3.4),
				color,
				Enum.Material.Metal,
				CYLINDER
			)
		end
	end
end

local function buildTurbines(parent: Instance, base: CFrame, level: number)
	local color = Config.Upgrades.RefinerySpeed.Color
	-- One engine per level above 1, in two rows on top of the crusher.
	for i = 1, level - 1 do
		local column = (i - 1) % 4
		local row = math.floor((i - 1) / 4)
		local at = base * CFrame.new(-5.4 + column * 3.6, 12.5, Layout.CrusherZ + (if row == 0 then 2.6 else -2.6))
		add(parent, "Engine", Vector3.new(2.8, 2.2, 3.4), at, DARK, Enum.Material.Metal)
		add(parent, "EngineGlow", Vector3.new(2.9, 0.4, 2.6), at * CFrame.new(0, -0.5, 0), color, Enum.Material.Neon)
		-- A fan on the outer face, turning around the Z axis.
		local out = if row == 0 then 1 else -1
		local pivot = at * CFrame.new(0, 0, out * 1.85) * CFrame.Angles(0, math.rad(90), 0)
		for turn = 0, 1 do
			local blade = add(
				parent,
				"FanBlade",
				Vector3.new(0.15, 1.9, 0.45),
				pivot * CFrame.Angles(turn * math.pi / 2, 0, 0),
				PALE,
				Enum.Material.Metal
			)
			spin(blade, pivot, 9)
		end
	end
	-- Flywheels on the crusher's sides at higher levels.
	if level >= 4 then
		for _, side in { -1, 1 } do
			local pivot = base * CFrame.new(side * 7.8, 5.6, Layout.CrusherZ + 2.6)
			add(
				parent,
				"Flywheel",
				Vector3.new(0.6, 3.6, 3.6),
				pivot,
				if level >= 7 then color else STEEL,
				if level >= 7 then Enum.Material.Neon else Enum.Material.Metal,
				CYLINDER
			)
			for turn = 0, 1 do
				local spoke = add(
					parent,
					"FlywheelSpoke",
					Vector3.new(0.8, 3.2, 0.4),
					pivot * CFrame.Angles(turn * math.pi / 2, 0, 0),
					YELLOW,
					Enum.Material.Metal
				)
				spin(spoke, pivot, side * 5)
			end
		end
	end
end

-- The furnace burns hotter with each level: dull red, then orange, then near white.
local function smelterHeat(level: number): Color3
	local t = (level - 1) / math.max(1, Upgrades.maxLevel("Smelter") - 1)
	local red = Color3.fromRGB(205, 60, 35)
	local orange = Color3.fromRGB(255, 150, 45)
	local white = Color3.fromRGB(255, 236, 170)
	return if t < 0.5 then red:Lerp(orange, t * 2) else orange:Lerp(white, t * 2 - 1)
end

local function buildBurners(parent: Instance, base: CFrame, level: number)
	local heat = smelterHeat(level)
	-- One burner stack per level above 1, along the back and front of the roof.
	for i = 1, level - 1 do
		local column = (i - 1) % 3
		local dz = if i <= 3 then 3.2 else -3.2
		-- The middle slot is the crucible, so stacks sit to its sides.
		local x = ({ -6.2, 6.2, -4 })[column + 1] * (if i > 3 then -1 else 1)
		local at = base * CFrame.new(x, 13, Layout.SmelterZ + dz)
		add(parent, "Burner", Vector3.new(2.6, 1.5, 1.5), at * UPRIGHT, PALE, Enum.Material.Metal, CYLINDER)
		add(
			parent,
			"BurnerCollar",
			Vector3.new(0.4, 1.9, 1.9),
			at * CFrame.new(0, 1.3, 0) * UPRIGHT,
			DARK,
			Enum.Material.Metal,
			CYLINDER
		)
		local flame = add(
			parent,
			"BurnerFlame",
			Vector3.new(0.6, 1.2, 1.2),
			at * CFrame.new(0, 1.7, 0) * UPRIGHT,
			WORK_OFF,
			Enum.Material.Neon,
			CYLINDER
		)
		flame:SetAttribute("WorkColor", heat)
	end
	-- Gold trim for a high-level smelter.
	if level >= 5 then
		for _, dz in { -4.95, 4.95 } do
			add(
				parent,
				"SmelterGold",
				Vector3.new(15.8, 0.5, 0.3),
				base * CFrame.new(0, 10.8, Layout.SmelterZ + dz),
				Color3.fromRGB(255, 205, 70),
				Enum.Material.Metal
			)
		end
	end
end

local function buildCrystals(parent: Instance, base: CFrame, level: number)
	local color = Config.Upgrades.Polisher.Color
	-- One turning crystal per level above 1, on a rack over the polisher.
	local count = level - 1
	for i = 1, count do
		local x = (i - (count + 1) / 2) * 1.8
		local size = 0.9 + level * 0.08
		local at = base * CFrame.new(x, 11, Layout.PolisherZ)
		add(parent, "CrystalStand", Vector3.new(1.2, 1, 1.2), at * CFrame.new(0, -1.4, 0), DARK, Enum.Material.Metal)
		-- Spinners turn around their pivot's X axis, so point that axis up.
		local pivot = at * UPRIGHT
		local crystal = add(
			parent,
			"Crystal",
			Vector3.new(size, size, size),
			at * CFrame.Angles(math.rad(45), 0, math.rad(35)),
			color:Lerp(Color3.new(1, 1, 1), (i - 1) * 0.08),
			Enum.Material.Neon
		)
		spin(crystal, pivot, 2)
	end
end

-- Switches smoke, sparks, lights and work-lamp colors in a folder on or off.
local function applyWorking(container: Instance, working: boolean)
	for _, child in container:GetDescendants() do
		if child:GetAttribute("WhileWorking") == true then
			if child:IsA("Smoke") or child:IsA("ParticleEmitter") or child:IsA("PointLight") then
				child.Enabled = working
			end
		end
		local workColor = child:GetAttribute("WorkColor")
		if child:IsA("BasePart") and typeof(workColor) == "Color3" then
			child.Color = if working then workColor else WORK_OFF
		end
	end
end

-- Public ---------------------------------------------------------------------------

function RefineryBuilder.build(plot: Model, floor: BasePart, trim: Color3)
	local base = Layout.base(floor)
	-- A Folder, not a Model, so the plot stays the nearest Model of every part.
	local factory = Instance.new("Folder")
	factory.Name = "Factory"

	buildHall(factory, base, trim)
	buildSigns(factory, base, trim)
	buildDropPad(plot, factory, base)
	buildBelt(factory, base, trim)
	buildHopper(factory, base)
	buildCrusher(factory, base)
	buildSmelter(factory, base)
	buildPolisher(factory, base)
	buildVault(plot, factory, base, trim)
	buildScreen(factory, base)
	buildCatwalk(factory, base)
	buildControlDesk(factory, base, trim)
	buildChimney(factory, base, trim)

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
		buildSilos(machines, base, Upgrades.levelOf(levels, "RefineryStorage"))
		buildTurbines(machines, base, Upgrades.levelOf(levels, "RefinerySpeed"))
		buildBurners(machines, base, Upgrades.levelOf(levels, "Smelter"))
		buildCrystals(machines, base, Upgrades.levelOf(levels, "Polisher"))
		machines.Parent = plot
	end

	-- Clients turn ingots into gems on the belt once the Polisher is bought.
	plot:SetAttribute("PolisherLevel", if levels then Upgrades.levelOf(levels, "Polisher") else 1)
	local heat = smelterHeat(if levels then Upgrades.levelOf(levels, "Smelter") else 1)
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
