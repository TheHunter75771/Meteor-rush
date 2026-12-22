--!strict
--[[
	WayBuilder: shows new players the way without words on the screen.

	Lamps and orange pennants line the trail out of the back gate, toward the
	meteors. Lights in the floor lead from the drop pad along the belt to the
	front of the plot, past a sign for the pickaxe shop. The numbers are in
	Config.Way.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Layout = require(ReplicatedStorage.Shared.RefineryLayout)
local WayLights = require(ReplicatedStorage.Shared.WayLights)
local EarthShape = require(script.Parent.EarthShape)
local VillageMeshes = require(script.Parent.VillageMeshes)
local WorldParts = require(script.Parent.WorldParts)

local WayBuilder = {}

local add = WorldParts.detail

local METAL = Enum.Material.Metal
local WOOD = Enum.Material.Wood
local PAINT = Enum.Material.SmoothPlastic
local NEON = Enum.Material.Neon

local STEEL = Color3.fromRGB(58, 62, 68)
local TIMBER = Color3.fromRGB(86, 62, 44)
local WARM = Color3.fromRGB(255, 196, 120)
local PENNANT = Color3.fromRGB(226, 104, 36) -- the glow of a meteor's cracks

local PICK_STEEL = Color3.fromRGB(176, 184, 196)
local PICK_WOOD = Color3.fromRGB(134, 92, 56)

-- A pickaxe hung flat against a board. `at` is the middle of the board with
-- -Z facing the reader.
function WayBuilder.pickaxe(parent: Instance, at: CFrame, scale: number)
	-- The kit's head runs along Z, so turn it to lie across the board.
	local turned = at * CFrame.Angles(0, 0, math.rad(35)) * CFrame.Angles(0, math.rad(90), 0)
	local size = Vector3.one * scale
	VillageMeshes.place(parent, "SteelPickGrip", turned, PICK_WOOD, WOOD, size)
	VillageMeshes.place(parent, "SteelPickHead", turned, PICK_STEEL, METAL, size)
end

-- Lamps with pennants on both sides of the trail out of the back gate.
local function buildTrailLamps(parent: Instance, base: CFrame)
	for i, spot in Config.Way.TrailLamps do
		for _, side in { -1, 1 } do
			local flat = base * CFrame.new(side * spot.X, 0, Layout.YardBackZ + spot.Y)
			-- The ground isn't level out here.
			local ground = EarthShape.heightAt(flat.X, flat.Z)
			local at = flat.Rotation + Vector3.new(flat.X, ground, flat.Z)
			add(parent, "WayPost", Vector3.new(0.5, 9, 0.5), at * CFrame.new(0, 3.5, 0), TIMBER, WOOD, { Solid = true })
			add(parent, "WayCap", Vector3.new(1.3, 0.3, 1.3), at * CFrame.new(0, 9.1, 0), STEEL, METAL)
			local lamp = add(parent, "NightLamp", Vector3.new(0.8, 1, 0.8), at * CFrame.new(0, 8.45, 0), WARM, NEON)
			lamp.CanQuery = false
			CollectionService:AddTag(lamp, "NightLamp")
			-- Real lights cost a lot on phones, so only the first pair has them.
			if i == 1 then
				WorldParts.light(lamp, WARM, 26, 1.3)
			end
			local pennant = add(
				parent,
				"WayPennant",
				Vector3.new(1.7, 4.2, 0.12),
				at * CFrame.new(side * 1.15, 5.4, 0),
				PENNANT,
				PAINT
			)
			pennant.CanQuery = false
		end
	end
end

-- Two rows of lights in the floor along the belt, from the drop pad to the front ramp.
local function buildFloorLights(parent: Instance, base: CFrame)
	local from, to = Layout.PadZ - 7, Layout.YardFrontZ + 3
	local steps = math.floor((from - to) / Config.Way.LaneSpacing)
	for i = 0, steps do
		local z = from - i * (from - to) / steps
		for _, side in { -1, 1 } do
			local at = base * CFrame.new(side * Config.Way.LaneX, 0.17, z)
			WayLights.mark(add(parent, "LaneLight", Vector3.new(0.9, 0.1, 3.4), at, WARM, NEON), "Paid")
		end
	end
end

-- The sign beside the hopper, read from the drop pad.
local function buildShopSign(parent: Instance, base: CFrame)
	local at = base * CFrame.new(Config.Way.SignX, 0, Layout.HopperZ + 5) * CFrame.Angles(0, math.pi, 0)
	for _, side in { -1, 1 } do
		add(
			parent,
			"WaySignPost",
			Vector3.new(0.5, 13, 0.5),
			at * CFrame.new(side * 3.2, 6.5, 0.4),
			TIMBER,
			WOOD,
			{ Solid = true }
		)
	end
	add(parent, "WayBoard", Vector3.new(7, 6, 0.4), at * CFrame.new(0, 9.8, 0), Color3.fromRGB(126, 92, 62), WOOD)
	local plate = add(
		parent,
		"WayPlate",
		Vector3.new(6.6, 2.4, 0.2),
		at * CFrame.new(0, 8.2, -0.25),
		Color3.fromRGB(38, 40, 44),
		METAL
	)
	local screen = WorldParts.surfaceScreen(plate, "Text", Enum.NormalId.Front)
	for i, line in { "PICKAXE SHOP", "in the village ahead" } do
		WorldParts.screenText(
			screen,
			"Line" .. i,
			line,
			UDim2.fromScale(0.05, if i == 1 then 0.08 else 0.56),
			UDim2.fromScale(0.9, if i == 1 then 0.48 else 0.36),
			if i == 1 then Color3.fromRGB(255, 226, 170) else Color3.fromRGB(214, 214, 220),
			Enum.Font.FredokaOne
		)
	end
	WayLights.mark(plate, "Paid", true)
	WayBuilder.pickaxe(parent, at * CFrame.new(0, 11.1, -0.5), 0.8)
end

function WayBuilder.build(plot: Model, base: CFrame)
	local folder = Instance.new("Folder")
	folder.Name = "Way"
	buildTrailLamps(folder, base)
	buildFloorLights(folder, base)
	buildShopSign(folder, base)
	folder.Parent = plot
end

return WayBuilder
