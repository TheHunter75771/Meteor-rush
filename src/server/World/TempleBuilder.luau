--!strict
--[[
	TempleBuilder: how the refineries on the planet look (see TempleService).

	A lot is a deck of old Builder stone with a belt across it. What every lot has
	from the start (deck, belt, basin, vault, drop pad, boards) is made once by
	`build`. `refresh` adds and removes what the owner bought, like RefineryBuilder
	does on Earth. A lot nobody owns shows only the bare deck.

	Inside a lot +Z is the front, the belt runs from -X to +X, and y 0 is the deck.
	The places come from Shared/Temple.

	Moving parts carry the tag TempleMove and two attributes for TempleController:
	Move (what it does) and Pivot (the point it moves around).
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Rebirths = require(ReplicatedStorage.Shared.Rebirths)
local Temple = require(ReplicatedStorage.Shared.Temple)
local ButtonBuilder = require(script.Parent.ButtonBuilder)
local PlanetKit = require(script.Parent.PlanetKit)
local WorldParts = require(script.Parent.WorldParts)

local TempleBuilder = {}

local settings = Config.Temple
local M = Enum.Material
local place, solid = PlanetKit.place, PlanetKit.solid
local detail, light = WorldParts.detail, WorldParts.light
local ONE = Vector3.one
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90))
local ABOUT = CFrame.Angles(0, math.pi, 0)

local PALE = Color3.fromRGB(204, 193, 182)
local DUSK = Color3.fromRGB(150, 138, 142)
local DEEP = Color3.fromRGB(96, 87, 100)
local GOLD = Color3.fromRGB(190, 142, 78)
local PURPLE = Color3.fromRGB(112, 80, 152)
local TEAL = Color3.fromRGB(56, 142, 146)
local PINK = Color3.fromRGB(158, 84, 122)
local SCREEN = Color3.fromRGB(24, 17, 44)
local WHITE = Color3.new(1, 1, 1)

local FRESH_TIME = 3 -- seconds something counts as just bought
local DECK = 0.15 -- how far the slabs stand above the deck's solid part

export type State = { Levels: Temple.Levels, Built: Temple.Pieces, Rebirths: number }
export type Status = {
	Owner: string,
	Queue: number,
	OnBelt: number,
	Max: number,
	Rate: number,
	CoinsPerOre: number,
}

local function newFolder(parent: Instance, name: string): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

-- A crystal cluster: a glowing core deep inside colored glass.
local function crystals(folder: Instance, piece: string, at: CFrame, scale: number, color: Color3)
	local core = place(folder, piece, at, Vector3.new(0.42, 0.8, 0.42) * scale, color:Lerp(Color3.new(), 0.3), M.Neon)
	local glass = place(folder, piece, at, ONE * scale, color:Lerp(WHITE, 0.2), M.Glass)
	if core then
		core.CastShadow = false
	end
	if glass then
		glass.Transparency = 0.18
		glass.CastShadow = false
	end
end

-- Marks a part that TempleController moves.
local function moving(part: BasePart?, kind: string, pivot: CFrame)
	if part then
		part:SetAttribute("Move", kind)
		part:SetAttribute("Pivot", pivot)
		CollectionService:AddTag(part, "TempleMove")
	end
end

-- What every lot has ------------------------------------------------------------------

local function board(parent: Instance, name: string, at: CFrame, size: Vector3): SurfaceGui
	for _, side in { -1, 1 } do
		detail(
			parent,
			"BoardPost",
			Vector3.new(0.7, size.Y + 1.6, 0.7),
			at * CFrame.new(side * (size.X / 2 + 0.35), (size.Y + 1.6) / 2, 0),
			DUSK,
			M.Marble,
			{ Solid = true }
		)
	end
	local face =
		detail(parent, name, size, at * CFrame.new(0, size.Y / 2 + 1.2, 0), SCREEN, M.SmoothPlastic, { Solid = true })
	detail(
		parent,
		"BoardTrim",
		Vector3.new(size.X + 1.8, 0.35, size.Z + 0.6),
		at * CFrame.new(0, size.Y + 1.5, 0),
		GOLD,
		M.Metal
	)
	return WorldParts.surfaceScreen(face, "Screen", Enum.NormalId.Back)
end

