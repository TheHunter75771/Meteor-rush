--!strict
--[[
	Cosmetics: every pickaxe skin, swing trail, warehouse paint and drone skin.

	Prices, buffs and how players earn Star Shards are in Config.Cosmetics.
	Skins work on every pickaxe (Shared/SkinFinish puts them on). Only pickaxe skins have
	a buff, set by their rarity. Drone skins are looks only: they are never in crates or
	sold for Robux. Ids are saved, so never rename or reuse one.
]]

local Config = require(script.Parent.Config)

export type Kind = "Skin" | "Trail" | "Paint" | "Drone"

export type Skin = {
	Id: string,
	Kind: "Skin",
	DisplayName: string,
	Rarity: string,
	Body: Color3, -- the head
	BodyMaterial: Enum.Material,
	Grip: Color3, -- the bands on the handle
	Glow: Color3, -- the collar, gems and light
	GlowMaterial: Enum.Material,
	Light: number?, -- studs of glow around it
	Sparks: number?, -- particles per second
	Spikes: number?, -- crystals growing along the head
	Halo: ("Crown" | "Neck")?, -- a ring of floating gems
	Exclusive: boolean?, -- see Cosmetics.Exclusives
}

export type Trail = {
	Id: string,
	Kind: "Trail",
	DisplayName: string,
	Colors: { Color3 }, -- newest part of the trail first
	Length: number, -- 1 = as long as the normal trail
}

export type Paint = {
	Id: string,
	Kind: "Paint",
	DisplayName: string,
	Wall: Color3,
	Roof: Color3,
	Trim: Color3,
}

-- Worn by all of a player's mining drones. The painted models are in meshes/drones, and
-- what is added on top is in DroneDecor on the client.
export type DroneSkin = {
	Id: string,
	Kind: "Drone",
	DisplayName: string,
	Rarity: string, -- sets the price
	Body: Color3,
	Trim: Color3,
	Frame: Color3,
	Glow: Color3, -- its lights and beam
}

export type Item = Skin | Trail | Paint | DroneSkin

local M = Enum.Material
local rgb = Color3.fromRGB

local Cosmetics = {}

Cosmetics.Kinds = { "Skin", "Trail", "Paint", "Drone" } :: { Kind }

