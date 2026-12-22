--!strict
--[[
	VillageWear: where feet, carts and animals have worn the village green down.

	Buildings that stand straight in tall grass look like toys. The builders tell
	this module where people walk (around walls, up to counters, short cuts
	between roads), and `apply` paints it into the terrain at the end: bare earth
	where it is worst, and short trampled turf around that. Only Grass terrain
	grows blades, so the worn places have none.

	It only repaints ground that is flat, dry and still grass. No parts are made.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local EarthShape = require(script.Parent.EarthShape)
local WorldParts = require(script.Parent.WorldParts)

local VillageWear = {}

local M = Enum.Material
local TOP = WorldParts.GROUND_TOP
local CELL = EarthShape.CELL

-- How worn a square of terrain is: 0 is untouched, and 1 has no grass left.
local worn: { [Vector3]: number } = {}

local function cellAt(x: number, z: number): (number, number)
	return math.floor(x / CELL), math.floor(z / CELL)
end

-- Wears down every square within `reach` studs of a shape. `distance` gives how
-- far a spot is from it.
local function wear(
	low: Vector3,
	high: Vector3,
	reach: number,
	strength: number,
	distance: (x: number, z: number) -> number
)
	local x0, z0 = cellAt(low.X - reach, low.Z - reach)
	local x1, z1 = cellAt(high.X + reach, high.Z + reach)
	for cx = x0, x1 do
		for cz = z0, z1 do
			local away = distance((cx + 0.5) * CELL, (cz + 0.5) * CELL)
			if away < reach then
				local key = Vector3.new(cx, 0, cz)
				local amount = strength * (1 - math.max(0, away) / reach)
				worn[key] = math.max(worn[key] or 0, amount)
			end
		end
	end
end

-- Around a building, or a yard. `at` is its middle, and `width` runs along X.
function VillageWear.around(at: CFrame, width: number, depth: number, reach: number, strength: number?)
	local half = math.sqrt(width * width + depth * depth) / 2
	local spot = at.Position
	local toLocal = at:Inverse()
	local size = Vector3.new(half, 0, half)
	wear(spot - size, spot + size, reach, strength or 1, function(x, z)
		local inside = toLocal * Vector3.new(x, spot.Y, z)
		local dx, dz = math.abs(inside.X) - width / 2, math.abs(inside.Z) - depth / 2
		return math.sqrt(math.max(dx, 0) ^ 2 + math.max(dz, 0) ^ 2)
	end)
end

-- A round patch, for a well or the foot of a tree.
function VillageWear.spot(spot: Vector3, radius: number, reach: number, strength: number?)
	local size = Vector3.new(radius, 0, radius)
	wear(spot - size, spot + size, reach, strength or 1, function(x, z)
		return math.sqrt((x - spot.X) ^ 2 + (z - spot.Z) ^ 2) - radius
	end)
end

-- A path people have trodden from one place to another. It bends a little to
-- one side, because nobody walks a ruled line. `bend` is in studs.
function VillageWear.path(from: Vector3, to: Vector3, width: number, bend: number, strength: number?)
	local along = to - from
	local side = Vector3.new(-along.Z, 0, along.X).Unit
	local steps = math.max(2, math.ceil(along.Magnitude / 3))
	for i = 0, steps do
		local t = i / steps
		local spot = from + along * t + side * (math.sin(t * math.pi) * bend)
		VillageWear.spot(spot, width / 2, 5, strength)
	end
end

-- Paints everything asked for since the last time into the terrain.
function VillageWear.apply()
	local look = Config.Village.Wear
	local size = Vector3.new(CELL, 4, CELL)
	for key, amount in worn do
		local x, z = (key.X + 0.5) * CELL, (key.Z + 0.5) * CELL
		local code = EarthShape.groundCodeAt(x, z)
		if code ~= EarthShape.Ground.Grass and code ~= EarthShape.Ground.LeafyGrass then
			continue
		end
		if math.abs(EarthShape.heightAt(x, z) - TOP) > 0.5 or EarthShape.waterDistanceAt(x, z) < look.ShoreGap then
			continue
		end
		-- Uneven edges, the same on every server.
		local worst = amount + math.noise(x / 9, z / 9, 5.3) * look.Raggedness
		local material = if worst > look.Bare then M.Ground elseif worst > look.Trampled then M.LeafyGrass else nil
		if material then
			Workspace.Terrain:FillBlock(CFrame.new(x, TOP - 2, z), size, material)
		end
	end
	table.clear(worn)
end

return VillageWear
