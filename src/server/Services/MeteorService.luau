--!strict
--[[
	MeteorService: drops meteors in the wilds on a timer, most of them near a plot.

	Every Config.Meteor.SpawnInterval seconds a wave of meteors falls from the
	sky (more meteors when more players are in the server). ShowerService also
	calls MeteorService.spawn() to rain Shower and Golden meteors. Each meteor has
	Health; mining removes Health and gives ore. Several players can mine the
	same meteor at once. When Health reaches 0 the meteor breaks.

	Every meteor remembers who hit it (Contributors). GiantService uses that to
	pay everyone who helped with a giant one.

	The same rocks fall on the first planet, with their own ores (Kind "Planet").
	PlanetService decides when. They never count as Earth's.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DayCycle = require(ReplicatedStorage.Shared.DayCycle)
local Film = require(ReplicatedStorage.Shared.Film)
local Planet = require(ReplicatedStorage.Shared.Planet)
local NaturePieces = require(ReplicatedStorage.Shared.NaturePieces)
local PlotSpots = require(ReplicatedStorage.Shared.PlotSpots)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Stars = require(ReplicatedStorage.Shared.Stars)
local MapService = require(script.Parent.MapService)
local MeshAssets = require(script.Parent.MeshAssets)
local NatureKit = require(script.Parent.Parent.World.NatureKit)
local PlanetKit = require(script.Parent.Parent.World.PlanetKit)
local PlanetTerrain = require(script.Parent.Parent.World.PlanetTerrain)

export type MeteorKind = "Normal" | "Shower" | "Golden" | "Giant" | "Moonlit" | "Frozen" | "Prism" | "Planet"

-- What one player has done to a meteor so far.
export type Contribution = { Damage: number, Hits: number }

export type Meteor = {
	Id: string,
	Kind: MeteorKind,
	Ore: Config.PlanetOre?, -- which ore is in it, on the planet
	OreMultiplier: number,
	Part: Part,
	Health: number,
	MaxHealth: number,
	Radius: number,
	Landed: boolean,
	LandedAt: number, -- os.clock(), 0 while it falls
	Obsidian: boolean, -- hardened by rain or lightning (see harden)
	Called: boolean, -- from a shower called with Robux: it must never give anything random (see ShowerService)
	Landing: Vector3, -- where it comes to rest (its Part waits in the sky until then)
	Crater: Crater?,
	Footprint: number, -- studs around its middle that other meteors stay out of
	Reach: number, -- studs its crater's saved terrain can reach
	Contributors: { [Player]: Contribution }, -- players who leave are dropped
}

-- The terrain under a crater, saved so it can be put back when the meteor goes.
type Crater = {
	Region: Region3,
	Materials: any, -- terrain before the impact
	Occupancies: any,
	DugMaterials: any, -- terrain right after digging
	DugOccupancies: any,
	Rubble: { BasePart },
}

local MeteorService = {}

local meteors: { [string]: Meteor } = {}
local healing: { [Meteor]: boolean } = {} -- gone, but their hole is still open or filling in
local nextId = 0
local random = Random.new()
-- Where a giant is about to land, so no other meteor takes the spot.
local reserved: Vector3? = nil

local giantRim = Config.Giant.CraterWidth / 2
local giantFootprint = giantRim + 6

-- Obsidian and giant ones don't count: they must never take the place of a
-- meteor that everyone can fill a backpack from.
local function countActive(): number
	local n = 0
	for _, meteor in meteors do
		if not meteor.Obsidian and meteor.Kind ~= "Giant" and meteor.Kind ~= "Planet" then
			n += 1
		end
	end
	return n
end

-- How far from the middle of a crater its saved block of terrain can reach. The
-- 4 covers rounding up to the terrain grid.
local function craterReach(size: number): number
	return size * Config.Meteor.CraterRadiusScale + math.max(4, size * 0.3) + 4 + 4
end

local giantReach = giantRim + 10 + 4 -- the same for a giant's crater

-- Would a crater here touch another one's ground? Each crater puts back the ground
-- it saved, so two that share ground would leave a hole behind for good.
-- `footprint` is the room it needs around it, `reach` its block of saved terrain.
local function isTooClose(
	spot: Vector3,
	footprint: number,
	reach: number,
	other: Vector3,
	otherFootprint: number,
	otherReach: number
): boolean
	local away = (other - spot) * Vector3.new(1, 0, 1)
	return away.Magnitude < otherFootprint + footprint + 8
		or math.max(math.abs(away.X), math.abs(away.Z)) < reach + otherReach
end

-- Is this spot clear of every other meteor and of holes that are still filling in?
local function isApart(spot: Vector3, footprint: number, reach: number): boolean
	if reserved and isTooClose(spot, footprint, reach, reserved, giantFootprint, giantReach) then
		return false
	end
	for _, other in meteors do
		if isTooClose(spot, footprint, reach, other.Landing, other.Footprint, other.Reach) then
			return false
		end
	end
	for other in healing do
		if isTooClose(spot, footprint, reach, other.Landing, other.Footprint, other.Reach) then
			return false
		end
	end
	return true
end

-- The same question for PlanetService, for a rock of this radius.
function MeteorService.isFree(spot: Vector3, radius: number): boolean
	return isApart(spot, radius * 3.4, craterReach(radius * 2))
end

function MeteorService.countOnPlanet(): number
	local n = 0
	for _, meteor in meteors do
		if meteor.Kind == "Planet" then
			n += 1
		end
	end
	return n
end

-- A random spot in the wilds (outside the hub, away from beacons and other
-- meteors, and off rock outcrops). With `near` (the middle of a plot) it lands
-- just outside that plot instead, and with `ahead` close to its back gate. Returns
-- the ground point, or nil when there is no free ground.
local function pickLandingSpot(radius: number, near: Vector3?, ahead: boolean?): Vector3?
	local inner = Config.Map.HubRadius + radius * 3.4 + 4
	local outer = Config.Map.ArenaRadius - radius - 12
	for attempt = 1, 160 do
		-- Wants a clearing as wide as the crater and its rubble. If that is hard
		-- to find, settles for a smaller one rather than a lake or a cliff.
		local room = radius * (if attempt <= 130 then 3.4 else 1.5)
		-- Random point in the ring. FarBias pulls more of them towards the hub,
		-- so a bigger map doesn't mean longer walks.
		local even = math.sqrt(random:NextNumber(inner * inner, outer * outer))
		local r = inner + (outer - inner) * ((even - inner) / (outer - inner)) ^ Config.Meteor.FarBias
		local theta = random:NextNumber() * math.pi * 2
		local spot = Vector3.new(math.cos(theta) * r, 0, math.sin(theta) * r)
		if near then
			local from = Config.Map.PlotSize / 2 + radius * 1.5
			local width = Config.Meteor.NearZoneWidth
			if ahead then
				-- Every plot faces the village, so out of the back gate is away from it.
				local spread = math.rad(Config.FirstSteps.MeteorSpread)
				theta = math.atan2(near.Z, near.X) + random:NextNumber(-spread, spread)
				width = Config.FirstSteps.MeteorRange
			end
			local away = random:NextNumber(from, from + width)
			spot = near + Vector3.new(math.cos(theta) * away, 0, math.sin(theta) * away)
		end
		local clear = spot.Magnitude > inner
			and not MapService.isNearBeacon(spot, 34)
			and not MapService.isBlocked(spot, room)
			and isApart(spot, radius * 3.4, craterReach(radius * 2))
		if clear then
			local ground = MapService.groundAt(spot.X, spot.Z)
			return ground
		end
	end
	return nil
end

-- Finds a clearing big enough for a giant and keeps it free until the giant is
-- there. Returns the ground point, or nil if the map has no room right now.
function MeteorService.reserveGiantSpot(): Vector3?
	local inner = Config.Map.HubRadius + giantFootprint
	local outer = math.min(Config.Giant.MaxDistance, Config.Map.ArenaRadius - giantFootprint)
	for attempt = 1, 1500 do
		-- Big clearings are rare, so it looks many times and then settles for a
		-- little less room around the crater.
		local room = giantRim + (if attempt <= 1000 then 10 else 2)
		local r = math.sqrt(random:NextNumber(inner * inner, outer * outer))
		local theta = random:NextNumber() * math.pi * 2
		local spot = Vector3.new(math.cos(theta) * r, 0, math.sin(theta) * r)
		if
			isApart(spot, giantFootprint, giantReach)
			and not MapService.isNearBeacon(spot, giantFootprint + 20)
			and not MapService.isBlocked(spot, room)
		then
			reserved = spot
			local ground = MapService.groundAt(spot.X, spot.Z)
			return ground
		end
	end
	return nil
end

function MeteorService.releaseGiantSpot()
	reserved = nil
end

local function updateHealthBar(meteor: Meteor)
	meteor.Part:SetAttribute("Health", meteor.Health)
	local gui = meteor.Part:FindFirstChild("HealthBar")
	local back = gui and gui:FindFirstChild("Back")
	local fill = back and back:FindFirstChild("Fill")
	if fill and fill:IsA("Frame") then
		fill.Size = UDim2.fromScale(math.clamp(meteor.Health / meteor.MaxHealth, 0, 1), 1)
	end
	local value = back and back:FindFirstChild("Value")
	if value and value:IsA("TextLabel") then
		value.Text = `{meteor.Health} / {meteor.MaxHealth}`
	end
	-- Open up hidden cracks as the meteor loses health, and glow hotter.
	local lost = 1 - meteor.Health / meteor.MaxHealth
	local light = meteor.Part:FindFirstChildOfClass("PointLight")
	if light then
		light.Brightness = 2 + lost * 4
	end
	for _, child in meteor.Part:GetChildren() do
		local revealAt = child:GetAttribute("RevealAt")
		if typeof(revealAt) == "number" and revealAt <= lost and child:IsA("BasePart") and child.Transparency > 0 then
			child.Transparency = 0
		end
	end
end

local function makeHealthBar(part: Part, radius: number, color: Color3)
	local gui = Instance.new("BillboardGui")
	gui.Name = "HealthBar"
	-- Sized in studs, so it shrinks with distance like part of the meteor.
	gui.Size = UDim2.fromScale(math.max(5, radius * 1.5), 1.4)
	gui.AlwaysOnTop = true -- or the player who is mining stands in front of it
	gui.StudsOffset = Vector3.new(0, radius + 2, 0)
	gui.LightInfluence = 0
	gui.MaxDistance = 70
	gui.Enabled = false -- shown once the meteor lands
	gui.Parent = part

	local back = Instance.new("Frame")
	back.Name = "Back"
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Color3.fromRGB(15, 19, 27)
	back.BackgroundTransparency = 0.05
	back.BorderSizePixel = 0
	back.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.16, 0)
	corner.Parent = back
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(186, 196, 212) -- the bare metal of the rims on the HUD
	stroke.Thickness = 2
	stroke.Parent = back
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0.15, 0)
	padding.PaddingBottom = UDim.new(0.15, 0)
	padding.PaddingLeft = UDim.new(0.02, 0)
	padding.PaddingRight = UDim.new(0.02, 0)
	padding.Parent = back

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.new(1, 1, 1)
	fill.BorderSizePixel = 0
	fill.Parent = back
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0.16, 0)
	fillCorner.Parent = fill
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.35), color:Lerp(Color3.new(0, 0, 0), 0.25))
	gradient.Rotation = 90
	gradient.Parent = fill

	local label = Instance.new("TextLabel")
	label.Name = "Value"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.FontFace = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold)
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.Text = ""
	label.ZIndex = 2
	label.Parent = back