local function line(gui: SurfaceGui, name: string, y: number, height: number, color: Color3, bold: boolean)
	WorldParts.screenText(
		gui,
		name,
		"",
		UDim2.fromScale(0.05, y),
		UDim2.fromScale(0.9, height),
		color,
		if bold then Enum.Font.FredokaOne else Enum.Font.GothamBold
	)
end

local function buildDeck(site: Folder, base: CFrame)
	place(site, "TempleCurb", base, ONE, DUSK, M.Marble)
	place(site, "TempleSlabs1", base, ONE, PALE, M.Marble)
	place(site, "TempleSlabs2", base, ONE, DUSK:Lerp(PALE, 0.72), M.Marble)
	place(site, "TempleSteps", base, ONE, PALE, M.Marble)
	-- A gentle hidden ramp over the steps.
	local ramp = solid(site, Vector3.new(17.6, 0.4, 7.2), base * CFrame.new(0, -0.95, 26.6) * CFrame.Angles(0.25, 0, 0))
	ramp.Name = "Ramp"
	for i = 0, 15 do -- little lights in the front edge
		local x = -41.25 + i * 5.5
		if math.abs(x) > 9 then
			detail(
				site,
				"EdgeLight",
				Vector3.new(2.2, 0.25, 0.15),
				base * CFrame.new(x, -0.5, 23.55),
				if i % 2 == 0 then TEAL else PINK,
				M.Neon
			)
		end
	end
end

-- What the wind and the years left around the deck: rubble, moss and grass, thickest
-- against the stone. The front stays clear for walking.
local function buildEdges(site: Folder, base: CFrame, index: number)
	local random = Random.new(index * 31)
	local wide, deep = Temple.Size.X / 2, Temple.Size.Z / 2
	for i = 1, 30 do
		local out = random:NextNumber(0.4, 4)
		local spot: CFrame
		if i % 3 == 0 then -- the short sides
			local side = if i % 2 == 0 then 1 else -1
			spot = base * CFrame.new(side * (wide + out), 0, random:NextNumber(-deep, deep))
		elseif i % 3 == 1 then
			spot = base * CFrame.new(random:NextNumber(-wide, wide), 0, -deep - out)
		else
			local side = if i % 2 == 0 then 1 else -1
			spot = base * CFrame.new(side * random:NextNumber(13, wide), 0, deep + out)
		end
		local at = CFrame.new((WorldParts.groundAt(spot.X, spot.Z)))
			* CFrame.Angles(0, random:NextNumber(0, math.pi * 2), 0)
		local green = Color3.fromRGB(112, 142, 98):Lerp(DUSK, random:NextNumber(0, 0.4))
		local size = ONE * random:NextNumber(0.9, 2)
		if i % 5 == 0 then
			local turn = CFrame.Angles(random:NextNumber(-0.4, 0.4), 0, random:NextNumber(-0.4, 0.4))
			place(site, "CrateBox", at * turn, Vector3.new(0.45, 0.28, 0.34) * size.X, PALE:Lerp(DUSK, 0.6), M.Slate)
		elseif i % 5 == 1 then
			place(site, `Tufts{1 + i % 2}`, at, size, green, M.Sand)
		elseif i % 5 == 2 then
			place(site, `Pebbles{1 + i % 2}`, at, size, DUSK, M.Slate)
		else
			place(site, `Moss{1 + i % 2}`, at * CFrame.new(0, -0.1, 0), size, green, M.Sand)
		end
	end
end

local function buildBelt(site: Folder, base: CFrame)
	place(site, "TempleTrough", base, ONE, PALE, M.Marble)
	place(site, "TempleTroughBands", base, ONE, GOLD, M.Metal)
	local length = Temple.BeltTo - Temple.BeltFrom
	local middle = (Temple.BeltTo + Temple.BeltFrom) / 2
	local belt = detail(
		site,
		"Belt",
		Vector3.new(length, 0.5, 4.4),
		base * CFrame.new(middle, Temple.BeltHeight - 0.25, 0),
		Color3.fromRGB(44, 34, 66),
		M.Fabric,
		{ Solid = true, Shadow = false }
	)
	belt.Parent = site
	solid(site, Vector3.new(length, 2.9, 1), base * CFrame.new(middle, 1.45, 2.95))
	solid(site, Vector3.new(length, 2.9, 1), base * CFrame.new(middle, 1.45, -2.95))
	for _, z in { -3.4, 3.4 } do
		detail(site, "BeltLight", Vector3.new(length, 0.16, 0.12), base * CFrame.new(middle, 1.9, z), TEAL, M.Neon)
	end
