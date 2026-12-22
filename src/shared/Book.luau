--!strict
--[[
	Book: the collection book. What can be found, where, and what a page gives.

	The first page is filled by breaking each type of meteor. The other pages each
	belong to one part of the map: breaking any meteor there sometimes turns up an
	ore that is found nowhere else. The chances and rewards are in Config.Book.

	Never rename a page or a find: saves remember them. New ones can be added at
	any time, because a page that was finished once stays finished.
]]

local Config = require(script.Parent.Config)

export type Rarity = "Common" | "Rare" | "Epic"

export type Find = {
	Id: string,
	Name: string,
	Hint: string, -- how to get it, shown even before it is found
	Color: Color3,
	Rarity: Rarity?, -- ores only
}

export type Page = {
	Id: string, -- "Meteors", or the name of the area (see EarthShape)
	Name: string,
	Color: Color3,
	Finds: { Find },
}

-- What a player's save holds.
export type Save = {
	Found: { [string]: number }, -- find id -> how many
	Broken: { [string]: number }, -- area page id -> meteors broken there
	Pages: { [string]: boolean }, -- finished pages
}

local Book = {}

Book.RarityNames = { Common = "Common", Rare = "Rare", Epic = "Very rare" } :: { [Rarity]: string }

-- The ids on the Meteors page are the meteor kinds in MeteorService, and "Obsidian".
Book.Pages = {
	{
		Id = "Meteors",
		Name = "Meteors",
		Color = Color3.fromRGB(235, 110, 70),
		Finds = {
			{
				Id = "Normal",
				Name = "Fire Meteor",
				Hint = "Falls all over the map",
				Color = Color3.fromRGB(236, 139, 70),
			},
			{
				Id = "Shower",
				Name = "Blue Meteor",
				Hint = "Falls in meteor showers",
				Color = Color3.fromRGB(90, 170, 255),
			},
			{
				Id = "Golden",
				Name = "Golden Meteor",
				Hint = "Falls now and then in meteor showers",
				Color = Color3.fromRGB(255, 210, 80),
			},
			{
				Id = "Obsidian",
				Name = "Obsidian Meteor",
				Hint = "A hot meteor cooled by heavy rain or lightning",
				Color = Color3.fromRGB(120, 70, 190),
			},
			{
				Id = "Giant",
				Name = "Giant Meteor",
				Hint = "Lands between showers. Help break one layer",
				Color = Color3.fromRGB(230, 80, 60),
			},
			{
				Id = "Moonlit",
				Name = "Moonlit Meteor",
				Hint = "Falls only at night",
				Color = Color3.fromRGB(205, 216, 250),
			},
			{
				Id = "Frozen",
				Name = "Frozen Meteor",
				Hint = "Falls in snow, thick fog or around sunrise",
				Color = Color3.fromRGB(130, 222, 255),
			},
			{
				Id = "Prism",
				Name = "Prism Meteor",
				Hint = "Very rare. Falls at any time",
				Color = Color3.fromRGB(255, 130, 225),
			},
		},
	},
	{
		Id = "Forest",
		Name = "Forest",
		Color = Color3.fromRGB(64, 168, 92),
		Finds = {
			{
				Id = "Mossite",
				Name = "Mossite",
				Hint = "Soft green stone",
				Color = Color3.fromRGB(122, 176, 84),
				Rarity = "Common",
			},
			{
				Id = "PineAmber",
				Name = "Pine Amber",
				Hint = "Old sap, baked by a falling star",
				Color = Color3.fromRGB(240, 160, 56),
				Rarity = "Common",
			},
			{
				Id = "Barkstone",
				Name = "Barkstone",
				Hint = "Looks like wood, weighs like iron",
				Color = Color3.fromRGB(164, 112, 74),
				Rarity = "Common",
			},
			{
				Id = "FernJade",
				Name = "Fern Jade",
				Hint = "There is a tiny leaf inside",
				Color = Color3.fromRGB(56, 214, 148),
				Rarity = "Rare",
			},
			{
				Id = "HeartwoodOpal",
				Name = "Heartwood Opal",
				Hint = "Warm to the touch, like something alive",
				Color = Color3.fromRGB(255, 128, 168),
				Rarity = "Epic",
			},
		},
	},
	{
		Id = "Lake",
		Name = "Lake",
		Color = Color3.fromRGB(52, 144, 220),
		Finds = {
			{
				Id = "Tidestone",
				Name = "Tidestone",
				Hint = "Smooth and always a little wet",
				Color = Color3.fromRGB(96, 156, 190),
				Rarity = "Common",
			},
			{
				Id = "RippleQuartz",
				Name = "Ripple Quartz",
				Hint = "Has rings in it, like a pond in the rain",
				Color = Color3.fromRGB(176, 220, 236),
				Rarity = "Common",
			},
			{
				Id = "PebblePearl",
				Name = "Pebble Pearl",
				Hint = "Round, white and easy to lose",
				Color = Color3.fromRGB(240, 232, 220),
				Rarity = "Common",
			},
			{
				Id = "DrownedSapphire",
				Name = "Drowned Sapphire",
				Hint = "Dark blue, right to the middle",
				Color = Color3.fromRGB(52, 96, 240),
				Rarity = "Rare",
			},
			{
				Id = "DeepwaterStar",
				Name = "Deepwater Star",
				Hint = "Still glowing after it was under water",
				Color = Color3.fromRGB(80, 240, 232),
				Rarity = "Epic",
			},
		},
	},
	{
		Id = "Canyon",
		Name = "Canyon",
		Color = Color3.fromRGB(214, 110, 56),
		Finds = {
			{
				Id = "Rustrock",
				Name = "Rustrock",
				Hint = "Red dust gets everywhere",
				Color = Color3.fromRGB(190, 88, 58),
				Rarity = "Common",
			},
			{
				Id = "Sandglass",
				Name = "Sandglass",
				Hint = "Desert sand, melted clear",
				Color = Color3.fromRGB(236, 206, 146),
				Rarity = "Common",
			},
			{
				Id = "CopperBloom",
				Name = "Copper Bloom",
				Hint = "Metal petals, green at the edges",
				Color = Color3.fromRGB(106, 186, 160),
				Rarity = "Common",
			},
			{
				Id = "SunfireRuby",
				Name = "Sunfire Ruby",
				Hint = "Too bright to look at around noon",
				Color = Color3.fromRGB(255, 62, 72),
				Rarity = "Rare",
			},
			{
				Id = "ThunderAgate",
				Name = "Thunder Agate",
				Hint = "Hold it to your ear and it rumbles",
				Color = Color3.fromRGB(178, 110, 255),
				Rarity = "Epic",
			},
		},
	},
	{
		Id = "Meadow",
		Name = "Meadow",
		Color = Color3.fromRGB(222, 170, 40),
		Finds = {
			{
				Id = "CloverStone",
				Name = "Clover Stone",
				Hint = "Lucky, some say",
				Color = Color3.fromRGB(104, 200, 100),
				Rarity = "Common",
			},
			{
				Id = "HoneyQuartz",
				Name = "Honey Quartz",
				Hint = "Bees keep landing on it",
				Color = Color3.fromRGB(255, 196, 66),
				Rarity = "Common",
			},
			{
				Id = "DaisyCrystal",
				Name = "Daisy Crystal",
				Hint = "White, with a yellow heart",
				Color = Color3.fromRGB(250, 246, 214),
				Rarity = "Common",
			},
			{
				Id = "PoppyGarnet",
				Name = "Poppy Garnet",
				Hint = "As red as the flowers around it",
				Color = Color3.fromRGB(226, 48, 96),
				Rarity = "Rare",
			},
			{
				Id = "SkyglowDiamond",
				Name = "Skyglow Diamond",
				Hint = "Shows the sky, even indoors",
				Color = Color3.fromRGB(150, 214, 255),
				Rarity = "Epic",
			},
		},
	},
} :: { Page }