Cosmetics.Skins = {
	{
		Id = "SkinMoss",
		Kind = "Skin",
		DisplayName = "Mossy",
		Rarity = "Common",
		Body = rgb(104, 142, 72),
		BodyMaterial = M.LeafyGrass,
		Grip = rgb(84, 60, 40),
		Glow = rgb(176, 210, 110),
		GlowMaterial = M.Grass,
	},
	{
		Id = "SkinCopper",
		Kind = "Skin",
		DisplayName = "Copper",
		Rarity = "Common",
		Body = rgb(196, 112, 66),
		BodyMaterial = M.Metal,
		Grip = rgb(66, 44, 36),
		Glow = rgb(92, 176, 150),
		GlowMaterial = M.CorrodedMetal,
	},
	{
		Id = "SkinCandy",
		Kind = "Skin",
		DisplayName = "Candy",
		Rarity = "Common",
		Body = rgb(255, 132, 178),
		BodyMaterial = M.SmoothPlastic,
		Grip = rgb(250, 246, 240),
		Glow = rgb(120, 226, 226),
		GlowMaterial = M.SmoothPlastic,
	},
	{
		Id = "SkinMidnight",
		Kind = "Skin",
		DisplayName = "Midnight",
		Rarity = "Common",
		Body = rgb(44, 54, 98),
		BodyMaterial = M.Metal,
		Grip = rgb(24, 26, 40),
		Glow = rgb(170, 186, 224),
		GlowMaterial = M.Metal,
	},
	{
		Id = "SkinEmber",
		Kind = "Skin",
		DisplayName = "Ember",
		Rarity = "Rare",
		Body = rgb(214, 74, 34),
		BodyMaterial = M.CrackedLava,
		Grip = rgb(48, 40, 40),
		Glow = rgb(255, 150, 50),
		GlowMaterial = M.Neon,
		Light = 8,
		Sparks = 10,
	},
	{
		Id = "SkinGlacier",
		Kind = "Skin",
		DisplayName = "Glacier",
		Rarity = "Rare",
		Body = rgb(126, 200, 240),
		BodyMaterial = M.Glacier,
		Grip = rgb(56, 84, 122),
		Glow = rgb(214, 246, 255),
		GlowMaterial = M.Neon,
		Light = 7,
		Spikes = 3,
	},
	{
		Id = "SkinGilded",
		Kind = "Skin",
		DisplayName = "Gilded",
		Rarity = "Rare",
		Body = rgb(246, 190, 62),
		BodyMaterial = M.Foil,
		Grip = rgb(122, 30, 44),
		Glow = rgb(228, 52, 74),
		GlowMaterial = M.Glass,
	},
	{
		Id = "SkinToxic",
		Kind = "Skin",
		DisplayName = "Toxic",
		Rarity = "Epic",
		Body = rgb(56, 70, 52),
		BodyMaterial = M.Slate,
		Grip = rgb(36, 38, 40),
		Glow = rgb(140, 255, 60),
		GlowMaterial = M.Neon,
		Light = 10,
		Sparks = 16,
		Spikes = 3,
	},
	{
		Id = "SkinThunder",
		Kind = "Skin",
		DisplayName = "Thunderhead",
		Rarity = "Epic",
		Body = rgb(62, 72, 104),
		BodyMaterial = M.DiamondPlate,
		Grip = rgb(30, 32, 46),
		Glow = rgb(255, 232, 80),
		GlowMaterial = M.Neon,
		Light = 10,
		Sparks = 24,
	},
	{
		Id = "SkinRose",
		Kind = "Skin",
		DisplayName = "Rose Quartz",
		Rarity = "Epic",
		Body = rgb(246, 150, 190),
		BodyMaterial = M.Glass,
		Grip = rgb(112, 60, 92),
		Glow = rgb(255, 110, 180),
		GlowMaterial = M.Neon,
		Light = 10,
		Sparks = 8,
		Spikes = 5,
	},
	{
		Id = "SkinSupernova",
		Kind = "Skin",
		DisplayName = "Supernova",
		Rarity = "Legendary",
		Body = rgb(255, 150, 60),
		BodyMaterial = M.Neon,
		Grip = rgb(70, 22, 40),
		Glow = rgb(255, 244, 190),
		GlowMaterial = M.Neon,
		Light = 14,
		Sparks = 34,
		Halo = "Crown",
	},
	{
		Id = "SkinGalaxy",
		Kind = "Skin",
		DisplayName = "Galaxy",
		Rarity = "Legendary",
		Body = rgb(74, 40, 160),
		BodyMaterial = M.Foil,
		Grip = rgb(18, 16, 48),
		Glow = rgb(96, 226, 255),
		GlowMaterial = M.Neon,
		Light = 14,
		Sparks = 30,
		Spikes = 5,
		Halo = "Neck",
	},
} :: { Skin }

-- Skins that crates never have and that Star Shards can't buy. The Skin Stall shows them
-- only to players who own them.
Cosmetics.Exclusives = {
	{
		Id = "SkinMeteorHeart", -- from Config.StarterBundle
		Kind = "Skin",
		DisplayName = "Meteor Heart",
		Rarity = "Rare",
		Body = rgb(58, 54, 74),
		BodyMaterial = M.Basalt,
		Grip = rgb(74, 58, 92),
		Glow = rgb(64, 240, 216),
		GlowMaterial = M.Neon,
		Light = 9,
		Sparks = 12,
		Exclusive = true,
	},
	{
		Id = "SkinRocketeer", -- for finishing the rocket (Config.Rocket.Reward)
		Kind = "Skin",
		DisplayName = "Rocketeer",
		Rarity = "Legendary",
		Body = rgb(232, 236, 244),
		BodyMaterial = M.SmoothPlastic,
		Grip = rgb(206, 62, 40),
		Glow = rgb(255, 158, 48),
		GlowMaterial = M.Neon,
		Light = 12,
		Sparks = 18,
		Exclusive = true,
	},
	{
		Id = "SkinOvertime", -- the last of the playtime prizes (Config.Playtime)
		Kind = "Skin",
		DisplayName = "Overtime",
		Rarity = "Rare",
		Body = rgb(34, 74, 98),
		BodyMaterial = M.Metal,
		Grip = rgb(122, 78, 40),
		Glow = rgb(255, 190, 84),
		GlowMaterial = M.Neon,
		Light = 8,
		Sparks = 8,
		Exclusive = true,
	},
} :: { Skin }

