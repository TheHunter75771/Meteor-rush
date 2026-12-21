--!strict
--[[
	SkyService: starts the day and night clock and runs the weather.

	The weather moves from one kind to the next the way real weather does: clouds
	gather before any rain, the wind picks up just ahead of it, a storm grows out
	of rain, and mist rises from wet ground afterwards. Fog forms before sunrise
	and burns off in the morning. The kinds, and what can follow what, are in
	Config.Weather.

	Published as Workspace attributes, so every client (and other scripts, like
	the village lamps) can follow along:
	  DayStartedAt  server time the clock started (see Shared.DayCycle)
	  IsNight       true from dusk to dawn
	  Weather       "Clear" | "Breezy" | "Cloudy" | "Fog" | "Rain", in one word
	  CloudAmount, RainAmount, FogAmount, GroundWet   0 to 1, changing gradually
	  WindSpeed     studs per second, before gusts
	  Lightning     a new Vector3 for every strike: degrees, studs away, seed
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local DayCycle = require(ReplicatedStorage.Shared.DayCycle)

local SkyService = {}

local settings = Config.Weather
local random = Random.new()

-- Fog needs the cool air from the end of the night until the sun is well up.
local function foggyHour(hour: number): boolean
	return hour > 3 and hour < 8.5
end

local function pickNext(current: string, hour: number): string
	local options = settings.Kinds[current].Next
	local total = 0
	local names: { string } = {}
	for name, chance in options do
		if name ~= "Fog" or foggyHour(hour) then
			table.insert(names, name)
			total += chance
		end
	end
	local roll = random:NextNumber() * total
	for _, name in names do
		roll -= options[name]
		if roll <= 0 then
			return name
		end
	end
	return "Clear"
end

-- Moves value towards target, a full step of 1 taking `seconds`.
local function drift(value: number, target: number, dt: number, seconds: number): number
	local most = dt / seconds
	return value + math.clamp(target - value, -most, most)
end

local function smooth(value: number, from: number, to: number): number
	local t = math.clamp((value - from) / (to - from), 0, 1)
	return t * t * (3 - 2 * t)
end

type Air = { Clouds: number, Rain: number, Fog: number, Wind: number, Wet: number }

-- One step of the weather. `dt` is in weather seconds, which can run faster than real ones.
local function advance(air: Air, kind: string, hour: number, dt: number, now: number)
	local target = settings.Kinds[kind]
	air.Clouds = drift(air.Clouds, target.Clouds, dt, settings.CloudTime)

	-- No rain until the clouds have closed, and it never falls evenly.
	local swell = 0.8 + 0.4 * math.noise(now / 23, 4.2)
	local rain = target.Rain * swell * smooth(air.Clouds, 0.55, 0.8)
	air.Rain = math.clamp(drift(air.Rain, rain, dt, settings.RainTime), 0, 1)

	-- The gust front: the wind rises just before the first drops.
	local front = if target.Rain > 0.5 and air.Rain < 0.3 and air.Clouds > 0.5 then 6 else 0
	air.Wind += (target.Wind + front - air.Wind) * math.min(1, dt / 10)

	local dry = 1 - air.Rain
	air.Wet = math.clamp(air.Wet + dt * (air.Rain / 25 - dry * dry * (1 + air.Wind / 12) / settings.DryTime), 0, 1)
	-- Mist hangs over wet ground once the rain stops, unless the wind blows it away.
	local mist = 0.35 * air.Wet * smooth(1 - air.Rain, 0.7, 1) * (1 - smooth(air.Wind, 4, 10))
	air.Fog = drift(air.Fog, math.max(target.Fog, mist), dt, settings.FogTime)
end

local function describe(air: Air): string
	if air.Rain > 0.12 then
		return "Rain"
	elseif air.Fog > 0.5 then
		return "Fog"
	elseif air.Clouds > 0.7 then
		return "Cloudy"
	elseif air.Wind > 9 then
		return "Breezy"
	end
	return "Clear"
end

local function publish(air: Air)
	local function round(value: number): number
		return math.round(value * 200) / 200
	end
	Workspace:SetAttribute("CloudAmount", round(air.Clouds))
	Workspace:SetAttribute("RainAmount", round(air.Rain))
	Workspace:SetAttribute("FogAmount", round(air.Fog))
	Workspace:SetAttribute("GroundWet", round(air.Wet))
	Workspace:SetAttribute("WindSpeed", math.round(air.Wind * 10) / 10)
	Workspace:SetAttribute("Weather", describe(air))
end

local function runWeather()
	local clear = settings.Kinds.Clear
	local air: Air = { Clouds = clear.Clouds, Rain = 0, Fog = 0, Wind = clear.Wind, Wet = 0 }
	publish(air)
	local kind = "Clear"
	local speed = if RunService:IsStudio() then settings.StudioSpeed else 1
	local left = random:NextNumber(settings.MinTime, settings.MaxTime)
	local strikeIn = 5

	while true do
		local dt = task.wait(1) * speed
		local hour = DayCycle.hour()
		-- Showers get a clear sky, so the falling stars are easy to see.
		local phase = Workspace:GetAttribute("ShowerPhase")
		if phase == "Warning" or phase == "Active" then
			kind = "Clear"
			left = settings.MinTime
			dt *= 5
		else
			left -= dt
			local burnedOff = kind == "Fog" and hour > 9 and hour < 18
			if left <= 0 or burnedOff then
				kind = pickNext(kind, hour)
				left = random:NextNumber(settings.MinTime, settings.MaxTime)
			end
		end
		advance(air, kind, hour, dt, Workspace:GetServerTimeNow())
		publish(air)

		if settings.Kinds[kind].Lightning and air.Rain > 0.5 then
			strikeIn -= dt / speed -- real seconds, so testing doesn't flash faster
			if strikeIn <= 0 then
				strikeIn = settings.LightningEvery * random:NextNumber(0.4, 1.8)
				Workspace:SetAttribute(
					"Lightning",
					Vector3.new(random:NextNumber(0, 360), random:NextNumber(900, 7000), random:NextInteger(1, 100000))
				)
			end
		end
	end
end

function SkyService.init()
	Workspace:SetAttribute("DayStartedAt", Workspace:GetServerTimeNow())
	Workspace:SetAttribute("IsNight", false)
	Workspace:SetAttribute("Weather", "Clear")

	task.spawn(function()
		while true do
			Workspace:SetAttribute("IsNight", DayCycle.darkness(DayCycle.hour()) > 0.35)
			task.wait(1)
		end
	end)

	if Config.Map.World ~= "Earth" then
		return -- no air on the Moon
	end
	task.spawn(runWeather)
end

return SkyService
