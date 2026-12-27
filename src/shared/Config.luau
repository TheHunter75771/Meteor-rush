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
	Damage: number, -- meteor HP removed per swing
	OreYield: number, -- ore gained per HP removed: better pickaxes get more out of the same meteor
	SwingCooldown: number, -- seconds between swings
	Color: Color3,
	Order: number, -- position in the shop list
}

local Config = {}

-- Players --------------------------------------------------------------------

Config.Player = {
	StartingCoins = 0,
	WalkSpeed = 22, -- Roblox default is 16
	SprintSpeed = 34, -- while holding Shift / the SPRINT button (no stamina limit)
}

-- Meteors --------------------------------------------------------------------

Config.Meteor = {
	SpawnInterval = 30, -- seconds between meteor spawns
	FirstSpawnDelay = 3, -- seconds after the server starts before the first meteor
	PerWave = 3, -- meteors in each spawn wave
	ExtraPerPlayers = 1, -- one extra meteor per wave for every this many players
	MaxActive = 18, -- no new meteors spawn while this many are on the map (outside showers)
	MinHealth = 40, -- weakest meteor (also the smallest)
	MaxHealth = 120, -- toughest meteor (also the biggest)
	Lifetime = 180, -- seconds before an unmined meteor fades away
	FlareTime = 1.1, -- seconds the star flares up before it falls
	FallTime = 2.6, -- seconds from the star to the ground
	BurnFrom = 0.35, -- how far down (0..1) the burning layer lights up around it
	MinSize = 5, -- studs (diameter) of a MinHealth meteor
	MaxSize = 14, -- studs (diameter) of a MaxHealth meteor
	GoldenMaxSizeScale = 1.35, -- Golden meteors can grow up to MaxSize times this
	NearShare = 0.75, -- how many of all meteors (showers too) land near a player's plot (0 to 1); the rest land anywhere
	NearMinimum = 4, -- a plot with fewer than this near it gets the next ones first (fewer when the server is full)
	NearZoneWidth = 90, -- "near" meteors land within this many studs of the edge of a plot
	JoinMeteorDelay = 5, -- seconds after joining before a nearby meteor drops (if none is near)
	FarBias = 1.4, -- 1 = spread evenly from hub to mountains, higher = more land close to the hub
	HiddenCracks = 4, -- extra cracks that open up as a meteor is mined
	CraterRadiusScale = 0.9, -- hole radius as a multiple of the meteor's size
	CraterHealDelay = 3, -- seconds after a meteor is gone before its hole starts filling in
	CraterFillTime = 3, -- seconds the hole takes to fill back in
}

-- Rare meteors that can fall in place of a normal one. When each can fall is in
-- MeteorService (pickKind): Moonlit at night, Frozen around sunrise, in thick
-- fog or in snow, Prism at any time.
export type RareMeteor = {
	Label: string, -- floats over it
	Chance: number, -- how many of the normal meteors turn into this one, while it can fall (0 to 1)
	Ore: number, -- times the ore
	Health: number, -- times the health
}

Config.RareMeteors = {
	Moonlit = { Label = "MOONLIT", Chance = 0.1, Ore = 2, Health = 1.25 },
	Frozen = { Label = "FROZEN", Chance = 0.15, Ore = 2, Health = 1.25 },
	Prism = { Label = "PRISM", Chance = 0.01, Ore = 5, Health = 2 },
} :: { [string]: RareMeteor }

Config.RareMeteorRules = {
	FrozenFrom = 4, -- hours of the game's day between which Frozen meteors can fall
	FrozenTo = 8,
	FrozenFog = 0.5, -- or whenever the fog is at least this thick (0 to 1)
	FrozenSnow = 0.3, -- or whenever it snows at least this hard (0 to 1)
	SnowLuck = 2, -- in snow they fall this many times as often
	StudioLuck = 5, -- rare meteors fall this many times as often when testing in Studio
	PrismSpeed = 0.12, -- times per second a Prism meteor goes through every color
}

-- Mining ---------------------------------------------------------------------

Config.Mining = {
	-- Max distance (studs) from the player to the meteor's surface.
	Range = 12,
	-- Extra grace (seconds) on the swing cooldown to forgive network lag.
	CooldownTolerance = 0.08,
	-- Lucky hits: now and then a swing goes much deeper. A meteor still holds the
	-- same amount of ore, so this makes mining livelier, not richer.
	LuckyChance = 0.05, -- chance per swing (0 = off)
	LuckyPower = 3, -- times the damage
}

-- Guide trail -------------------------------------------------------------------
-- The row of glowing dots that leads to a meteor, your base, a beacon or a quest.
-- Distances are in studs from the player.
Config.Guide = {
	MeteorColor = Color3.fromRGB(190, 96, 255),
	PlaceColor = Color3.fromRGB(255, 150, 20), -- your base, beacons, shops and quests
	Length = 42, -- how far ahead the trail reaches
	Spacing = 3, -- between two dots
	Speed = 5, -- studs per second the dots drift toward the target
	FadeInFrom = 3, -- invisible this close to you...
	FadeInTo = 7, -- ...and fully visible from here
	FadeOutFrom = 26, -- starts to fade away again, gone at Length
	EndGap = 3, -- the last dot stops this far before the target
	EndFade = 5,
	FadeTime = 0.4, -- seconds the whole trail takes to appear or go away
	Hover = 2.2, -- above the ground, so tall grass doesn't hide it
	Bob = 0.12, -- how far the dots float up and down
	BobSpeed = 2,
	NearPixels = 23, -- how wide a dot's glow is on the screen, near the camera...
	FarPixels = 15, -- ...and at the far end. The bright middle is about half of it.
	CameraFadeFrom = 5, -- invisible this close to the camera...
	CameraFadeTo = 11, -- ...and fully visible from here
	-- The glow: circles on top of each other, as shares of its width.
	Rings = {
		{ Size = 1, Strength = 0.09, White = 0 },
		{ Size = 0.84, Strength = 0.14, White = 0 },
		{ Size = 0.69, Strength = 0.24, White = 0 },
		{ Size = 0.55, Strength = 0.42, White = 0.05 },
		{ Size = 0.42, Strength = 0.65, White = 0.15 },
		{ Size = 0.28, Strength = 0.95, White = 0.35 },
	},
	TreeReach = 12, -- branches this close to a trunk don't hide the dots
	TreeEvery = 1, -- seconds between looking up which trees are near
	BodyWidth = 2.5, -- keeps dots behind your own character hidden
	RootHeight = 3, -- from the middle of a character down to its feet
	LookUp = 5, -- looks for ground from this far above the last known height
	LookDown = 40,
	LookHigh = 30, -- the second look, for steep hills
	LookupsPerFrame = 3,
	Follow = 8, -- how fast a dot follows bumps in the ground
}

-- Refinery -------------------------------------------------------------------

Config.Refinery = {
	CoinsPerOre = 2, -- Coins paid out per refined ore, before the Smelter and Polisher
	-- Speed (ore per second) and storage come from Config.Upgrades.
	BeltSpeed = 10, -- studs per second the belt moves (ore and players standing on it).
	-- Coins are paid when ore reaches the vault, so a slower belt also pays later.
	BuyCooldown = 0.4, -- shortest time between two purchases on step-on buttons
	-- The ore on the belt is only for show. Lower these if phones lag.
	MaxBeltOrePerSecond = 3, -- chunks put on the belt per second, at most
	DepositChunks = 14, -- chunks that fly into the hopper when you drop ore
	InteriorViewDistance = 300, -- studs: racks, office and other indoor detail aren't drawn past this
	BeltViewDistance = 210, -- studs: refineries farther away than this don't animate
	-- Roblox turns uploaded pieces half way around, so the builders turn them back.
	-- The village and nature pieces use this too.
	MeshTurn = 180, -- degrees
	-- The overhead crane: how far it rolls each way (studs), and seconds for a round trip.
	Crane = { Along = 55, AlongTime = 160, Across = 8, AcrossTime = 41 },
	DustRate = 45, -- specks of dust per second in the air of each warehouse
	HumVolume = 0.22, -- loudness of the machines while they work
	HumSpeed = 0.42, -- playback speed; lower sounds deeper
	WorkVolume = 0.35, -- loudness of the crusher's jaws and the press's hammer when they hit
	WorkViewDistance = 130, -- studs: sparks and hits of machines farther away aren't shown
	MeshWait = 40, -- most seconds the server waits for the 3D pieces before using plain stand-ins
	MeshStall = 8, -- it stops waiting sooner if no piece has arrived for this many seconds
}

-- Overdrive -------------------------------------------------------------------
-- Bringing home ore from special meteors makes the refinery line faster and its
-- ore worth more for a while. The time only runs while there is ore to refine.

Config.Overdrive = {
	-- Seconds from a whole meteor, by kind. Players who share one share these too.
	Seconds = {
		Shower = 6,
		Golden = 30,
		Obsidian = 30,
		Moonlit = 15,
		Frozen = 15,
		Prism = 45,
	} :: { [string]: number },
	MaxSeconds = 180, -- the most a player can store
	-- How much faster the line runs is the OverdriveEngine's value in Config.Upgrades.
	CoinShare = 0.5, -- ore pays this much of the extra speed on top (0.5 x 50% = 25% more Coins)
	BeltSpeed = 1.5, -- the belt itself moves this many times faster; keep it slow enough to walk on
	Color = Color3.fromRGB(255, 200, 50), -- lamps and belt during Overdrive
	-- A line that keeps running gets faster, up to WarmBonus % after WarmTime seconds.
	WarmBonus = 10,
	WarmTime = 600,
	HumSpeed = 1.5, -- the machines sound this many times higher
	Sparks = 60, -- gold sparks per second along the belt
}

-- Building --------------------------------------------------------------------
-- The warehouse itself, bought piece by piece with step-on buttons. The next
-- few pieces in this order get a button (see ButtonsShown). `Needs` lists
-- pieces that must stand first. Never rename an Id: saves remember them.
export type BuildingPiece = {
	Id: string,
	DisplayName: string,
	Price: number,
	Needs: { string }?,
}

Config.Building = {
	BonusPerPiece = 3, -- % more Coins for each piece (until a rebirth)
	ButtonsShown = 3, -- how many building buttons stand on the floor at a time
	-- The parts of a new piece fly in from this high up and this far out (studs).
	-- Each part takes DropTime seconds, and the highest parts start DropSpread
	-- seconds after the lowest.
	DropHeight = 12,
	DropSide = 12,
	DropTime = 1.1,
	DropSpread = 0.7,
	Pieces = {
		{ Id = "Fence", DisplayName = "Fence and gate", Price = 100 },
		{ Id = "Frame", DisplayName = "Steel frame", Price = 250 },
		{ Id = "Walls", DisplayName = "Walls", Price = 500, Needs = { "Frame" } },
		{ Id = "Doors", DisplayName = "Big doors", Price = 800, Needs = { "Walls" } },
		{ Id = "Roof", DisplayName = "Roof and skylights", Price = 1200, Needs = { "Walls" } },
		{ Id = "Lights", DisplayName = "Lights", Price = 1500, Needs = { "Roof" } },
		{ Id = "Racks", DisplayName = "Storage racks", Price = 2000 },
		{ Id = "Stock", DisplayName = "Forklift and stock", Price = 3000 },
		{ Id = "Pipes", DisplayName = "Pipes and power", Price = 5000, Needs = { "Walls" } },
		{ Id = "Workshop", DisplayName = "Workshop", Price = 8000 },
		{ Id = "Crane", DisplayName = "Overhead crane", Price = 14000, Needs = { "Frame" } },
		{ Id = "Office", DisplayName = "Control office", Price = 25000 },
		{ Id = "BreakRoom", DisplayName = "Break room", Price = 45000, Needs = { "Office" } },
		{ Id = "Walkways", DisplayName = "Upper walkways", Price = 70000, Needs = { "Office" } },
		{ Id = "Loading", DisplayName = "Loading hall", Price = 100000 },
		{ Id = "Rooftop", DisplayName = "Rooftop units", Price = 130000, Needs = { "Roof" } },
	} :: { BuildingPiece },
}

-- Stations ---------------------------------------------------------------------
-- Shops and machines you must walk up to before you can buy from them.

Config.Stations = {
	Range = 16, -- studs from the counter or machine; past this the server refuses the sale
}

-- How big the screens and buttons are. Raise FullSizeAt to make everything smaller.
Config.Ui = {
	FullSizeAt = 760, -- pixels of screen height at which the UI is drawn at its full size
	MinScale = 0.68, -- phones stop here, so text stays readable and buttons easy to tap
	MaxScale = 1.3,
}

-- The settings menu. What each choice does, and what a new player starts with.
Config.Settings = {
	StoreName = "PlayerSettings_v1", -- a new name forgets everyone's settings (never their save)
	Defaults = { Effects = 10, Nature = 10, Graphics = "Auto", UiSize = "Normal" }, -- volumes go from 0 to 10
	UiSizes = { Small = 0.85, Normal = 1, Big = 1.2 } :: { [string]: number }, -- times the normal size
	LowQuality = 0.15, -- share of rain, plants, wildlife and foam left on low graphics
}

-- The main menu: your avatar in the village square, with the statue behind it.
Config.Menu = {
	Camera = Vector3.new(30, 6.4, 38), -- studs from the middle of the village; Y is above the square
	LookAt = Vector3.new(-1, 9.5, -8),
	Hero = Vector3.new(21, 0, 24.5), -- where your own avatar stands
	Fov = 55,
	SwayDegrees = 1.6, -- the camera drifts this far to each side
	SwayTime = 22, -- seconds for one full drift
}

-- The loading page: it stays up until the world around you is there (see WorldLoader).
Config.Loading = {
	VillageRadius = 160, -- studs around the village square that must be there before the menu opens
	VillageWait = 25, -- seconds at most
	BaseRadius = 130, -- studs around you that must be there before you can play
	BaseWait = 15, -- seconds at most
	Stall = 8, -- seconds without anything new after which it stops waiting
	Together = 24, -- how many models and pictures are fetched at the same time
}