Cosmetics.Trails = {
	{
		Id = "TrailFlame",
		Kind = "Trail",
		DisplayName = "Flame",
		Colors = { rgb(255, 240, 150), rgb(255, 140, 40), rgb(210, 40, 20) },
		Length = 1.4,
	},
	{
		Id = "TrailFrost",
		Kind = "Trail",
		DisplayName = "Frost",
		Colors = { rgb(240, 252, 255), rgb(130, 214, 255), rgb(60, 110, 230) },
		Length = 1.4,
	},
	{
		Id = "TrailSlime",
		Kind = "Trail",
		DisplayName = "Slime",
		Colors = { rgb(226, 255, 130), rgb(110, 236, 70), rgb(20, 130, 70) },
		Length = 1.4,
	},
	{
		Id = "TrailBubblegum",
		Kind = "Trail",
		DisplayName = "Bubblegum",
		Colors = { rgb(255, 232, 246), rgb(255, 130, 200), rgb(150, 120, 255) },
		Length = 1.6,
	},
	{
		Id = "TrailComet",
		Kind = "Trail",
		DisplayName = "Comet",
		Colors = { rgb(255, 255, 255), rgb(110, 240, 255), rgb(120, 60, 255) },
		Length = 2.4,
	},
	{
		Id = "TrailRainbow",
		Kind = "Trail",
		DisplayName = "Rainbow",
		Colors = {
			rgb(255, 70, 70),
			rgb(255, 170, 50),
			rgb(255, 240, 80),
			rgb(80, 225, 100),
			rgb(70, 150, 255),
			rgb(170, 80, 255),
		},
		Length = 2,
	},
} :: { Trail }

Cosmetics.Paints = {
	{
		Id = "PaintBarn",
		Kind = "Paint",
		DisplayName = "Barn Red",
		Wall = rgb(164, 58, 48),
		Roof = rgb(84, 80, 82),
		Trim = rgb(222, 214, 200),
	},
	{
		Id = "PaintSky",
		Kind = "Paint",
		DisplayName = "Sky Blue",
		Wall = rgb(108, 168, 214),
		Roof = rgb(52, 84, 126),
		Trim = rgb(232, 238, 244),
	},
	{
		Id = "PaintForest",
		Kind = "Paint",
		DisplayName = "Forest",
		Wall = rgb(78, 122, 82),
		Roof = rgb(74, 60, 48),
		Trim = rgb(206, 180, 122),
	},
	{
		Id = "PaintSunset",
		Kind = "Paint",
		DisplayName = "Sunset",
		Wall = rgb(232, 134, 72),
		Roof = rgb(116, 52, 86),
		Trim = rgb(255, 216, 142),
	},
	{
		Id = "PaintStealth",
		Kind = "Paint",
		DisplayName = "Stealth",
		Wall = rgb(52, 56, 66),
		Roof = rgb(32, 34, 42),
		Trim = rgb(226, 62, 56),
	},
	{
		Id = "PaintRoyal",
		Kind = "Paint",
		DisplayName = "Royal",
		Wall = rgb(108, 74, 168),
		Roof = rgb(56, 42, 98),
		Trim = rgb(236, 190, 84),
	},
} :: { Paint }

