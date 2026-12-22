--!strict
--[[
	Drones: how many mining drones a player can buy, and how a drone flies.

	The server decides where each drone goes. It writes the trip on a small
	Configuration in Workspace.Drones, and every device works out from that where
	the drone is right now, so nothing has to be sent while it flies.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Rebirths = require(ReplicatedStorage.Shared.Rebirths)

local Drones = {}

Drones.FOLDER = "Drones" -- in Workspace

-- Dock: resting on its landing pad. Out: flying to a meteor. Drill: mining it.
-- Back: carrying the ore to the back door, where it waits until the hopper is free.
-- In: flying in to the hopper. Drop: letting the ore fall in. Leave: flying out again.
-- Home: around the corner to its pad. Return: straight to its pad, without any ore.
export type Phase = "Dock" | "Out" | "Drill" | "Back" | "In" | "Drop" | "Leave" | "Home" | "Return"

export type Trip = {
	Phase: Phase,
	From: Vector3,
	To: Vector3,
	StartedAt: number, -- server time
	Duration: number, -- seconds
	Via: Vector3?, -- the corner it flies around (Home)
}

-- Drones a player with this many rebirths may own. How many they did buy is in the
-- save, and in the Drones attribute on the player.
function Drones.allowed(rebirths: number): number
	return math.clamp(rebirths - Config.Drones.FirstRebirth + 1, 0, Config.Drones.MaxCount)
end

-- What the next drone costs, or nil when there is none for sale yet.
function Drones.buyPrice(owned: number, rebirths: number): number?
	if owned >= Drones.allowed(rebirths) then
		return nil
	end
	return Rebirths.price(Config.Drones.Prices[owned + 1], rebirths)
end

-- For a player without a drone: how to get one.
function Drones.howToStart(rebirths: number): string
	return if Drones.allowed(rebirths) == 0
		then `First drone at rebirth {Config.Drones.FirstRebirth}`
		else "Buy your first drone on your plot"
end

-- Upgrades --------------------------------------------------------------------------

export type Levels = { [string]: number } -- upgrade id -> level (0 = not bought yet)

-- The upgrade ids, in the order they are shown.
Drones.UpgradeIds = {} :: { string }
for id in Config.Drones.Upgrades do
	table.insert(Drones.UpgradeIds, id)
end
table.sort(Drones.UpgradeIds, function(a, b)
	return Config.Drones.Upgrades[a].Order < Config.Drones.Upgrades[b].Order
end)

function Drones.maxLevel(id: string): number
	return #Config.Drones.Upgrades[id].Prices
end

-- The level of an upgrade, whatever the save says.
function Drones.levelOf(levels: Levels, id: string): number
	local level = levels[id]
	return if typeof(level) == "number" and level == level
		then math.clamp(math.floor(level), 0, Drones.maxLevel(id))
		else 0
end

-- What all of an upgrade's levels add together.
function Drones.bonus(levels: Levels, id: string): number
	return Drones.levelOf(levels, id) * Config.Drones.Upgrades[id].PerLevel
end

-- What the next level costs, or nil when there is none. Rebirths make it cheaper.
function Drones.price(levels: Levels, id: string, rebirths: number): number?
	local price = Config.Drones.Upgrades[id].Prices[Drones.levelOf(levels, id) + 1]
	return if price then Rebirths.price(price, rebirths) else nil
end

-- What one drone earns, as a share of the refinery's full-speed income.
function Drones.share(levels: Levels): number
	return Config.Drones.Share + Drones.bonus(levels, "Drill")
end

-- Every how many trips a star haul comes, or nil without a scanner. It is never random
-- (see Config.Drones.Upgrades.Scanner).
function Drones.starEvery(levels: Levels): number?
	local share = Drones.bonus(levels, "Scanner")
	return if share > 0 then math.max(1, math.floor(1 / share + 1e-6)) else nil
end

-- Minutes of refinery income one drone adds for every hour away.
function Drones.offlineMinutes(levels: Levels): number
	return Config.Drones.OfflineMinutes + Drones.bonus(levels, "Battery")
end

-- Flying ----------------------------------------------------------------------------

-- Seconds a flight takes.
function Drones.flightTime(from: Vector3, to: Vector3): number
	local flat = Vector3.new(to.X - from.X, 0, to.Z - from.Z).Magnitude
	return math.max(Config.Drones.MinFlightTime, flat / Config.Drones.Speed)
end

local function smooth(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Where a drone is at this server time. To and from a meteor it climbs first, crosses
-- high above the trees and roofs, then comes down.
function Drones.position(trip: Trip, now: number): Vector3
	local phase = trip.Phase
	if phase == "Dock" or phase == "Drill" or phase == "Drop" then
		return trip.To
	end
	local t = math.clamp((now - trip.StartedAt) / math.max(trip.Duration, 0.01), 0, 1)
	if phase == "In" or phase == "Leave" then
		return trip.From:Lerp(trip.To, smooth(t))
	end
	if phase == "Home" then
		-- A curve around the corner, then straight down between the other drones.
		local k = smooth(t / 0.75)
		local corner = trip.Via or trip.From:Lerp(trip.To, 0.5)
		local flat = trip.From:Lerp(corner, k):Lerp(corner:Lerp(trip.To, k), k)
		local down = smooth((t - 0.62) / 0.38)
		return Vector3.new(flat.X, trip.From.Y + (trip.To.Y - trip.From.Y) * down, flat.Z)
	end
	-- Nearly up before it crosses, so it clears the warehouse behind its landing pad.
	local across = smooth((t - 0.2) / 0.6)
	local climb = smooth(t / 0.3) * smooth((1 - t) / 0.3)
	local flat = trip.From:Lerp(trip.To, across)
	-- Measured from the lower end, so a drone sent elsewhere in mid-air doesn't keep climbing.
	local low, high = math.min(trip.From.Y, trip.To.Y), math.max(trip.From.Y, trip.To.Y)
	local top = math.max(low + Config.Drones.CruiseHeight, high + 5)
	return Vector3.new(flat.X, flat.Y + (top - flat.Y) * climb, flat.Z)
end

-- True while it has ore hanging under it.
function Drones.isCarrying(phase: Phase): boolean
	return phase == "Back" or phase == "In"
end

-- 0 while it stands on its landing pad, up to 1 in the air.
function Drones.lift(trip: Trip, now: number): number
	local t = math.clamp((now - trip.StartedAt) / math.max(trip.Duration, 0.01), 0, 1)
	if trip.Phase == "Dock" then
		return 0
	elseif trip.Phase == "Out" then
		return smooth(t / 0.2)
	elseif trip.Phase == "Home" or trip.Phase == "Return" then
		return smooth((1 - t) / 0.2)
	end
	return 1
end

return Drones
