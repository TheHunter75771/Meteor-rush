--!strict
--[[
	VillageStorm: how far the village is with getting ready for a storm.

	StormService sets two Workspace attributes:
	  VillageStorm    "Calm" | "Boarding" | "Boarded" | "Clearing"
	  VillageStormAt  server time that state began

	Every sandbag pile and boarded window has its own moment in the work, so they
	go up one after another, at the same time for everyone. Anything that wants to
	join in (villagers carrying planks, for example) can ask the same questions.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

export type State = "Calm" | "Boarding" | "Boarded" | "Clearing"

local VillageStorm = {}

function VillageStorm.state(): State
	local value = Workspace:GetAttribute("VillageStorm")
	if value == "Boarding" or value == "Boarded" or value == "Clearing" then
		return value
	end
	return "Calm"
end

-- How much of the village is boarded up right now, 0 to 1.
function VillageStorm.progress(): number
	local state = VillageStorm.state()
	if state == "Calm" then
		return 0
	elseif state == "Boarded" then
		return 1
	end
	local began = Workspace:GetAttribute("VillageStormAt")
	local passed = if typeof(began) == "number" then Workspace:GetServerTimeNow() - began else 0
	local done = math.clamp(passed / Config.Weather.VillagePrepTime, 0, 1)
	return if state == "Boarding" then done else 1 - done
end

-- When the thing at this spot gets its turn, 0 (first) to 1 (last).
function VillageStorm.turn(position: Vector3): number
	return (math.abs(math.noise(position.X * 0.37, position.Y * 0.61, position.Z * 0.37)) * 37) % 0.94 + 0.03
end

-- Should the thing at this spot be boarded up at this moment?
function VillageStorm.isBoarded(position: Vector3): boolean
	return VillageStorm.progress() >= VillageStorm.turn(position)
end

return VillageStorm