Cosmetics.Drones = {
	{
		Id = "DroneBee",
		Kind = "Drone",
		DisplayName = "Bumblebee",
		Rarity = "Common",
		Body = rgb(255, 200, 40),
		Trim = rgb(44, 38, 36),
		Frame = rgb(44, 38, 36),
		Glow = rgb(255, 236, 140),
	},
	{
		Id = "DroneRescue",
		Kind = "Drone",
		DisplayName = "Rescue",
		Rarity = "Common",
		Body = rgb(244, 246, 250),
		Trim = rgb(222, 44, 44),
		Frame = rgb(70, 76, 90),
		Glow = rgb(120, 200, 255),
	},
	{
		Id = "DroneLadybug",
		Kind = "Drone",
		DisplayName = "Ladybug",
		Rarity = "Rare",
		Body = rgb(226, 40, 44),
		Trim = rgb(34, 30, 34),
		Frame = rgb(34, 30, 34),
		Glow = rgb(255, 250, 240),
	},
	{
		Id = "DroneShark",
		Kind = "Drone",
		DisplayName = "Shark",
		Rarity = "Rare",
		Body = rgb(92, 124, 152),
		Trim = rgb(226, 234, 240),
		Frame = rgb(48, 64, 84),
		Glow = rgb(255, 226, 90),
	},
	{
		Id = "DroneDragon",
		Kind = "Drone",
		DisplayName = "Dragon",
		Rarity = "Epic",
		Body = rgb(46, 150, 84),
		Trim = rgb(240, 196, 70),
		Frame = rgb(28, 62, 48),
		Glow = rgb(255, 120, 40),
	},
	{
		Id = "DroneUfo",
		Kind = "Drone",
		DisplayName = "Flying Saucer",
		Rarity = "Epic",
		Body = rgb(176, 184, 204),
		Trim = rgb(120, 70, 200),
		Frame = rgb(66, 60, 96),
		Glow = rgb(130, 255, 90),
	},
	{
		Id = "DroneComet",
		Kind = "Drone",
		DisplayName = "Comet",
		Rarity = "Legendary",
		Body = rgb(44, 44, 112),
		Trim = rgb(120, 220, 255),
		Frame = rgb(22, 20, 58),
		Glow = rgb(190, 240, 255),
	},
	{
		Id = "DronePhoenix",
		Kind = "Drone",
		DisplayName = "Golden Phoenix",
		Rarity = "Legendary",
		Body = rgb(255, 190, 60),
		Trim = rgb(224, 56, 36),
		Frame = rgb(112, 30, 34),
		Glow = rgb(255, 236, 150),
	},
} :: { DroneSkin }

local LISTS: { [string]: { Item } } = {
	Skin = Cosmetics.Skins :: any,
	Trail = Cosmetics.Trails :: any,
	Paint = Cosmetics.Paints :: any,
	-- While they are off nobody can see, buy or own one.
	Drone = if Config.Cosmetics.DroneSkins then Cosmetics.Drones :: any else {},
}

local byId: { [string]: Item } = {}
for _, list in LISTS do
	for _, item in list do
		assert(byId[item.Id] == nil, `Two cosmetics are called {item.Id}`)
		byId[item.Id] = item
	end
end

for _, skin in Cosmetics.Exclusives do
	assert(byId[skin.Id] == nil, `Two cosmetics are called {skin.Id}`)
	byId[skin.Id] = skin
end

function Cosmetics.get(id: string): Item?
	return byId[id]
end

function Cosmetics.list(kind: Kind): { Item }
	return LISTS[kind]
end

function Cosmetics.skin(id: string): Skin?
	local item = byId[id]
	return if item and item.Kind == "Skin" then item :: any else nil
end

function Cosmetics.trail(id: string): Trail?
	local item = byId[id]
	return if item and item.Kind == "Trail" then item :: any else nil
end

function Cosmetics.paint(id: string): Paint?
	local item = byId[id]
	return if item and item.Kind == "Paint" then item :: any else nil