local pagesById: { [string]: Page } = {}
local pageOfFind: { [string]: Page } = {}
local findsById: { [string]: Find } = {}
for _, page in Book.Pages do
	pagesById[page.Id] = page
	for _, find in page.Finds do
		pageOfFind[find.Id] = page
		findsById[find.Id] = find
	end
end

function Book.page(id: string): Page?
	return pagesById[id]
end

function Book.find(id: string): Find?
	return findsById[id]
end

function Book.pageOf(findId: string): Page?
	return pageOfFind[findId]
end

-- How many different things on a page have been found.
function Book.countFound(page: Page, found: { [string]: number }): number
	local n = 0
	for _, find in page.Finds do
		if (found[find.Id] or 0) > 0 then
			n += 1
		end
	end
	return n
end

-- The extra Coins from finished pages, in percent.
function Book.bonus(pages: { [string]: boolean }): number
	local n = 0
	for _, page in Book.Pages do
		if pages[page.Id] then
			n += 1
		end
	end
	return n * Config.Book.BonusPerPage
end

function Book.isFull(pages: { [string]: boolean }): boolean
	for _, page in Book.Pages do
		if not pages[page.Id] then
			return false
		end
	end
	return true
end

-- The most meteors in an area it can take to get the first ore of this rarity.
function Book.certainAfter(rarity: Rarity): number
	return math.ceil(Config.Book.CertainAfter / Config.Book.Chances[rarity])
end

-- Which ore turns up when a meteor breaks in this area, if any. `broken` counts
-- the meteors broken there, this one too. `luck` multiplies the chances.
-- `roll` and `pick` are random numbers from 0 to 1.
function Book.roll(
	page: Page,
	found: { [string]: number },
	broken: number,
	luck: number,
	roll: number,
	pick: number
): Find?
	local byRarity: { [string]: { Find } } = {}
	for _, find in page.Finds do
		if find.Rarity then
			local list = byRarity[find.Rarity] or {}
			byRarity[find.Rarity] = list
			table.insert(list, find)
		end
	end

	-- Bad luck has an end: after enough meteors, a missing rare one is certain.
	for _, rarity in { "Epic", "Rare" } :: { Rarity } do
		for _, find in byRarity[rarity] or {} do
			if (found[find.Id] or 0) == 0 and broken * luck >= Book.certainAfter(rarity) then
				return find
			end
		end
	end

	-- One roll decides, rarest first.
	local upTo = 0
	for _, rarity in { "Epic", "Rare", "Common" } :: { Rarity } do
		upTo += Config.Book.Chances[rarity] * luck
		local list = byRarity[rarity]
		if roll < upTo and list then
			return list[math.min(#list, math.floor(pick * #list) + 1)]
		end
	end
	return nil
end

return Book
