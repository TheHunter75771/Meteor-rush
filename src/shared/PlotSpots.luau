--!strict
--[[
	PlotSpots: where each player plot stands, worked out from Config.Map.PlotSpots.
	The terrain, the plot builder, meteors and animals all ask this module, so
	moving a plot only takes one edit in Config.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local PlotSpots = {}

local HALF = Config.Map.PlotSize / 2

-- The middle of a plot, at height 0.
function PlotSpots.center(index: number): Vector3
	local spot = Config.Map.PlotSpots[index]
	local angle = math.rad(spot.Angle)
	return Vector3.new(math.cos(angle) * spot.Distance, 0, math.sin(angle) * spot.Distance)
end

-- Unit directions of every plot, worked out once because distance() runs for
-- every square of the terrain.
local list: { { cos: number, sin: number, distance: number } } = {}
for _, spot in Config.Map.PlotSpots do
	local angle = math.rad(spot.Angle)
	table.insert(list, { cos = math.cos(angle), sin = math.sin(angle), distance = spot.Distance })
end

-- Studs from (x, z) to the edge of the nearest plot. Negative = on a plot.
function PlotSpots.distance(x: number, z: number): number
	local best = math.huge
	for _, plot in list do
		-- How far away it is along the line to the village, and to the side.
		local along = math.abs(x * plot.cos + z * plot.sin - plot.distance) - HALF
		local side = math.abs(z * plot.cos - x * plot.sin) - HALF
		local away = if along > 0 and side > 0 then math.sqrt(along * along + side * side) else math.max(along, side)
		best = math.min(best, away)
	end
	return best
end

return PlotSpots
