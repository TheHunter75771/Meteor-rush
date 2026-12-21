--!strict
--[[
	AuroraNight: what the village puts out in the square for the northern lights.

	Blankets with cushions, food and lamps, candle jars around the fountain, a
	telescope, and paper lanterns in the colors of the sky. The villagers who come
	to watch are markers, like every villager (see VillageController). The sky and
	the lanterns that float up are drawn on each player's device.

	Built once. WorldEventService puts it out and clears it away.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Layout = require(ReplicatedStorage.Shared.VillageLayout)
local KeepsakeBuilder = require(script.Parent.KeepsakeBuilder)
local Kit = require(script.Parent.VillageKit)
local Meshes = require(script.Parent.VillageMeshes)
local WorldParts = require(script.Parent.WorldParts)

local AuroraNight = {}

local C = Kit.Colors
local M = Enum.Material
local BALL = Enum.PartType.Ball
local CYLINDER = Enum.PartType.Cylinder
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- stands a cylinder on its end
local TOP = WorldParts.GROUND_TOP + Layout.SquareTop
local LIGHTS_AT = 255 -- degrees; where the brightest curtain hangs (see AuroraController)

local CREAM = Color3.fromRGB(232, 222, 200)
local GLOWS = {
	Color3.fromRGB(120, 255, 176),
	Color3.fromRGB(96, 226, 236),
	Color3.fromRGB(190, 132, 255),
	Color3.fromRGB(255, 146, 206),
}
local FLAME = Color3.fromRGB(255, 200, 120)

local function onSquare(degrees: number, distance: number): Vector3
	local angle = math.rad(degrees)
	return Vector3.new(math.cos(angle) * distance, TOP, math.sin(angle) * distance)
end

-- A spot that faces the lights, `turn` degrees to the side.
local function facingLights(at: Vector3, turn: number): CFrame
	local angle = math.rad(LIGHTS_AT + turn)
	return CFrame.lookAt(at, at + Vector3.new(math.cos(angle), 0, math.sin(angle)))
end

local function disc(
	parent: Instance,
	name: string,
	height: number,
	width: number,
	at: CFrame,
	color: Color3,
	material: Enum.Material
): BasePart
	return Kit.deco(parent, name, Vector3.new(height, width, width), at * UPRIGHT, color, material, CYLINDER)
end

local function candleJar(parent: Instance, at: CFrame, glow: Color3)
	local glass = disc(parent, "CandleGlass", 0.75, 0.62, at * CFrame.new(0, 0.38, 0), glow, M.Glass)
	glass.Transparency = 0.55
	disc(parent, "CandleRim", 0.08, 0.68, at * CFrame.new(0, 0.76, 0), C.Iron, M.Metal)
	Kit.deco(parent, "CandleFlame", Vector3.one * 0.34, at * CFrame.new(0, 0.36, 0), glow, M.Neon, BALL)
end

local function mug(parent: Instance, at: CFrame, color: Color3)
	disc(parent, "Mug", 0.42, 0.36, at * CFrame.new(0, 0.21, 0), color, M.Slate)
	disc(parent, "Cocoa", 0.04, 0.29, at * CFrame.new(0, 0.42, 0), Color3.fromRGB(88, 54, 38), M.SmoothPlastic)
end

-- A striped blanket with two people on it. -Z faces the lights.
local function picnic(parent: Instance, at: CFrame, cloth: Color3, glow: Color3)
	Kit.deco(
		parent,
		"Blanket",
		Vector3.new(7.4, 0.1, 5.6),
		at * CFrame.new(0, 0.05, 0),
		Kit.faded(cloth, 0.15),
		M.Fabric
	)
	for _, x in { -2.9, -1.45, 0, 1.45, 2.9 } do
		local stripe = at * CFrame.new(x, 0.08, 0)
		Kit.deco(parent, "BlanketStripe", Vector3.new(0.34, 0.08, 5.6), stripe, CREAM, M.Fabric)
	end
	for _, side in { -1, 1 } do
		-- Fringes on both ends, and a cushion behind each of them.
		local fringe = at * CFrame.new(0, 0.05, side * 2.95)
		Kit.deco(parent, "BlanketFringe", Vector3.new(7.2, 0.06, 0.34), fringe, CREAM, M.Fabric)
		local cushion = at * CFrame.new(side * 1.9, 0.34, 2.05) * CFrame.Angles(math.rad(-14), side * 0.2, 0)
		Kit.deco(parent, "Cushion", Vector3.new(1.7, 0.6, 1.2), cushion, glow:Lerp(cloth, 0.55), M.Fabric)
		Kit.villagerSpot(parent, at * CFrame.new(side * 1.9, 0.1, 0.9) * CFrame.Angles(0, side * -0.12, 0), "GazeSit")
	end
	Kit.basket(parent, at * CFrame.new(0, 0.1, 1.5) * CFrame.Angles(0, 0.5, 0))
	disc(parent, "Plate", 0.08, 1.3, at * CFrame.new(0, 0.16, -0.7), CREAM, M.Marble)
	for k = 0, 4 do
		local spot = at * CFrame.Angles(0, k * 1.26, 0)
		local bun = CFrame.new(
			(spot * CFrame.new(0.36, 0.34, 0)).Position + (at * CFrame.new(0, 0, -0.7)).Position - at.Position
		)
		Kit.deco(parent, "Bun", Vector3.one * 0.44, bun, Color3.fromRGB(196, 136, 76), M.SmoothPlastic, BALL)
	end
	mug(parent, at * CFrame.new(-0.95, 0.1, -1.2), Color3.fromRGB(150, 74, 62))
	mug(parent, at * CFrame.new(0.95, 0.1, -1.35), Color3.fromRGB(70, 104, 132))
	local lamp = at * CFrame.new(3.1, 0.1, -2.1)
	candleJar(parent, lamp, FLAME)
	candleJar(parent, at * CFrame.new(-3.1, 0.1, -2.2), glow)
	local shine = parent:FindFirstChild("CandleFlame")
	if shine and shine:IsA("BasePart") then
		WorldParts.light(shine, FLAME, 13, 0.9)
	end
end

-- Paper lanterns on a string between two points.
local function lanternString(parent: Instance, from: Vector3, to: Vector3, first: number)
	local last = from
	for i = 1, 5 do
		local t = i / 5
		local point = from:Lerp(to, t) - Vector3.new(0, math.sin(t * math.pi) * 1.9, 0)
		Kit.beam(parent, "LanternWire", last, point, 0.1, C.Iron, M.Fabric)
		if i < 5 then
			local glow = GLOWS[(first + i) % #GLOWS + 1]
			local size = 1.5 + (i + first) % 2 * 0.5
			local middle = CFrame.new(point - Vector3.new(0, size / 2 + 0.25, 0))
			local paper =
				Kit.deco(parent, "PaperLantern", Vector3.one * size, middle, glow:Lerp(CREAM, 0.25), M.Neon, BALL)
			paper.Transparency = 0.12
			for _, side in { -1, 1 } do
				local rim = middle * CFrame.new(0, side * size * 0.47, 0)
				disc(parent, "LanternRim", 0.12, size * 0.42, rim, C.DarkTimber, M.Wood)
			end
			local tassel = middle * CFrame.new(0, -size * 0.5 - 0.42, 0)
			Kit.deco(parent, "Tassel", Vector3.new(0.12, 0.8, 0.12), tassel, glow, M.Fabric)
		end
		last = point
	end
end

function AuroraNight.build(): Model
	local model = Instance.new("Model")
	model.Name = "AuroraNight"

	-- Blankets between the fountain and the benches, clear of the streets.
	for i, degrees in { 62, 122, 200, 318 } do
		local group = Instance.new("Folder")
		group.Name = "Picnic"
		group.Parent = model
		local cloths = {
			Color3.fromRGB(154, 62, 66),
			Color3.fromRGB(54, 92, 140),
			Color3.fromRGB(70, 118, 88),
			Color3.fromRGB(118, 74, 142),
		}
		picnic(group, facingLights(onSquare(degrees, 25.6), if i % 2 == 0 then 12 else -10), cloths[i], GLOWS[i])
	end

	-- Candle jars all along the rim of the fountain.
	for i = 0, 23 do
		local angle = math.rad(i * 15 + 7.5)
		local rim = Vector3.new(math.cos(angle) * 18.5, WorldParts.GROUND_TOP + 2.44, math.sin(angle) * 18.5)
		candleJar(model, CFrame.new(rim), GLOWS[i % #GLOWS + 1])
	end

	-- Someone brought a telescope.
	local lookout = facingLights(onSquare(96, 27), 0)
	KeepsakeBuilder.item(model, "Telescope", lookout, 2)
	Kit.villagerSpot(model, lookout * CFrame.new(0.4, 0, 3.4), "Stargaze")
	Meshes.place(model, "WoodCrate", lookout * CFrame.new(-2.6, 0, 1.4), C.Plank, M.Wood, Vector3.one * 0.5)

	-- More people standing around, some of them children.
	for i, spot in { { 78, 29.5 }, { 108, 30 }, { 146, 25 }, { 224, 26 }, { 341, 28 } } do
		local at = facingLights(onSquare(spot[1], spot[2]), (i - 3) * 9)
		Kit.villagerSpot(model, at, "Gaze")
		if i % 2 == 1 then
			Kit.villagerSpot(model, at * CFrame.new(2.1, 0, -0.5), "GazeChild")
		end
	end

	-- Lanterns from lamp post to lamp post, between the streets.
	for i = 0, 5 do
		local from = onSquare(i * 60 + 13, Layout.SquareRadius - 2) + Vector3.new(0, 10.6, 0)
		local to = onSquare(i * 60 + 47, Layout.SquareRadius - 2) + Vector3.new(0, 10.6, 0)
		for _, foot in { from, to } do
			local pole = CFrame.new(foot.X, TOP + 5.4, foot.Z)
			Kit.deco(model, "LanternPole", Vector3.new(0.35, 10.8, 0.35), pole, C.DarkTimber, M.Wood)
		end
		lanternString(model, from, to, i)
	end
	return model
end

return AuroraNight