end

function Cosmetics.droneSkin(id: string): DroneSkin?
	local item = byId[id]
	return if item and item.Kind == "Drone" then item :: any else nil
end

-- True for a skin that can't be bought with Star Shards or found in a crate.
function Cosmetics.isExclusive(id: string): boolean
	local skin = Cosmetics.skin(id)
	return skin ~= nil and skin.Exclusive == true
end

-- The rarity of a skin, for a pickaxe or a drone. Trails and paint have none.
function Cosmetics.rarityOf(item: Item): string?
	local skin = Cosmetics.skin(item.Id) or Cosmetics.droneSkin(item.Id)
	return if skin then skin.Rarity else nil
end

-- What it costs in Star Shards.
function Cosmetics.price(item: Item): number
	local rarity = Cosmetics.rarityOf(item)
	if rarity then
		return Config.Cosmetics.Rarities[rarity].Shards
	end
	return if item.Kind == "Trail" then Config.Cosmetics.TrailShards else Config.Cosmetics.PaintShards
end

-- The product that sells this skin for Robux. An Id of 0 means it isn't for sale yet.
function Cosmetics.product(skinId: string): Config.ProductConfig?
	local skin = Cosmetics.skin(skinId)
	if skin == nil or skin.Exclusive then
		return nil
	end
	local rarity = Config.Cosmetics.Rarities[skin.Rarity]
	return {
		Key = skin.Id,
		Id = Config.Cosmetics.SkinProducts[skin.Id] or 0,
		Robux = rarity.Robux,
		Kind = "Skin",
		DisplayName = skin.DisplayName,
		Description = `The {skin.DisplayName} pickaxe skin`,
		Color = rarity.Color,
	}
end

-- Star Crates -----------------------------------------------------------------------

-- Rarity names, most common first.
Cosmetics.Rarities = {} :: { string }
for name in Config.Cosmetics.Rarities do
	table.insert(Cosmetics.Rarities, name)
end
table.sort(Cosmetics.Rarities, function(a, b)
	return Config.Cosmetics.Rarities[a].Order < Config.Cosmetics.Rarities[b].Order
end)

function Cosmetics.skinsOf(rarity: string): { Skin }
	local list = {}
	for _, skin in Cosmetics.Skins do
		if skin.Rarity == rarity then
			table.insert(list, skin)
		end
	end
	return list
end

do
	local total = 0
	for _, rarity in Cosmetics.Rarities do
		total += Config.Cosmetics.Rarities[rarity].CrateOdds
		assert(#Cosmetics.skinsOf(rarity) > 0, `No skin is {rarity}`)
	end
	assert(math.abs(total - 100) < 1e-6, `Star Crate odds add up to {total}, not 100`)
end

-- The skin in a crate. Both numbers are random, from 0 up to but not including 1:
-- the first picks the rarity by its odds, the second one of its skins, all as likely.
function Cosmetics.crateSkin(rarityRoll: number, skinRoll: number): Skin
	local left = rarityRoll * 100
	local picked = Cosmetics.Rarities[1]
	for _, rarity in Cosmetics.Rarities do
		picked = rarity
		left -= Config.Cosmetics.Rarities[rarity].CrateOdds
		if left < 0 then
			break
		end
	end
	local skins = Cosmetics.skinsOf(picked)
	return skins[math.min(#skins, math.floor(skinRoll * #skins) + 1)]
end

-- % more Coins while this skin is worn. 0 for no skin.
function Cosmetics.coinBonus(skinId: string): number
	local skin = Cosmetics.skin(skinId)
	return if skin then Config.Cosmetics.Rarities[skin.Rarity].CoinBonus else 0
end

function Cosmetics.trailColor(trail: Trail): ColorSequence
	local points = {}
	for i, color in trail.Colors do
		table.insert(points, ColorSequenceKeypoint.new((i - 1) / (#trail.Colors - 1), color))
	end
	return ColorSequence.new(points)
end

return Cosmetics