end

local healCrater: (crater: Crater) -> ()

local function removeMeteor(meteor: Meteor, broken: boolean)
	if meteors[meteor.Id] == nil then
		return
	end
	meteors[meteor.Id] = nil
	local part = meteor.Part
	part:SetAttribute("Health", 0)
	local crater = meteor.Crater
	if crater then
		-- The crater stays a while, then the ground heals.
		healing[meteor] = true
		task.delay(Config.Meteor.CraterHealDelay, function()
			healCrater(crater)
			healing[meteor] = nil
		end)
	end
	for _, child in part:GetChildren() do
		if child:IsA("BasePart") then
			TweenService:Create(child, TweenInfo.new(0.3), { Transparency = 1 }):Play()
		end
	end
	local tween =
		TweenService:Create(part, TweenInfo.new(broken and 0.3 or 1.5), { Size = Vector3.one * 0.5, Transparency = 1 })
	tween:Play()
	tween.Completed:Once(function()
		part:Destroy()
	end)
end

type Look = { rock: Color3, material: Enum.Material, fire: Color3, fire2: Color3, glow: Color3 }
local KIND_LOOKS: { [MeteorKind]: Look } = {
	Normal = {
		rock = Color3.fromRGB(80, 60, 55),
		material = Enum.Material.Basalt,
		fire = Color3.fromRGB(236, 139, 70),
		fire2 = Color3.fromRGB(139, 80, 55),
		glow = Color3.fromRGB(255, 140, 50),
	},
	Shower = {
		rock = Color3.fromRGB(55, 65, 110),
		material = Enum.Material.Basalt,
		fire = Color3.fromRGB(90, 170, 255),
		fire2 = Color3.fromRGB(60, 80, 200),
		glow = Color3.fromRGB(90, 170, 255),
	},
	Golden = {
		rock = Color3.fromRGB(230, 180, 60),
		material = Enum.Material.Foil,
		fire = Color3.fromRGB(255, 220, 90),
		fire2 = Color3.fromRGB(255, 150, 40),
		glow = Color3.fromRGB(255, 210, 80),
	},
	Giant = {
		rock = Color3.fromRGB(66, 48, 58),
		material = Enum.Material.Basalt,
		fire = Color3.fromRGB(255, 110, 60),
		fire2 = Color3.fromRGB(150, 40, 90),
		glow = Color3.fromRGB(255, 90, 60),
	},
	Moonlit = {
		rock = Color3.fromRGB(196, 206, 232),
		material = Enum.Material.Marble,
		fire = Color3.fromRGB(200, 214, 255),
		fire2 = Color3.fromRGB(120, 130, 220),
		glow = Color3.fromRGB(205, 220, 255),
	},
	Frozen = {
		rock = Color3.fromRGB(150, 216, 246),
		material = Enum.Material.Ice,
		fire = Color3.fromRGB(150, 236, 255),
		fire2 = Color3.fromRGB(60, 150, 220),
		glow = Color3.fromRGB(120, 226, 255),
	},
	Prism = {
		rock = Color3.fromRGB(255, 120, 220),
		material = Enum.Material.Foil,
		fire = Color3.fromRGB(255, 130, 230),
		fire2 = Color3.fromRGB(110, 220, 255),
		glow = Color3.fromRGB(255, 150, 240),
	},
}