end

local function buildVault(site: Folder, base: CFrame)
	local at = base * CFrame.new(Temple.VaultX, DECK, 0)
	place(site, "TempleVault", at, ONE, PALE, M.Marble)
	place(site, "TempleDome", at, ONE, Color3.fromRGB(112, 156, 146), M.CorrodedMetal)
	place(site, "TempleDomeRibs", at, ONE, GOLD, M.Metal)
	place(site, "TempleVaultDoor", at, ONE, DEEP, M.Metal)
	detail(site, "VaultLight", ONE * 1.5, at * CFrame.new(0, 12, 0), Color3.fromRGB(255, 217, 138), M.Neon, {
		Shape = Enum.PartType.Ball,
	})
	detail(site, "VaultMouth", Vector3.new(0.3, 3.4, 4.6), at * CFrame.new(-6.35, 3.8, 0), SCREEN, M.SmoothPlastic)
	solid(site, Vector3.new(12.6, 11, 12.6), at * CFrame.new(0, 5.5, 0), true)
end

-- The basin. It gets bands, crystals and light as it is upgraded.
local function buildBasin(site: Folder, base: CFrame)
	local at = base * CFrame.new(Temple.MachineX.Basin, DECK, 0)
	place(site, "TempleBasin", at, ONE, PALE, M.Marble)
	solid(site, Vector3.new(11, 5, 11), at * CFrame.new(0, 2.5, 0), true)
end

local function buildDropPad(lot: Model, site: Folder, base: CFrame)
	local at = base * CFrame.new(Temple.DropSpot) * CFrame.new(0, DECK, 0)
	-- A plain square catches players (StepOn); the round one is what they see.
	local pad = solid(lot, Vector3.new(6.4, 0.3, 6.4), at * CFrame.new(0, 0.1, 0))
	pad.Name = "DropPad"
	pad.CanCollide = false
	detail(site, "PadRing", Vector3.new(0.36, 8, 8), at * CFrame.new(0, 0.1, 0) * UPRIGHT, GOLD, M.Metal, {
		Shape = Enum.PartType.Cylinder,
	})
	local glow =
		detail(site, "PadGlow", Vector3.new(0.4, 6.8, 6.8), at * CFrame.new(0, 0.12, 0) * UPRIGHT, PURPLE, M.Neon, {
			Shape = Enum.PartType.Cylinder,
			Transparency = 0.25,
		})
	light(glow, PURPLE, 14, 1.2)
	WorldParts.worldLabel({
		Adornee = pad,
		Name = "PadLabel",
		Title = "DROP PLANET ORE",
		OffsetY = 6,
		Width = 9,
		Height = 1.6,
		MaxDistance = 90,
		Accent = Color3.fromRGB(214, 170, 255),
	})
end

local function buildBoards(site: Folder, base: CFrame)
	local status = board(site, "StatusBoard", base * CFrame.new(-29, DECK, 8.6), Vector3.new(8.4, 5, 0.4))
	line(status, "Title", 0.05, 0.2, TEAL, true)
	line(status, "Queue", 0.28, 0.15, WHITE, false)
	line(status, "Belt", 0.45, 0.15, WHITE, false)
	line(status, "Speed", 0.62, 0.13, Color3.fromRGB(200, 190, 226), false)
	line(status, "Worth", 0.77, 0.17, Color3.fromRGB(255, 214, 120), true)
	local name = board(site, "NameBoard", base * CFrame.new(34, DECK, 21.6), Vector3.new(11, 2.4, 0.4))
	line(name, "Owner", 0.08, 0.5, WHITE, true)
	line(name, "Kind", 0.6, 0.3, Color3.fromRGB(255, 160, 214), false)
end

-- The lot with this number.
function TempleBuilder.build(parent: Instance, index: number): Model
	local planet = Config.Planet.Center
	local spot = settings.Spots[index]
	local x, z = planet.X + spot.X, planet.Z + spot.Z
	local ground = WorldParts.groundAt(x, z)
	-- The front looks at the middle of the planet.
	local at = Vector3.new(x, ground.Y + 1.7, z)
	local base = CFrame.lookAt(at, at + Vector3.new(spot.X, 0, spot.Z))

	local lot = Instance.new("Model")
	lot.Name = `Temple{index}`
	lot:SetAttribute("Index", index)
	local floor =
		detail(lot, "Floor", Temple.Size, base * CFrame.new(0, -Temple.Size.Y / 2, 0), DEEP, M.Slate, { Solid = true })
	lot.PrimaryPart = floor
	local site = newFolder(lot, "Site")
	buildDeck(site, base)
	buildEdges(site, base, index)
	buildBelt(site, base)
	buildVault(site, base)
	buildBasin(site, base)
	buildDropPad(lot, site, base)
	buildBoards(site, base)
	newFolder(lot, "Building")
	newFolder(lot, "Machines")
	newFolder(lot, "Buttons")
	lot.Parent = parent
	return lot
