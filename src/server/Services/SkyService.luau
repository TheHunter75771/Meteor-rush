--!strict
--[[
	SkyService: starts the day and night clock and runs the weather.

	The weather moves from one kind to the next the way real weather does: clouds
	gather before any rain, the wind picks up just ahead of it, a storm grows out
	of rain, and mist rises from wet ground afterwards. Fog forms before sunrise
	and burns off in the morning. The kinds, and what can follow what, are in
	Config.Weather. Snow never mixes with rain: one waits until the other has stopped.

	Published as Workspace attributes, so every client (and other scripts, like
	the village lamps) can follow along:
	  DayStartedAt  server time the clock started (see Shared.DayCycle)
	  IsNight       true from dusk to dawn
	  Weather       "Clear" | "Breezy" | "Cloudy" | "Fog" | "Rain" | "Snow", in one word
	  CloudAmount, RainAmount, FogAmount, GroundWet   0 to 1, changing gradually
	  SnowAmount    how hard it snows, 0 to 1
	  SnowCover     how much snow lies on the land, 0 to 1; it melts slowly
	  WindSpeed     studs per second, before gusts
	  Lightning     a new Vector3 for every far-off strike: degrees, studs away, seed
	  Storm         true from the moment a thunderstorm is on its way until it moves on
	  FloodLevel    height of the flood water in studs (see Shared.Flood)
	What the weather does to the land is in StormService.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local DayCycle = require(ReplicatedStorage.Shared.DayCycle)
local Film = require(ReplicatedStorage.Shared.Film)
local WorldEvents = require(ReplicatedStorage.Shared.WorldEvents)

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
	local night = DayCycle.darkness(hour) > 0.35
	local function chanceOf(name: string): number
		local colder = night and settings.Kinds[name].Snow ~= nil
		return options[name] * (if colder then settings.Snow.NightChance else 1)
	end
	for name in options do
		if name ~= "Fog" or foggyHour(hour) then
			table.insert(names, name)
			total += chanceOf(name)
		end
	end
	local roll = random:NextNumber() * total
	for _, name in names do
		roll -= chanceOf(name)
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

type Air = {
	Clouds: number,
	Rain: number,
	Snow: number,
	Cover: number,
	Fog: number,
	Wind: number,
	Wet: number,
	Flood: number,
}

-- One step of the weather. `dt` is in weather seconds, which can run faster than real ones.
-- `landDt` leaves out the hurry before a meteor shower: water can't drain in a blink,
-- and snow can't melt in one.
local function advance(air: Air, kind: string, dt: number, landDt: number, now: number)
	local target = settings.Kinds[kind]
	air.Clouds = drift(air.Clouds, target.Clouds, dt, settings.CloudTime)

	-- No rain until the clouds have closed, and it never falls evenly.
	local swell = 0.8 + 0.4 * math.noise(now / 23, 4.2)
	local closed = smooth(air.Clouds, 0.55, 0.8)
	local rain = if air.Snow > 0.05 then 0 else target.Rain * swell * closed
	air.Rain = math.clamp(drift(air.Rain, rain, dt, settings.RainTime), 0, 1)
	local snowfall = if air.Rain > 0.05 then 0 else (target.Snow or 0) * swell * closed
	air.Snow = math.clamp(drift(air.Snow, snowfall, dt, settings.Snow.StartTime), 0, 1)

	-- The gust front: the wind rises just before the first drops.
	local front = if target.Rain > 0.5 and air.Rain < 0.3 and air.Clouds > 0.5 then 6 else 0
	air.Wind += (target.Wind + front - air.Wind) * math.min(1, dt / 10)

	local dry = 1 - air.Rain
	air.Wet = math.clamp(air.Wet + dt * (air.Rain / 25 - dry * dry * (1 + air.Wind / 12) / settings.DryTime), 0, 1)

	-- Snow piles up while it falls. Afterwards it melts, and leaves the ground damp.
	local snow = settings.Snow
	local melt = math.clamp(1 - air.Snow * 6, 0, 1) * (1 + air.Rain * (snow.RainMelts - 1)) / snow.MeltTime
	if air.Cover > 0 and melt > 0 then
		air.Wet = math.max(air.Wet, drift(air.Wet, math.min(0.4, air.Cover), dt, 40))
	end
	air.Cover = math.clamp(air.Cover + landDt * (air.Snow / snow.CoverTime - melt), 0, 1)

	-- Flood water, 0 (none) to 1 (as high as it gets). Light rain drains away as
	-- fast as it falls, ordinary rain fills the rivers, only a storm goes higher.
	local flood = settings.Flood
	local most = if air.Rain > 0.85 then 1 else (flood.RainTop - flood.Lowest) / (flood.StormTop - flood.Lowest)
	local pour = math.clamp((air.Rain - 0.45) / 0.55, 0, 1)
	if pour > 0 and air.Flood < most then
		air.Flood = math.min(most, air.Flood + pour * landDt / flood.RiseTime)
	else
		air.Flood = math.max(0, air.Flood - (1 - pour) * landDt / flood.DrainTime)
	end

	-- Mist hangs over wet ground once the rain stops, unless the wind blows it away.
	local mist = 0.35 * air.Wet * smooth(1 - air.Rain, 0.7, 1) * (1 - smooth(air.Wind, 4, 10))
	air.Fog = drift(air.Fog, math.max(target.Fog, mist), dt, settings.FogTime)
end

local function describe(air: Air): string
	if air.Rain > 0.12 then
		return "Rain"
	elseif air.Snow > 0.12 then
		return "Snow"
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
	Workspace:SetAttribute("SnowAmount", round(air.Snow))
	Workspace:SetAttribute("SnowCover", round(air.Cover))
	Workspace:SetAttribute("FogAmount", round(air.Fog))
	Workspace:SetAttribute("GroundWet", round(air.Wet))
	Workspace:SetAttribute("WindSpeed", math.round(air.Wind * 10) / 10)
	Workspace:SetAttribute("Weather", describe(air))
	local flood = settings.Flood
	local level = if flood.Enabled then flood.Lowest + (flood.StormTop - flood.Lowest) * air.Flood else flood.Lowest
	Workspace:SetAttribute("FloodLevel", math.round(level * 100) / 100)
end

local function runWeather()
	local clear = settings.Kinds.Clear
	local air: Air = {
		Clouds = clear.Clouds,
		Rain = 0,
		Snow = 0,
		Cover = 0,
		Fog = 0,
		Wind = clear.Wind,
		Wet = 0,
		Flood = 0,
	}
	publish(air)
	local kind = "Clear"
	local speed = if RunService:IsStudio() then settings.StudioSpeed else 1
	local left = random:NextNumber(settings.MinTime, settings.MaxTime)
	local strikeIn = 5
	-- Weathers that are sure to come first, for testing.
	local coming: { string } = if RunService:IsStudio() then table.clone(settings.StudioFirst) else {}
	if #coming > 0 then
		kind = table.remove(coming, 1) :: string
		left = settings.MaxTime * (settings.Kinds[kind].Lasts or 1)
	end

	while true do
		local dt = task.wait(1) * speed
		if Film.isOn() then
			continue -- TrailerService makes the weather
		end
		local passed = dt
		local hour = DayCycle.hour()
		-- Showers and northern lights get a clear sky, so they are easy to see.
		local phase = Workspace:GetAttribute("ShowerPhase")
		if phase == "Warning" or phase == "Active" or WorldEvents.isOn("Aurora") then
			kind = "Clear"
			left = settings.MinTime
			dt *= 5
		else
			left -= dt
			local burnedOff = kind == "Fog" and hour > 9 and hour < 18
			if left <= 0 or burnedOff then
				kind = table.remove(coming, 1) or pickNext(kind, hour)
				left = random:NextNumber(settings.MinTime, settings.MaxTime) * (settings.Kinds[kind].Lasts or 1)
			end
		end
		advance(air, kind, dt, passed, Workspace:GetServerTimeNow())
		publish(air)
		Workspace:SetAttribute("Storm", settings.Kinds[kind].Lightning == true)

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