-- Every planet ore glows in its own color.
local function oreLook(ore: Config.PlanetOre): Look
	return {
		rock = ore.Rock,
		material = Enum.Material.Slate,
		fire = ore.Color,
		fire2 = ore.Color:Lerp(Color3.fromRGB(60, 30, 110), 0.5),
		glow = ore.Color,
	}
end

-- A loose piece of rock with broken edges, about `size` studs wide. Decoration only.
-- One of the four smooth, sharp-edged blocks (weathered rocks until they are uploaded).
local function blockPiece(k: number): string
	return if NatureKit.has("Block" .. k) then "Block" .. k else "Rock" .. k
end

local function brokenRock(size: number, at: CFrame, color: Color3, material: Enum.Material): BasePart
	local folder = MapService.getMeteorFolder()
	local piece = if size < 1 then "Stone" .. random:NextInteger(1, 2) else blockPiece(random:NextInteger(1, 4))
	local info = NaturePieces[piece]
	local scale = size / math.max(info.Size.X, info.Size.Y, info.Size.Z)
	local rock: BasePart? = NatureKit.place(folder, piece, at, Vector3.one * scale, color, material, size > 1)
	if rock == nil then
		-- Until the rocks are uploaded.
		local block = Instance.new("Part")
		block.Size = Vector3.new(size, size * 0.7, size * 0.9)
		block.CFrame = at
		block.Color = color
		block.Material = material
		block.Anchored = true
		block.CanCollide = false
		block.CanQuery = false
		block.CanTouch = false
		CollectionService:AddTag(block, "StepStone") -- like the real stones, see NatureKit.place
		block.Parent = folder
		rock = block
	end
	local chunk = rock :: BasePart
	chunk.Name = "Rubble"
	return chunk
end

-- Digs a gaping crater into the terrain: a deep bowl lined with scorched
-- rock, a raised rim and rubble thrown around it. Because it is terrain, it
-- follows slopes and blends with the ground. The terrain before and after
-- is saved so the hole can fill back in smoothly later.
-- A giant gets a wide, shallow dish instead, so nobody gets stuck in it.
local function digCrater(ground: Vector3, size: number, kind: MeteorKind): Crater
	local terrain = Workspace.Terrain
	-- The bowl is a sphere whose center sits a little above the ground, so
	-- the hole is wide at the top and deep in the middle.
	local bowlRadius = size * Config.Meteor.CraterRadiusScale
	local bowlCenter = ground + Vector3.new(0, bowlRadius * 0.3, 0)
	local lining = math.max(4, size * 0.3)
	local reach = Vector3.one * (bowlRadius + lining + 4) -- keep craterReach in step with this
	local floorY = ground.Y - bowlRadius * 0.45
	local rimRadius = bowlRadius * 0.95
	if kind == "Giant" then
		-- The bottom slice of a much bigger sphere: as wide as the rim, only
		-- CraterDepth deep.
		local depth = Config.Giant.CraterDepth
		bowlRadius = (giantRim * giantRim + depth * depth) / (2 * depth)
		bowlCenter = ground + Vector3.new(0, bowlRadius - depth, 0)
		lining = 5
		reach = Vector3.new(giantRim + 10, depth + 12, giantRim + 10)
		floorY = ground.Y - depth * 0.8
		rimRadius = giantRim
	end
	local scorched, molten = Enum.Material.Basalt, Enum.Material.CrackedLava
	local rubbleColor, rubbleMaterial = Color3.fromRGB(70, 55, 50), Enum.Material.Basalt
	if kind == "Planet" then
		scorched, molten = PlanetTerrain.Scorched, PlanetTerrain.Molten
		rubbleColor, rubbleMaterial = Color3.fromRGB(98, 70, 130), Enum.Material.Slate
	end
	local region = Region3.new(ground - reach, ground + reach):ExpandToGrid(4)
	local materials, occupancies = terrain:ReadVoxels(region, 4)

	-- Work voxel by voxel. This only ever REMOVES ground or recolours ground
	-- that is already there, so it can never build a mound above the surface.
	local sx, sy, sz = occupancies.Size.X, occupancies.Size.Y, occupancies.Size.Z
	local corner = region.CFrame.Position - region.Size / 2
	local dugMaterials = table.create(sx)
	local dugOccupancies = table.create(sx)
	for x = 1, sx do
		local matsX = table.create(sy)
		local occX = table.create(sy)
		for y = 1, sy do
			local matsY = table.create(sz)
			local occY = table.create(sz)
			for z = 1, sz do
				local voxel = corner + Vector3.new(x - 0.5, y - 0.5, z - 0.5) * 4
				local before = occupancies[x][y][z]
				local material = materials[x][y][z]
				local distance = (voxel - bowlCenter).Magnitude
				-- Smooth edge: fully empty inside the bowl, back to normal 4 studs out.
				local occupancy = math.min(before, math.clamp((distance - bowlRadius) / 4, 0, 1))
				-- The burnt ground has a ragged edge, never a neat circle.
				local ragged = 0.62 + math.noise(voxel.X / 11, voxel.Z / 11, 3.3) * 1.1
				local burnt = lining * math.clamp(ragged, 0.15, 1)
				if voxel.Y < ground.Y - 2 then
					burnt = math.max(burnt, 6) -- no grass or sand is left down in the hole
				end
				if occupancy > 0 and distance < bowlRadius + burnt then
					-- Scorched walls, with patches of molten rock at the very bottom.
					local hot = math.noise(voxel.X / 7, voxel.Z / 7, 8.1) > -0.12
					material = if voxel.Y < floorY and hot then molten else scorched
				end
				if occupancy <= 0 then
					material = Enum.Material.Air
				end
				matsY[z] = material
				occY[z] = occupancy
			end
			matsX[y] = matsY
			occX[y] = occY
		end
		dugMaterials[x] = matsX
		dugOccupancies[x] = occX
	end
	terrain:WriteVoxels(region, 4, dugMaterials, dugOccupancies)

	-- Rubble: broken rock in and around the hole. Many small bits, a few big ones,
	-- burnt black near the middle and the color of the ground farther out.
	local rubble: { BasePart } = {}
	local count = math.floor(size * 1.6) + 5
	local soil = rubbleColor
	if kind ~= "Planet" then
		local middle = materials[math.ceil(sx / 2)][math.ceil(sy / 2)][math.ceil(sz / 2)]
		if middle ~= Enum.Material.Air and middle ~= Enum.Material.Water then
			soil = terrain:GetMaterialColor(middle):Lerp(rubbleColor, 0.5)
		end
	end
	for i = 1, count do
		local angle = i * 2.4 + random:NextNumber(-0.5, 0.5)
		local out = random:NextNumber(0.62, 1.5)
		local distance = rimRadius * out
		local spot = ground + Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance)
		local surface = MapService.groundAt(spot.X, spot.Z)
		local chunkSize = (0.35 + 1.9 * random:NextNumber() ^ 2.5) * math.min(size / 8, 2.5)
		local burn = math.clamp(1.5 - out, 0, 1)
		local color = soil:Lerp(Color3.fromRGB(34, 29, 28), burn * random:NextNumber(0.6, 1))
		local turn =
			CFrame.Angles(random:NextNumber(-0.6, 0.6), random:NextNumber(0, 6.28), random:NextNumber(-0.6, 0.6))
		local at = CFrame.new(surface + Vector3.new(0, -chunkSize * 0.1, 0)) * turn
		local chunk = brokenRock(chunkSize, at, color, rubbleMaterial)
		NatureKit.harden(chunk, surface.Y)
		table.insert(rubble, chunk)
	end

	return {
		Region = region,
		Materials = materials,
		Occupancies = occupancies,
		DugMaterials = dugMaterials,
		DugOccupancies = dugOccupancies,
		Rubble = rubble,
	}
