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
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local MeteorService = require(script.Parent.MeteorService)

local ShowerService = {}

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

local function notifyAll(text: string, kind: string)
	Remotes.get().Notify:FireAllClients(text, kind)
end

local function runShower(endsAt: number)
	MeteorService.setShowerActive(true)
	notifyAll("METEOR SHOWER! Blue meteors give 2x ore, Golden give 5x!", "good")
	while Workspace:GetServerTimeNow() < endsAt do
		if #Players:GetPlayers() > 0 and MeteorService.countActive() < Config.Shower.MaxActive then
			local kind = if random:NextNumber() < Config.Shower.GoldenChance then "Golden" else "Shower"
			MeteorService.spawn(kind)
			if kind == "Golden" then
				notifyAll("A GOLDEN meteor is falling!", "good")
			end
		end
		task.wait(Config.Shower.SpawnEvery)
	end
	MeteorService.setShowerActive(false)
	notifyAll("The meteor shower is over.", "info")
end

function ShowerService.init()
	task.spawn(function()
		local nextStart = Workspace:GetServerTimeNow() + ShowerService.interval()
		setPhase("Idle", nextStart)
		while true do
			-- Idle until the warning.
			while Workspace:GetServerTimeNow() < nextStart - Config.Shower.WarningTime do
				task.wait(1)
			end
			setPhase("Warning", nextStart)
			notifyAll(`Meteor shower in {Config.Shower.WarningTime} seconds! Get ready!`, "info")

			while Workspace:GetServerTimeNow() < nextStart do
				task.wait(0.25)
			end
			setPhase("Active", nextStart)
			runShower(nextStart + Config.Shower.Duration)

			-- Schedule the next one, start to start.
			nextStart += ShowerService.interval()
			if nextStart < Workspace:GetServerTimeNow() + Config.Shower.WarningTime then
				nextStart = Workspace:GetServerTimeNow() + ShowerService.interval()
			end
			setPhase("Idle", nextStart)
		end
	end)
end

return ShowerService