end

-- Machines ---------------------------------------------------------------------------

type MachineMaker = (folder: Instance, base: CFrame, level: number) -> ()

local MACHINES: { [string]: MachineMaker } = {}

MACHINES.Basin = function(folder: Instance, base: CFrame, level: number)
	local at = base * CFrame.new(Temple.MachineX.Basin, DECK, 0)
	place(folder, "TempleBasinBands", at, ONE, GOLD, M.Metal)
	for i = 1, level + 1 do
		local angle = i * 2.4
		local color = ({ PURPLE, TEAL, PINK })[i % 3 + 1]
		local spot = at * CFrame.new(math.cos(angle) * 2.3, 3.2, math.sin(angle) * 2.3)
		crystals(folder, `Crystals{i % 3 + 1}`, spot * CFrame.Angles(0, angle, 0), 0.16 + 0.02 * level, color)
	end
	local glow =
		detail(folder, "BasinGlow", Vector3.new(0.3, 8.6, 8.6), at * CFrame.new(0, 3.9, 0) * UPRIGHT, PURPLE, M.Neon, {
			Shape = Enum.PartType.Cylinder,
			Transparency = 0.35,
		})
	light(glow, PURPLE, 14 + level * 2, 1)
end

MACHINES.Rollers = function(folder: Instance, base: CFrame, level: number)
	local at = base * CFrame.new(Temple.MachineX.Rollers, DECK, 0)
	place(folder, "TempleCrusher", at, ONE, PALE, M.Marble)
	place(folder, "TempleCrusherBands", at, ONE, GOLD, M.Metal)
	place(folder, "TempleCrusherRunes", at, ONE, PURPLE, M.Neon)
	for i, x in { -2.1, 2.1 } do
		local pivot = at * CFrame.new(x, 5.4, 0)
		local kind = if i == 1 then "RollerA" else "RollerB"
		moving(place(folder, "TempleRoller", pivot, ONE, DEEP, M.Slate), kind, pivot)
		moving(place(folder, "TempleRollerTeeth", pivot, ONE, PURPLE, M.Neon), kind, pivot)
	end
	for i = 1, level - 1 do
		local spot = at * CFrame.new(((i % 2) * 2 - 1) * 1.2, 12.4, -6 + i * 12 / level)
		crystals(folder, `Crystals{i % 3 + 1}`, spot * CFrame.Angles(0, i, 0), 0.34 + 0.04 * i, PURPLE)
	end
	for _, z in { -5, 5 } do
		solid(folder, Vector3.new(9, 12.4, 2.8), at * CFrame.new(0, 6.2, z))
	end
	local lamp = detail(folder, "CrusherGlow", Vector3.new(6, 0.2, 6), at * CFrame.new(0, 10.8, 0), PURPLE, M.Neon)
	light(lamp, PURPLE, 18, 1.3)
end