end

-- Fills the hole back in over Config.Meteor.CraterFillTime seconds by blending
-- the terrain from "dug" back to "before", a few steps at a time.
healCrater = function(crater: Crater)
	for _, chunk in crater.Rubble do
		-- It fades and shrinks, so nobody should bump into it any more.
		chunk.CanCollide = false
		chunk.CanQuery = false
		TweenService:Create(chunk, TweenInfo.new(Config.Meteor.CraterFillTime), {
			Transparency = 1,
			Size = chunk.Size * 0.3,
		}):Play()
		task.delay(Config.Meteor.CraterFillTime, function()
			chunk:Destroy()
		end)
	end

	local steps = 8
	local before = crater.Occupancies
	local dug = crater.DugOccupancies
	local sx, sy, sz = before.Size.X, before.Size.Y, before.Size.Z
	for step = 1, steps do
		task.wait(Config.Meteor.CraterFillTime / steps)
		local t = step / steps
		local blendMaterials = table.create(sx)
		local blendOccupancies = table.create(sx)
		for x = 1, sx do
			local matsX = table.create(sy)
			local occX = table.create(sy)
			for y = 1, sy do
				local matsY = table.create(sz)
				local occY = table.create(sz)
				for z = 1, sz do
					local from = dug[x][y][z]
					local to = before[x][y][z]
					occY[z] = from + (to - from) * t
					-- Use the original material where the ground comes back,
					-- otherwise keep what is there while it shrinks away.
					matsY[z] = if to > 0 then crater.Materials[x][y][z] else crater.DugMaterials[x][y][z]
				end
				matsX[y] = matsY
				occX[y] = occY
			end
			blendMaterials[x] = matsX
			blendOccupancies[x] = occX
		end
		Workspace.Terrain:WriteVoxels(crater.Region, 4, blendMaterials, blendOccupancies)
	end
	-- Finish with the exact original terrain.
	Workspace.Terrain:WriteVoxels(crater.Region, 4, crater.Materials, crater.Occupancies)
end

