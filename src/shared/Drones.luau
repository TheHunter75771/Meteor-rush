--!strict
--[[
	Drones: how many mining drones a player has, and how a drone flies.

	The server decides where each drone goes. It writes the trip on a small
	Configuration in Workspace.Drones, and every device works out from that where
	the drone is right now, so nothing has to be sent while it flies.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local Drones = {}

Drones.FOLDER = "Drones" -- in Workspace

-- Dock: waiting at the base. Out: flying to a meteor. Drill: mining it.
-- Back: carrying the haul home.
export type Phase = "Dock" | "Out" | "Drill" | "Back"

export type Trip = {
	Phase: Phase,
	From: Vector3,
	To: Vector3,
	StartedAt: number, -- server time
	Duration: number, -- seconds
}

-- Drones a player with this many rebirths has.
function Drones.count(rebirths: number): number
	return math.clamp(rebirths - Config.Drones.FirstRebirth + 1, 0, Config.Drones.MaxCount)
end

-- Seconds a flight takes.
function Drones.flightTime(from: Vector3, to: Vector3): number
	local flat = Vector3.new(to.X - from.X, 0, to.Z - from.Z).Magnitude
	return math.max(Config.Drones.MinFlightTime, flat / Config.Drones.Speed)
end

local function smooth(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Where a drone is at this server time. It climbs first, crosses high above the
-- trees and roofs, then comes down.
function Drones.position(trip: Trip, now: number): Vector3
	if trip.Phase == "Dock" or trip.Phase == "Drill" then
		return trip.To
	end
	local t = math.clamp((now - trip.StartedAt) / math.max(trip.Duration, 0.01), 0, 1)
	local across = smooth((t - 0.1) / 0.8)
	local climb = smooth(t / 0.3) * smooth((1 - t) / 0.3)
	local flat = trip.From:Lerp(trip.To, across)
	-- Measured from the lower end, so a drone sent elsewhere in mid-air doesn't keep climbing.
	local low, high = math.min(trip.From.Y, trip.To.Y), math.max(trip.From.Y, trip.To.Y)
	local top = math.max(low + Config.Drones.CruiseHeight, high + 5)
	return Vector3.new(flat.X, flat.Y + (top - flat.Y) * climb, flat.Z)
end

return Drones