MACHINES.Ring = function(folder: Instance, base: CFrame, level: number)
	local at = base * CFrame.new(Temple.MachineX.Ring, DECK, 0)
	-- Turned a little toward the visitors, so the ore goes through and it still looks round.
	local ring = at * CFrame.new(0, 10.5, 0) * CFrame.Angles(0, math.rad(32), 0)
	moving(place(folder, "TempleRing1", ring, ONE, PALE, M.Marble), "Ring", ring)
	moving(place(folder, "TempleRing2", ring, ONE, DUSK, M.Marble), "Ring", ring)
	moving(place(folder, "TempleRingRunes", ring, ONE, PINK, M.Neon), "Ring", ring)
	for _, x in { -6.6, 6.6 } do
		local foot = ring * CFrame.new(x, -10.5, 0)
		place(folder, "TempleStand", foot, Vector3.new(0.8, 0.74, 1), DUSK, M.Marble)
		solid(folder, Vector3.new(4.6, 2.6, 3.6), foot * CFrame.new(0, 1.3, 0))
	end
	local size = 0.72 + 0.07 * level
	local star = place(folder, "TempleStar", ring, ONE * size, PINK, M.Neon)
	moving(star, "Star", ring)
	if star then
		light(star, PINK, 22 + level * 2, 1.4)
	end
	for i = 1, math.min(3, level - 1) do -- one more hoop around the star per level
		local lean = ring * CFrame.Angles(0.5 + i * 0.8, i * 1.3, 0)
		moving(
			place(folder, "TempleHalo", lean, ONE * (0.8 + i * 0.13), PINK:Lerp(WHITE, 0.3), M.Neon),
			`Halo{i}`,
			lean
		)
	end
	for i = 4, level - 1 do -- the last levels light the stands
		local foot = ring * CFrame.new(if i == 4 then -7.4 else 7.4, -7.95, 0)
		crystals(folder, "Crystals2", foot, 0.22, PINK)
	end
end

MACHINES.Bell = function(folder: Instance, base: CFrame, level: number)
	local at = base * CFrame.new(Temple.MachineX.Bell, DECK, 0)
	place(folder, "TempleBellFrame", at, ONE, PALE, M.Marble)
	place(folder, "TempleBellFrameBands", at, ONE, GOLD, M.Metal)
	local pivot = at * CFrame.new(0, 12, 0)
	moving(place(folder, "TempleBell", pivot, ONE, GOLD, M.Metal), "Bell", pivot)
	moving(place(folder, "TempleBellBands", pivot, ONE, TEAL, M.Neon), "Bell", pivot)
	local clapper = detail(folder, "Clapper", ONE * 1.3, pivot * CFrame.new(0, -7, 0), TEAL, M.Neon, {
		Shape = Enum.PartType.Ball,
	})
	light(clapper, TEAL, 18, 1.3)
	moving(clapper, "Clapper", pivot)
	for i = 1, level - 1 do
		local spot = at * CFrame.new(0, 13.6, -7 + i * 14 / level)
		crystals(folder, `Crystals{i % 3 + 1}`, spot * CFrame.Angles(0, i * 2, 0), 0.24 + 0.03 * (i % 2), TEAL)
	end
	for _, z in { -5, 5 } do
		solid(folder, Vector3.new(9.6, 8, 2.4), at * CFrame.new(0, 4, z))
	end
end

-- Pieces bought for looks and a bonus ---------------------------------------------------

type PieceMaker = (folder: Instance, base: CFrame) -> ()

local COLUMN_Z = -19
local COLUMNS = 8
local BROKEN = 7 -- the pillar that lost its top
local PIECES: { [string]: PieceMaker } = {}

local function columnX(i: number): number
	return -38.5 + (i - 1) * 11
end

PIECES.Lamps = function(folder: Instance, base: CFrame)
	local spots = {
		Vector2.new(-43, 21.3),
		Vector2.new(-17.5, 21.6),
		Vector2.new(17.5, 21.6),
		Vector2.new(43, 21.3),
		Vector2.new(-43, -21),
		Vector2.new(43, -21),
	}
	for i, spot in spots do
		local at = base * CFrame.new(spot.X, DECK, spot.Y)
		local color = if i % 2 == 0 then TEAL else PINK
		place(folder, "Column2", at, Vector3.new(0.32, 0.5, 0.32), PALE, M.Marble)
		detail(folder, "LampCup", Vector3.new(0.5, 1.7, 1.7), at * CFrame.new(0, 4.5, 0) * UPRIGHT, GOLD, M.Metal, {
			Shape = Enum.PartType.Cylinder,
		})
		crystals(folder, `Crystals{i % 3 + 1}`, at * CFrame.new(0, 4.6, 0), 0.17, color)
		local bulb = detail(folder, "LampLight", ONE * 0.8, at * CFrame.new(0, 5.2, 0), color, M.Neon, {
			Shape = Enum.PartType.Ball,
		})
		light(bulb, color, 20, 1.2)
		solid(folder, Vector3.new(1.3, 5, 1.3), at * CFrame.new(0, 2.5, 0))
	end
end