local function detailPart(
	parent: Part,
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	cframe: CFrame,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material
	p.Shape = shape or Enum.PartType.Block
	p.CFrame = cframe
	p.Anchored = false
	p.CanCollide = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = false
	-- Tapping a lump counts as tapping the meteor.
	p:SetAttribute("MeteorId", parent:GetAttribute("MeteorId"))
	p.Parent = parent
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = parent
	weld.Part1 = p
	weld.Parent = p
	return p
end

-- Jagged chunks, scorch marks, branching glowing cracks and embers, so the
-- meteor reads as a cracked, burning rock instead of a plain ball. Some cracks
-- start hidden and open up as the meteor is mined (see updateHealthBar).
local function addEmbers(part: Part, glow: Color3)
	-- Embers drifting up off the hot rock.
	local embers = Instance.new("ParticleEmitter")
	embers.Name = "Embers"
	embers.Texture = "rbxasset://textures/particles/fire_sparks_main.dds"
	embers.Color = ColorSequence.new(glow, Color3.fromRGB(255, 80, 30))
	embers.LightEmission = 1
	embers.Size = NumberSequence.new(0.25, 0)
	embers.Lifetime = NumberRange.new(1, 2)
	embers.Rate = 6
	embers.Speed = NumberRange.new(1, 3)
	embers.SpreadAngle = Vector2.new(60, 60)
	embers.Acceleration = Vector3.new(0, 3, 0)
	embers.EmissionDirection = Enum.NormalId.Top
	embers.Parent = part
end

-- Puts one of Noah's meteor meshes on the meteor, if any are set (see
-- MeshAssets). The ball stays as an invisible hitbox.
local function addMeteorMesh(
	part: Part,
	size: number,
	kind: MeteorKind,
	look: { rock: Color3, material: Enum.Material }
): boolean
	local entries = MeshAssets.meteors()
	local own = if kind == "Giant" then MeshAssets.giant() else nil
	if own then
		entries = { own }
	end
	if #entries == 0 then
		return false
	end
	-- Precise collision: clients raycast the rock to put hit marks and cracks on it.
	local mesh = MeshAssets.make(entries[random:NextInteger(1, #entries)], size * 1.1, true)
	if mesh == nil then
		return false
	end
	mesh.Name = "Rock"
	mesh.CastShadow = true
	if kind == "Golden" or kind == "Planet" or Config.RareMeteors[kind] then
		-- These swap the painted rock for their own: gold, ice, the planet's stone and so on.
		MeshAssets.clearTexture(mesh)
		mesh.Color = look.rock
		mesh.Material = look.material
	end
	-- Tapping the rock counts as tapping the meteor.
	mesh:SetAttribute("MeteorId", part:GetAttribute("MeteorId"))
	mesh.CFrame = part.CFrame
		* CFrame.Angles(random:NextNumber(0, 6.28), random:NextNumber(0, 6.28), random:NextNumber(0, 6.28))
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = part
	weld.Part1 = mesh
	weld.Parent = mesh
	mesh.Parent = part
	part.Transparency = 1
	return true
end

-- Where the middle of a giant of this size sits: resting on its crater's floor.
local function giantCenter(ground: Vector3, size: number): Vector3
	return ground + Vector3.new(0, size / 2 - Config.Giant.CraterDepth - 1, 0)
end

-- Nobody ends up inside a giant: whoever stands where it lands is put down at the
-- edge of the crater.
local function clearLandingSpot(ground: Vector3)
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if character and root and root:IsA("BasePart") then
			local away = (root.Position - ground) * Vector3.new(1, 0, 1)
			if away.Magnitude < giantRim and math.abs(root.Position.Y - ground.Y) < Config.Giant.Size then
				local direction = if away.Magnitude > 0.5 then away.Unit else Vector3.xAxis
				local edge = ground + direction * (giantRim + 4)
				local floor = MapService.groundAt(edge.X, edge.Z)
				local stand = floor + Vector3.new(0, 4, 0)
				character:PivotTo(CFrame.lookAt(stand, Vector3.new(ground.X, stand.Y, ground.Z)))
			end
		end
	end
end

-- Clusters of ore crystals growing out of a planet rock, so you can see what is in it.
local function addOreCrystals(part: Part, radius: number, color: Color3)
	local clusters = 7
	for i = 1, clusters do
		-- Spread evenly around it, one on top and none underneath.
		local angle = i * 2.4 + random:NextNumber(-0.3, 0.3)
		local up = 1 - 1.25 * (i - 1) / (clusters - 1)
		local side = math.sqrt(1 - up * up)
		local out = Vector3.new(math.cos(angle) * side, up, math.sin(angle) * side)
		-- The piece stands on its foot, so point its Y axis away from the rock.
		local foot = CFrame.lookAt(part.Position + out * radius * 0.82, part.Position + out * radius * 2, Vector3.xAxis)
			* CFrame.Angles(-math.pi / 2, 0, 0)
			* CFrame.Angles(0, random:NextNumber(0, math.pi * 2), 0)
		local scale = radius * random:NextNumber(0.07, 0.12)
		local shine = color:Lerp(Color3.new(1, 1, 1), random:NextNumber(0, 0.25))
		local crystals = PlanetKit.place(part, "Crystals2", foot, Vector3.one * scale, shine, Enum.Material.Neon)
		if crystals then
			crystals.CastShadow = false
			crystals.Massless = true
			crystals.Anchored = false
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = part
			weld.Part1 = crystals
			weld.Parent = crystals
		end
	end
end

local function decorateMeteor(
	part: Part,
	radius: number,
	look: { rock: Color3, material: Enum.Material, glow: Color3 },
	meshed: boolean
)
	local center = part.CFrame
	if meshed then
		addEmbers(part, look.glow)
		return
	end

	-- Angular chunks pushing out of the surface give a jagged outline.
	for _ = 1, random:NextInteger(10, 14) do
		local dir = random:NextUnitVector()
		local chunk = radius * random:NextNumber(0.25, 0.4)
		detailPart(
			part,
			"Chunk",
			Vector3.new(chunk, chunk * random:NextNumber(0.6, 1), chunk * random:NextNumber(0.7, 1.2)),
			look.rock:Lerp(Color3.new(0, 0, 0), random:NextNumber(0, 0.35)),
			look.material,
			CFrame.new(center.Position + dir * radius * 0.86)
				* CFrame.Angles(random:NextNumber(0, 6.28), random:NextNumber(0, 6.28), random:NextNumber(0, 6.28))
		)
	end

	-- Glowing cracks. Each crack walks across the surface in short flat
	-- segments and sometimes splits into a thinner branch.
	local veinColor = look.glow:Lerp(Color3.new(0, 0, 0), 0.15)
	local function crack(startDir: Vector3, startHeading: Vector3, segments: number, width: number, revealAt: number?)
		local dir = startDir
		local heading = startHeading
		local step = 0.13 -- radians of the sphere per segment (short, so it hugs the curve)
		for _ = 1, segments do
			-- Half sunk into the rock so it reads as a groove, not a stick.
			local surface = center.Position + dir * radius * 0.998
			local vein = detailPart(
				part,
				"Vein",
				Vector3.new(width, 0.1, radius * step * 1.1),
				veinColor,
				Enum.Material.Neon,
				CFrame.lookAt(surface, surface + heading, dir)
			)
			if revealAt then
				vein.Transparency = 1
				vein:SetAttribute("RevealAt", revealAt)
			end
			-- Sometimes split off a thinner branch at an angle.
			if segments > 2 and random:NextNumber() < 0.22 then
				local side = if random:NextNumber() < 0.5 then -1 else 1
				local angle = side * random:NextNumber(0.6, 1.1)
				local branchHeading = (heading * math.cos(angle) + dir:Cross(heading) * math.sin(angle)).Unit
				crack(dir, branchHeading, math.floor(segments / 2), width * 0.65, revealAt)
			end
			-- Walk along the surface, wobbling a little like a real crack.
			local nextDir = (dir * math.cos(step) + heading * math.sin(step)).Unit
			heading = (heading * math.cos(step) - dir * math.sin(step)).Unit
			heading = (heading + nextDir:Cross(heading) * random:NextNumber(-0.5, 0.5)).Unit
			heading = (heading - nextDir * heading:Dot(nextDir)).Unit
			dir = nextDir
		end
	end
	local function randomHeading(dir: Vector3): Vector3
		return dir:Cross(random:NextUnitVector()).Unit
	end
	for _ = 1, random:NextInteger(3, 4) do
		local dir = random:NextUnitVector()
		crack(dir, randomHeading(dir), random:NextInteger(8, 14), 0.12, nil)
	end
	-- Hidden cracks that open up as the meteor takes damage.
	for i = 1, Config.Meteor.HiddenCracks do
		local dir = random:NextUnitVector()
		crack(dir, randomHeading(dir), random:NextInteger(7, 12), 0.1, i / (Config.Meteor.HiddenCracks + 1))
	end

	addEmbers(part, look.glow)
end

local function makeSmokeTrail(part: Part, size: number): ParticleEmitter
	local smoke = Instance.new("ParticleEmitter")
	smoke.Name = "SmokeTrail"
	smoke.Texture = "rbxasset://textures/particles/explosion01_smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(70, 60, 60), Color3.fromRGB(40, 35, 40))
	smoke.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.4),
		NumberSequenceKeypoint.new(1, 1),
	})
	smoke.Size = NumberSequence.new(size * 0.5, size * 1.3)
	smoke.Lifetime = NumberRange.new(1.2, 2.2)
	smoke.Rate = 45
	smoke.Speed = NumberRange.new(1, 3)
	smoke.SpreadAngle = Vector2.new(20, 20)
	smoke.RotSpeed = NumberRange.new(-30, 30)
	smoke.Parent = part
	return smoke
end

