--!strict
--[[
	Flood: how high the flood water stands, for the server and every client.

	SkyService works the level out from the rain and publishes it as the Workspace
	attribute FloodLevel (a height in studs). The water is one flat surface, so
	how deep it is somewhere is just the level minus the height of the ground.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local Flood = {}

-- Lakes and rivers stand at -2, so anything lower can't be seen.
local HIDDEN = -2.05

function Flood.level(): number
	local value = Workspace:GetAttribute("FloodLevel")
	return if typeof(value) == "number" then value else Config.Weather.Flood.Lowest
end

-- True while there is flood water anywhere on the map.
function Flood.active(): boolean
	return Flood.level() > HIDDEN
end

-- How deep the flood is over ground at this height, 0 if it is dry.
function Flood.depth(groundHeight: number): number
	return if Flood.active() then math.max(0, Flood.level() - groundHeight) else 0
end

return Flood
