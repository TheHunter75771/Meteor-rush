--!strict
--[[
	SkyService: starts the day and night clock and picks the weather.

	Published as Workspace attributes, so every client (and other scripts, like
	the village lamps) can follow along:
	  DayStartedAt  server time the clock started (see Shared.DayCycle)
	  IsNight       true from dusk to dawn
	  Weather       "Clear" | "Breezy" | "Fog" | "Rain"
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local DayCycle = require(ReplicatedStorage.Shared.DayCycle)

local SkyService = {}

local random = Random.new()

local function pickWeather(current: string): string
	-- Never the same twice in a row.
	local names: { string } = {}
	local total = 0
	for name, chance in Config.Weather.Chances do
		if name ~= current and chance > 0 then
			table.insert(names, name)
			total += chance
		end
	end
	local roll = random:NextNumber() * total
	for _, name in names do
		roll -= Config.Weather.Chances[name]
		if roll <= 0 then
			return name
		end
	end
	return "Clear"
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
	task.spawn(function()
		local weather = "Clear"
		while true do
			local length = if RunService:IsStudio()
				then Config.Weather.StudioTime
				else random:NextNumber(Config.Weather.MinTime, Config.Weather.MaxTime)
			local endsAt = os.clock() + length
			while os.clock() < endsAt do
				-- Showers get a clear sky, so the falling stars are easy to see.
				local phase = Workspace:GetAttribute("ShowerPhase")
				local showering = phase == "Warning" or phase == "Active"
				Workspace:SetAttribute("Weather", if showering then "Clear" else weather)
				task.wait(1)
			end
			weather = pickWeather(weather)
		end
	end)
end

return SkyService
