--!strict
--[[
	DayCycle: what time of day it is. Server and clients work it out from the
	shared server clock, so nothing has to be sent every frame.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local DayCycle = {}

local SUNRISE = 6
local SUNSET = 18

function DayCycle.enabled(): boolean
	return Config.DayCycle.Enabled and Config.Map.World == "Earth"
end

-- Seconds into a full day (starting at sunrise) for an hour 0..24.
local function secondsAt(hour: number): number
	local day, night = Config.DayCycle.DayLength, Config.DayCycle.NightLength
	local sinceSunrise = (hour - SUNRISE) % 24
	if sinceSunrise < SUNSET - SUNRISE then
		return sinceSunrise / 12 * day
	end
	return day + (sinceSunrise - 12) / 12 * night
end

local held: number? = nil

-- Stops the clock at this hour on this side (server or device); nil lets it run
-- again. For the trailer mode.
function DayCycle.hold(hour: number?)
	held = hour
end

-- The hour of the day right now, 0 to 24.
function DayCycle.hour(): number
	if held then
		return held
	end
	if not DayCycle.enabled() then
		return Config.Worlds[Config.Map.World].ClockTime
	end
	local day, night = Config.DayCycle.DayLength, Config.DayCycle.NightLength
	local startedAt = Workspace:GetAttribute("DayStartedAt")
	local now = Workspace:GetServerTimeNow()
	local elapsed = if typeof(startedAt) == "number" then now - startedAt else 0
	if RunService:IsStudio() then
		elapsed *= Config.DayCycle.StudioSpeed
	end
	local seconds = (secondsAt(Config.DayCycle.StartHour) + elapsed) % (day + night)
	if seconds < day then
		return SUNRISE + seconds / day * 12
	end
	return (SUNSET + (seconds - day) / night * 12) % 24
end

-- How dark it is: 0 in the day, 1 at night, in between at dawn and dusk.
function DayCycle.darkness(hour: number): number
	if not DayCycle.enabled() then
		return 0
	end
	local fromNoon = math.abs(hour - 12) -- 6 at sunrise and sunset
	return math.clamp((fromNoon - 5.7) / 1.3, 0, 1)
end

-- How orange the sky is: 1 right at sunrise and sunset, 0 the rest of the time.
function DayCycle.glow(hour: number): number
	if not DayCycle.enabled() then
		return 0
	end
	return math.clamp(1 - math.abs(math.abs(hour - 12) - 5.9) / 1.1, 0, 1)
end

return DayCycle