PIECES.Gate = function(folder: Instance, base: CFrame)
	for _, side in { -1, 1 } do
		local at = base * CFrame.new(side * 7.6, DECK, 22) * (if side < 0 then ABOUT else CFrame.new())
		place(folder, "TempleProng", at, ONE, PALE, M.Marble)
		detail(folder, "GateBall", ONE * 2.2, at * CFrame.new(0.9, 14.7, 0), GOLD, M.Metal, {
			Shape = Enum.PartType.Ball,
			Shadow = true,
		})
		for i = 1, 5 do
			local x = if i == 1 then 1.2 elseif i == 5 then 1.1 else 1.5
			detail(
				folder,
				"GateBand",
				Vector3.new(2.7 - 0.2 * i, 0.24, 2.7 - 0.2 * i),
				at * CFrame.new(x, 2.4 + i * 2, 0),
				PINK,
				M.Neon
			)
		end
		solid(folder, Vector3.new(3.2, 14, 3.2), at * CFrame.new(0.6, 7, 0))
	end
	for i = 1, 4 do -- the strings
		local string = detail(
			folder,
			"GateString",
			Vector3.new(17.6, 0.09, 0.09),
			base * CFrame.new(0, DECK + 7.4 + i * 1.5, 22),
			Color3.fromRGB(255, 190, 224),
			M.Neon
		)
		moving(string, `String{i}`, string.CFrame)
	end
end

PIECES.Garden = function(folder: Instance, base: CFrame)
	for i, spot in { Vector2.new(-40, 19.9), Vector2.new(-22.6, 20), Vector2.new(22.2, 20.2), Vector2.new(41, 13.5) } do
		local at = base * CFrame.new(spot.X, DECK, spot.Y) * CFrame.Angles(0, i, 0)
		place(folder, "TemplePlanter", at, ONE * 0.95, PALE, M.Marble)
		place(folder, "TempleMoss", at, ONE * 0.95, Color3.fromRGB(104, 150, 118), M.Sand)
		crystals(folder, `Crystals{i % 3 + 1}`, at * CFrame.new(0, 1.7, 0), 0.24, if i > 2 then TEAL else PINK)
		solid(folder, Vector3.new(4.8, 2.4, 4.8), at * CFrame.new(0, 1.2, 0), true)
	end
	for i, x in { -33, -11, 11, 33 } do -- wild ones between the pillars
		local at = base * CFrame.new(x, DECK, -20.5)
		crystals(folder, `Crystals{i % 3 + 1}`, at, 0.2, if i % 2 == 0 then PURPLE else TEAL)
	end
end

PIECES.Columns = function(folder: Instance, base: CFrame)
	for i = 1, COLUMNS do
		local at = base * CFrame.new(columnX(i), DECK, COLUMN_Z)
		local broken = i == BROKEN
		place(folder, if broken then "Column2" else "Column1", at, ONE, PALE, M.Marble)
		if broken then
			crystals(folder, "Crystals1", at * CFrame.new(0, 8.4, 0), 0.3, TEAL)
		else
			detail(
				folder,
				"ColumnBand",
				Vector3.new(0.5, 3.6, 3.6),
				at * CFrame.new(0, 13.6, 0) * UPRIGHT,
				GOLD,
				M.Metal,
				{
					Shape = Enum.PartType.Cylinder,
				}
			)
		end
		for k = 1, if broken then 1 else 3 do
			place(
				folder,
				`TempleSign{(i + k) % 4 + 1}`,
				at * CFrame.new(0, 0.4 + k * 3, 1.5),
				Vector3.new(0.5, 0.5, 1),
				TEAL,
				M.Neon
			)
		end
		solid(folder, Vector3.new(3.4, if broken then 9 else 16, 3.4), at * CFrame.new(0, if broken then 4.5 else 8, 0))
	end
end

PIECES.Arches = function(folder: Instance, base: CFrame)
	for i = 1, BROKEN - 2 do
		local at = base * CFrame.new(columnX(i) + 5.5, DECK + 15.7, COLUMN_Z)
		place(folder, "TempleArch", at, ONE, if i % 2 == 0 then DUSK else PALE, M.Marble)
		local key = at * CFrame.new(0, 4.3, 1.5)
		detail(folder, "ArchKey", Vector3.new(0.9, 0.9, 0.3), key * CFrame.Angles(0, 0, math.rad(45)), PINK, M.Neon)
	end
end