-- Drops one meteor of the given kind somewhere in the wilds.
-- `near` = the middle of a plot: land just outside it, a short walk away.
-- `giant` is only for a Giant: the ground point from reserveGiantSpot, and its health.
-- `first` is only for a new player's first one: small, and right outside the back gate.
-- `planet` is only for a Planet one: its ore, and what finds a spot for a rock this big.
-- `aim` is only for the trailer mode: exactly where it lands, from which star, how tough.
-- Returns the meteor, or nil when there is no free ground for it right now.
function MeteorService.spawn(
	kind: MeteorKind,
	near: Vector3?,
	giant: { Ground: Vector3, Health: number }?,
	first: boolean?,
	planet: { Ore: Config.PlanetOre, FindSpot: (radius: number) -> Vector3? }?,
	aim: { Ground: Vector3, Star: number, Health: number }?
): Meteor?
	local look = if planet then oreLook(planet.Ore) else KIND_LOOKS[kind]
	local health = if first
		then Config.FirstSteps.MeteorHealth
		else random:NextInteger(Config.Meteor.MinHealth, Config.Meteor.MaxHealth)
	if aim then
		health = aim.Health
	end
	if kind == "Golden" then
		health = math.floor(health * Config.Shower.GoldenHealthMultiplier)
	end
	local rare = Config.RareMeteors[kind]
	if rare then
		health = math.floor(health * rare.Health)
	end
	-- Size follows health: weak meteors are small, tough ones are big. Golden
	-- meteors have extra health, so they come out biggest (capped).
	local t = (health - Config.Meteor.MinHealth) / math.max(1, Config.Meteor.MaxHealth - Config.Meteor.MinHealth)
	local size = math.min(
		Config.Meteor.MinSize + (Config.Meteor.MaxSize - Config.Meteor.MinSize) * t,
		Config.Meteor.MaxSize * Config.Meteor.GoldenMaxSizeScale
	)
	if giant then
		health, size = giant.Health, Config.Giant.Size
	end
	if planet then
		local numbers = Config.Planet
		health = random:NextInteger(numbers.MinHealth, numbers.MaxHealth)
		local share = (health - numbers.MinHealth) / math.max(1, numbers.MaxHealth - numbers.MinHealth)
		size = numbers.MinSize + (numbers.MaxSize - numbers.MinSize) * share
	end
	local radius = size / 2
	local oreMultiplier = if planet
		then Config.Planet.OrePerHealth
		elseif kind == "Golden" then Config.Shower.GoldenOreMultiplier
		elseif kind == "Shower" then Config.Shower.ShowerOreMultiplier
		elseif rare then rare.Ore
		else 1

	local free = if giant
		then giant.Ground
		elseif planet then planet.FindSpot(radius)
		elseif aim then (if MeteorService.isFree(aim.Ground, radius) then aim.Ground else nil)
		else pickLandingSpot(radius, near, first)
	if free == nil and first then
		free = pickLandingSpot(radius, near)
	end
	if free == nil and near then
		free = pickLandingSpot(radius, nil) -- it's full around that plot
	end
	if free == nil then
		return nil
	end
	local ground: Vector3 = free
	nextId += 1
	local id = "M" .. nextId
	-- Sits down in its hole (see digCrater).
	local landing = if giant then giantCenter(ground, size) else ground - Vector3.new(0, radius * 0.3, 0)
	-- Every meteor starts as one of the bright stars in the sky. Each player's
	-- device draws the fall itself (MeteorFallController), so it is smooth and
	-- really leaves the star they see. Here it only waits up there until it lands.
	local star = if aim then aim.Star else random:NextInteger(1, Stars.count())
	local start = landing + Stars.direction(star) * Config.Stars.Distance

	local part = Instance.new("Part")
	part.Name = "Meteor"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * size
	part.Material = look.material
	part.Color = look.rock
	part.Anchored = true
	part.CanCollide = false
	part.CFrame = CFrame.new(start)
	part:SetAttribute("MeteorId", id)
	part:SetAttribute("Kind", kind)
	if planet then
		part:SetAttribute("Ore", planet.Ore.Id)
	end
	part:SetAttribute("Health", health)
	part:SetAttribute("MaxHealth", health)

	local fire = Instance.new("Fire")
	fire.Size = size
	fire.Heat = 15
	fire.Color = look.fire
	fire.SecondaryColor = look.fire2
	fire.Parent = part

	local glow = Instance.new("PointLight")
	glow.Color = look.glow
	glow.Range = size * 2.5
	glow.Brightness = 2
	glow.Parent = part

	if kind == "Golden" or rare or planet then
		if planet == nil or planet.Ore.Worth > 5 then
			local sparkles = Instance.new("Sparkles")
			sparkles.SparkleColor = look.glow
			sparkles.Parent = part
		end
		local label = Instance.new("BillboardGui")
		label.Name = "KindLabel"
		label.Size = UDim2.fromScale(12, 2.2)
		label.StudsOffset = Vector3.new(0, radius + 4.2, 0)
		label.LightInfluence = 0
		label.MaxDistance = 180
		label.Parent = part
		local text = Instance.new("TextLabel")
		text.Size = UDim2.fromScale(1, 1)
		text.BackgroundTransparency = 1
		text.Text = if planet
			then `{planet.Ore.DisplayName:upper()} x{planet.Ore.Worth}`
			else `{if rare then rare.Label else "GOLDEN"} x{oreMultiplier}`
		text.TextScaled = true
		text.FontFace = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold)
		text.TextColor3 = look.glow
		text.TextStrokeTransparency = 0.2
		text.Parent = label
	end

	makeHealthBar(part, radius, look.glow)
	decorateMeteor(part, radius, look, addMeteorMesh(part, size, kind, look))
	if planet then
		addOreCrystals(part, radius, look.glow)
	end
	local smoke = makeSmokeTrail(part, size)
	part.Parent = MapService.getMeteorFolder()

	local meteor: Meteor = {
		Id = id,
		Kind = kind,
		Ore = if planet then planet.Ore else nil,
		OreMultiplier = oreMultiplier,
		Part = part,
		Health = health,
		MaxHealth = health,
		Radius = radius,
		Landed = false,
		LandedAt = 0,
		Obsidian = false,
		Called = false,
		Landing = landing,
		Footprint = if giant then giantFootprint else radius * 3.4,
		Reach = if giant then giantReach else craterReach(size),
		Contributors = {},
	}
	meteors[id] = meteor

	local fallsAt = Workspace:GetServerTimeNow() + Config.Meteor.FlareTime
	local shownAs = if planet then planet.Ore.Id else kind -- devices color the fall by this
	Remotes.get().MeteorFalling:FireAllClients(id, star, landing, size, shownAs, fallsAt)
	task.delay(Config.Meteor.FlareTime + Config.Meteor.FallTime, function()
		if meteors[id] == nil then
			return
		end
		if giant then
			clearLandingSpot(ground)
		end
		part.CFrame = CFrame.new(landing)
		meteor.Landed = true
		meteor.LandedAt = os.clock()
		updateHealthBar(meteor)
		part.CanCollide = true
		part:SetAttribute("Landed", true)
		fire.Size = size * 0.4
		glow.Brightness = 1 -- so close to the ground, more light turns the crater white
		local bar = part:FindFirstChild("HealthBar")
		if bar and bar:IsA("BillboardGui") then
			bar.Enabled = giant == nil -- a giant's bar is on the screen instead (GiantController)
		end

		-- Wisps of smoke keep rising after it lands.
		smoke.Rate = 5
		meteor.Crater = digCrater(ground, size, kind)

		Remotes.get().MeteorLanded:FireAllClients(ground, size, shownAs)
	end)

	local lifetime = if giant
		then Config.Meteor.FlareTime + Config.Meteor.FallTime + Config.Giant.StayTime
		else Config.Meteor.Lifetime
	task.delay(lifetime, function()
		removeMeteor(meteor, false)
	end)
	return meteor
end

-- Is this meteor still on the map (or on its way down)?
function MeteorService.isAlive(meteor: Meteor): boolean
	return meteors[meteor.Id] ~= nil
end

-- A giant lost a layer: the rock underneath is smaller, on the same crater floor.
-- `heat` goes from 0 (the outside) to 1 (the core).
function MeteorService.shrinkGiant(meteor: Meteor, ground: Vector3, size: number, heat: number)
	local part = meteor.Part
	local scale = size / part.Size.X
	meteor.Radius = size / 2
	meteor.Landing = giantCenter(ground, size)
	part.Size = Vector3.one * size
	part.CFrame = CFrame.new(meteor.Landing)
	local rock = part:FindFirstChild("Rock")
	if rock and rock:IsA("BasePart") then
		rock.Size *= scale
	else
		-- Built from parts: give the smaller ball new lumps and cracks.
		for _, child in part:GetChildren() do
			if child.Name == "Chunk" or child.Name == "Vein" or child.Name == "Embers" then
				child:Destroy()
			end
		end
		decorateMeteor(part, meteor.Radius, KIND_LOOKS.Giant, false)
	end
	-- Hotter and brighter the closer to the core.
	local color = KIND_LOOKS.Giant.glow:Lerp(Color3.fromRGB(255, 208, 84), heat)
	local light = part:FindFirstChildOfClass("PointLight")
	if light then
		light.Color = color
	end
	local embers = part:FindFirstChild("Embers")
	if embers and embers:IsA("ParticleEmitter") then
		embers.Color = ColorSequence.new(color, Color3.fromRGB(255, 80, 30))
		embers.Rate = 14 + 30 * heat
		embers.Speed = NumberRange.new(4, 9)
		embers.Size = NumberSequence.new(0.7, 0)
	end
	updateHealthBar(meteor)
end

