--!strict
--[[
	PlotSpots: where each player plot stands, worked out from Config.Map.PlotSpots.
	The terrain, the plot builder, meteors and animals all ask this module, so
	moving a plot only takes one edit in Config.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Layout = require(ReplicatedStorage.Shared.RefineryLayout)

local PlotSpots = {}

local HALF = Config.Map.PlotSize / 2
local HALF_LENGTH = Config.Map.PlotLength / 2
-- The Drone Bay's deck beside each plot, along the plot from its middle.
local DECK_ALONG = Layout.DroneDeck.Z - Layout.CenterZ
local DECK_HALF = Layout.DroneDeck.Length / 2
local DECK_OUT = HALF + Layout.DroneDeck.Depth + 1

-- The middle of a plot, at height 0.
function PlotSpots.center(index: number): Vector3
	local spot = Config.Map.PlotSpots[index]
	local angle = math.rad(spot.Angle)
	return Vector3.new(math.cos(angle) * spot.Distance, 0, math.sin(angle) * spot.Distance)
end

-- The middle of the square at the back of a plot, by the ore drop. Meteors that
-- should land near a plot are measured from here, not from the village side.
function PlotSpots.workEnd(index: number): Vector3
	local center = PlotSpots.center(index)
	return center + center.Unit * (HALF_LENGTH - HALF)
end

-- Unit directions of every plot, worked out once because distance() runs for
-- every square of the terrain.
local list: { { cos: number, sin: number, distance: number } } = {}
for _, spot in Config.Map.PlotSpots do
	local angle = math.rad(spot.Angle)
	table.insert(list, { cos = math.cos(angle), sin = math.sin(angle), distance = spot.Distance })
end

-- Studs from (x, z) to the edge of the nearest plot. Negative = on a plot, 0 = where its
-- Drone Bay is or will be: level ground that is kept free.
function PlotSpots.distance(x: number, z: number): number
	local best = math.huge
	for _, plot in list do
		-- How far away it is along the line to the village, and to the side.
		local out = x * plot.cos + z * plot.sin - plot.distance
		local across = z * plot.cos - x * plot.sin
		local along = math.abs(out) - HALF_LENGTH
		local side = math.abs(across) - HALF
		local away = if along > 0 and side > 0 then math.sqrt(along * along + side * side) else math.max(along, side)
		if across > HALF and away > 0 then
			local deckAlong = math.max(math.abs(out - DECK_ALONG) - DECK_HALF, 0)
			local deckOut = math.max(across - DECK_OUT, 0)
			away = math.min(away, math.sqrt(deckAlong * deckAlong + deckOut * deckOut))
		end
		best = math.min(best, away)
	end
	return best
end

return PlotSpots