-- Shop zoom-in: how the camera shows off pickaxes and backpacks (looks only).
Config.ShopView = {
	GlideTime = 0.8, -- seconds for the camera to glide to an item
	Fov = 50,
	MaxFov = 80, -- the lens widens up to this when a narrow screen needs more room
	Fill = 0.72, -- how much of the free part of the screen an item fills
	MinDistance = 6, -- studs
	MaxDistance = 9.5, -- studs; the shopkeeper stands just behind this
	PickaxeSize = Vector2.new(5, 5.8), -- studs across and up that must fit on screen
	BackpackSize = Vector2.new(5, 5.2),
	StepForward = 1.1, -- studs an item moves off the wall while you look at it
	TurnDegrees = 24, -- how far it turns to each side
	TurnTime = 6, -- seconds for a full turn there and back
	WalkAway = 4, -- studs you can move before the shop closes
	-- Card color for each backpack level, picked to match the bag.
	BackpackColors = {
		Color3.fromRGB(168, 118, 78),
		Color3.fromRGB(214, 104, 52),
		Color3.fromRGB(128, 150, 62),
		Color3.fromRGB(60, 150, 235),
		Color3.fromRGB(92, 196, 240),
		Color3.fromRGB(190, 84, 240),
		Color3.fromRGB(255, 112, 40),
		Color3.fromRGB(134, 74, 240),
		Color3.fromRGB(240, 180, 50),
	},
}

-- Upgrades -------------------------------------------------------------------
-- Each upgrade has levels. Level 1 is what every player starts with (Price 0).
-- Value is what the level gives: backpack size, refinery ore per second, or
-- refinery storage. Price is the Coins to reach that level.
export type UpgradeLevel = { Value: number, Price: number }
export type UpgradeConfig = {
	Id: string,
	DisplayName: string,
	Description: string,
	Unit: string, -- shown after the value, e.g. "ore"
	UnitOne: string?, -- the same for exactly one
	Order: number,
	Color: Color3,
	InRefinery: boolean?, -- sold by a button at a machine on your own belt, so the Upgrades panel skips it
	After: string?, -- the machine that must be built before this one's button appears
	Format: string?, -- how the machine's display writes a value, e.g. "+%g%% Coins"
	Station: string?, -- the shop you must stand at to buy it (nil = anywhere)
	Levels: { UpgradeLevel },
}

Config.Upgrades = {
	Backpack = {
		Id = "Backpack",
		DisplayName = "Backpack",
		Description = "Carry more ore per trip",
		Unit = "ore",
		Order = 1,
		Color = Color3.fromRGB(170, 110, 255),
		Station = "BackpackShop",
		Levels = {
			{ Value = 25, Price = 0 },
			{ Value = 40, Price = 120 },
			{ Value = 60, Price = 350 },
			{ Value = 90, Price = 900 },
			{ Value = 130, Price = 2200 },
			{ Value = 200, Price = 6000 },
			{ Value = 320, Price = 18000 },
			{ Value = 500, Price = 60000 },
			{ Value = 800, Price = 150000 },
		},
	},
	RefinerySpeed = {
		Id = "RefinerySpeed",
		DisplayName = "Crusher",
		Description = "Turn ore into Coins faster",
		Unit = "ore/s",
		Order = 2,
		Color = Color3.fromRGB(255, 160, 60),
		InRefinery = true,
		Format = "%g ore/s",
		Levels = {
			{ Value = 1.5, Price = 0 },
			{ Value = 2.5, Price = 150 },
			{ Value = 4, Price = 450 },
			{ Value = 6, Price = 1200 },
			{ Value = 8, Price = 3000 },
			{ Value = 11, Price = 8000 },
			{ Value = 16, Price = 30000 },
			{ Value = 23, Price = 110000 },
			{ Value = 32, Price = 320000 },
		},
	},
	RefineryStorage = {
		Id = "RefineryStorage",
		DisplayName = "Ore Silos",
		Description = "Store more ore so your base earns longer",
		Unit = "ore",
		Order = 3,
		Color = Color3.fromRGB(90, 200, 255),
		InRefinery = true,
		Format = "holds %g ore",
		Levels = {
			{ Value = 600, Price = 0 },
			{ Value = 1000, Price = 300 },
			{ Value = 1600, Price = 1000 },
			{ Value = 3000, Price = 4000 },
			{ Value = 6000, Price = 15000 },
			{ Value = 12000, Price = 50000 },
		},
	},
	-- Coins per ore = CoinsPerOre x the Smelter's value, plus the bonuses of the
	-- Washer, Sorter, Polisher and Press, plus the building bonus (Config.Building).
	Washer = {
		Id = "Washer",
		DisplayName = "Washer",
		Description = "Wash the dirt off crushed ore for bonus Coins",
		Unit = "% bonus",
		Order = 7,
		Color = Color3.fromRGB(80, 170, 235),
		InRefinery = true,
		After = "RefinerySpeed",
		Format = "+%g%% Coins",
		Levels = {
			{ Value = 0, Price = 0 },
			{ Value = 5, Price = 200 },
			{ Value = 10, Price = 700 },
			{ Value = 15, Price = 2200 },
			{ Value = 20, Price = 10000 },
			{ Value = 25, Price = 35000 },
		},
	},
	Press = {
		Id = "Press",
		DisplayName = "Press",
		Description = "Stamp gems into heavy bars for bonus Coins",
		Unit = "% bonus",
		Order = 8,
		Color = Color3.fromRGB(245, 200, 80),
		InRefinery = true,
		After = "Polisher",
		Format = "+%g%% Coins",
		Levels = {
			{ Value = 0, Price = 0 },
			{ Value = 10, Price = 4000 },
			{ Value = 20, Price = 15000 },
			{ Value = 30, Price = 45000 },
			{ Value = 40, Price = 120000 },
			{ Value = 50, Price = 260000 },
		},
	},
	Smelter = {
		Id = "Smelter",
		DisplayName = "Smelter",
		Description = "Melt ore into ingots worth more Coins",
		Unit = "x value",
		Order = 5,
		Color = Color3.fromRGB(255, 95, 70),
		InRefinery = true,
		After = "Washer",
		Format = "x%g value",
		Levels = {
			{ Value = 1, Price = 0 },
			{ Value = 1.15, Price = 250 },
			{ Value = 1.3, Price = 800 },
			{ Value = 1.45, Price = 2500 },
			{ Value = 1.6, Price = 10000 },
			{ Value = 1.8, Price = 40000 },
			{ Value = 2, Price = 140000 },
		},
	},
	Polisher = {
		Id = "Polisher",
		DisplayName = "Polisher",
		Description = "Polish ingots into gems for bonus Coins",
		Unit = "% bonus",
		Order = 6,
		Color = Color3.fromRGB(110, 235, 220),
		InRefinery = true,
		After = "Smelter",
		Format = "+%g%% Coins",
		Levels = {
			{ Value = 0, Price = 0 },
			{ Value = 10, Price = 1500 },
			{ Value = 20, Price = 5000 },
			{ Value = 30, Price = 20000 },
			{ Value = 40, Price = 60000 },
			{ Value = 50, Price = 170000 },
		},
	},
	BeltMotor = {
		Id = "BeltMotor",
		DisplayName = "Belt Motor",
		Description = "Drive the whole line faster",
		Unit = "% speed",
		Order = 9,
		Color = Color3.fromRGB(120, 200, 95),
		InRefinery = true,
		After = "RefinerySpeed",
		Format = "+%g%% speed",
		Levels = {
			{ Value = 0, Price = 0 },
			{ Value = 4, Price = 600 },
			{ Value = 8, Price = 2500 },
			{ Value = 12, Price = 10000 },
			{ Value = 16, Price = 40000 },
			{ Value = 20, Price = 130000 },
		},
	},
	Sorter = {
		Id = "Sorter",
		DisplayName = "Sorter",
		Description = "Pick out rich ore for bonus Coins",
		Unit = "% bonus",
		Order = 10,
		Color = Color3.fromRGB(190, 120, 255),
		InRefinery = true,
		After = "Washer",
		Format = "+%g%% Coins",
		Levels = {
			{ Value = 0, Price = 0 },
			{ Value = 5, Price = 1000 },
			{ Value = 10, Price = 4000 },
			{ Value = 15, Price = 15000 },
			{ Value = 20, Price = 50000 },
			{ Value = 25, Price = 150000 },
		},
	},
	-- Its value is how much faster the line runs during Overdrive (Config.Overdrive).
	OverdriveEngine = {
		Id = "OverdriveEngine",
		DisplayName = "Overdrive Engine",
		Description = "Make the boost from special meteors stronger",
		Unit = "% faster",
		Order = 11,
		Color = Color3.fromRGB(255, 85, 60),
		InRefinery = true,
		After = "Smelter",
		Format = "+%g%% in Overdrive",
		Levels = {
			{ Value = 50, Price = 0 },
			{ Value = 75, Price = 2000 },
			{ Value = 100, Price = 12000 },
			{ Value = 125, Price = 50000 },
			{ Value = 150, Price = 160000 },
		},
	},
	Beacons = {
		Id = "Beacons",
		DisplayName = "Ore Beacons",
		Description = "Unlock beacons that send ore home, nearest first",
		Unit = "beacons",
		UnitOne = "beacon",
		Order = 4,
		Color = Color3.fromRGB(120, 220, 255),
		Station = "UpgradeShop",
		Levels = {
			{ Value = 0, Price = 0 },
			{ Value = 1, Price = 200 },
			{ Value = 2, Price = 1200 },
			{ Value = 3, Price = 4000 },
			{ Value = 4, Price = 12000 },
		},
	},
} :: { [string]: UpgradeConfig }

-- 3D meshes ------------------------------------------------------------------
-- Noah's own meshes. The easy way: drop FBX files in meshes/ and double-click
-- upload-meshes.cmd. It uploads them and fills in src/shared/MeshUploads.luau,
-- which is used before anything below.
-- The manual way: paste MeshId and TextureID from an imported MeshPart's
-- Properties here. Leave an id as "" to keep the part-built look for that item.
-- Meteors pick a random mesh. Pickaxe meshes should stand upright: handle
-- down, head at the top. Rotation (degrees) turns a pickaxe mesh if it comes
-- in facing the wrong way, for uploaded and pasted meshes alike. Meshy makes
-- pickaxes with the blades pointing left and right, so Y = 90 turns them to
-- point the way the swing goes, like the part-built pickaxes.

export type MeshEntry = { MeshId: string, TextureId: string, Rotation: Vector3?, ModelId: string? }

Config.Meshes = {
	Meteors = {
		{ MeshId = "", TextureId = "" },
		{ MeshId = "", TextureId = "" },
		{ MeshId = "", TextureId = "" },
	} :: { MeshEntry },
	Pickaxes = {
		Starter = { MeshId = "", TextureId = "", Rotation = Vector3.new(0, 90, 0) },
		Iron = { MeshId = "", TextureId = "", Rotation = Vector3.new(0, 90, 0) },
		Crystal = { MeshId = "", TextureId = "", Rotation = Vector3.new(0, 90, 0) },
		Plasma = { MeshId = "", TextureId = "", Rotation = Vector3.new(0, 90, 0) },
		Steel = { MeshId = "", TextureId = "", Rotation = Vector3.new(0, 90, 0) },
		Obsidian = { MeshId = "", TextureId = "", Rotation = Vector3.new(0, 90, 0) },
		Magma = { MeshId = "", TextureId = "", Rotation = Vector3.new(0, 90, 0) },
		Frost = { MeshId = "", TextureId = "", Rotation = Vector3.new(0, 90, 0) },
		Void = { MeshId = "", TextureId = "", Rotation = Vector3.new(0, 90, 0) },
		Starforged = { MeshId = "", TextureId = "", Rotation = Vector3.new(0, 90, 0) },
	} :: { [string]: MeshEntry },
	-- How long a pickaxe mesh is from end of handle to top of head, in studs,
	-- before Config.PickaxeScale.
	PickaxeLength = 4,
	-- Backpacks (meshes/backpacks/Level1.glb and so on). Longest side in studs at
	-- the first and the last level; the levels between grow evenly.
	BackpackSize = { First = 2, Last = 2.9 },
	BackpackTurn = 180, -- degrees; use 0 if the straps show instead of the front
	-- How far the straps stick out at each level, as a share of the longest side.
	-- That much sinks into the player, so the bag itself rests on their back.
	BackpackStraps = { 0.05, 0.03, 0.1, 0.16, 0.23, 0.12, 0.02, 0.28, 0.22 },
}

-- How big pickaxes look on the character (1 = the original design size).
Config.PickaxeScale = 0.6
Config.EquipCooldown = 0.3 -- shortest time between two pickaxe switches, in seconds

-- Pickaxes -------------------------------------------------------------------
-- The first pickaxe is free and every player owns it from the start.

