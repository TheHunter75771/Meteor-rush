--!strict
--[[
	DroneBay: the landing pads where drones rest, and the control board that upgrades them.

	It is a deck of its own on the ground beside the plot, around the corner from the back
	gate, facing away from the warehouse. Nothing of it is
	there until the owner has bought a drone: before that there is only a step-on button,
	and before the rebirth that unlocks the first drone not even that. Every drone bought
	adds its landing pad. The board has a row of lights for each upgrade, one per level.
	DroneService sells the drones and upgrades, and DroneBayController opens the window.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Drones = require(ReplicatedStorage.Shared.Drones)
local Layout = require(ReplicatedStorage.Shared.RefineryLayout)
local ButtonBuilder = require(script.Parent.ButtonBuilder)
local WorldParts = require(script.Parent.WorldParts)

local DroneBay = {}

DroneBay.PROMPT = "DroneBayPrompt"

local add = WorldParts.detail

local METAL = Enum.Material.Metal
local PAINT = Enum.Material.SmoothPlastic
local NEON = Enum.Material.Neon
local DIAMOND = Enum.Material.DiamondPlate
local CYLINDER = Enum.PartType.Cylinder

local STEEL = Color3.fromRGB(62, 66, 74)
local DARK = Color3.fromRGB(36, 39, 46)
local PALE = Color3.fromRGB(150, 155, 164)
local WHITE = Color3.fromRGB(232, 236, 242)
local SCREEN = Color3.fromRGB(14, 18, 26)
local GLOW = Color3.fromRGB(80, 220, 255)
local HAZARD = Color3.fromRGB(255, 190, 40)
local UNLIT = Color3.fromRGB(40, 50, 62)

-- The color of each upgrade, here and in the window.
DroneBay.Colors = {
	Drill = Color3.fromRGB(255, 140, 60),
	Scanner = Color3.fromRGB(190, 120, 255),
	Battery = Color3.fromRGB(110, 235, 120),
} :: { [string]: Color3 }

local GROUND = -0.95 -- the ground beside a plot, from the plot's zero point
local FLAT = CFrame.Angles(0, 0, math.rad(90)) -- lays a cylinder on its end

-- A landing pad: a drum with a ring of light.
local function buildPad(bay: Folder, pad: CFrame)
	local top = Layout.DronePadTop
	add(bay, "Pad", Vector3.new(top - 0.1, 5.8, 5.8), pad * CFrame.new(0, (top - 0.1) / 2, 0) * FLAT, STEEL, METAL, {
		Shape = CYLINDER,
		Solid = true,
	})
	add(bay, "PadGlow", Vector3.new(0.1, 5.2, 5.2), pad * CFrame.new(0, top - 0.1, 0) * FLAT, GLOW, NEON, {
		Shape = CYLINDER,
	})
	add(bay, "PadTop", Vector3.new(0.14, 4.8, 4.8), pad * CFrame.new(0, top - 0.08, 0) * FLAT, DARK, METAL, {
		Shape = CYLINDER,
	})
	for turn = 45, 315, 90 do
		local around = pad * CFrame.Angles(0, math.rad(turn), 0)
		add(bay, "PadMark", Vector3.new(0.3, 0.06, 1.1), around * CFrame.new(0, top, -1.65), HAZARD, PAINT)
		add(bay, "PadFoot", Vector3.new(0.9, 0.4, 0.7), around * CFrame.new(0, 0.2, -2.95), PALE, METAL)
	end
	-- The H of a landing pad.
	for _, x in { -0.62, 0.62 } do
		add(bay, "PadLetter", Vector3.new(0.3, 0.06, 1.7), pad * CFrame.new(x, top, 0), WHITE, PAINT)
	end
	add(bay, "PadLetter", Vector3.new(1, 0.06, 0.3), pad * CFrame.new(0, top, 0), WHITE, PAINT)
	-- Four lamps around the edge.
	for turn = 0, 270, 90 do
		local lamp = pad * CFrame.Angles(0, math.rad(turn), 0) * CFrame.new(0, top - 0.05, -2.72)
		add(bay, "PadLamp", Vector3.new(0.3, 0.26, 0.22), lamp, GLOW, NEON)
	end
end

-- A post between two pads that charges the drones on both. `index` is the first of the two.
local function buildCharger(bay: Folder, base: CFrame, index: number)
	local first, second =
		Layout.dronePad(index, Config.Drones.MaxCount), Layout.dronePad(index + 1, Config.Drones.MaxCount)
	local foot = base * first:Lerp(second, 0.5) * CFrame.new(0, 0, 2.5)
	add(bay, "Charger", Vector3.new(0.8, 2.6, 0.7), foot * CFrame.new(0, 1.3, 0), STEEL, METAL, { Solid = true })
	add(bay, "ChargerCap", Vector3.new(1, 0.25, 0.9), foot * CFrame.new(0, 2.7, 0), HAZARD, PAINT)
	add(bay, "ChargerFace", Vector3.new(0.5, 0.9, 0.06), foot * CFrame.new(0, 1.8, -0.36), DARK, PAINT)
	for i = 0, 2 do
		local bar = foot * CFrame.new(0, 1.5 + i * 0.28, -0.4)
		add(bay, "ChargerBar", Vector3.new(0.36, 0.16, 0.05), bar, DroneBay.Colors.Battery, NEON)
	end
	for _, side in { -1, 1 } do
		local cable = foot * CFrame.new(side * 0.8, 0.12, -0.4) * CFrame.Angles(0, math.rad(side * 24), 0)
		add(bay, "ChargerCable", Vector3.new(1.3, 0.16, 0.16), cable, DARK, PAINT)
	end
end

-- The deck everything stands on. `at` is the middle of the bay, on top of the deck.
local function buildDeck(bay: Folder, at: CFrame)
	local length, depth = Layout.DroneDeck.Length, Layout.DroneDeck.Depth
	local middle = at * CFrame.new(0, 0, 4.6 - depth / 2)
	add(bay, "DroneDeck", Vector3.new(length, 1, depth), middle * CFrame.new(0, -0.5, 0), STEEL, DIAMOND, {
		Solid = true,
	})
	-- A striped edge on the three open sides.
	local front, side = -depth / 2 + 0.25, length / 2 - 0.25
	for i = 0, 15 do
		local x = (i - 7.5) * length / 16
		local color = if i % 2 == 0 then HAZARD else DARK
		add(bay, "DeckEdge", Vector3.new(length / 16, 0.05, 0.5), middle * CFrame.new(x, 0.02, front), color, PAINT)
	end
	for _, turn in { -1, 1 } do
		for i = 0, 5 do
			local z = (i - 2.5) * depth / 6
			local color = if i % 2 == 0 then HAZARD else DARK
			local edge = middle * CFrame.new(turn * side, 0.02, z)
			add(bay, "DeckEdge", Vector3.new(0.5, 0.05, depth / 6), edge, color, PAINT)
		end
		-- A lamp on each outer corner, and one at the back.
		for _, z in { -depth / 2 + 0.7, depth / 2 - 0.7 } do
			local post = middle * CFrame.new(turn * (side - 0.5), 0, z)
			add(bay, "DeckPost", Vector3.new(0.3, 1.5, 0.3), post * CFrame.new(0, 0.75, 0), PALE, METAL)
			add(bay, "DeckLamp", Vector3.new(0.45, 0.4, 0.45), post * CFrame.new(0, 1.7, 0), GLOW, NEON)
		end
	end
end

-- The control board and everything around it.
local function buildBoard(bay: Folder, at: CFrame)
	-- The control board behind it, on two legs.
	local board = at * CFrame.new(0, 4.5, 2.9)
	for _, x in { -2.9, 2.9 } do
		add(bay, "Leg", Vector3.new(0.45, 6.6, 0.5), at * CFrame.new(x, 3.3, 2.95), STEEL, METAL, { Solid = true })
		add(bay, "Foot", Vector3.new(0.9, 0.3, 1.3), at * CFrame.new(x, 0.15, 2.8), DARK, METAL)
	end
	add(bay, "Board", Vector3.new(5.6, 3.9, 0.35), board, DARK, METAL, { Solid = true, Shadow = true })
	for _, y in { -2, 2 } do
		add(bay, "BoardTrim", Vector3.new(5.7, 0.16, 0.45), board * CFrame.new(0, y, 0), GLOW, NEON)
	end
	local screen = add(bay, "BoardScreen", Vector3.new(5.3, 3.6, 0.06), board * CFrame.new(0, 0, -0.19), SCREEN, PAINT)
	local gui = WorldParts.surfaceScreen(screen, "Display", Enum.NormalId.Front)
	gui.PixelsPerStud = 60
	local bold = Enum.Font.FredokaOne
	WorldParts.screenText(
		gui,
		"Title",
		"DRONE BAY",
		UDim2.fromScale(0.05, 0.04),
		UDim2.fromScale(0.9, 0.22),
		GLOW,
		bold
	)
	WorldParts.screenText(gui, "Count", "", UDim2.fromScale(0.05, 0.27), UDim2.fromScale(0.9, 0.13), WHITE, bold)
	for row, id in Drones.UpgradeIds do
		local y = 0.26 + row * 0.185
		local text = Config.Drones.Upgrades[id].DisplayName:upper()
		local name = WorldParts.screenText(
			gui,
			id,
			text,
			UDim2.fromScale(0.05, y),
			UDim2.fromScale(0.4, 0.14),
			DroneBay.Colors[id],
			bold
		)
		name.TextXAlignment = Enum.TextXAlignment.Left
		for level = 1, Drones.maxLevel(id) do
			-- Seen from the front, -X is on the right.
			local light = add(
				bay,
				"Light",
				Vector3.new(0.4, 0.34, 0.08),
				board * CFrame.new(-0.05 - (level - 1) * 0.54, (0.43 - y) * 3.6, -0.24),
				UNLIT,
				PAINT
			)
			light:SetAttribute("Upgrade", id)
			light:SetAttribute("Level", level)
		end
	end

	-- A beacon on top, and a dish that listens for meteors.
	add(bay, "Mast", Vector3.new(0.22, 1.7, 0.22), at * CFrame.new(-2.9, 7.4, 2.95), PALE, METAL)
	local lamp = add(bay, "Lamp", Vector3.one * 0.55, at * CFrame.new(-2.9, 8.4, 2.95), GLOW, NEON, {
		Shape = Enum.PartType.Ball,
	})
	WorldParts.light(lamp, GLOW, 14, 0.8)
	local dish = at * CFrame.new(2.9, 7.2, 2.8) * CFrame.Angles(math.rad(35), math.rad(20), 0)
	add(bay, "DishPost", Vector3.new(0.3, 0.9, 0.3), at * CFrame.new(2.9, 6.9, 2.95), PALE, METAL)
	local faceOut = CFrame.Angles(0, math.rad(90), 0)
	add(bay, "Dish", Vector3.new(0.18, 1.7, 1.7), dish * faceOut, WHITE, PAINT, { Shape = CYLINDER })
	add(bay, "DishRim", Vector3.new(0.1, 1.95, 1.95), dish * CFrame.new(0, 0, 0.08) * faceOut, PALE, METAL, {
		Shape = CYLINDER,
	})
	add(bay, "DishArm", Vector3.new(0.1, 0.1, 0.8), dish * CFrame.new(0, 0, -0.45), STEEL, METAL)
	add(bay, "DishTip", Vector3.one * 0.26, dish * CFrame.new(0, 0, -0.9), HAZARD, NEON, { Shape = Enum.PartType.Ball })

	-- A repair arm over the pad.
	local arm = at * CFrame.new(2.6, 0, 1.6)
	add(bay, "ArmBase", Vector3.new(0.9, 1.1, 1.1), arm * CFrame.new(0, 0.55, 0) * FLAT, HAZARD, PAINT, {
		Shape = CYLINDER,
		Solid = true,
	})
	local lower = arm * CFrame.new(0, 1, 0) * CFrame.Angles(math.rad(-14), 0, math.rad(8))
	add(bay, "ArmLower", Vector3.new(0.38, 2, 0.38), lower * CFrame.new(0, 1, 0), HAZARD, PAINT)
	local elbow = lower * CFrame.new(0, 2, 0)
	add(bay, "ArmJoint", Vector3.new(0.6, 0.6, 0.6), elbow, DARK, METAL, { Shape = CYLINDER })
	local upper = elbow * CFrame.Angles(math.rad(-78), math.rad(0), 0)
	add(bay, "ArmUpper", Vector3.new(0.3, 1.6, 0.3), upper * CFrame.new(0, 0.8, 0), HAZARD, PAINT)
	add(bay, "ArmHand", Vector3.new(0.45, 0.35, 0.45), upper * CFrame.new(0, 1.7, 0), DARK, METAL)
	add(bay, "ArmTip", Vector3.new(0.14, 0.3, 0.14), upper * CFrame.new(0, 2, 0), GLOW, NEON)

	-- Spare batteries on the other side.
	add(bay, "Rack", Vector3.new(1, 1.7, 1.6), at * CFrame.new(-2.7, 0.85, 1.6), STEEL, METAL, { Solid = true })
	for i = 0, 2 do
		local cell = at * CFrame.new(-2.7, 1.95, 1.1 + i * 0.5)
		add(bay, "Cell", Vector3.new(0.5, 0.38, 0.38), cell * FLAT, WHITE, PAINT, { Shape = CYLINDER })
		add(
			bay,
			"CellCap",
			Vector3.new(0.1, 0.4, 0.4),
			cell * CFrame.new(0, 0.2, 0) * FLAT,
			DroneBay.Colors.Battery,
			NEON,
			{
				Shape = CYLINDER,
			}
		)
	end
end

local function center(base: CFrame): CFrame
	return base * Layout.DroneBay
end

-- An empty bay, with only the unseen spot where its owner stands to use it (DroneService
-- needs one that never goes away). `base` is the plot's zero point (see RefineryLayout).
function DroneBay.build(plot: Model, base: CFrame)
	local bay = Instance.new("Folder")
	bay.Name = "DroneBay"
	add(bay, "PromptSpot", Vector3.one, center(base) * CFrame.new(0, 3, 0.4), WHITE, PAINT, {
		Transparency = 1,
		Shadow = false,
	})
	bay.Parent = plot
end

-- Only the owner's device turns this on (DroneBayController).
local function addPrompt(bay: Instance)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = DroneBay.PROMPT
	prompt.ActionText = "Upgrade drones"
	prompt.ObjectText = "Drone Bay"
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.MaxActivationDistance = Config.Village.PromptDistance
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	CollectionService:AddTag(prompt, DroneBay.PROMPT)
	prompt.Parent = bay:FindFirstChild("PromptSpot")
end

-- Adds a part of the bay, or takes it away. A fresh one drops into place
-- (TycoonController).
local function setGroup(bay: Instance, name: string, wanted: boolean, fresh: boolean, fill: (group: Folder) -> ())
	local old = bay:FindFirstChild(name)
	if old and not wanted then
		old:Destroy()
	elseif wanted and old == nil then
		local group = Instance.new("Folder")
		group.Name = name
		fill(group)
		if fresh then
			group:SetAttribute("Fresh", true)
		end
		group.Parent = bay
	end
end

local function light(board: Instance, count: number, levels: Drones.Levels)
	for _, thing in board:GetChildren() do
		local id, level = thing:GetAttribute("Upgrade"), thing:GetAttribute("Level")
		if thing:IsA("BasePart") and typeof(id) == "string" and typeof(level) == "number" then
			local lit = level <= Drones.levelOf(levels, id)
			thing.Color = if lit then DroneBay.Colors[id] else UNLIT
			thing.Material = if lit then NEON else PAINT
		end
	end
	local gui = board:FindFirstChild("Display", true)
	local label = gui and gui:FindFirstChild("Count")
	if label and label:IsA("TextLabel") then
		label.Text = `{count} of {Config.Drones.MaxCount} drones`
	end
end

local showing: { [Model]: string } = {} -- what each bay shows now

-- Shows the drones a player owns, and a button for the next one if `price` is given.
-- 0 drones and no price leaves nothing at all, as on a plot without an owner. `fresh`
-- means one was just bought. Safe to call often: this runs each time a player's Coins
-- change, and only does something when the bay changes.
function DroneBay.show(plot: Model, count: number, levels: Drones.Levels, price: number?, fresh: boolean?)
	local bay, floor = plot:FindFirstChild("DroneBay"), plot:FindFirstChild("Floor")
	if bay == nil or floor == nil or not floor:IsA("BasePart") then
		return
	end
	local wanted = `{count} {price}`
	for _, upgrade in Drones.UpgradeIds do
		wanted ..= ` {Drones.levelOf(levels, upgrade)}`
	end
	if showing[plot] == wanted then
		return
	end
	showing[plot] = wanted

	local base = Layout.base(floor)
	local isNew = fresh == true
	local most = Config.Drones.MaxCount
	local button = bay:FindFirstChild("Button")
	if button then
		button:Destroy()
	end
	for index = 1, most do
		setGroup(bay, "Pad" .. index, index <= count, isNew, function(group)
			buildPad(group, base * Layout.dronePad(index, most))
			if index % 2 == 1 and index < most then
				buildCharger(group, base, index)
			end
		end)
	end
	setGroup(bay, "Station", count > 0, isNew, function(group)
		buildDeck(group, center(base))
		buildBoard(group, center(base))
	end)
	local spot = bay:FindFirstChild("PromptSpot")
	local prompt = spot and spot:FindFirstChild(DroneBay.PROMPT)
	if count > 0 and prompt == nil then
		addPrompt(bay)
	elseif count == 0 and prompt then
		prompt:Destroy()
	end
	local station = bay:FindFirstChild("Station")
	if station then
		light(station, count, levels)
	end
	if price then
		local group = Instance.new("Folder")
		group.Name = "Button"
		local at = base * Layout.dronePad(count + 1, most)
		if count == 0 then
			-- There is no deck yet, so it stands on the ground.
			at *= CFrame.new(0, GROUND - Layout.DroneBay.Y, 0)
			ButtonBuilder.piece(group, at, "Mining drone", price, "Mines meteors for you")
		else
			ButtonBuilder.low(group, at, `Drone {count + 1}`, price, "Mines meteors for you")
		end
		group.Parent = bay
	end
end

-- The plate to step on for the next drone, if one is for sale.
function DroneBay.button(plot: Model): BasePart?
	local bay = plot:FindFirstChild("DroneBay")
	local group = bay and bay:FindFirstChild("Button")
	local plate = group and group:FindFirstChild("Button")
	return if plate and plate:IsA("BasePart") then plate else nil
end

return DroneBay