PIECES.Banners = function(folder: Instance, base: CFrame)
	local colors = { Color3.fromRGB(122, 63, 208), Color3.fromRGB(31, 159, 156), Color3.fromRGB(216, 71, 143) }
	for i, gap in { 1, 3, 5 } do
		local at = base * CFrame.new(columnX(gap) + 5.5, DECK, COLUMN_Z + 0.4)
		detail(folder, "BannerRod", Vector3.new(8.4, 0.35, 0.35), at * CFrame.new(0, 13.6, 0), GOLD, M.Metal)
		detail(
			folder,
			"Banner",
			Vector3.new(5, 8, 0.2),
			at * CFrame.new(0, 9.5, 0),
			colors[i],
			M.Fabric,
			{ Shadow = true }
		)
		for _, y in { 13.2, 5.6 } do
			detail(folder, "BannerHem", Vector3.new(5.2, 0.4, 0.26), at * CFrame.new(0, y, 0), GOLD, M.Metal)
		end
		place(
			folder,
			`TempleSign{i}`,
			at * CFrame.new(0, 8, 0.2),
			Vector3.new(0.9, 0.9, 1),
			Color3.fromRGB(255, 224, 160),
			M.Neon
		)
	end
end

PIECES.Stones = function(folder: Instance, base: CFrame)
	local spots = {
		Vector3.new(30, 13, -18),
		Vector3.new(34, 17, -20),
		Vector3.new(27, 18, -15),
		Vector3.new(31, 21.5, -18),
		Vector3.new(-41, 15, -8),
		Vector3.new(-36, 19, -13),
		Vector3.new(42, 14, 12),
	}
	for i, spot in spots do
		local at = base * CFrame.new(spot) * CFrame.Angles(i, i * 2, 0)
		local piece = if i % 3 == 0 then "CrateBox" else `FloatRock{i % 2 + 1}`
		local size = if piece == "CrateBox" then 0.6 else 0.22 + (i % 3) * 0.05
		local rock = place(folder, piece, at, ONE * size, if i % 2 == 0 then DUSK else PALE, M.Marble)
		moving(rock, `Float{i}`, at)
	end
end

PIECES.Star = function(folder: Instance, base: CFrame)
	local at = base * CFrame.new(-10, DECK, -12)
	place(folder, "TempleStand", at, Vector3.new(1.1, 1, 1.9), DUSK, M.Marble)
	place(folder, "TempleHalo", at * CFrame.new(0, 3.5, 0), Vector3.new(0.5, 2, 0.5), GOLD, M.Metal)
	solid(folder, Vector3.new(6.6, 3.5, 7), at * CFrame.new(0, 1.75, 0))
	crystals(folder, "HeartCore", at * CFrame.new(0, 3.9, 0), 0.085, TEAL)
	for i = 1, 2 do
		local hoop = at * CFrame.new(0, 8.5, 0) * CFrame.Angles(i * 0.6, 0, i * 0.5)
		moving(place(folder, "TempleHalo", hoop, ONE * (0.55 + i * 0.12), PINK, M.Neon), `Halo{i}`, hoop)
	end
	local glow = detail(folder, "HeartGlow", ONE * 0.6, at * CFrame.new(0, 6, 0), TEAL, M.Neon, {
		Shape = Enum.PartType.Ball,
	})
	light(glow, TEAL, 30, 1.6)
end

-- Showing what is bought ----------------------------------------------------------------

local function refreshButtons(folder: Folder, base: CFrame, state: State?)
	local wanted: { [string]: () -> () } = {}
	local function button(name: string, attribute: string, id: string, fill: (group: Instance) -> ())
		wanted[name] = function()
			local group = newFolder(folder, name)
			group:SetAttribute(attribute, id)
			fill(group)
		end
	end
	if state then
		local rebirths = state.Rebirths
		for id, machine in settings.Machines do
			if Temple.isUnlocked(state.Levels, id) then
				local level = Temple.levelOf(state.Levels, id)
				local nextLevel = machine.Levels[level + 1]
				button(`{id}_{level}_{rebirths}`, "MachineId", id, function(group)
					local at = base * CFrame.new(Temple.MachineX[id], DECK, Temple.BoardZ) * ABOUT
					local speed = if id == "Rollers" then Rebirths.speed(rebirths) else 1
					ButtonBuilder.machine(group, at, Temple.ButtonReach, {
						Title = machine.DisplayName,
						Color = machine.Color,
						Level = level,
						MaxLevel = #machine.Levels,
						Now = Temple.describe(id, level, speed),
						Next = if nextLevel then Temple.describe(id, level + 1, speed) else nil,
						Price = if nextLevel then Rebirths.price(nextLevel.Price, rebirths) else nil,
						Scale = 0.7,
					})
				end)
			end
		end
		for i, piece in Temple.available(state.Built) do
			button(`{piece.Id}_{i}_{rebirths}`, "PieceId", piece.Id, function(group)
				local spot = Temple.PieceSpots[i]
				local at = base * CFrame.new(spot.X, DECK, spot.Y) * ABOUT
				local price = Rebirths.price(piece.Price, rebirths)
				ButtonBuilder.piece(group, at, piece.DisplayName, price, `+{settings.BonusPerPiece}% Coins`)
			end)
		end
	end
	for _, group in folder:GetChildren() do
		if wanted[group.Name] then
			wanted[group.Name] = nil
		else
			group:Destroy()
		end
	end
	for _, make in wanted do
		make()
	end
