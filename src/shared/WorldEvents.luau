--!strict
--[[
	WorldEvents: what is happening in the world right now, for the server and
	every client, and what the merchant's charms do.

	WorldEventService publishes these Workspace attributes:
	  WorldEvent        "" | "Aurora" | "Bloom" | "Merchant"
	  WorldEventEndsAt  server time it ends
	  WorldEventSpot    Vector3 to walk to (nil for the northern lights)
	  MerchantStock     keepsake ids for sale, such as "Globe,Lantern"
	MerchantService puts the seconds left of each charm, the keepsakes owned and
	the price of a charm on the player.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

export type Event = "Aurora" | "Bloom" | "Merchant"

local WorldEvents = {}

local merchant = Config.WorldEvents.Merchant

function WorldEvents.current(): Event?
	local value = Workspace:GetAttribute("WorldEvent")
	if value == "Aurora" or value == "Bloom" or value == "Merchant" then
		return value
	end
	return nil
end

function WorldEvents.isOn(event: Event): boolean
	return Workspace:GetAttribute("WorldEvent") == event
end

function WorldEvents.timeLeft(): number
	local endsAt = Workspace:GetAttribute("WorldEventEndsAt")
	return if typeof(endsAt) == "number" then math.max(0, endsAt - Workspace:GetServerTimeNow()) else 0
end

function WorldEvents.charm(id: string): Config.CharmConfig?
	for _, charm in merchant.Charms do
		if charm.Id == id then
			return charm
		end
	end
	return nil
end

function WorldEvents.keepsake(id: string): Config.KeepsakeConfig?
	for _, keepsake in merchant.Keepsakes do
		if keepsake.Id == id then
			return keepsake
		end
	end
	return nil
end

-- The keepsakes for sale on this visit.
function WorldEvents.stock(): { string }
	local value = Workspace:GetAttribute("MerchantStock")
	return if typeof(value) == "string" and value ~= "" then value:split(",") else {}
end

-- The player attribute with the seconds left of a charm.
function WorldEvents.charmAttribute(id: string): string
	return "Charm" .. id
end

-- How much more ore a hit gives. `charms` is the player's saved Charms.
function WorldEvents.oreMultiplier(charms: { [string]: number }): number
	local percent = 100
	if WorldEvents.isOn("Aurora") then
		percent += Config.WorldEvents.Aurora.OreBonus
	end
	if (charms.Whetstone or 0) > 0 then
		percent += merchant.WhetstoneBonus
	end
	return percent / 100
end

function WorldEvents.speedMultiplier(player: Player): number
	local left = player:GetAttribute(WorldEvents.charmAttribute("Boots"))
	return if typeof(left) == "number" and left > 0 then 1 + merchant.BootsBonus / 100 else 1
end

return WorldEvents