Config.Pickaxes = {
	Starter = {
		Id = "Starter",
		DisplayName = "Rusty Pick",
		Price = 0,
		Damage = 1,
		OreYield = 1,
		SwingCooldown = 0.6,
		Color = Color3.fromRGB(150, 110, 80),
		Order = 1,
	},
	Iron = {
		Id = "Iron",
		DisplayName = "Iron Pick",
		Price = 150,
		Damage = 2,
		OreYield = 1,
		SwingCooldown = 0.5,
		Color = Color3.fromRGB(190, 190, 200),
		Order = 2,
	},
	Steel = {
		Id = "Steel",
		DisplayName = "Steel Pick",
		Price = 400,
		Damage = 3,
		OreYield = 1,
		SwingCooldown = 0.5,
		Color = Color3.fromRGB(120, 150, 185),
		Order = 3,
	},
	Crystal = {
		Id = "Crystal",
		DisplayName = "Crystal Pick",
		Price = 900,
		Damage = 4,
		OreYield = 1,
		SwingCooldown = 0.45,
		Color = Color3.fromRGB(110, 200, 255),
		Order = 4,
	},
	Obsidian = {
		Id = "Obsidian",
		DisplayName = "Obsidian Pick",
		Price = 2000,
		Damage = 6,
		OreYield = 1,
		SwingCooldown = 0.45,
		Color = Color3.fromRGB(150, 90, 235),
		Order = 5,
	},
	Plasma = {
		Id = "Plasma",
		DisplayName = "Plasma Pick",
		Price = 4500,
		Damage = 8,
		OreYield = 1.25,
		SwingCooldown = 0.4,
		Color = Color3.fromRGB(255, 90, 200),
		Order = 6,
	},
	Magma = {
		Id = "Magma",
		DisplayName = "Magma Pick",
		Price = 18000,
		Damage = 10,
		OreYield = 1.5,
		SwingCooldown = 0.4,
		Color = Color3.fromRGB(255, 110, 40),
		Order = 7,
	},
	Frost = {
		Id = "Frost",
		DisplayName = "Frost Pick",
		Price = 75000,
		Damage = 12,
		OreYield = 2,
		SwingCooldown = 0.38,
		Color = Color3.fromRGB(170, 230, 255),
		Order = 8,
	},
	Void = {
		Id = "Void",
		DisplayName = "Void Pick",
		Price = 240000,
		Damage = 16,
		OreYield = 2.5,
		SwingCooldown = 0.38,
		Color = Color3.fromRGB(125, 70, 255),
		Order = 9,
	},
	Starforged = {
		Id = "Starforged",
		DisplayName = "Starforged Pick",
		Price = 650000,
		Damage = 22,
		OreYield = 3,
		SwingCooldown = 0.38,
		Color = Color3.fromRGB(255, 205, 90),
		Order = 10,
	},
} :: { [string]: PickaxeConfig }

Config.StarterPickaxe = "Starter"

-- Map ------------------------------------------------------------------------

-- Where each player's plot stands: degrees around the map and studs from the
-- center. Every plot faces the village. The land flattens itself and a trail is
-- laid from the village to each one. Keep them clear of water and the beacons.
local plotSpots: { { Angle: number, Distance: number } } = {
	{ Angle = 0, Distance = 345 },
	{ Angle = 60, Distance = 345 },
	{ Angle = 126, Distance = 330 }, -- closer in and turned a little, because of the river behind it
	{ Angle = 180, Distance = 345 },
	{ Angle = 240, Distance = 345 },
	{ Angle = 303, Distance = 345 }, -- turned a little, because of the pond beside it
}

Config.Map = {
	-- Which world this server builds. "Earth" is the starting world. "Moon" is
	-- the space map from earlier slices, kept for the rocket slice (not
	-- reachable in normal play yet; set this to "Moon" to look at it in Studio).
	World = "Earth",
	ArenaRadius = 800, -- studs from the center to the edge of the world
	PlotSpots = plotSpots,
	PlotCount = #plotSpots, -- also set Max Players to this in Game Settings
	PlotSize = 120, -- studs a plot is wide; the refinery in Shared.RefineryLayout is sized to fit this
	PlotLength = 220, -- studs from a plot's front (the village side) to its back gate
	HubRadius = 210, -- no meteors, hills or rocks inside this circle
	VillageRadius = 200, -- the village is built up to here, and the trails start here
	BeaconCount = 4, -- deposit beacons spread around the wilds
	BeaconRingRadius = 480, -- studs from the center to each beacon
}

-- Village (the hub) ---------------------------------------------------------------