-- Takes every meteor on Earth away, for the trailer mode.
function MeteorService.clear()
	for _, meteor in table.clone(meteors) do
		if meteor.Kind ~= "Planet" then
			removeMeteor(meteor, false)
		end
	end
end

function MeteorService.countActive(): number
	return countActive()
end

local showerActive = false

-- ShowerService turns this on so regular waves pause during a shower.
function MeteorService.setShowerActive(active: boolean)
	showerActive = active
end

-- How many meteors that anyone can mine are close to a plot (given by its middle).
local function countNear(plot: Vector3): number
	local n = 0
	for _, meteor in meteors do
		local flat = meteor.Landing * Vector3.new(1, 0, 1)
		if
			not meteor.Obsidian
			and meteor.Kind ~= "Giant"
			and (flat - plot).Magnitude < Config.Map.PlotSize / 2 + 25 + Config.Meteor.NearZoneWidth
		then
			n += 1
		end
	end
	return n
end

-- Where the next meteor should land: the middle of the plot (of a player on Earth)
-- with the fewest meteors around it, or nil for anywhere in the wilds. Most land
-- near a plot (Config.Meteor.NearShare), and all of them do while one is short of
-- meteors. `limit` is how many may be on the map at once: on a full server each
-- plot gets a smaller part of that, so some still land far out.
function MeteorService.pickPlot(limit: number): Vector3?
	local plots: { Vector3 } = {}
	for _, player in Players:GetPlayers() do
		local index = player:GetAttribute("PlotIndex")
		if typeof(index) == "number" and player:GetAttribute("World") ~= Config.Planet.Name then
			table.insert(plots, PlotSpots.workEnd(index))
		end
	end
	local best: Vector3? = nil
	local fewest = math.huge
	for _, plot in plots do
		local count = countNear(plot)
		if count < fewest then
			best, fewest = plot, count
		end
	end
	local share = Config.Meteor.NearShare
	local wanted = math.min(Config.Meteor.NearMinimum, math.floor(limit * share / math.max(1, #plots)))
	if fewest < wanted or random:NextNumber() < share then
		return best
	end
	return nil
end

-- Which kind the next meteor of a wave is: nearly always a normal one.
local function pickKind(): MeteorKind
	local rules = Config.RareMeteorRules
	local luck = if RunService:IsStudio() then rules.StudioLuck else 1
	local hour = DayCycle.hour()
	local fog = Workspace:GetAttribute("FogAmount")
	local snow = Workspace:GetAttribute("SnowAmount")
	local snowing = typeof(snow) == "number" and snow >= rules.FrozenSnow
	local canFall: { { Kind: MeteorKind, Now: boolean, Luck: number? } } = {
		{ Kind = "Prism", Now = true },
		{ Kind = "Moonlit", Now = Workspace:GetAttribute("IsNight") == true },
		{
			Kind = "Frozen",
			Now = (DayCycle.enabled() and hour >= rules.FrozenFrom and hour < rules.FrozenTo)
				or (typeof(fog) == "number" and fog >= rules.FrozenFog)
				or snowing,
			Luck = if snowing then rules.SnowLuck else 1,
		},
	}
	for _, option in canFall do
		-- Never all of them, not even with the extra luck in Studio.
		local chance = math.min(0.75, Config.RareMeteors[option.Kind].Chance * luck * (option.Luck or 1))
		if option.Now and random:NextNumber() < chance then
			return option.Kind
		end
	end
	return "Normal"
end

local function spawnWave()
	local playerCount = #Players:GetPlayers()
	if playerCount == 0 or showerActive or Film.isOn() then
		return
	end
	local count = Config.Meteor.PerWave + math.floor(playerCount / Config.Meteor.ExtraPerPlayers)
	-- Keep a few meteors close to every player's plot, so nobody (especially a
	-- new player) has to cross the whole map to find their first one.
	local spawned = 0
	for _ = 1, count do
		if countActive() >= Config.Meteor.MaxActive then
			break
		end
		local kind = pickKind()
		if MeteorService.spawn(kind, MeteorService.pickPlot(Config.Meteor.MaxActive)) then
			spawned += 1
			local rare = Config.RareMeteors[kind]
			if rare then
				Remotes.get().Notify:FireAllClients(`A {rare.Label} meteor is falling!`, "good", "Info")
			end
		end
	end
	if spawned > 0 then
		Remotes.get().Notify:FireAllClients(
			if spawned == 1 then "A meteor is falling!" else `{spawned} meteors are falling!`,
			"info",
			"None"
		)
	end
end

-- Obsidian -------------------------------------------------------------------------

local obsidian = Config.Weather.Obsidian
local OBSIDIAN_ROCK = Color3.fromRGB(17, 16, 20)
local OBSIDIAN_GLOW = Color3.fromRGB(150, 90, 235)

-- Can this pickaxe break this meteor? Obsidian and the planet's ores need a strong one.
function MeteorService.canMine(meteor: Meteor, pickaxeId: string): boolean
	if meteor.Ore then
		return Planet.canBreak(meteor.Ore, pickaxeId)
	end
	if not meteor.Obsidian then
		return true
	end
	local pickaxe = Config.Pickaxes[pickaxeId]
	return pickaxe ~= nil and pickaxe.Order >= Config.Pickaxes[obsidian.Pickaxe].Order
end

-- Landed meteors that are still hot, so rain or lightning could harden them.
function MeteorService.hotMeteors(): { Meteor }
	local list = {}
	for _, meteor in meteors do
		if
			meteor.Landed
			and meteor.Kind == "Normal"
			and not meteor.Obsidian
			and meteor.Health == meteor.MaxHealth -- never harden one that someone is mining
			and os.clock() - meteor.LandedAt < obsidian.HotTime
		then
			table.insert(list, meteor)
		end
	end
	return list
end

-- Would hardening this one leave a player without a normal meteor near their plot?
local function isNeeded(meteor: Meteor): boolean
	local flat = meteor.Landing * Vector3.new(1, 0, 1)
	for _, player in Players:GetPlayers() do
		local index = player:GetAttribute("PlotIndex")
		if typeof(index) == "number" then
			local plot = PlotSpots.workEnd(index)
			local close = (flat - plot).Magnitude < Config.Map.PlotSize / 2 + 25 + Config.Meteor.NearZoneWidth
			if close and countNear(plot) - 1 < obsidian.KeepNear then
				return true
			end
		end
	end
	return false
end

-- Black volcanic glass: broad, flat, shiny faces with sharp edges between them. It
-- takes the place of the round rock. False when the rocks aren't uploaded yet.
local function obsidianBody(meteor: Meteor): boolean
	local part, size = meteor.Part, meteor.Radius * 2
	-- One big block, and smaller ones that break through its sides.
	for i = 1, 5 do
		local piece = blockPiece(if i == 1 then random:NextInteger(1, 2) * 3 - 2 else random:NextInteger(1, 4))
		local info = NaturePieces[piece]
		local wide = size * (if i == 1 then 1.12 else random:NextNumber(0.4, 0.6))
		local stretch = if i == 1 then Vector3.new(1, 1, 1) else Vector3.new(1, random:NextNumber(0.8, 1.5), 1)
		local rock = NatureKit.place(
			part,
			piece,
			CFrame.identity,
			Vector3.one * wide / info.Size * stretch,
			OBSIDIAN_ROCK:Lerp(Color3.fromRGB(38, 34, 48), random:NextNumber(0, 0.5)),
			Enum.Material.SmoothPlastic,
			true
		)
		if rock == nil then
			return false
		end
		local angle, up = i * 1.7 + random:NextNumber(-0.3, 0.3), random:NextNumber(-0.1, 0.6)
		local out = Vector3.new(math.cos(angle), up, math.sin(angle)).Unit * (if i == 1 then 0 else size * 0.31)
		local turn =
			CFrame.Angles(random:NextNumber(-0.5, 0.5), random:NextNumber(0, 6.28), random:NextNumber(-0.5, 0.5))
		rock.CFrame = CFrame.new(part.Position + out) * turn
		rock.Name = if i == 1 then "Rock" else "Shard"
		rock.Reflectance = 0.07
		rock.CanQuery = true
		rock:SetAttribute("MeteorId", part:GetAttribute("MeteorId"))
		rock.Anchored = false
		rock.Massless = true
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = part
		weld.Part1 = rock
		weld.Parent = rock
	end
	return true
end

-- Turns a hot meteor into obsidian: black glass, tougher, and worth more ore.
-- Returns false when it has to stay a normal one.
function MeteorService.harden(meteor: Meteor): boolean
	local already = 0
	for _, other in meteors do
		if other.Obsidian then
			already += 1
		end
	end
	if meteors[meteor.Id] == nil or meteor.Obsidian or already >= obsidian.MostAtOnce or isNeeded(meteor) then
		return false
	end
	meteor.Obsidian = true
	meteor.OreMultiplier *= obsidian.Ore
	meteor.MaxHealth = math.floor(meteor.MaxHealth * obsidian.Health)
	meteor.Health = meteor.MaxHealth

	local part = meteor.Part
	part:SetAttribute("MaxHealth", meteor.MaxHealth)
	part:SetAttribute("Obsidian", true)
	part.Color = OBSIDIAN_ROCK
	part.Material = Enum.Material.SmoothPlastic
	part.Reflectance = 0.07
	local before = part:GetDescendants()
	local shaped = obsidianBody(meteor)
	if shaped then
		part.Transparency = 1
	end
	for _, child in before do
		-- The new body has its own shape.
		if child:IsA("Fire") or (shaped and child:IsA("BasePart")) then
			child:Destroy()
		elseif child:IsA("ParticleEmitter") then
			child.Enabled = false
		elseif child:IsA("PointLight") then
			child.Color = OBSIDIAN_GLOW
			child.Brightness = 0.5
		elseif child:IsA("BasePart") then
			if child.Name == "Vein" then
				child.Color = OBSIDIAN_GLOW
			else
				if child:IsA("MeshPart") then
					MeshAssets.clearTexture(child)
				end
				child.Color = OBSIDIAN_ROCK
				child.Material = Enum.Material.SmoothPlastic
				child.Reflectance = 0.07
			end
		end
	end

	-- A cloud of steam as it cools in a moment.
	local steam = Instance.new("ParticleEmitter")
	steam.Name = "Steam"
	steam.Texture = "rbxasset://textures/particles/smoke_main.dds"
	steam.Color = ColorSequence.new(Color3.fromRGB(226, 232, 238))
	steam.Transparency = NumberSequence.new(0.45, 1)
	steam.Size = NumberSequence.new(meteor.Radius, meteor.Radius * 3)
	steam.Lifetime = NumberRange.new(1.5, 3)
	steam.Speed = NumberRange.new(4, 9)
	steam.SpreadAngle = Vector2.new(50, 50)
	steam.Rate = 22
	steam.Parent = part
	task.delay(5, function()
		steam.Enabled = false
	end)

	local label = Instance.new("BillboardGui")
	label.Name = "KindLabel"
	label.Size = UDim2.fromScale(13, 2.8)
	label.StudsOffset = Vector3.new(0, meteor.Radius + 4.6, 0)
	label.LightInfluence = 0
	label.MaxDistance = 140
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Text = `OBSIDIAN x{obsidian.Ore}\nneeds {Config.Pickaxes[obsidian.Pickaxe].DisplayName}`
	text.TextScaled = true
	text.FontFace = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold)
	text.TextColor3 = Color3.fromRGB(200, 160, 255)
	text.TextStrokeTransparency = 0.2
	text.Parent = label
	label.Parent = part
	updateHealthBar(meteor)
	return true
end

-- Finds a landed meteor by id, or nil.
function MeteorService.get(id: string): Meteor?
	local meteor = meteors[id]
	if meteor and meteor.Landed and meteor.Health > 0 then
		return meteor
	end
	return nil
end

-- Landed meteors that mining drones may visit. Giants are left to the players, and
-- the planet is too far to fly.
function MeteorService.forDrones(): { Meteor }
	local list: { Meteor } = {}
	for _, meteor in meteors do
		local kind: string = meteor.Kind
		if meteor.Landed and meteor.Health > 0 and kind ~= "Giant" and kind ~= "Planet" then
			table.insert(list, meteor)
		end
	end
	return list
end

-- Distance from a point to the meteor's surface (0 if inside).
function MeteorService.distanceTo(meteor: Meteor, position: Vector3): number
	return math.max(0, (meteor.Part.Position - position).Magnitude - meteor.Radius)
end

-- The closest landed meteor within `range` studs of `position` that this pickaxe
-- can mine, or nil.
function MeteorService.findNearest(position: Vector3, range: number, pickaxeId: string): Meteor?
	local best: Meteor? = nil
	local bestDistance = range
	for _, meteor in meteors do
		if meteor.Landed and meteor.Health > 0 and MeteorService.canMine(meteor, pickaxeId) then
			local distance = MeteorService.distanceTo(meteor, position)
			if distance <= bestDistance then
				best = meteor
				bestDistance = distance
			end
		end
	end
	return best
end

-- Removes up to `amount` Health and remembers who did it. Returns how much was
-- removed and whether the meteor broke.
function MeteorService.damage(meteor: Meteor, amount: number, player: Player): (number, boolean)
	local dealt = math.min(amount, meteor.Health)
	meteor.Health -= dealt
	local contribution = meteor.Contributors[player] or { Damage = 0, Hits = 0 }
	meteor.Contributors[player] = contribution
	contribution.Damage += dealt
	contribution.Hits += 1
	updateHealthBar(meteor)
	if meteor.Health <= 0 then
		removeMeteor(meteor, true)
		return dealt, true
	end
	return dealt, false
end

function MeteorService.init()
	Players.PlayerRemoving:Connect(function(player)
		for _, meteor in meteors do
			meteor.Contributors[player] = nil
		end
	end)

	-- A player who joins with no meteor nearby gets one dropped close to their
	-- plot a few seconds after they arrive.
	Players.PlayerAdded:Connect(function(player)
		task.wait(Config.Meteor.JoinMeteorDelay)
		local index = player:GetAttribute("PlotIndex")
		if typeof(index) ~= "number" or player.Parent == nil then
			return
		end
		local plot = PlotSpots.workEnd(index)
		if countNear(plot) == 0 and countActive() < Config.Meteor.MaxActive then
			if MeteorService.spawn("Normal", plot) then
				Remotes.get().Notify:FireClient(player, "A meteor is falling near your base!", "info")
			end
		end
	end)

	task.spawn(function()
		task.wait(Config.Meteor.FirstSpawnDelay)
		while true do
			spawnWave()
			task.wait(Config.Meteor.SpawnInterval)
		end
	end)
end

return MeteorService
