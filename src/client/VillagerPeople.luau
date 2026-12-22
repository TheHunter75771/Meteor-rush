--!strict
--[[
	VillagerPeople: who the villagers are when you talk to them: names, jobs and
	small talk. The villagers who give quests are in Shared/Quests instead.
]]

local Workspace = game:GetService("Workspace")

local VillagerTypes = require(script.Parent.VillagerTypes)

local VillagerPeople = {}

local WOMEN = {
	"Ada",
	"Berta",
	"Clara",
	"Dagny",
	"Edith",
	"Freya",
	"Greta",
	"Hilda",
	"Ingrid",
	"Josie",
	"Kaya",
	"Linnea",
	"Mabel",
	"Nora",
	"Olive",
	"Petra",
	"Rosa",
	"Signe",
	"Thea",
	"Ursula",
	"Vera",
	"Willa",
	"Ylva",
	"Zelda",
}
local MEN = {
	"Alban",
	"Bertil",
	"Casper",
	"Dunstan",
	"Edmund",
	"Felix",
	"Gustav",
	"Harold",
	"Ivar",
	"Jonas",
	"Klaus",
	"Lars",
	"Magnus",
	"Nils",
	"Oskar",
	"Percy",
	"Rufus",
	"Silas",
	"Tobias",
	"Ulric",
	"Victor",
	"Walter",
	"Yorick",
	"Zeke",
}
local CHILDREN = { "Pip", "Bea", "Tam", "Wren", "Kit", "Dot", "Milo", "Fern", "Robin", "Juno", "Sunny", "Bo" }

type Job = { Title: string, Lines: { string } }

-- People at work, by the job on their VillagerSpot.
local WORK: { [string]: Job } = {
	Hoe = {
		Title = "Farmer",
		Lines = {
			"Meteor dust is good for cabbages. Don't tell the other farmers.",
			"I ploughed up something flat and hard under this field once. Stone, and very old.",
			"If one of those rocks lands on my wheat, I'm sending you the bill.",
		},
	},
	Pick = {
		Title = "Orchard keeper",
		Lines = {
			"The best apples are always one branch higher than you can reach.",
			"Every tree here is older than I am. They've seen more meteors, too.",
		},
	},
	Fish = {
		Title = "Angler",
		Lines = {
			"Shh. You'll scare them.",
			"There's something big and shiny at the bottom of the big lake. It isn't a fish.",
			"The fish bite better after a meteor lands. I don't ask why.",
		},
	},
	Sweep = {
		Title = "Street sweeper",
		Lines = {
			"I swept this street this morning. Then the sky dropped more dust on it.",
			"You can tell a lot about a village by its corners.",
		},
	},
	Seller = {
		Title = "Market seller",
		Lines = {
			"Fresh today! Well, fresh this week.",
			"My family has traded in this market forever. We've sold stranger things than meteor rock.",
			"Pickaxes, backpacks and upgrades are all around the square. I only do food.",
		},
	},
	Skins = {
		Title = "Skin seller",
		Lines = {
			"A plain pickaxe digs just as deep. But who wants a plain pickaxe?",
			"I take Star Shards. They fall with meteor showers, so look up now and then.",
			"The Galaxy one? I made it on a clear night, and I haven't slept well since.",
		},
	},
	Serve = {
		Title = "Innkeeper",
		Lines = {
			"A traveler once paid for a room with a map of the stars. I still have it somewhere.",
			"Come by at night. That's when the good stories start.",
		},
	},
	Play = {
		Title = "Child",
		Lines = {
			"You can't catch me!",
			"I'm going to fly to the stars when I grow up. Elder Maren says somebody has to.",
			"I found a rock that hums! I have to keep it outside.",
		},
	},
}

-- People out for a walk, sitting down or chatting.
local TRADES: { Job } = {
	{ Title = "Carpenter", Lines = { "Every roof beam in this street is mine. Go on, look up." } },
	{ Title = "Weaver", Lines = { "The backpack shop buys all my cloth. Miners wear out a lot of bags." } },
	{ Title = "Potter", Lines = { "I tried mixing meteor dust into the clay. The bowl glowed for a week." } },
	{ Title = "Shepherd", Lines = { "My sheep stare up at the sky before every shower. They know." } },
	{ Title = "Miller", Lines = { "As long as there's wind, there's bread." } },
	{ Title = "Tailor", Lines = { "That's a sturdy coat you have. You'll need it out there." } },
	{ Title = "Mason", Lines = { "I laid the stones on this road. Mind the ones by the monument, they wobble." } },
	{
		Title = "Herbalist",
		Lines = { "Forest ferns for a cough, meadow flowers for a sore back. Mining is bad for both." },
	},
	{ Title = "Beekeeper", Lines = { "The hives are out in the meadow. Be polite to them." } },
	{ Title = "Cobbler", Lines = { "You run everywhere, don't you? I can tell by the soles." } },
	{ Title = "Baker", Lines = { "Up before the sun, asleep before the stars. I miss all the meteors." } },
	{ Title = "Lamplighter", Lines = { "When the lamps come on, look up. That's the best time to see them fall." } },
}

local ANYONE = {
	"Your refinery is the talk of the village.",
	"Golden meteors only come with the showers. Keep an eye on the sky.",
	"Beacons can send your ore home, so you don't have to carry it all the way.",
	"Bram's hammer wakes me every morning. I'd miss it if it stopped.",
}

export type Person = { Name: string, Job: string, Lines: { string } }

local function pick<T>(list: { T }, random: Random): T
	return list[random:NextInteger(1, #list)]
end

local taken: { [string]: boolean } = {}

local function pickName(list: { string }, random: Random): string
	local name = pick(list, random)
	-- Two people with the same name would be confusing, so try a few times.
	for _ = 1, 20 do
		if not taken[name] then
			break
		end
		name = pick(list, random)
	end
	taken[name] = true
	return name
end

-- Makes up someone with this look. `work` is the job on their VillagerSpot, or
-- nil for people out walking.
function VillagerPeople.new(look: VillagerTypes.Look, work: string?, random: Random): Person
	local child = look.Head == "Child"
	local names = if child then CHILDREN elseif look.Torso == "Woman" then WOMEN else MEN
	local job = if child then WORK.Play else (if work then WORK[work] else nil) or pick(TRADES, random)
	return { Name = pickName(names, random), Job = job.Title, Lines = job.Lines }
end

-- Something to say right now. The weather and the sky come first.
function VillagerPeople.say(lines: { string }): string
	local phase = Workspace:GetAttribute("ShowerPhase")
	if phase == "Warning" then
		return "The sky's turning red! Grab your pickaxe, a shower is coming!"
	elseif phase == "Active" then
		return "What are you doing here? It's raining meteors out there! Go!"
	end
	if math.random() < 0.35 then
		local weather = Workspace:GetAttribute("Weather")
		if weather == "Storm" then
			return "What a storm. I hope the roof holds."
		elseif weather == "Rain" or weather == "Drizzle" then
			return "Good weather for the fields, bad weather for my socks."
		elseif weather == "Snow" then
			return if math.random() < 0.5
				then "Snow! They say frozen meteors come down with it. Keep your eyes on the sky."
				else "My nose is an icicle, but doesn't the village look lovely in white?"
		elseif weather == "Fog" then
			return "I can hardly see my own feet in this fog."
		elseif Workspace:GetAttribute("IsNight") == true then
			return "Look at all those stars. Hard to believe some of them come down here."
		end
	end
	if math.random() < 0.25 then
		return ANYONE[math.random(#ANYONE)]
	end
	return lines[math.random(#lines)]
end

return VillagerPeople
