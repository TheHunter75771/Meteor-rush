--!strict
--[[
	WorldEventService: decides when something special happens in the world.

	One event at a time, and it only starts when there is room for all of it before
	the next giant meteor or shower:
	  Aurora    northern lights on a clear night. More ore from every hit. They are
	            only in the sky, so a giant meteor may fall under them.
	  Bloom     crystals grow in the canyon (BloomService).
	  Merchant  a traveling merchant visits the village (MerchantService). Not in a storm.
	Of the events that are possible, the one that was seen longest ago comes next.
	The numbers are in Config.WorldEvents; what clients can read is in
	Shared/WorldEvents.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local DayCycle = require(ReplicatedStorage.Shared.DayCycle)
local Film = require(ReplicatedStorage.Shared.Film)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local WorldEvents = require(ReplicatedStorage.Shared.WorldEvents)
local BloomService = require(script.Parent.BloomService)
local GiantService = require(script.Parent.GiantService)
local MerchantService = require(script.Parent.MerchantService)
local AuroraNight = require(script.Parent.Parent.World.AuroraNight)

local WorldEventService = {}

local settings = Config.WorldEvents
local STUDIO = RunService:IsStudio()
local ORDER: { WorldEvents.Event } = { "Merchant", "Bloom", "Aurora" }

type EventRules = {
	Length: number,
	Hello: string,
	Bye: string,
	canStart: () -> boolean,
	start: () -> Vector3?, -- returns where it is, if it is somewhere
	step: (() -> boolean)?, -- called every second; false ends it early
	stop: () -> (),
}

local function getNumber(name: string): number
	local value = Workspace:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

local function darkness(): number
	return DayCycle.darkness(DayCycle.hour())
end

-- Seconds of darkness left tonight.
local function nightLeft(): number
	local untilSunrise = (6 - DayCycle.hour()) % 24
	return if untilSunrise > 12 then 0 else untilSunrise / 12 * Config.DayCycle.NightLength
end

local auroraNight: Model? = nil -- what the village puts out for the northern lights. Built once

local RULES: { [WorldEvents.Event]: EventRules } = {
	Aurora = {
		Length = settings.Aurora.Length,
		Hello = `Northern lights! Every hit gives {settings.Aurora.OreBonus}% more ore while they shine.`,
		Bye = "The northern lights fade away.",
		canStart = function()
			local clear = getNumber("CloudAmount") < 0.6 and Workspace:GetAttribute("Storm") ~= true
			return DayCycle.enabled()
				and darkness() > 0.7
				and clear
				and (STUDIO or nightLeft() > settings.Aurora.Length)
		end,
		start = function()
			local night = auroraNight or AuroraNight.build()
			auroraNight = night
			night.Parent = Workspace
			return nil
		end,
		step = function()
			return darkness() > 0.35
		end,
		stop = function()
			if auroraNight then
				auroraNight.Parent = nil
			end
		end,
	},
	Bloom = {
		Length = settings.Bloom.Length,
		Hello = "Crystals are blooming in the canyon! Go and gather some.",
		Bye = "The last crystals crumble to dust.",
		canStart = function()
			return true
		end,
		start = BloomService.start,
		step = BloomService.step,
		stop = BloomService.stop,
	},
	Merchant = {
		Length = settings.Merchant.Length,
		Hello = "A traveling merchant has come to the village with rare goods!",
		Bye = "The merchant packs up and moves on.",
		canStart = function()
			return Workspace:GetAttribute("Storm") ~= true and Workspace:GetAttribute("VillageStorm") ~= "Boarded"
		end,
		start = MerchantService.arrive,
		stop = MerchantService.leave,
	},
}

-- Seconds until the next shower is announced; 0 while one is going on.
local function untilShower(): number
	if STUDIO then
		return math.huge
	elseif Workspace:GetAttribute("ShowerPhase") ~= "Idle" then
		return 0
	end
	local left = getNumber("ShowerStartsAt") - Workspace:GetServerTimeNow() - Config.Shower.WarningTime
	return math.max(0, left)
end

-- The same for the next giant meteor.
local function untilGiant(): number
	if STUDIO then
		return math.huge
	elseif Workspace:GetAttribute("GiantPhase") ~= "Idle" then
		return 0
	end
	return GiantService.nextIn() or math.huge
end

local lastSeen: { [WorldEvents.Event]: number } = {}

local function pick(): WorldEvents.Event?
	local best: WorldEvents.Event? = nil
	local bestSeen = math.huge
	for _, event in ORDER do
		local rules = RULES[event]
		local seen = lastSeen[event] or 0
		local free = math.min(untilShower(), if event == "Aurora" then math.huge else untilGiant())
		if seen < bestSeen and rules.Length <= free and rules.canStart() then
			best = event
			bestSeen = seen
		end
	end
	return best
end

local function run(event: WorldEvents.Event)
	local rules = RULES[event]
	local notify = Remotes.get().Notify
	lastSeen[event] = os.clock()
	local spot = rules.start()
	Workspace:SetAttribute("WorldEventSpot", spot)
	Workspace:SetAttribute("WorldEventEndsAt", Workspace:GetServerTimeNow() + rules.Length)
	Workspace:SetAttribute("WorldEvent", event)
	notify:FireAllClients(rules.Hello, "good", "Info")
	while WorldEvents.timeLeft() > 0 and not Film.isOn() do
		task.wait(1)
		if rules.step and not rules.step() then
			break
		end
	end
	notify:FireAllClients(rules.Bye, "info")
end

-- Puts the northern lights in the sky for the trailer mode, or takes them away.
function WorldEventService.filmLights(on: boolean)
	if on then
		RULES.Aurora.start()
		Workspace:SetAttribute("WorldEventSpot", nil)
		Workspace:SetAttribute("WorldEventEndsAt", Workspace:GetServerTimeNow() + RULES.Aurora.Length)
		Workspace:SetAttribute("WorldEvent", "Aurora")
	else
		Workspace:SetAttribute("WorldEvent", "")
		RULES.Aurora.stop()
	end
end

function WorldEventService.init()
	Workspace:SetAttribute("WorldEvent", "")
	MerchantService.init()
	if not settings.Enabled or Config.Map.World ~= "Earth" then
		return
	end

	task.spawn(function()
		local quietFor = 0 -- seconds since the last shower or event
		while true do
			quietFor += task.wait(1)
			if untilShower() <= 0 or #Players:GetPlayers() == 0 or Film.isOn() then
				quietFor = 0
				continue
			end
			local event = if quietFor >= (if STUDIO then settings.StudioGap else settings.Gap) then pick() else nil
			if event then
				local ok, problem = pcall(run, event)
				if not ok then
					-- One bad event must not stop the next ones.
					warn(`[Meteor Rush] World event {event}: {problem}`)
				end
				Workspace:SetAttribute("WorldEvent", "")
				local stopped, trouble = pcall(RULES[event].stop)
				if not stopped then
					warn(`[Meteor Rush] World event {event}: {trouble}`)
				end
				quietFor = 0
			end
		end
	end)
end

return WorldEventService