end

-- Makes the lot show what its owner has. No state means nobody owns it. What was just
-- `bought` drops into place (TycoonController).
function TempleBuilder.refresh(lot: Model, state: State?, bought: string?)
	local floor = lot.PrimaryPart
	assert(floor, "A lot has no floor")
	local base = floor.CFrame * CFrame.new(0, Temple.Size.Y / 2, 0)
	local building = lot:FindFirstChild("Building") :: Folder
	local machines = lot:FindFirstChild("Machines") :: Folder

	local function make(parent: Folder, id: string, level: number, fill: (group: Instance) -> ())
		local group = Instance.new("Folder")
		group.Name = id
		group:SetAttribute("Level", level)
		fill(group)
		if id == bought then
			group:SetAttribute("Fresh", true)
			task.delay(FRESH_TIME, function()
				group:SetAttribute("Fresh", nil)
			end)
		end
		group.Parent = parent
	end

	for id, build in MACHINES do
		local level = if state then Temple.levelOf(state.Levels, id) else 1
		lot:SetAttribute("Level" .. id, level) -- tells clients what the ore turns into
		local old = machines:FindFirstChild(id)
		if old and old:GetAttribute("Level") ~= level then
			old:Destroy()
			old = nil
		end
		if old == nil and level > 1 then
			make(machines, id, level, function(group)
				build(group, base, level)
			end)
		end
	end
	for id, build in PIECES do
		local built = state ~= nil and state.Built[id] == true
		local old = building:FindFirstChild(id)
		if old and not built then
			old:Destroy()
		elseif built and old == nil then
			make(building, id, 1, function(group)
				build(group, base)
			end)
		end
	end
	refreshButtons(lot:FindFirstChild("Buttons") :: Folder, base, state)
end

local function write(lot: Model, boardName: string, name: string, text: string)
	local site = lot:FindFirstChild("Site")
	local face = site and site:FindFirstChild(boardName)
	local screen = face and face:FindFirstChild("Screen")
	local label = screen and screen:FindFirstChild(name)
	if label and label:IsA("TextLabel") and label.Text ~= text then
		label.Text = text
	end
end

-- The numbers on the lot's boards. No status means nobody owns it.
function TempleBuilder.setStatus(lot: Model, status: Status?)
	lot:SetAttribute("Working", status ~= nil and status.OnBelt > 0)
	if status == nil then
		write(lot, "NameBoard", "Owner", "EMPTY LOT")
		write(lot, "NameBoard", "Kind", "Waiting for its owner")
		write(lot, "StatusBoard", "Title", "BUILDER REFINERY")
		for _, name in { "Queue", "Belt", "Speed", "Worth" } do
			write(lot, "StatusBoard", name, "")
		end
		return
	end
	write(lot, "NameBoard", "Owner", status.Owner)
	write(lot, "NameBoard", "Kind", `{Config.Planet.Name} refinery`)
	write(lot, "StatusBoard", "Title", if status.OnBelt > 0 then "WORKING" else "WAITING FOR ORE")
	write(lot, "StatusBoard", "Queue", `Basin: {status.Queue} of {status.Max} ore`)
	write(lot, "StatusBoard", "Belt", `On the belt: {status.OnBelt} ore`)
	write(lot, "StatusBoard", "Speed", `{status.Rate} ore every second`)
	write(lot, "StatusBoard", "Worth", `{math.round(status.CoinsPerOre * 10) / 10} Coins x ore worth`)
end

return TempleBuilder