Config.Village = {
	PromptDistance = 14, -- studs from a shop counter at which the Shop button appears (keep below Stations.Range)
	VillagerCount = 14, -- villagers walking the streets, besides the ones at work (drawn on each player's device; 0 = none)
	VillagerSpeed = 5, -- studs per second
	VillagerRange = 320, -- villagers stop moving when the camera is farther than this
	GreetDistance = 11, -- villagers stop and look at you when you come this close
	-- How worn the buildings look. Clearness is 0 (solid) to 1 (can't be seen).
	Age = {
		PlasterWidth = 20, -- studs of wall for each sheet of weathered plaster
		DampClearness = 0.9, -- damp along the foot of the walls (seven layers on top of each other)
		StreakClearness = 0.68, -- rain streaks under the windows
		MossEvery = 11, -- studs of roof edge for each patch of moss
		CrackedWindows = 0.3, -- share of windows with a crack in the wall above them
	},
	-- Grass worn away where people walk (see World/VillageWear). Wear goes from 0 to 1.
	Wear = {
		Bare = 0.6, -- more worn than this is bare earth
		Trampled = 0.27, -- more worn than this is short turf, without blades of grass
		Raggedness = 0.55, -- how uneven the edges are (0 = smooth)
		ShoreGap = 7, -- studs around water that are left alone
	},
}

-- Mining drones --------------------------------------------------------------------
-- Drones mine meteors on their own. Rebirths unlock them, and players then buy them
-- with Coins on a step-on button beside their plot. They pay Coins, don't use
-- up the meteor, stay through rebirths and are never sold for Robux.

export type DroneUpgradeConfig = {
	Order: number,
	DisplayName: string,
	PerLevel: number,
	Prices: { number },
}

Config.Drones = {
	FirstRebirth = 3, -- the rebirth that puts the first drone up for sale; each one after it adds another
	MaxCount = 4, -- drones a player can have
	-- Coins for the first drone, the second and so on (one entry per drone). The rebirth
	-- discount applies, so right after rebirths 3 to 6 they cost 85k, 240k, 750k and 1.75M.
	Prices = { 100000, 300000, 1000000, 2500000 },
	-- Bought with Coins at the Drone Bay beside the plot. They work on all of a player's
	-- drones and stay through rebirths. Each level adds PerLevel; Prices has one entry per level.
	Upgrades = {
		-- share of the refinery's income, on top of Share below
		Drill = {
			Order = 1,
			DisplayName = "Drill",
			PerLevel = 0.005,
			Prices = { 40000, 120000, 360000, 900000, 2000000 },
		},
		-- how many of all trips bring a star haul (0.02 = every 50th). Never make this a
		-- chance: Coins are sold for Robux, so better odds for Coins count as a paid random item.
		Scanner = {
			Order = 2,
			DisplayName = "Scanner",
			PerLevel = 0.02,
			Prices = { 30000, 90000, 270000, 700000, 1500000 },
		},
		-- minutes for every hour away, on top of OfflineMinutes below
		Battery = {
			Order = 3,
			DisplayName = "Battery",
			PerLevel = 0.05,
			Prices = { 30000, 90000, 270000, 700000, 1500000 },
		},
	} :: { [string]: DroneUpgradeConfig },
	StarHaul = 3, -- a star haul pays this many times what the trip would
	Share = 0.05, -- what one drone earns, as a share of the refinery's full-speed income
	OfflineMinutes = 0.5, -- extra minutes of refinery income each drone brings for every hour away
	StudioFree = true, -- drones and their upgrades cost nothing in Studio, for testing (never saved)
	StudioCount = 0, -- give everyone this many in Studio, to test them (0 = same rules as the live game)
	Speed = 70, -- studs per second
	MinFlightTime = 5, -- seconds, even for a meteor right by the base
	CruiseHeight = 55, -- studs they climb above the lower end of a flight (the refinery roof is about 45 high)
	DrillTime = 9, -- seconds spent on a meteor
	HopperSpeed = 15, -- studs per second between the back door and the hopper
	DropTime = 2, -- seconds above the hopper while the ore falls in
	HomeTime = 4.5, -- seconds from the back door to the landing pad
	DockTime = 8, -- seconds of rest on the landing pad between two trips
	WaitTime = 5, -- seconds before looking again when there is no meteor
	MaxTripTime = 90, -- seconds away after which a drone whose meteor broke goes home
	PickFrom = 3, -- it picks one of this many closest meteors
	HoverSide = 3, -- studs beside the meteor while drilling
	HoverHeight = 3, -- studs above its top
	ViewDistance = 600, -- drones farther from the camera than this aren't drawn
	DecorDistance = 130, -- skin ornaments and upgrades are hidden past this (sooner on slow devices)
	DetailDistance = 220, -- rotors and sparks stop past this
	Size = 0.85, -- how big the drones are (1 = about 7.5 studs wide)
	HumDistance = 60, -- studs from which a drone can be heard
	HumVolume = 0.12, -- loudness right next to one (0 = silent)
}

-- Free Coins ----------------------------------------------------------------------
-- Offline earnings, the daily streak, playtime prizes and codes pay in minutes of the player's own
-- refinery income. A new player can't keep even the first refinery busy, so this
-- keeps those rewards small until they have earned a lot of Coins themselves.

Config.FreeCoins = {
	EarnedPercent = 1, -- one minute of a free reward is worth at most this % of all the Coins the player earned by playing
	MinPerMinute = 10, -- and at least this many Coins, so someone brand new still gets something
}

-- Offline earnings ---------------------------------------------------------------
-- The refinery keeps making some Coins while a player is away. Paid in minutes of
-- their own refinery's income (see FreeCoins), so it stays worth coming back for.

Config.Offline = {
	MinutesPerHour = 2, -- minutes of refinery income for each hour away
	MaxHours = 8, -- time away past this earns nothing more
	MinAway = 10, -- minutes away before it pays anything
	SettleTime = 5, -- seconds after joining before it is worked out (Roblox has to say which passes they own first)
	SaveTime = 30, -- seconds between noting that a player is still here
	StudioSpeed = 60, -- in Studio, time away counts this many times faster (60 = a minute away is an hour)
}

-- Daily streak --------------------------------------------------------------------
-- A reward for each day a player comes back. After the last day it starts over.

Config.Streak = {
	Minutes = { 2, 3, 4, 5, 6, 8, 12 }, -- minutes of refinery income paid on each day
	MissedDays = 1, -- days in a row a player can miss without starting over
	OpenAfter = 8, -- seconds after joining before a message says that a reward is waiting
	StudioDay = 120, -- seconds a "day" lasts in Studio, to try the whole week
}

-- Playtime prizes ------------------------------------------------------------------
-- A row of prizes for the time someone plays each day, one every few minutes. The time
-- is kept when they leave and come back, and starts over at midnight UTC. Each prize
-- must be worth more than the one before it: minutes of Coins and minutes of 2x Coins
-- count about the same.

export type PlaytimePrize = {
	Coins: number?, -- minutes of refinery income (see FreeCoins)
	AtLeast: number?, -- Coins it pays at the very least, so it means something to a new player
	Boost: number?, -- minutes of 2x Coins
	Skin: string?, -- a skin for whoever doesn't have it yet (from Cosmetics.Exclusives)
}

Config.Playtime = {
	Enabled = true, -- false takes the button, the clock and the prizes out of the game
	Every = 5, -- minutes of playing for each prize
	Prizes = {
		{ Coins = 0.25, AtLeast = 20 },
		{ Coins = 0.5, AtLeast = 30 },
		{ Coins = 0.75, AtLeast = 45 },
		{ Coins = 1, AtLeast = 60 },
		{ Coins = 1.25, AtLeast = 80 },
		{ Coins = 1.5, AtLeast = 100 },
		{ Boost = 2 },
		{ Coins = 2.25, AtLeast = 150 },
		{ Coins = 2.5, AtLeast = 200 },
		{ Boost = 3 },
		{ Coins = 3.25, AtLeast = 300 },
		{ Boost = 4, Skin = "SkinOvertime" },
	} :: { PlaytimePrize },
	StudioSpeed = 30, -- in Studio the clock runs this many times faster (30 = a prize every 10 seconds)
	StudioDay = 600, -- seconds a "day" lasts in Studio, to see the prizes start over
}

-- Codes ---------------------------------------------------------------------------
-- Codes players type in for Coins. The live list isn't here: it is the "Codes"
-- config on the game's Configs page on Roblox's Creator Hub, so it can change without
-- publishing the game. Write it as: LAUNCH 10, STORM 5 2027-01-31
-- That is the code, the minutes of refinery income it pays, and if you like, the
-- last day it works (UTC). Never use a code's name again: players who had it
-- before can't get the new one.

Config.Codes = {
	Key = "Codes", -- the name of the config on the Creator Hub (type: string)
	MaxMinutes = 14, -- a code never pays more than this, in case of a typo
	MaxLength = 20, -- letters and numbers in a code
	Cooldown = 1, -- seconds between two tries
	StudioList = "TEST 5", -- extra codes that only work in Studio
}

-- Quests -------------------------------------------------------------------------
-- What each quest asks for and pays. The story, and what each one counts, is in
-- Shared/Quests. Never rename a quest: saves remember them.

export type QuestNumbers = {
	Amount: number?, -- how much to do (left out when the goal is to own something)
	Level: number?, -- the upgrade level to reach
	Coins: number?, -- daily quests pay by DailyMinutes instead
	Boost: number?, -- % more Coins from the refinery, for good
	Title: string?, -- shown over the player's name
}

Config.Quests = {
	MaxActive = 3, -- quests a player can be on at once
	UnfoldFor = 12, -- seconds the other cards stay on a phone after a tap on "more"
	DailyMinutes = 3, -- a daily quest pays what the player's refinery earns in this many minutes
	VisitDistance = 45, -- studs from the middle of a place that count as having found it
	TalkDistance = 9, -- studs from a villager at which their name and Talk button appear (keep below GreetDistance)
	LeaveDistance = 15, -- walking this far away ends the talk (keep below Stations.Range)
	MarkerDistance = 260, -- studs from which the ? and ! over villagers can be seen
	TitleDistance = 70, -- studs from which titles over players can be read
	List = {
		Elder1 = { Amount = 15, Coins = 30 },
		Elder2 = { Amount = 25, Coins = 50 },
		Elder3 = { Amount = 20, Coins = 75 }, -- keep it under one backpack, and Elder1 to Elder3 enough for the Iron Pick
		Elder4 = { Coins = 100 },
		Elder5 = { Amount = 4, Coins = 150, Title = "Stargazer" },
		Ring1 = { Amount = 60, Coins = 300 },
		Ring2 = { Coins = 300 },
		Ring3 = { Amount = 10, Coins = 400 },
		Ring4 = { Coins = 500, Title = "Ringfinder" }, -- finding the ring wakes the rebirth gate
		Smith1 = { Amount = 8, Coins = 250 },
		Smith2 = { Coins = 200 },
		Smith3 = { Amount = 250, Coins = 400 },
		Smith4 = { Coins = 450 },
		Smith5 = { Amount = 600, Coins = 1000, Boost = 5 },
		Seller1 = { Amount = 100, Coins = 200 },
		Seller2 = { Amount = 500, Coins = 250 },
		Seller3 = { Level = 3, Coins = 300 },
		Seller4 = { Coins = 350 },
		Seller5 = { Amount = 500, Coins = 800, Title = "Trader" },
		Farmer1 = { Amount = 10, Coins = 250 },
		Farmer2 = { Coins = 300 },
		Farmer3 = { Amount = 300, Coins = 400 },
		Farmer4 = { Level = 4, Coins = 500 },
		Farmer5 = { Amount = 25, Coins = 900, Boost = 5 },
		Angler1 = { Coins = 250 },
		Angler2 = { Amount = 250, Coins = 300 },
		Angler3 = { Coins = 400 },
		Angler4 = { Level = 2, Coins = 300 },
		Angler5 = { Amount = 800, Coins = 1000, Title = "Deep Diver" },
		Innkeeper1 = { Amount = 100, Coins = 300 },
		Innkeeper2 = { Amount = 5, Coins = 400 },
		Innkeeper3 = { Coins = 400 },
		Innkeeper4 = { Amount = 1, Coins = 600 },
		Innkeeper5 = { Amount = 1000, Coins = 1200, Boost = 5 },
		ElderDayA = { Amount = 200 },
		ElderDayB = { Amount = 8 },
		SmithDayA = { Amount = 250 },
		SmithDayB = { Amount = 10 },
		SellerDayA = { Amount = 600 },
		SellerDayB = { Amount = 250 },
		FarmerDayA = { Amount = 10 },
		FarmerDayB = { Amount = 200 },
		AnglerDayA = { Amount = 200 },
		AnglerDayB = { Amount = 250 },
		InnkeeperDayA = { Amount = 120 },
		InnkeeperDayB = { Amount = 600 },
	} :: { [string]: QuestNumbers },
}

-- First steps --------------------------------------------------------------------
-- What a new player gets from spawning until their first pickaxe. The quests
-- themselves are Elder Maren's first four (Shared/Quests, numbers above).

Config.FirstSteps = {
	RadioDelay = 1.5, -- seconds before a radio quest pays out and the next one starts
	MeteorDelay = 1.5, -- seconds after the loading page is gone before the first meteor falls
	LandingWait = 30, -- seconds it waits at most for that page to go
	MeteorHealth = 60, -- enough ore for the first two backpacks (25 ore each)
	MeteorSpread = 25, -- degrees to either side of straight out from the plot's back gate
	MeteorRange = 45, -- it lands at most this many studs farther out than it has to
	ReadSpeed = 22, -- letters per second people read; how long a radio message stays
	TipTime = 6, -- seconds the tip about the controls stays
	GuideDistance = 6, -- the trail to a shop or person goes away this close (studs)
}

-- Tells Roblox's own analytics how far new players get, for the funnel chart on the
-- Creator Hub. See OnboardingService for the steps.
Config.Onboarding = {
	Enabled = true, -- false = send nothing
}

-- The way around, shown by the world itself --------------------------------------
-- Lamps, pennants, floor lights and signs on each plot (World/WayBuilder).

Config.Way = {
	-- Lamps on both sides of the trail out of the back gate: how far from its middle, and
	-- how far out from the plot's edge. Keep them close, so craters don't swallow them.
	TrailLamps = { Vector2.new(17.5, 2), Vector2.new(13, 11) },
	LaneX = 9.9, -- where the two rows of floor lights run, in studs beside the belt
	LaneSpacing = 7, -- studs between two floor lights
	SignX = 16.4, -- where the pickaxe shop sign stands, in studs beside the belt
}

-- Rebirths ----------------------------------------------------------------------
-- Starting over in exchange for buffs that stay for good. Coins, ore, pickaxes,
-- the backpack, beacons, machines and the warehouse reset. Quests, titles, the
-- rocket, leaderboard totals and anything else bought with Robux stay.

Config.Rebirth = {
	FirstCost = 50000, -- Coins for the first rebirth
	CostGrowth = 3, -- each one costs this many times the one before
	Max = 10, -- most rebirths a player can have (the gate has a light for each)
	-- Buffs per rebirth, all in percent. They add up: 3 rebirths = 3 times these.
	CoinBonus = 50, -- more Coins from refined ore
	SpeedBonus = 10, -- faster mining and a faster refinery
	Discount = 5, -- cheaper pickaxes, backpacks, beacons, machines and building pieces (not the rocket)
	-- In Studio the gate is awake and a rebirth is free, and the save goes back to how it was the next
	-- time the player joins. false = same rules as the live game.
	StudioTest = true,
}

-- Rocket ------------------------------------------------------------------------
-- The launch site in the meadow. Finishing a villager's quest line unlocks one
-- piece, and the player then pays its price on a step-on button at the site.
-- Everyone shares the site but sees their own rocket. Never rename an Id:
-- saves remember them.
export type RocketPiece = {
	Id: string,
	DisplayName: string,
	Price: number, -- Coins
	Quest: string, -- the quest that unlocks it (ids from Shared/Quests)
	Giver: string, -- whose quests those are, for the sign
}

Config.Rocket = {
	-- In Studio every piece is unlocked and free, starts unbuilt and is never
	-- saved, so the whole site can be looked at. false = same rules as the live game.
	StudioTest = true,
	RebirthsNeeded = 3, -- rebirths a player needs before they can build any piece (0 = none)
	ViewDistance = 700, -- studs: lamps stop blinking and the dish stops turning farther away than this
	-- A new piece comes down from this high up (studs), taking LowerTime seconds.
	-- When several move at once, each starts LowerGap seconds after the one below it.
	LowerHeight = 36,
	LowerTime = 3.2,
	LowerGap = 1.4,
	-- The launch. Times are in seconds and add up to about 47.
	-- The physics of the trip to Vesper (Shared/Flight). Distances are studs, times are
	-- seconds of the film. Speeds and forces come out of these; nothing else sets them.
	Physics = {
		EarthGravity = 13, -- 9.8 meters at the rocket's scale, 1 stud = 75 cm
		VesperGravity = 4.1, -- as much weaker as it is for players there
		Climb = {
			Time = 12, -- a little longer than the film shows
			Thrust = 1.24, -- the engines' push, compared to the full rocket's weight
			Burn = 0.055, -- share of the full weight burned each second
			Drag = 0.0024,
			AirDepth = 90, -- every so many studs up, the air is 2.7 times thinner
			TurnAt = 3.6, -- it leans over a little, and gravity does the rest
			TurnTime = 0.9,
			Turn = math.rad(5),
		},
		Fall = {
			Height = 665, -- where it starts, a little above what the film shows
			Speed = 300,
			Lean = math.rad(45), -- how flat it comes in, 0 = straight down
			Drag = 0.0171,
			AirDepth = 138,
			Engine = 8.8, -- how much speed the engine takes off each second
			EngineStart = 0.25, -- until it burns at full power
			MostLean = 0.6, -- how far the engine may tip it to stop it going sideways
			Straighten = 1.4, -- how quickly it straightens up as that speed goes
			TouchSpeed = 4.5,
			Rock = 0.55, -- how fast it rocks in the wind
			LegSpring = 7.5, -- how stiff its legs are
			LegDamping = 0.35,
		},
	},
	Launch = {
		-- true lets players launch in the live game. Keep it false until there is a
		-- planet to land on. In Studio launching always works while StudioTest is on.
		Open = false,
		StudioKey = Enum.KeyCode.L, -- in Studio, this key plays the launch from anywhere, with or without a rocket
		WalkTime = 3.2, -- the pilot walks over the bridge to the capsule
		BoardTime = 5.8, -- until the countdown starts
		CountTime = 5, -- countdown
		FireLead = 1.6, -- the engines light this long before liftoff
		FlightTime = 9.8, -- from liftoff until the view cuts to space
		SpaceTime = 12.4,
		LandTime = 13.7, -- from Vesper's sky until the player takes over
		Rest = 8, -- after a launch, before the next one can start
		Shake = 1, -- 0 = the camera never shakes
		ShakeRange = 420, -- studs from the pad where other players still feel it
		Volume = 0.9,
		SoundRange = 1400, -- studs
	},
	-- For finishing the rocket. The skin is in Cosmetics.Exclusives, so nothing else gives it.
	Reward = { Skin = "SkinRocketeer", Title = "Rocket Builder" },
	-- 10,550,000 Coins in all. Players reach this after three rebirths, when Coins
	-- come in fast, so each piece should still take a while to save up for.
	Pieces = {
		{ Id = "Plans", DisplayName = "Control room", Price = 50000, Quest = "Elder5", Giver = "Elder Maren" },
		{ Id = "Foundation", DisplayName = "Launch pad", Price = 1000000, Quest = "Farmer5", Giver = "Odo" },
		{
			Id = "Wiring",
			DisplayName = "Power and lights",
			Price = 1500000,
			Quest = "Seller5",
			Giver = "Tilly",
		},
		{ Id = "Frame", DisplayName = "Tower and body", Price = 2000000, Quest = "Smith5", Giver = "Bram" },
		{
			Id = "StarChart",
			DisplayName = "Crew capsule",
			Price = 2500000,
			Quest = "Innkeeper5",
			Giver = "Juniper",
		},
		{ Id = "Engine", DisplayName = "Engines and fuel", Price = 3500000, Quest = "Angler5", Giver = "Finn" },
	} :: { RocketPiece },
}

-- The first planet ---------------------------------------------------------------
-- Vesper: where the rocket flies. It stands far away on the same map, so refineries
-- keep running while their owners are there. It is built in Studio, and in the live
-- game once Config.Rocket.Launch.Open is true.

export type PlanetOre = {
	Id: string,
	DisplayName: string,
	Chance: number, -- how many of every 100 meteors on the planet are this one
	Worth: number, -- Coins per ore, as a multiple of ordinary ore
	Pickaxe: string, -- the weakest pickaxe that can break it
	Color: Color3, -- its glow
	Rock: Color3,
}

export type PlanetPlace = { X: number, Z: number, Radius: number }
export type PlanetMesa = { X: number, Z: number, Radius: number, Height: number }

Config.Planet = {
	Name = "Vesper",
	StudioKey = Enum.KeyCode.P, -- in Studio, this key jumps to the planet and back
	Center = Vector3.new(6000, 0, 0), -- keep clear of the launch film's stage at (0, 4000, 0)
	Ground = 40, -- height of the flat ground, in studs
	Radius = 420, -- studs from the middle to the mountains
	LandingSite = Vector3.new(0, 0, 235), -- from the middle; players arrive here
	CargoPads = { Vector3.new(38, 0, 205), Vector3.new(0, 0, -215) }, -- from the middle; send ore home

	Gravity = 62, -- Earth is 196
	JumpHeight = 17, -- studs; 7 on Earth

	MinHealth = 150, -- Earth's meteors have 40 to 120
	MaxHealth = 380,
	MinSize = 7, -- studs (diameter) of a MinHealth meteor
	MaxSize = 15,
	OrePerHealth = 0.33, -- ore for each point of damage, before the pickaxe's bonus (1 on Earth)
	-- Meteors only fall while someone is on the planet.
	SpawnInterval = 24, -- seconds between waves
	PerWave = 3,
	ExtraPerPlayers = 1, -- one extra meteor per wave for every this many players there
	MaxActive = 14,
	ArriveMeteors = 4, -- topped up to this many when someone lands on an empty planet
	NearMin = 45, -- they land this far from a player on the planet
	NearMax = 190,
	Ores = {
		{
			Id = "Duskite",
			DisplayName = "Duskite",
			Chance = 70,
			Worth = 2,
			Pickaxe = "Obsidian",
			Color = Color3.fromRGB(186, 110, 255),
			Rock = Color3.fromRGB(74, 52, 104),
		},
		{
			Id = "Glimmerite",
			DisplayName = "Glimmerite",
			Chance = 25,
			Worth = 3,
			Pickaxe = "Magma",
			Color = Color3.fromRGB(70, 235, 225),
			Rock = Color3.fromRGB(38, 76, 92),
		},
		{
			Id = "Starcore",
			DisplayName = "Starcore",
			Chance = 5,
			Worth = 6,
			Pickaxe = "Void",
			Color = Color3.fromRGB(255, 120, 190),
			Rock = Color3.fromRGB(120, 46, 88),
		},
	} :: { PlanetOre },

	-- How much there is to see. If phones struggle, lower Density first.
	Density = 1,
	Seed = 77, -- same number = same planet on every server
	Craters = 20,
	Crystals = 80,
	WallCrystals = 22, -- the huge ones in the mountains
	Spires = 26,
	Arches = 5,
	Boulders = 80,
	RockFalls = 26, -- heaps of rock at the foot of the mountains
	Plants = 110,
	Vents = 10,
	FloatingRocks = 16,
	LanternTrees = 30, -- the giant mushrooms of the glow forest
	Drifters = 12, -- the glowing creatures in the air
	GroundCover = 0.8, -- how much of the ground around you has small things on it (0 to 1)
	Spores = 14, -- glowing specks in the air per second (0 = none)

	-- The special places, in studs from the middle. Radius is the room each one gets.
	Places = {
		Heart = { X = 0, Z = 20, Radius = 58 }, -- the crystal 120 studs tall
		Forest = { X = -235, Z = 60, Radius = 80 },
		Ruins = { X = 240, Z = 40, Radius = 52 },
		Pools = { X = 215, Z = -200, Radius = 62 },
		Bones = { X = -210, Z = -215, Radius = 66 },
		Outpost = { X = -62, Z = 246, Radius = 30 },
	} :: { [string]: PlanetPlace },
	PlateauHeight = 14, -- the ruins stand this high
	-- Rocks with a flat top and steps you can jump up in low gravity.
	Mesas = {
		{ X = 135, Z = -95, Radius = 38, Height = 33 },
		{ X = -115, Z = -80, Radius = 34, Height = 33 },
		{ X = 335, Z = -75, Radius = 42, Height = 44 },
		{ X = -335, Z = 185, Radius = 36, Height = 33 },
		{ X = -340, Z = -105, Radius = 38, Height = 44 },
		{ X = 150, Z = 310, Radius = 34, Height = 22 },
		{ X = -150, Z = 335, Radius = 32, Height = 22 },
	} :: { PlanetMesa },
	-- The glowing river, from the fall in the west to the lake in the east. The bridge
	-- is where it crosses X = 0.
	River = {
		Vector3.new(-425, 0, -20),
		Vector3.new(-335, 0, 25),
		Vector3.new(-290, 0, 118),
		Vector3.new(-200, 0, 162),
		Vector3.new(-105, 0, 128),
		Vector3.new(0, 0, 135),
		Vector3.new(105, 0, 112),
		Vector3.new(195, 0, 135),
		Vector3.new(290, 0, 185),
		Vector3.new(372, 0, 168),
	},
	RiverWidth = 20,
	LakeRadius = 30,
	-- Paths with lamps, from the landing site to the special places.
	Trails = {
		{ Vector3.new(0, 0, 212), Vector3.new(0, 0, 135), Vector3.new(0, 0, 82) },
		{
			Vector3.new(0, 0, 82),
			Vector3.new(58, 0, 58),
			Vector3.new(68, 0, 0),
			Vector3.new(38, 0, -92),
			Vector3.new(0, 0, -196),
		},
		{ Vector3.new(58, 0, 58), Vector3.new(120, 0, 38), Vector3.new(222, 0, 40) },
		{ Vector3.new(0, 0, 82), Vector3.new(-80, 0, 72), Vector3.new(-150, 0, 52), Vector3.new(-250, 0, 52) },
		{ Vector3.new(0, 0, -196), Vector3.new(-90, 0, -190), Vector3.new(-160, 0, -205) },
		{ Vector3.new(0, 0, -196), Vector3.new(90, 0, -205), Vector3.new(190, 0, -198) },
	} :: { { Vector3 } },
	LampSpacing = 34, -- studs between the lamps along them

	Look = {
		ClockTime = 20.5, -- night, so the stars show and the moon lights the ground
		-- Set by real Studio pictures: a night there shows much darker than it sounds.
		Brightness = 7,
		OutdoorAmbient = Color3.fromRGB(164, 160, 174),
		AmbientShare = 0.62,
		Exposure = 0.55,
		Saturation = -0.05,
		AtmosphereDensity = 0.32,
		AtmosphereHaze = 1.8,
		AtmosphereGlare = 0.2,
		AtmosphereColor = Color3.fromRGB(142, 122, 160),
		AtmosphereDecay = Color3.fromRGB(62, 56, 100),
		Clouds = 0,
	} :: WorldLook,
	-- The river and the lake, on the device of whoever is there.
	Water = {
		Color = Color3.fromRGB(38, 112, 122),
		Clearness = 0.4, -- 1 = you see straight to the bottom
		Shine = 0.75, -- how much the sky mirrors in it (0 to 1)
		Waves = 0.14, -- wave size (0 to 1)
	},
	-- The color of each kind of ground (PlanetShape says where it is).
	GroundColors = {
		Dust = Color3.fromRGB(156, 143, 147),
		Dark = Color3.fromRGB(118, 109, 118),
		Pale = Color3.fromRGB(160, 148, 146),
		Ice = Color3.fromRGB(110, 160, 168),
		Moss = Color3.fromRGB(104, 132, 98),
		Coral = Color3.fromRGB(170, 126, 112),
		Paving = Color3.fromRGB(136, 128, 130),
	} :: { [string]: Color3 },
	WindVolume = 0.35, -- the low wind you hear there
}

-- The second refinery --------------------------------------------------------------
-- Every player has a lot on Vesper with a refinery of its own, bought piece by piece
-- like the one on Earth. It only takes ore mined on the planet, and stays through
-- rebirths. Never rename an Id: saves remember them.

export type TempleSpot = { X: number, Z: number }

Config.Temple = {
	-- One lot for each plot on Earth, in studs from the middle of the planet.
	Spots = {
		{ X = 40, Z = 330 },
		{ X = 125, Z = 210 },
		{ X = -210, Z = 255 },
		{ X = 230, Z = -75 },
		{ X = -230, Z = -85 },
		{ X = 65, Z = -300 },
	} :: { TempleSpot },
	FlatRadius = 50, -- studs of level ground around each lot's middle
	ViewDistance = 220, -- studs: refineries farther away than this don't animate

	-- Coins for one ore, before the planet ore's own worth. A full refinery on Earth
	-- pays about 15, so this one is a little better from the start.
	CoinsPerOre = 16,
	BeltSpeed = 9, -- studs per second
	-- Coins per ore = CoinsPerOre x the Ring's value, plus the Bell's bonus, plus the
	-- bonus of the pieces below.
	Machines = {
		Basin = {
			Id = "Basin",
			DisplayName = "Ore Basin",
			Description = "Hold more ore from the planet",
			Unit = "ore",
			Order = 1,
			Color = Color3.fromRGB(110, 190, 255),
			Format = "holds %g ore",
			Levels = {
				{ Value = 2000, Price = 0 },
				{ Value = 4000, Price = 200000 },
				{ Value = 8000, Price = 500000 },
				{ Value = 14000, Price = 1000000 },
				{ Value = 24000, Price = 2000000 },
			},
		},
		Rollers = {
			Id = "Rollers",
			DisplayName = "Crystal Rollers",
			Description = "Crush ore faster",
			Unit = "ore/s",
			Order = 2,
			Color = Color3.fromRGB(186, 110, 255),
			Format = "%g ore/s",
			Levels = {
				{ Value = 15, Price = 0 },
				{ Value = 22, Price = 300000 },
				{ Value = 30, Price = 700000 },
				{ Value = 42, Price = 1500000 },
				{ Value = 60, Price = 2500000 },
			},
		},
		Ring = {
			Id = "Ring",
			DisplayName = "Heart Ring",
			Description = "Ore that passes the star is worth more",
			Unit = "x value",
			Order = 3,
			Color = Color3.fromRGB(255, 120, 190),
			After = "Rollers",
			Format = "x%g value",
			Levels = {
				{ Value = 1, Price = 0 },
				{ Value = 1.1, Price = 400000 },
				{ Value = 1.2, Price = 1200000 },
				{ Value = 1.3, Price = 3000000 },
				{ Value = 1.4, Price = 5000000 },
				{ Value = 1.5, Price = 8000000 },
			},
		},
		Bell = {
			Id = "Bell",
			DisplayName = "Song Bell",
			Description = "Ring ore into bars for bonus Coins",
			Unit = "% bonus",
			Order = 4,
			Color = Color3.fromRGB(70, 235, 225),
			After = "Ring",
			Format = "+%g%% Coins",
			Levels = {
				{ Value = 0, Price = 0 },
				{ Value = 4, Price = 300000 },
				{ Value = 8, Price = 900000 },
				{ Value = 12, Price = 2000000 },
				{ Value = 16, Price = 3500000 },
				{ Value = 20, Price = 5000000 },
			},
		},
	} :: { [string]: UpgradeConfig },

	BonusPerPiece = 3, -- % more Coins here for each piece
	ButtonsShown = 3, -- how many of these have a button at a time
	Pieces = {
		{ Id = "Lamps", DisplayName = "Crystal lamps", Price = 250000 },
		{ Id = "Gate", DisplayName = "Singing gate", Price = 500000 },
		{ Id = "Garden", DisplayName = "Crystal gardens", Price = 900000 },
		{ Id = "Columns", DisplayName = "Builder columns", Price = 1400000 },
		{ Id = "Arches", DisplayName = "Stone arches", Price = 2000000, Needs = { "Columns" } },
		{ Id = "Banners", DisplayName = "Banners", Price = 2800000, Needs = { "Columns" } },
		{ Id = "Stones", DisplayName = "Floating stones", Price = 3600000 },
		{ Id = "Star", DisplayName = "Little Heart", Price = 4500000, Needs = { "Gate" } },
	} :: { BuildingPiece },
}

-- Collection book ----------------------------------------------------------------
-- What can be found is in Shared/Book. Every broken meteor can turn up one ore
-- that belongs to that part of the map.

Config.Book = {
	BonusPerPage = 2, -- % more Coins for each finished page, for good
	FullTitle = "Meteor Hunter", -- shown over the player's name when every page is finished
	FairShare = 0.1, -- share of a meteor's health you must take off for it to count (0 to 1)
	-- Chance that a broken meteor turns up an ore this rare. The area's common ores share theirs.
	Chances = { Common = 0.36, Rare = 0.04, Epic = 0.01 } :: { [string]: number },
	-- A missing rare ore is certain after this many times the usual number of meteors
	-- (2 means the 50th for a rare one, and the 200th for a very rare one).
	CertainAfter = 2,
	StudioLuck = 5, -- finds come this many times faster when testing in Studio
}

-- Leaderboards ------------------------------------------------------------------
-- The boards in the village square. They rank every player of the game, on all
-- servers, by the all-time stats in their save.

export type LeaderboardConfig = {
	Stat: string, -- which saved stat it ranks (see Stats in DataService). Don't rename: it names the saved board
	Title: string,
	Color: Color3,
}

Config.Leaderboards = {
	Size = 10, -- names on each board
	RefreshTime = 120, -- seconds between loading the boards from Roblox (going under 60 may hit Roblox's limits)
	SaveTime = 300, -- seconds between saving each player's scores (also saved when they leave)
	RedrawTime = 10, -- seconds between redraws, which add the live scores of players in this server
	Boards = {
		{ Stat = "CoinsEarned", Title = "TOP EARNERS", Color = Color3.fromRGB(214, 146, 40) },
		{ Stat = "OreMined", Title = "TOP MINERS", Color = Color3.fromRGB(62, 118, 190) },
		{ Stat = "MeteorsBroken", Title = "METEOR BREAKERS", Color = Color3.fromRGB(176, 70, 60) },
	} :: { LeaderboardConfig },
}

-- Skins, trails and paint ----------------------------------------------------------
-- The looks themselves (names and colors) are in Shared/Cosmetics. They cost Star
-- Shards, which only come from playing and are never sold for Robux or Coins.

export type RarityConfig = {
	Order: number,
	Color: Color3,
	CoinBonus: number, -- % more Coins while a skin of this rarity is worn
	Shards: number, -- price of one exact skin
	CrateOdds: number, -- % of Star Crates with a skin of this rarity. All rarities together must be 100
	Robux: number, -- a note of the Robux price to set on Roblox for one exact skin
	Duplicate: number, -- Star Shards back when a crate has a skin you already own
}

Config.Cosmetics = {
	DroneSkins = true, -- drone skins at the Skin Stall
	Rarities = {
		Common = {
			Order = 1,
			Color = Color3.fromRGB(150, 214, 130),
			CoinBonus = 0,
			Shards = 40,
			CrateOdds = 55,
			Robux = 29,
			Duplicate = 4,
		},
		Rare = {
			Order = 2,
			Color = Color3.fromRGB(74, 172, 255),
			CoinBonus = 2,
			Shards = 80,
			CrateOdds = 28,
			Robux = 59,
			Duplicate = 6,
		},
		Epic = {
			Order = 3,
			Color = Color3.fromRGB(198, 108, 255),
			CoinBonus = 4,
			Shards = 160,
			CrateOdds = 13,
			Robux = 99,
			Duplicate = 9,
		},
		Legendary = {
			Order = 4,
			Color = Color3.fromRGB(255, 190, 50),
			CoinBonus = 6,
			Shards = 320,
			CrateOdds = 4,
			Robux = 199,
			Duplicate = 12,
		},
	} :: { [string]: RarityConfig },
	-- The developer product that sells each skin for Robux. While an id is 0 that skin
	-- isn't for sale: nobody in the live game sees the button, and Studio gives it free.
	SkinProducts = {
		SkinMoss = 0,
		SkinCopper = 0,
		SkinCandy = 0,
		SkinMidnight = 0,
		SkinEmber = 0,
		SkinGlacier = 0,
		SkinGilded = 0,
		SkinToxic = 0,
		SkinThunder = 0,
		SkinRose = 0,
		SkinSupernova = 0,
		SkinGalaxy = 0,
	} :: { [string]: number },
	-- Skins have many small ornaments, so each device only draws them on its own player's
	-- pickaxe and the nearest others. Slow devices and low graphics get fewer.
	Ornaments = {
		Distance = 60, -- studs
		Others = 8, -- pickaxes, the ones on show at the Skin Stall included
	},
	CrateShards = 12, -- price of a Star Crate: one random skin
	CrateOpenTime = 4.8, -- seconds the opening takes on screen (see CrateShow), at most
	CrateGap = 0.5, -- seconds between two crates at least, for players who skip the opening
	TrailShards = 60, -- price of any swing trail
	PaintShards = 80, -- price of any warehouse paint

	-- Where Star Shards come from.
	ShowerMeteorShards = 2, -- for breaking a blue meteor from a shower
	GoldenMeteorShards = 6, -- for breaking a Golden meteor
	MaxShardsPerShower = 15, -- most a player can get from meteors between one shower's start and the next
	DailyQuestShards = 4,
	StudioMultiplier = 20, -- everything above gives this many times more in Studio, for testing
}

-- Game passes ---------------------------------------------------------------------
-- Shown in the village's game pass shop. An Id of 0 means it isn't on Roblox yet, so
-- the shop says "Opening soon". In Studio you can then tap its button to try it for
-- free. The price players see and pay is the one set on Roblox. Robux is only a note
-- of the price to set there. Never rename a Key: the code looks passes up by it.

export type GamePassConfig = {
	Key: string,
	Id: number, -- from the Creator Dashboard, 0 = not made yet
	Robux: number,
	DisplayName: string,
	Description: string,
	Color: Color3,
}

Config.GamePasses = {
	{
		Key = "FasterSprint",
		Id = 2128740862,
		Robux = 99,
		DisplayName = "Faster Sprint",
		Description = "Sprint faster, all the time",
		Color = Color3.fromRGB(110, 200, 255),
	},
	{
		Key = "AutoMine",
		Id = 2129276999,
		Robux = 149,
		DisplayName = "Auto Mine",
		Description = "Swings by itself next to a meteor",
		Color = Color3.fromRGB(230, 120, 40),
	},
	{
		Key = "VIP",
		Id = 2130355425,
		Robux = 199,
		DisplayName = "VIP",
		Description = "Gold name tag, trail and plot sign",
		Color = Color3.fromRGB(255, 208, 110),
	},
	{
		Key = "Teleport",
		Id = 2130619299,
		Robux = 199,
		DisplayName = "Teleport",
		Description = "Warp home, to the village or launch site",
		Color = Color3.fromRGB(180, 130, 255),
	},
	{
		Key = "PocketBeacon",
		Id = 2132736883,
		Robux = 249,
		DisplayName = "Pocket Beacon",
		Description = "Send your ore home from anywhere",
		Color = Color3.fromRGB(120, 235, 200),
	},
	{
		Key = "DoubleOre",
		Id = 2128883031,
		Robux = 399,
		DisplayName = "Double Ore",
		Description = "2x ore, and your refinery runs 2x as fast",
		Color = Color3.fromRGB(255, 200, 70),
	},
} :: { GamePassConfig }

-- What the passes do.
Config.PassPerks = {
	SprintSpeed = 44, -- studs per second with Faster Sprint (Player.SprintSpeed without)
	OreMultiplier = 2, -- Double Ore: ore from meteors
	RefineryMultiplier = 2, -- Double Ore: refinery speed. Without this, the refinery would hold the extra ore back
	BeamCooldown = 30, -- seconds between uses of the Pocket Beacon
	TeleportCooldown = 20, -- seconds between uses of Teleport
	VipColor = Color3.fromRGB(255, 208, 110),
}

-- Where the Teleport pass can take its owner, in the order of its menu. WarpService
-- (server) knows the exact spots. Never list a place that players have to find or earn
-- first, such as the rebirth portal or the planet.
Config.TeleportPlaces = {
	{ Key = "Refinery", DisplayName = "My refinery", Color = Color3.fromRGB(240, 150, 50) },
	{ Key = "Village", DisplayName = "Village", Color = Color3.fromRGB(80, 190, 110) },
	{ Key = "LaunchSite", DisplayName = "Launch site", Color = Color3.fromRGB(80, 150, 240) },
}

-- Things players can buy again and again. Ids and prices work like the passes above.
-- Coin packs are sized by what the buyer's own refinery earns, so they stay useful
-- all game. The shop shows the exact amount before anyone pays.
export type ProductConfig = {
	Key: string,
	Id: number, -- from the Creator Dashboard, 0 = not made yet
	Robux: number,
	Kind: "Coins" | "Boost" | "Shower" | "Skin" | "Bundle", -- Skin: see Cosmetics.product
	DisplayName: string,
	Description: string,
	Color: Color3,
	Minutes: number?, -- Coins: minutes of refinery income it gives. Boost: minutes it lasts
	MinCoins: number?, -- Coins: never fewer than this
	-- Only for a Bundle, which has a Coin pack (Minutes and MinCoins) as well:
	Skin: string?, -- id of the pickaxe skin in it
	BoostMinutes: number?, -- minutes of 2x Coins in it
}

Config.Products = {
	{
		Key = "CoinsSmall",
		Id = 3750197696,
		Robux = 29,
		Kind = "Coins",
		DisplayName = "Pouch of Coins",
		Description = "15 minutes of refinery income",
		Color = Color3.fromRGB(255, 205, 60),
		Minutes = 15,
		MinCoins = 1000,
	},
	{
		Key = "CoinsMedium",
		Id = 3750197946,
		Robux = 79,
		Kind = "Coins",
		DisplayName = "Chest of Coins",
		Description = "45 minutes of refinery income",
		Color = Color3.fromRGB(255, 180, 50),
		Minutes = 45,
		MinCoins = 3000,
	},
	{
		Key = "CoinsLarge",
		Id = 3750198143,
		Robux = 179,
		Kind = "Coins",
		DisplayName = "Vault of Coins",
		Description = "2 hours of refinery income",
		Color = Color3.fromRGB(255, 150, 40),
		Minutes = 120,
		MinCoins = 8000,
	},
	{
		Key = "CoinBoost",
		Id = 3750198376,
		Robux = 39,
		Kind = "Boost",
		DisplayName = "2x Coins",
		Description = "Double refinery Coins for 15 minutes",
		Color = Color3.fromRGB(80, 210, 120),
		Minutes = 15,
	},
	{
		Key = "MeteorShower",
		Id = 3750198558,
		Robux = 49,
		Kind = "Shower",
		DisplayName = "Call a Meteor Shower",
		Description = "2x ore for all. No Golden or Star Shards",
		Color = Color3.fromRGB(90, 170, 255),
	},
} :: { ProductConfig }

-- One per player, offered once they have bought their first pickaxe. While the Id is 0
-- nobody in the live game sees it, and Studio gives it free. Its skin is in no crate
-- and has the bonus of its rarity, like any other skin.
Config.StarterBundle = {
	Key = "StarterBundle",
	Id = 3750198758,
	Robux = 99,
	Kind = "Bundle",
	DisplayName = "Starter Bundle",
	Description = "A skin, Coins and 2x Coins. One per player",
	Color = Color3.fromRGB(64, 224, 208),
	Minutes = 15,
	MinCoins = 1000,
	Skin = "SkinMeteorHeart",
	BoostMinutes = 15,
} :: ProductConfig
Config.StarterBundleDelay = 4 -- seconds after leaving the shop with a first pickaxe until its window opens, once

-- Extra Coins from refined ore for playing on the same server as Roblox friends.
Config.FriendBoost = {
	PercentPerFriend = 10, -- extra Coins for each friend on the server
	MaxPercent = 20, -- the most a player can get this way
	CheckEvery = 60, -- seconds between looks for new friendships (joins count at once)
	StudioCount = 1, -- pretend friends in Studio, to test it (0 = same rules as the live game)
}

-- Likes, favorites and group members earn everyone more Coins, on every server.
-- Each of the three gives +PerStep for every 10 up to 1,000, then for every 100 up
-- to 10,000, every 1,000 up to 100,000, and so on. Added up, they multiply refined ore.
-- Never offer a player something for their own like, favorite or join: this is for the total only.
Config.Community = {
	-- Which game to count. 0 = not set yet, so there is no boost. Studio prints the number to use.
	-- .github/workflows/community-counts.yml reads both ids from here.
	UniverseId = 10792565240, -- the group's Meteor Rush
	GroupId = 351078463, -- the Roblox group "Hunter Game Productions" (0 = no group)
	PerStep = 0.0025, -- how much each step adds (0.0025 = 0.25% of the Coins without a boost)
	FirstStep = 10, -- how many likes the first steps take
	StepsPerSize = 100, -- a step gets 10 times bigger at this many of the current size (10 x 100 = 1,000)
	-- Written twice an hour by the workflow above. Roblox doesn't let a game read its own likes.
	Url = "https://raw.githubusercontent.com/TheHunter75771/Meteor-rush/community-counts/counts.json",
	CheckEvery = 300, -- seconds between looks at the file
	RetryAfter = 30, -- seconds until it looks again when that failed
	-- Pretend numbers in Studio, to test it (set them all to 0 for no boost).
	StudioCounts = { Likes = 47, Favorites = 23, Members = 12 } :: { [string]: number },
}

Config.ProductRules = {
	BoostMultiplier = 2, -- what the Coin boost does to refinery Coins
	MaxShowersWaiting = 2, -- called showers that can wait in line before nobody can buy another
}

-- How each world looks. The meteor shower fades the sky back to these values.
export type WorldLook = {
	ClockTime: number,
	Brightness: number,
	OutdoorAmbient: Color3,
	AtmosphereDensity: number,
	AtmosphereHaze: number,
	AtmosphereGlare: number,
	AtmosphereColor: Color3,
	AtmosphereDecay: Color3,
	Clouds: number, -- cloud cover 0..1 (0 = no clouds)
	AmbientShare: number?, -- light in deep shade, as a share of OutdoorAmbient (only planets use it)
	Exposure: number?, -- like a camera: 1 shows everything twice as bright (only planets use it)
	Saturation: number?, -- how strong the colors are, -1 to 1 (only planets use it)
}

Config.Worlds = {
	Earth = {
		ClockTime = 14.5,
		Brightness = 3,
		OutdoorAmbient = Color3.fromRGB(126, 126, 128),
		AtmosphereDensity = 0.3,
		AtmosphereHaze = 1.3,
		AtmosphereGlare = 0.3,
		AtmosphereColor = Color3.fromRGB(208, 214, 220),
		AtmosphereDecay = Color3.fromRGB(128, 144, 162),
		Clouds = 0.55,
	},
	Moon = {
		ClockTime = 19.5,
		Brightness = 2,
		OutdoorAmbient = Color3.fromRGB(120, 110, 150),
		AtmosphereDensity = 0.32,
		AtmosphereHaze = 1.6,
		AtmosphereGlare = 0.2,
		AtmosphereColor = Color3.fromRGB(150, 120, 190),
		AtmosphereDecay = Color3.fromRGB(80, 60, 120),
		Clouds = 0,
	},
} :: { [string]: WorldLook }

-- Terrain and decoration ---------------------------------------------------------

Config.Decor = {
	Seed = 42, -- same number = same world layout every server
	HillCount = 70, -- rolling hills outside the hub
	HillMinRadius = 18,
	HillMaxRadius = 55,
	OutcropCount = 45, -- rock outcrops
	CrystalClusterCount = 40, -- glowing crystal clusters
	MushroomCount = 35, -- glowing space mushrooms
	OldCraterCount = 25, -- old cold craters dug into the ground
	SaltFlatCount = 12, -- pale flat patches
	AsteroidCount = 30, -- rocks floating in the sky
}

-- How much there is to see on Earth. If phones struggle, lower Density first:
-- it scales every count below (landmarks, trails and bridges always stay).
Config.Earth = {
	Density = 1, -- 1 = everything, 0.5 = half as many plants and rocks
	ForestPines = 290,
	MountainPines = 520, -- small, light ones on the slopes around the map
	ForestTrees = 70, -- leafy trees between the pines
	LakeTrees = 110,
	MeadowTrees = 85,
	DeadTrees = 16, -- in the canyon
	Cacti = 45,
	Hoodoos = 16, -- stacked rock towers in the canyon
	Bushes = 170,
	Ferns = 110,
	MushroomRings = 30,
	FallenLogs = 30,
	FlowerPatches = 130,
	PollenShare = 0.35, -- share of flower patches with drifting pollen
	Boulders = 115,
	CrystalClusters = 22, -- meteor crystals left by old impacts
	LanternSpacing = 95, -- studs between lanterns along the trails
	-- Little places to find near the trails, and how many of each.
	Scenes = {
		Camp = 6,
		Picnic = 4,
		Wagon = 5,
		StandingStones = 2,
		Ruins = 3,
		Beehives = 3,
		WoodPile = 5,
		Cairn = 12,
		Bones = 2,
	} :: { [string]: number },
	GroundCoverRange = 66, -- studs of grass tufts, flowers and pebbles around you (0 = none)
}

-- Day and night (Earth only) -----------------------------------------------------

Config.DayCycle = {
	Enabled = true, -- false = always the daytime look in Config.Worlds.Earth
	DayLength = 8 * 60, -- seconds of daylight
	NightLength = 4 * 60, -- seconds of night
	StudioSpeed = 3, -- days go this many times faster when testing in Studio
	StartHour = 9, -- a new server starts at this hour of the day (0 to 24)
	-- The sky at sunrise and sunset, and in the middle of the night.
	Sunset = {
		Brightness = 2.4,
		OutdoorAmbient = Color3.fromRGB(136, 114, 108),
		AtmosphereDensity = 0.31,
		AtmosphereHaze = 1.7,
		AtmosphereGlare = 0.6,
		AtmosphereColor = Color3.fromRGB(255, 200, 158),
		AtmosphereDecay = Color3.fromRGB(188, 112, 88),
		Clouds = 0.5,
	},
	Night = {
		Brightness = 1.7,
		OutdoorAmbient = Color3.fromRGB(126, 138, 170), -- raise this if nights are too dark
		AtmosphereDensity = 0.2,
		AtmosphereHaze = 0.4,
		AtmosphereGlare = 0,
		AtmosphereColor = Color3.fromRGB(70, 84, 130),
		AtmosphereDecay = Color3.fromRGB(26, 32, 66),
		Clouds = 0.12, -- few clouds, so the stars show
	},
}

Config.Stars = {
	Count = 110, -- big bright stars that meteors can fall from
	SkyStars = 5000, -- small background stars (Roblox allows up to 5000)
	Distance = 620, -- studs away the bright stars are drawn (keep above 500)
	Size = 2.4, -- studs, average bright star
	ShootingEvery = 9, -- seconds between small shooting stars at night, on average
}

-- Weather and wildlife -------------------------------------------------------------
-- Weather is the same for everyone; it stays clear during meteor showers.
-- Wildlife only exists on each player's own device, close to them. If a
-- device runs slowly, the game cuts these numbers down on that device by itself.

export type WeatherKind = {
	Clouds: number, -- 0 = the usual sky, 1 = no blue left
	Rain: number, -- 0 to 1
	Snow: number?, -- 0 to 1, never together with rain
	Fog: number, -- 0 to 1
	Wind: number, -- studs per second
	Lightning: boolean?,
	Lasts: number?, -- times the usual length
	Next: { [string]: number }, -- what can follow, and how often (bigger = more often)
}

Config.Weather = {
	MinTime = 70, -- seconds a kind of weather lasts
	MaxTime = 170,
	StudioSpeed = 2, -- weather goes this many times faster when testing in Studio
	StudioFirst = { "Clear", "Breezy", "Storm", "Snow" }, -- the first weathers when testing in Studio ({} = start clear)
	CloudTime = 45, -- seconds for a clear sky to cloud over completely
	RainTime = 22, -- seconds for rain to grow from nothing to a downpour
	FogTime = 45, -- seconds for thick fog to form
	DryTime = 90, -- seconds for soaked ground to dry
	Kinds = {
		Clear = { Clouds = 0, Rain = 0, Fog = 0, Wind = 3, Next = { Clear = 3, Breezy = 3, Cloudy = 3, Fog = 3 } },
		Breezy = { Clouds = 0.25, Rain = 0, Fog = 0, Wind = 14, Next = { Clear = 3, Cloudy = 3 } },
		Cloudy = {
			Clouds = 0.85,
			Rain = 0,
			Fog = 0,
			Wind = 6,
			Next = { Clear = 4, Breezy = 1, Drizzle = 2, Rain = 2, Flurries = 2 },
		},
		Drizzle = { Clouds = 0.9, Rain = 0.3, Fog = 0.15, Wind = 4, Next = { Cloudy = 2, Rain = 1, Clear = 2 } },
		Rain = { Clouds = 1, Rain = 0.7, Fog = 0, Wind = 8, Next = { Drizzle = 2, Storm = 4, Clear = 2 } },
		Storm = {
			Clouds = 1,
			Rain = 1,
			Fog = 0,
			Wind = 17,
			Lasts = 1.6, -- times as long as other weather, so the water can rise
			Lightning = true,
			Next = { Rain = 1, Drizzle = 1, Clear = 3 },
		},
		Flurries = {
			Clouds = 0.85,
			Rain = 0,
			Snow = 0.35,
			Fog = 0.05,
			Wind = 4,
			Next = { Snow = 4, Cloudy = 1, Clear = 1 },
		},
		Snow = {
			Clouds = 1,
			Rain = 0,
			Snow = 1,
			Fog = 0.1,
			Wind = 6,
			Lasts = 1.8, -- long enough to turn the land white and enjoy it
			Next = { Flurries = 1, Clear = 2 },
		},
		Fog = { Clouds = 0.3, Rain = 0, Fog = 1, Wind = 1, Next = { Clear = 3, Cloudy = 1 } },
	} :: { [string]: WeatherKind },
	RainRate = 420, -- raindrops per second around you in a downpour
	Splashes = 70, -- splashes per second on the ground near you
	WetGround = 0.22, -- how much darker soaked ground gets (0 = not at all)
	LightningEvery = 14, -- seconds between lightning strikes in a storm, on average
	LightningFlash = 0.12, -- how bright the screen flashes (0 = never)
	ThunderVolume = 0.8,
	Rainbow = true, -- after rain, when the sun is low

	-- Snow settles on the ground, roofs and trees, and melts slowly afterwards.
	-- It never slows anyone down. What it brings is Frozen meteors.
	Snow = {
		StartTime = 18, -- seconds for snowfall to grow from nothing to its thickest
		CoverTime = 75, -- seconds of thick snow until everything is white
		MeltTime = 170, -- seconds for it all to melt in dry weather
		RainMelts = 4, -- times as fast in heavy rain
		NightChance = 2, -- clouds turn to snow this many times as easily at night
		Flakes = 150, -- snowflakes per second around you in thick snow
		Whiteness = 0.92, -- how white the land gets (0 = not at all)
		RoofDepth = 0.9, -- studs of snow on a roof
		Drifts = 34, -- heaps of snow near you (0 = none)
		DriftRange = 80, -- studs around you
		Footprints = 60, -- most footprints at once (0 = none)
		FootprintTime = 28, -- seconds until fresh snow has filled one
		Snowmen = true, -- in the village, while the snow is deep
	},

	-- Lightning that hits the land near players. It never strikes close to anyone.
	Strikes = {
		Every = 16, -- seconds between strikes in a storm, on average (0 = none)
		Range = 380, -- studs from a player, at most
		SafeDistance = 40, -- studs from every player, at least
		MeteorChance = 0.4, -- how often it goes for a hot meteor when there is one
		BurnTime = 18, -- seconds a struck tree burns
		CharTime = 120, -- seconds it stays black
		ScorchTime = 90, -- seconds the burnt patch of ground stays
	},

	-- Hot meteors that cool too fast turn into obsidian: tougher, but worth more.
	Obsidian = {
		Pickaxe = "Obsidian", -- the weakest pickaxe that can mine it (an id from Config.Pickaxes)
		HotTime = 75, -- seconds after landing that a meteor is still hot
		MinRain = 0.6, -- how hard it must rain (0 to 1)
		RainChance = 0.35, -- how many of the hot meteors harden in such rain
		MostAtOnce = 4, -- obsidian meteors on the map at the same time
		KeepNear = 1, -- normal meteors that always stay near each player's plot
		Health = 2, -- times the meteor's normal health
		Ore = 4, -- times the ore
	},

	-- Floods. Heights are in studs: lakes stand at -2, the village at 0, plots at 1.
	Flood = {
		Enabled = true,
		Lowest = -2.4, -- out of sight, under the lakes
		RainTop = -0.5, -- as high as ordinary rain can bring it: rivers over their banks
		StormTop = 2.2, -- as high as a long storm can bring it: knee-deep in the village and on plots
		RiseTime = 75, -- seconds of the heaviest rain to reach the top
		DrainTime = 130, -- seconds to drain from the top
		Slow = 0.45, -- how much of your speed the deepest water takes
	},

	-- The village gets ready for a storm: sandbags at the doors, planks over the windows.
	VillagePrepTime = 25, -- seconds to put everything up (and to take it down)
}

-- Small things that tie the weather to the place you are in.
Config.Atmosphere = {
	PuddleChance = 0.4, -- how many of the possible spots get a puddle (0 = none)
	PuddleRange = 80, -- studs around you
	Dust = 9, -- clouds of dust per second in a strong wind in the canyon
	-- How sounds echo in each place. Other choices are in Enum.ReverbType.
	Echo = {
		Hall = Enum.ReverbType.Hangar, -- under a high roof, such as your refinery
		Room = Enum.ReverbType.Room,
		Canyon = Enum.ReverbType.Mountains,
		Forest = Enum.ReverbType.Forest,
	} :: { [string]: Enum.ReverbType },
}

-- How lakes, the river and the waterfall look.
Config.Water = {
	DayColor = Color3.fromRGB(38, 74, 72), -- the tint of deep water
	NightColor = Color3.fromRGB(10, 20, 30),
	RainColor = Color3.fromRGB(54, 72, 74),
	Clearness = 0.62, -- 1 = you see straight to the bottom, 0 = you see nothing under water
	RainClearness = 0.4,
	Shine = 0.6, -- how much the sky mirrors in it (0 to 1)
	CalmWaves = 0.06, -- wave size in still air (0 to 1)
	WindyWaves = 0.2,
	WaveSpeed = 8,
	ShoreStones = 1, -- scales the wet stones along the shores (0 = none)
	FoamRange = 150, -- studs: foam closer than this moves
	StreamFoam = 26, -- lines of foam drifting down the river near you (0 = none)
	StreamSpeed = 5, -- studs per second
	RainRings = 30, -- rings from raindrops per second on the lake near you
}

Config.Life = {
	Amount = 1, -- scales all wildlife below (0 = none)
	Range = 130, -- studs: animals appear and disappear at about this distance
	BirdFlocks = 2,
	BirdsPerFlock = 5,
	GroundBirds = 3, -- little groups pecking in the grass, which fly off when you come close
	Butterflies = 7,
	Deer = 3,
	Rabbits = 4,
	Tumbleweeds = 3, -- canyon, when it's windy
	FleeDistance = 26, -- animals run when you get this close
	FishJumpEvery = 5, -- seconds between jumping fish at a lake near you
	Leaves = 34, -- most loose leaves drifting around you
	Balloons = 4, -- hot-air balloons drifting over the map
	BalloonSpeed = 5, -- studs per second
	SwayRange = 95, -- studs: trees closer than this move in the wind
	SwayTrees = 22, -- most trees moving at once
	SlowFps = 32, -- below this many frames per second, wildlife is cut down
}

-- Meteor shower ----------------------------------------------------------------

Config.Shower = {
	Interval = 15 * 60, -- seconds between showers (15 minutes)
	StudioInterval = 120, -- shorter wait when testing in Studio, so you can see it
	WarningTime = 30, -- seconds of warning before it starts
	Duration = 60, -- seconds the shower lasts
	SpawnEvery = 1.5, -- seconds between meteors during the shower
	MaxActive = 45, -- cap on meteors on the map during a shower
	ShowerOreMultiplier = 2, -- shower meteors give this much more ore
	GoldenChance = 0.1, -- chance a shower meteor is Golden (never in a shower called with Robux: see ShowerService)
	GoldenOreMultiplier = 5,
	GoldenHealthMultiplier = 2.5, -- Golden meteors are tougher
}

-- Giant meteors ----------------------------------------------------------------
-- Too big for one player. One falls halfway between two showers. It breaks in
-- layers, and every layer pays Coins to everyone who helped break it.

Config.Giant = {
	WarningTime = 30, -- seconds between the warning (with a marker at the spot) and the landing
	StayTime = 4 * 60, -- seconds it stays after landing
	MaxDistance = 650, -- studs from the middle of the map, at most
	Size = 45, -- studs (diameter) when it lands
	CraterWidth = 68, -- studs
	BarDistance = 130, -- studs: closer than this, the big bar shows instead of the small chip
	CraterDepth = 9, -- studs; shallow, so everyone can walk in and out
	-- From the outside in. Hits: how many swings it takes, whatever the pickaxe.
	-- Minutes: the pay, in minutes of your own refinery at full speed.
	-- Size: how big the rock still is while you work on this layer.
	Layers = {
		{ Name = "Crust", Hits = 100, Minutes = 0.5, Size = 45 },
		{ Name = "Mantle", Hits = 140, Minutes = 0.5, Size = 39 },
		{ Name = "Molten layer", Hits = 180, Minutes = 0.75, Size = 33 },
		{ Name = "Core", Hits = 230, Minutes = 1.25, Size = 26 },
	},
	ExtraPerPlayer = 0.15, -- this much tougher for every player on the server past the second
	MinHits = 8, -- hits you must land on a layer to be paid for it
	CorePlayers = 2, -- the core only cracks while at least this many players are hitting it
	ShakeScale = 5, -- its landing is felt this many times farther than a normal one
	CoreMemory = 15, -- seconds that a player still counts as hitting it after a swing
	Effects = { -- only looks and sounds; lower the counts if phones lag
		Plates = 14, -- pieces that fly off when a layer breaks
		Boulders = 12, -- rocks thrown out of the crater when it lands
		DustPuffs = 12, -- clouds of dust around the rim when it lands
		BoomVolume = 1.4,
		IncomingVolume = 0.7, -- the far-off thunder when the warning starts
		HearRange = 900, -- studs: how far away you can hear it land and break
	},
}

-- World events -------------------------------------------------------------------
-- Now and then something special happens for everyone, one thing at a time and
-- never during a shower: northern lights over the whole map,
-- crystals that bloom in the canyon, or a merchant who visits the village.

export type CharmConfig = { Id: string, DisplayName: string, Text: string }
export type KeepsakeConfig = { Id: string, DisplayName: string, Text: string, Price: number }

Config.WorldEvents = {
	Enabled = true,
	Gap = 45, -- seconds between a shower or another event and the next event, at least
	-- For testing in Studio: events follow each other this many seconds apart, also
	-- during showers. The northern lights still wait for the night.
	StudioGap = 15,

	Aurora = {
		Length = 120, -- seconds; it also ends at dawn
		OreBonus = 25, -- percent more ore from every hit while it lasts
	},

	Bloom = {
		Length = 160, -- seconds
		Near = 300, -- studs from the middle of the map, at least and at most
		Far = 600,
		Reach = 95, -- studs from the middle of the bloom to its farthest crystal
		Crystals = 14, -- crystals standing at once
		RegrowTime = 8, -- seconds until another one grows after one is gathered
		HoldTime = 0.8, -- seconds you hold the button to gather one
		Range = 12, -- studs
		MaxEach = 6, -- crystals one player can gather in one bloom, so there are enough for everyone
		Minutes = 0.25, -- what each pays, in minutes of your own refinery at full speed
		MinCoins = 10,
	},

	Merchant = {
		Length = 300, -- seconds the merchant stays
		Spot = { Angle = 249, Distance = 107 }, -- on the grass beside the Market
		KeepsakesPerVisit = 2, -- how many of the keepsakes below are for sale at a time

		-- Charms work for some minutes of play. Every visit has both. They cost
		-- some minutes of your own refinery, so the price is fair for everyone.
		CharmTime = 10 * 60, -- seconds one lasts
		CharmMax = 30 * 60, -- seconds you can have saved up
		CharmMinutes = 2, -- the price, in minutes of your own refinery at full speed
		CharmMinPrice = 50, -- Coins
		WhetstoneBonus = 30, -- percent more ore from every hit
		BootsBonus = 15, -- percent faster walking and running
		Charms = {
			{ Id = "Whetstone", DisplayName = "Star Whetstone", Text = "+30% ore for 10 minutes" },
			{ Id = "Boots", DisplayName = "Feather Boots", Text = "Run 15% faster for 10 minutes" },
		} :: { CharmConfig },

		-- Keepsakes stand in front of your plot for good, also after a rebirth.
		-- They are only there to show off. Never sold for Robux.
		Keepsakes = {
			{ Id = "Lantern", DisplayName = "Wanderer's Lantern", Text = "It never goes out", Price = 10000 },
			{ Id = "Globe", DisplayName = "Star Globe", Text = "Every star has its place", Price = 30000 },
			{ Id = "Telescope", DisplayName = "Brass Telescope", Text = "It has seen Mars", Price = 75000 },
			{ Id = "Geode", DisplayName = "Giant Geode", Text = "Plain rock, purple heart", Price = 150000 },
			{ Id = "Idol", DisplayName = "Golden Meteor", Text = "Solid gold, still warm", Price = 300000 },
		} :: { KeepsakeConfig },
	},
}

-- Effects (visual and sound polish; lower these if phones lag) -----------------

Config.Effects = {
	-- The yellow arrow over your drop pad fades out as the camera gets close, so it
	-- never blocks the view: gone at Min studs, solid from Max studs.
	PadArrowFade = NumberRange.new(12, 24),
	ViewDistance = 300, -- studs from the camera: other players' hits farther away make no sparks or sounds
	CameraShakeRange = 70, -- studs: players closer than this feel a meteor land
	CameraShakeStrength = 0.8, -- studs of camera wobble at the impact point
	CameraShakeTime = 0.5, -- seconds
	DebrisPerImpact = 8, -- rock chunks thrown out when a meteor lands
	ChunksPerHit = 3, -- ore chunks that fly to you on each hit
	ShardsPerHit = 7, -- rock shards that burst out of the spot you hit
	MaxCracksPerMeteor = 8, -- glowing impact marks left on a meteor (cracks: Config.Cracks)
	HitShake = 0.12, -- studs of camera kick on your own hits (0 = off)
	HitPitchRise = 0.45, -- how much higher a hit sounds on a meteor that is about to break (0 = always the same)
	LuckyVolume = 0.5, -- loudness of the bell on a lucky hit
	CoinPopMinInterval = 0.9, -- seconds between "+Coins" pop-ups at your refinery
}

-- The cards that celebrate a finished quest or a new find (client/Moments) -------

Config.Moments = {
	RewardTime = 2.4, -- seconds the card for a finished quest stays
	Confetti = 26, -- paper pieces around it (0 = none)
}

-- Cutscenes on Earth (client/Cutscene and client/GateFilm): the ring in the cave
-- waking up, and a rebirth. Both can be skipped. The times are in GateFilm.

Config.Cutscenes = {
	WakeDistance = 18, -- studs from the ring: the first time you come this near, it wakes up
	Shake = 1, -- how much the camera shakes (0 = not at all)
	Pebbles = 14, -- small stones that rise around the ring (0 = none)
	Volume = 0.8, -- loudness of the rumble, the chimes and the burst
	AnswerTime = 5, -- seconds the dark lasts at most while the server does the rebirth
}

-- Meteor damage (cracks, hit marks, crumbling; only looks, see MeteorDamage) ---

Config.Cracks = {
	MaxSegments = 90, -- crack pieces on a meteor that is about to break (lower if phones lag)
	EarlySegments = 8, -- the first hits always show up to this many pieces, even on tough meteors
	SegmentsPerHit = 2, -- pieces per hit for those first hits
	MaxSegmentsPerHit = 4, -- most crack pieces added by one hit (cracks grow over several hits)
	MaxTips = 10, -- how many crack ends can grow at once
	NewCrackEvery = 6, -- a new crack starts at the hit spot every this many hits
	StepLength = 0.06, -- one crack piece, as a share of the meteor's size
	Width = 0.12, -- crack width on a 10-stud meteor (scales with size)
	Wobble = 18, -- degrees a crack can turn per piece (higher = more zig-zag)
	BranchChance = 0.08, -- chance a crack splits at each piece
	MarkSize = 0.55, -- impact mark width on a 10-stud meteor (scales with size)
	CrumbleBelow = 0.3, -- below this share of health, chunks break off and the glow rises
	ChunkChance = 0.35, -- chance a hit knocks off a chunk while crumbling
	ChunkSize = 0.12, -- chunk size, as a share of the meteor's size
	MaxChunkSize = 2.5, -- studs, so a giant doesn't drop boulders on people
	ChunkLifetime = 3, -- seconds before a broken-off chunk disappears
	GlowBoost = 1.5, -- extra glow just before breaking (1.5 = 2.5x as bright)
}

-- Pickaxe swing (what it looks like; the server's cooldown is in Config.Pickaxes)

Config.Swing = {
	-- The uploaded swing animation, like "rbxassetid://123456". Blank = Studio
	-- builds a temporary one from src/shared/Animations/PickaxeSwing, which
	-- only works in Studio. See "Publishing the swing animation" in README.md.
	AnimationId = "rbxassetid://98375591990370",
	AnimationLength = 0.6, -- seconds the animation file lasts at normal speed
	-- A swing lasts this share of the pickaxe's cooldown, so holding MINE
	-- chains swings back to back. Faster picks swing faster.
	CooldownFraction = 0.95,
	MinDuration = 0.36, -- seconds: never faster than this
	MaxDuration = 0.57, -- seconds: never slower than this
	-- Points in the swing, as a share of its length (0 = start, 1 = end).
	-- These three must match the key times in scripts/make-swing-animation.py.
	WindupEnd = 0.36, -- pick is high behind the head
	ImpactAt = 0.55, -- pick hits the rock (sparks and ore appear here)
	HoldFraction = 0.1, -- short bounce on the rock before pulling back
	TurnSpeed = 18, -- how fast you turn to face the meteor (higher = snappier)
	TrailLifetime = 0.16, -- seconds the trail behind the pick head lasts
	TrailTransparency = 0.25, -- 0 = solid trail, 1 = invisible
	WhooshVolume = 0.35,
	WhooshPitch = 2.4, -- playback speed of the whoosh sound
	WhooshLength = 0.22, -- seconds before the whoosh fades out
	MaxAnimateDistance = 180, -- studs: no trail or whoosh for players farther away than this
}

-- Sounds -----------------------------------------------------------------------
-- These are sounds built into the Roblox client, so they are always licensed.
-- To use nicer ones, find Roblox-made audio in the Creator Store and paste its
-- id here as "rbxassetid://123456".

Config.Sounds = {
	MeteorImpact = "rbxasset://sounds/impact_explosion_03.mp3",
	MineHit = "rbxasset://sounds/action_jump_land.mp3",
	MeteorBreak = "rbxasset://sounds/impact_explosion_03.mp3",
	Deposit = "rbxasset://sounds/volume_slider.ogg",
	Click = "rbxasset://sounds/volume_slider.ogg", -- stands in for the sounds of buttons and windows
	BuildThud = "rbxasset://sounds/action_jump_land.mp3", -- a new rocket piece or the press hammer lands
	BuildClank = "rbxasset://sounds/action_jump_land.mp3",
	-- The rushing-wind sound, sped up and cut short, makes the swing whoosh.
	Overdrive = "rbxasset://sounds/action_falling.ogg", -- the line speeds up; played fast
	RefineryHum = "rbxasset://sounds/action_falling.ogg", -- slowed down to a rumble
	Swing = "rbxasset://sounds/action_falling.ogg",
	-- Background sounds: real recordings by Pro Sound Effects on the Roblox
	-- Creator Store. "" turns a sound off.
	Wind = "rbxassetid://9116258071", -- Leaves Rustle, Wind Blowing Through Trees 1
	Rain = "rbxassetid://9112851846", -- Rain Bright 1
	Splash = "rbxasset://sounds/impact_water.mp3",
	Birds = "rbxassetid://9112832081", -- Morning Forest Birds 3
	Crickets = "rbxassetid://9112764040", -- Crickets Canyon 1
	Stream = "rbxassetid://9119646409", -- Stream Bed 1
}

-- Loudness of the background sounds (0 = silent). The numbers differ a lot
-- because the recordings do: rain is recorded 28 dB quieter than the stream.
-- They are set so each one ends up about equally soft. Master turns all of
-- them up or down at once.
Config.AmbientVolume = {
	Master = 1,
	Wind = 0.6, -- in a strong wind; quieter when calm
	Rain = 2,
	Birds = 0.2,
	Crickets = 0.8,
	Stream = 0.1, -- right next to the water
}

-- How see-through bought pieces are while they fly into place (see client/FlyIn).
-- AppearBy and SolidFrom are parts of the way: 0 = start, 1 = in place.
Config.FlyIn = {
	Ghost = 0.72, -- 0 = solid, 1 = invisible
	AppearBy = 0.15,
	SolidFrom = 0.55,
}

-- The knock when a piece you bought lands. Until World.ogg is uploaded, Sounds.BuildThud plays.
Config.PurchaseSounds = {
	LandVolume = 0.5,
}

-- Buttons, windows and messages (client/UiSound says what each name is for).
-- They also follow the player's own "Sound effects" setting.
Config.UiSounds = {
	Volume = 1, -- all of them at once (0 = silent)
	UnderResult = 0.45, -- how loud a press is while a result, such as the coin notes, is still heard
	FadeTime = 0.05, -- seconds in which an old sound makes way for a new one
	RepeatAfter = 6, -- the same message from the server again within this many seconds is silent
	Each = {
		Hover = 0.18,
		Press = 0.4,
		Pick = 0.4,
		Step = 0.45,
		SwitchOn = 0.45,
		SwitchOff = 0.45,
		Open = 0.45,
		Close = 0.4,
		Info = 0.25,
		Good = 0.45,
		Bad = 0.5,
		Equip = 0.5,
		Deposit = 0.5,
		Buy = 0.6,
		Collect = 0.55,
		Find = 0.5,
		Win = 0.5,
		Rebirth = 0.6,
	} :: { [string]: number },
}

-- Footsteps. The sounds are our own, made by scripts/make-sounds.py; run
-- upload-meshes.cmd once to get them. Until then Roblox's plain step is tuned.
Config.Footsteps = {
	Volume = 0.45, -- your own steps
	OtherPlayers = 0.7, -- other players' steps, compared to your own
	Range = 70, -- studs from which steps can be heard
	-- Steps per second, for the legs and the sound. Lower is calmer, with longer strides.
	Pace = { Walk = 3.1, Sprint = 4 },
	DefaultVolume = 0.35, -- Roblox's own step, used until ours is uploaded
	Loudness = {
		Grass = 0.75,
		Dirt = 0.8,
		Sand = 0.7,
		Snow = 0.8,
		Stone = 0.9,
		Wood = 1,
		Metal = 1,
		Water = 1,
	} :: { [string]: number },
}

-- Bodies that react to the world -----------------------------------------------
-- Feet stand on slopes, steps and rocks, heads turn to what is close, and the free
-- hand reaches for what you use. Drawn on each player's own device, on top of the
-- animations. Old blocky avatars (R6) have no knees and stay as they were.

Config.BodyMotion = {
	Enabled = true, -- false turns all of it off, everywhere
	ToggleKey = Enum.KeyCode.K, -- Studio only: switches it off and on, to compare
	Feet = true,
	Stones = true, -- feet also step on the small loose stones that are not solid
	Heads = true,
	Hands = true,
	Villagers = true, -- villagers turn their head to you before you are close enough to stop them
	Players = 8, -- how many players near the camera get it, you included
	Range = 80, -- studs from the camera
	SlowPlayers = 2, -- the same for slow devices
	SlowRange = 40,
	-- Feet. The shares are of the length of a leg, so small and tall avatars work alike.
	StepUp = 0.5, -- ground higher than this is not stepped on
	StepDown = 0.4, -- ground lower than this is left alone, such as at the edge of a cliff
	MaxTilt = 35, -- degrees the sole turns to a slope at most
	FootSpeed = 24, -- how fast feet follow the ground (higher = snappier)
	HipSpeed = 9, -- how fast the hips sink so that the lower foot reaches
	RunningHips = 0.4, -- how much of that is left at full sprint, so running doesn't bob
	-- Heads
	LookRanges = { Item = 12, Villager = 14, Player = 16, Meteor = 26, Falling = 260 }, -- studs
	LookShare = 0.85, -- 0 = the animation keeps the head, 1 = eyes fixed on the thing
	MaxTurn = 65, -- degrees left and right
	MaxNod = 28, -- degrees up and down
	LookAngle = 85, -- things farther to the side than this are not looked at
	HeadSpeed = 6,
	VillagerRange = 24, -- studs from which walking villagers look at you
	-- Hands
	ReachIn = 0.18, -- seconds to stretch the arm out
	ReachHold = 0.3,
	ReachOut = 0.35,
}

-- Trailer mode ---------------------------------------------------------------
-- Studio only: press Key and the game films itself, one shot after another, for a
-- screen recording. Nothing it shows is saved. See "Filming the trailer" in README.md.

export type TrailerShot = {
	Id: string,
	Hour: number, -- time of day, 0 to 24
	Seconds: number, -- how long it films
	Settle: number, -- seconds of black screen before it, for the sky, weather and models to be ready
	Storm: boolean?,
}

Config.Trailer = {
	Enabled = true, -- false = off in Studio too. It never works in the live game
	Key = Enum.KeyCode.T, -- starts it; press again to stop
	Only = "", -- film just this one, such as "Storm" ("" = all of them)
	SwingEvery = 0.6, -- seconds between swings
	Miners = 3, -- stand-ins who mine the giant with you, like other players would
	Shots = {
		{ Id = "Shower", Hour = 18.7, Seconds = 13, Settle = 9 },
		{ Id = "Mine", Hour = 18.7, Seconds = 8, Settle = 4 },
		{ Id = "Pickaxes", Hour = 17.2, Seconds = 9, Settle = 8 },
		{ Id = "Crusher", Hour = 10, Seconds = 7, Settle = 10 },
		{ Id = "Line", Hour = 10, Seconds = 9, Settle = 4 },
		{ Id = "Drones", Hour = 10, Seconds = 9, Settle = 7 },
		{ Id = "Flight", Hour = 10.5, Seconds = 7, Settle = 3 },
		{ Id = "Drill", Hour = 10.5, Seconds = 8, Settle = 3 },
		{ Id = "Storm", Hour = 14, Seconds = 9, Settle = 12, Storm = true },
		{ Id = "Lights", Hour = 23, Seconds = 9, Settle = 14 },
		{ Id = "Rocket", Hour = 18.1, Seconds = 8, Settle = 12 },
		{ Id = "Sky", Hour = 18.8, Seconds = 9, Settle = 8 },
		{ Id = "GiantFall", Hour = 18.8, Seconds = 9, Settle = 8 },
		{ Id = "Giant", Hour = 18.8, Seconds = 10, Settle = 6 },
	} :: { TrailerShot },
}

-- Data -----------------------------------------------------------------------

Config.SaveSlots = {
	Count = 3, -- saves per player. Lowering this hides the higher ones (they stay stored)
}

Config.Data = {
	-- Changing this name starts everyone with fresh data. Only change it on purpose.
	StoreName = "PlayerData_v1",
}

return Config
