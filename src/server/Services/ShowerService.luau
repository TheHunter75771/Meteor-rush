--!strict
--[[
	ShowerService: the meteor shower event.

	Every Config.Shower.Interval seconds (15 minutes; Config.Shower.StudioInterval
	when testing in Studio) a shower starts:
	  1. Warning: Config.Shower.WarningTime seconds before, everyone is told.
	  2. Active: for Config.Shower.Duration seconds, a meteor falls every
	     Config.Shower.SpawnEvery seconds. They are Shower meteors (more ore),
	     and some are Golden (much more ore, tougher).
	  3. Back to Idle until the next one.

	The schedule is published as Workspace attributes so every client can
	show the same countdown and change the sky:
	  ShowerPhase    "Idle" | "Warning" | "Active"
	  ShowerStartsAt server time (Workspace:GetServerTimeNow()) of the next start
	  ShowerEndsAt   server time it ends
	  ShowerCalled   true from the start of a called (bought) shower to the next start
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Film = require(ReplicatedStorage.Shared.Film)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local MeteorService = require(script.Parent.MeteorService)

local ShowerService = {}

-- A shower that a player called. Started turns true when it begins.
export type Request = { Name: string, Started: boolean }

local requests: { Request } = {}
local paidRunning = false

local random = Random.new()

-- Seconds from the start of one shower to the start of the next.
function ShowerService.interval(): number
	return if RunService:IsStudio() then Config.Shower.StudioInterval else Config.Shower.Interval
end

local function setPhase(phase: string, startsAt: number)
	Workspace:SetAttribute("ShowerPhase", phase)
	Workspace:SetAttribute("ShowerStartsAt", startsAt)
	Workspace:SetAttribute("ShowerEndsAt", startsAt + Config.Shower.Duration)
end

local function notifyAll(text: string, kind: string, sound: string?)
	Remotes.get().Notify:FireAllClients(text, kind, sound)
end

-- A called shower was paid for, so nothing in it may be random: Roblox counts that as a
-- paid random item, with rules of its own. It has no Golden meteors, and its meteors are
-- marked Called, so they give no Star Shards and no ores for the collection book.
local function runShower(endsAt: number, called: boolean)
	MeteorService.setShowerActive(true)
	notifyAll(
		if called
			then `METEOR SHOWER! Every blue meteor gives {Config.Shower.ShowerOreMultiplier}x ore!`
			else "METEOR SHOWER! Blue meteors give 2x ore, Golden give 5x!",
		"good",
		"None" -- the sky rumbles (ShowerController)
	)
	while Workspace:GetServerTimeNow() < endsAt and not Film.isOn() do
		if #Players:GetPlayers() > 0 and MeteorService.countActive() < Config.Shower.MaxActive then
			local golden = not called and random:NextNumber() < Config.Shower.GoldenChance
			local kind: MeteorService.MeteorKind = if golden then "Golden" else "Shower"
			local meteor = MeteorService.spawn(kind, MeteorService.pickPlot(Config.Shower.MaxActive))
			if meteor then
				meteor.Called = called
			end
			if meteor and kind == "Golden" then
				notifyAll("A GOLDEN meteor is falling!", "good", "Info")
			end
		end
		task.wait(Config.Shower.SpawnEvery)
	end
	MeteorService.setShowerActive(false)
	notifyAll("The meteor shower is over.", "info")
end

-- Calls a shower as soon as there is room for one. Everyone gets the usual warning first.
function ShowerService.request(name: string): Request
	local request = { Name = name, Started = false }
	table.insert(requests, request)
	return request
end

-- Called showers that aren't over yet.
function ShowerService.waiting(): number
	return #requests + (if paidRunning then 1 else 0)
end

function ShowerService.init()
	task.spawn(function()
		local nextStart = Workspace:GetServerTimeNow() + ShowerService.interval()
		setPhase("Idle", nextStart)
		while true do
			-- Idle until the warning.
			while
				Film.isOn()
				or (Workspace:GetServerTimeNow() < nextStart - Config.Shower.WarningTime and #requests == 0)
			do
				task.wait(1)
			end
			local called = table.remove(requests, 1)
			local startsAt = nextStart
			if called then
				paidRunning = true
				startsAt = Workspace:GetServerTimeNow() + Config.Shower.WarningTime
				notifyAll(`{called.Name} called a meteor shower! Get ready!`, "good", "None")
			else
				notifyAll("A meteor shower is coming! Get ready!", "info", "None")
			end
			setPhase("Warning", startsAt)

			while Workspace:GetServerTimeNow() < startsAt and not Film.isOn() do
				task.wait(0.25)
			end
			Workspace:SetAttribute("ShowerCalled", called ~= nil)
			setPhase("Active", startsAt)
			if called then
				called.Started = true
			end
			runShower(startsAt + Config.Shower.Duration, called ~= nil)
			paidRunning = false

			-- Schedule the next one, start to start.
			-- A called shower is extra: the usual one still comes, a little later if need be.
			local soonest = Workspace:GetServerTimeNow() + Config.Shower.WarningTime + 5
			if called then
				nextStart = math.max(nextStart, soonest)
			else
				nextStart += ShowerService.interval()
				if nextStart < soonest then
					nextStart = Workspace:GetServerTimeNow() + ShowerService.interval()
				end
			end
			setPhase("Idle", nextStart)
		end
	end)
end

return ShowerService
