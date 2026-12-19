--!strict
--[[
	Config: every tunable number in Meteor Rush lives here.

	Change a value, save, and Rojo syncs it into Studio. Press Play to test.
	The server reads these values to decide prices and rewards, so editing them
	on a client does nothing.
]]

export type PickaxeConfig = {
	Id: string,
	DisplayName: string,
	Price: number, -- Coins
	Damage: number, -- meteor HP removed per swing (also ore gained per swing)
	SwingCooldown: number, -- seconds between swings
	Color: Color3,
	Order: number, -- position in the shop list
}

local Config = {}

-- Players --------------------------------------------------------------------

Config.Player = {
	StartingCoins = 0,
	BackpackCapacity = 25, -- max ore a player can carry at once
}

-- Meteors --------------------------------------------------------------------

Config.Meteor = {
	SpawnInterval = 30, -- seconds between meteor spawns
	FirstSpawnDelay = 3, -- seconds after the server starts before the first meteor
	PerWave = 1, -- meteors in each spawn wave
	ExtraPerPlayers = 2, -- one extra meteor per wave for every this many players
	MaxActive = 6, -- no new meteors spawn while this many are on the map
	MinHealth = 40,
	MaxHealth = 80,
	Lifetime = 180, -- seconds before an unmined meteor fades away
	FallTime = 1.5, -- seconds for the meteor to drop from the sky
	FallHeight = 120, -- studs above the ground where the meteor appears
	MinSize = 6, -- studs (diameter)
	MaxSize = 10,
}

-- Mining ---------------------------------------------------------------------

Config.Mining = {
	-- Max distance (studs) from the player to the meteor's surface.
	Range = 12,
	-- Extra grace (seconds) on the swing cooldown to forgive network lag.
	CooldownTolerance = 0.08,
}

-- Refinery -------------------------------------------------------------------

Config.Refinery = {
	OrePerSecond = 1, -- ore the refinery processes each second
	CoinsPerOre = 2, -- Coins paid out per refined ore
	MaxQueue = 500, -- most ore a refinery can hold waiting to be refined
}

-- Pickaxes -------------------------------------------------------------------
-- The first pickaxe is free and every player owns it from the start.

Config.Pickaxes = {
	Starter = {
		Id = "Starter",
		DisplayName = "Rusty Pick",
		Price = 0,
		Damage = 1,
		SwingCooldown = 0.6,
		Color = Color3.fromRGB(150, 110, 80),
		Order = 1,
	},
	Iron = {
		Id = "Iron",
		DisplayName = "Iron Pick",
		Price = 150,
		Damage = 2,
		SwingCooldown = 0.5,
		Color = Color3.fromRGB(190, 190, 200),
		Order = 2,
	},
	Crystal = {
		Id = "Crystal",
		DisplayName = "Crystal Pick",
		Price = 900,
		Damage = 4,
		SwingCooldown = 0.45,
		Color = Color3.fromRGB(110, 200, 255),
		Order = 3,
	},
	Plasma = {
		Id = "Plasma",
		DisplayName = "Plasma Pick",
		Price = 4500,
		Damage = 8,
		SwingCooldown = 0.4,
		Color = Color3.fromRGB(255, 90, 200),
		Order = 4,
	},
} :: { [string]: PickaxeConfig }

Config.StarterPickaxe = "Starter"

-- Map ------------------------------------------------------------------------

Config.Map = {
	ArenaRadius = 140, -- studs from the center to the edge of the ground
	PlotCount = 6, -- also set Max Players to this in Game Settings
	PlotRingRadius = 110, -- studs from the center to each plot
	PlotSize = 36, -- studs (square)
	MeteorZoneRadius = 70, -- meteors land inside this circle, away from plots
}

-- Data -----------------------------------------------------------------------

Config.Data = {
	-- Changing this name starts everyone with fresh data. Only change it on purpose.
	StoreName = "PlayerData_v1",
}

return Config
