--!strict
--[[
	Quests: the villagers' quests and the story of Earth.

	Amounts and rewards are in Config.Quests, so this file is only the story and
	the rules both the server and the client need.

	THE STORY. Every meteor is a piece of the same broken world, and something in
	them hums the same rhythm. Long ago the village tried to fly there and find out
	why, but the rocket pad was taken apart and its pieces were scattered. Each
	villager's line ends with one piece of it:
		Elder Maren (elder)       the plans for the pad
		Bram (blacksmith)         proof that somebody lived up there, and the frame
		Market seller             the wiring, traded away years ago   (not written yet)
		Farmer                    the old foundation, under the field (not written yet)
		Angler                    the engine, at the bottom of the lake (not written yet)
		Innkeeper                 the star chart that says where to aim (not written yet)
	Then the player builds the pad and the rocket, to go to the first planet. Until
	that planet exists the rocket can be built but not launched, so nobody here
	promises a flight.

	Each villager gives their quests in order, one at a time. Never rename a quest
	or villager Id: saves remember them.
]]

local Building = require(script.Parent.Building)
local Config = require(script.Parent.Config)
local Upgrades = require(script.Parent.Upgrades)

local Quests = {}

-- What a quest counts.
--   Mine   ore dug out of meteors
--   Break  meteors broken
--   Drop   ore dropped off at the refinery
--   Earn   Coins paid by the refinery
--   Pickaxe  owning this pickaxe or a better one (Id)
export type Goal = "Mine" | "Break" | "Drop" | "Earn" | "Pickaxe"

export type Quest = {
	Id: string,
	Title: string,
	Goal: Goal,
	PickaxeId: string?, -- for the Pickaxe goal
	Task: string, -- what to do, for the tracker
	Offer: { string }, -- what they say before you accept, a page each
	Remind: string, -- while you're still working on it
	Finish: { string }, -- when you come back
}

export type Giver = {
	Id: string,
	Name: string,
	Role: string,
	Needs: string?, -- a quest that must be done before this villager has any
	Locked: string?, -- what they say until then
	Idle: string, -- when all their quests are done
	Line: { Quest },
}

Quests.Givers = {
	{
		Id = "Elder",
		Name = "Elder Maren",
		Role = "Village elder",
		Idle = "Keep listening to the stones. The others in the village each know a little more than they let on.",
		Line = {
			{
				Id = "Elder1",
				Title = "Strange stones",
				Goal = "Mine",
				Task = "Mine ore from meteors",
				Offer = {
					"So you're the new miner! I'm Maren. I have watched this sky for seventy years.",
					"The stars used to stay up there. Now they fall day and night, and nobody can tell me why.",
					"Go out past the village, find one that has landed, and dig some ore out of it. I want to know what they're made of.",
				},
				Remind = "Any meteor outside the village will do. Follow the beam if you can't see one.",
				Finish = {
					"Let me hold it up to my ear... there. Do you hear that? It hums.",
					"Rock doesn't hum. Not any rock from around here.",
				},
			},
			{
				Id = "Elder2",
				Title = "A home for the ore",
				Goal = "Drop",
				Task = "Drop off ore at your refinery",
				Offer = {
					"That plot outside the village is yours now. It isn't much to look at yet, but the belt works.",
					"Carry your ore to the pad at the back of it. The belt does the rest, and pays you in Coins.",
				},
				Remind = "Walk onto the drop pad at the back of your plot with ore in your backpack.",
				Finish = {
					"I could hear your belt running from here. It's good to have a miner in the village again.",
				},
			},
			{
				Id = "Elder3",
				Title = "Honest pay",
				Goal = "Earn",
				Task = "Earn Coins from your refinery",
				Offer = {
					"You'll need Coins if you're going to get anywhere with those stones.",
					"Keep the refinery fed. Machines and buildings on your plot make every piece of ore worth more.",
				},
				Remind = "Your refinery pays when the ore reaches the vault at the front.",
				Finish = {
					"Well earned. And do you know, the hum got louder when your belt started?",
					"It's as if the stones were answering each other.",
				},
			},
			{
				Id = "Elder4",
				Title = "The right tool",
				Goal = "Pickaxe",
				PickaxeId = "Iron",
				Task = "Buy the Iron Pick at the Pickaxe Shop",
				Offer = {
					"That rusty pick won't get you to the heart of a meteor, and the heart is where the hum comes from.",
					"The Pickaxe Shop is right on this square. Get yourself an Iron Pick.",
				},
				Remind = "The Pickaxe Shop has a blue sign and stands right on the square.",
				Finish = {
					"Now that will bite. Bram next door will be pleased to see good iron being used.",
				},
			},
			{
				Id = "Elder5",
				Title = "What the stones say",
				Goal = "Break",
				Task = "Break meteors all the way open",
				Offer = {
					"One last thing, and then I'll tell you a secret.",
					"Break some meteors right down to the heart. Listen to each one, and tell me if they all hum the same.",
				},
				Remind = "Keep hitting a meteor until there's nothing left of it.",
				Finish = {
					"All the same? Then it's true. They are all pieces of one place, and it's calling.",
					"My grandmother believed it too. Before I was born, this village built a rocket pad to go and see.",
					"It never flew. They took it apart, and the pieces are all over this valley. But I kept the plans. Here.",
					"Go and see Bram, the blacksmith by the Pickaxe Shop. Tell Bram that Maren says it's time.",
				},
			},
		},
	},
	{
		Id = "Smith",
		Name = "Bram",
		Role = "Blacksmith",
		Needs = "Elder5",
		Locked = "Can't stop, the iron's hot. If you're new here, go and see Elder Maren on the square first.",
		Idle = "I'm forging the frame for the pad. Someone in this village must know where the other pieces went.",
		Line = {
			{
				Id = "Smith1",
				Title = "Metal that hums",
				Goal = "Break",
				Task = "Break meteors for Bram",
				Offer = {
					"Maren says it's time? Seventy years of stories, and now it's time. All right then.",
					"If we're building a rocket pad, I need to know what this meteor metal can take. Break me some open.",
				},
				Remind = "Still need more broken open. Mind your toes.",
				Finish = {
					"Look at that. It doesn't melt like iron. It goes soft and then sets again by itself, as if it remembers its shape.",
				},
			},
			{
				Id = "Smith2",
				Title = "A better edge",
				Goal = "Pickaxe",
				PickaxeId = "Steel",
				Task = "Buy the Steel Pick at the Pickaxe Shop",
				Offer = {
					"Your pick is throwing sparks. The deep metal is too hard for it.",
					"Steel will do it. Get one from the shop, and I'll pay for part of it when you're back.",
				},
				Remind = "Steel. It's the one after the Iron Pick.",
				Finish = { "That's an edge I'd put my name on. Here, for the cost." },
			},
			{
				Id = "Smith3",
				Title = "Feed the forge",
				Goal = "Drop",
				Task = "Drop off ore at your refinery",
				Offer = {
					"The frame of that pad stood as tall as the windmill. That's a lot of metal.",
					"Run a good load of ore through your refinery. I'll collect the bars for the frame.",
				},
				Remind = "Your refinery, not my anvil. I only have two hands.",
				Finish = {
					"Good clean bars. I've started on the first leg of the frame.",
					"Funny thing. The bars line themselves up at night, and they all point at the same bit of sky.",
				},
			},
			{
				Id = "Smith4",
				Title = "Clear as crystal",
				Goal = "Pickaxe",
				PickaxeId = "Crystal",
				Task = "Buy the Crystal Pick at the Pickaxe Shop",
				Offer = {
					"There's something hard inside the bigger ones. Steel slides right off it.",
					"A Crystal Pick would cut it cleanly. It costs a fair bit, but I'll help with that afterwards.",
				},
				Remind = "Save up for the Crystal Pick. More machines on your belt means more Coins.",
				Finish = { "Beautiful. Now we can get at whatever's in there without smashing it." },
			},
			{
				Id = "Smith5",
				Title = "The piece with bolts",
				Goal = "Mine",
				Task = "Mine ore and look for the hard piece",
				Offer = {
					"Now dig, and dig a lot. If you hit something that rings like a bell, bring it straight to me.",
				},
				Remind = "You'll know it when you hear it ring.",
				Finish = {
					"Put it on the anvil. Wipe the dust off... Those are bolts. Somebody MADE this.",
					"There were people up there. Builders, like us. And their whole world came apart.",
					"I'll tune your refinery the way they built theirs. It'll pay you better from now on, for good.",
					"And the frame will be ready. Now we need the rest of the pad.",
				},
			},
		},
	},
} :: { Giver }

local byId: { [string]: Quest } = {}
for _, giver in Quests.Givers do
	for _, quest in giver.Line do
		assert(byId[quest.Id] == nil, `Two quests are called {quest.Id}`)
		assert(Config.Quests.List[quest.Id], `{quest.Id} has no numbers in Config.Quests.List`)
		byId[quest.Id] = quest
	end
end

export type Done = { [string]: boolean }
export type Active = { [string]: number } -- quest id -> how far along

function Quests.get(id: string): Quest?
	return byId[id]
end

function Quests.giver(id: string): Giver?
	for _, giver in Quests.Givers do
		if giver.Id == id then
			return giver
		end
	end
	return nil
end

function Quests.numbers(quest: Quest): Config.QuestNumbers
	return Config.Quests.List[quest.Id]
end

-- How much of the goal has to be done.
function Quests.target(quest: Quest): number
	return Quests.numbers(quest).Amount or 1
end

-- The quest this villager is on for a player: the first one not handed in yet.
-- nil when the whole line is done.
function Quests.current(giver: Giver, done: Done): Quest?
	for _, quest in giver.Line do
		if not done[quest.Id] then
			return quest
		end
	end
	return nil
end

function Quests.isOpen(giver: Giver, done: Done): boolean
	return giver.Needs == nil or done[giver.Needs] == true
end

-- How many quests a player is on. Ids that aren't in this file don't count.
function Quests.countActive(active: Active): number
	local count = 0
	for id in active do
		if byId[id] then
			count += 1
		end
	end
	return count
end

-- How far along a quest is. Goals about owning something look at what the player
-- has, so buying it before taking the quest counts too.
function Quests.progress(quest: Quest, counted: number, ownedPickaxes: { [string]: boolean }): number
	if quest.Goal == "Pickaxe" then
		local wanted = Config.Pickaxes[quest.PickaxeId or ""]
		for id, owned in ownedPickaxes do
			local pickaxe = Config.Pickaxes[id]
			if owned and pickaxe and wanted and pickaxe.Order >= wanted.Order then
				return 1
			end
		end
		return 0
	end
	return math.clamp(counted, 0, Quests.target(quest))
end

-- The extra Coins from finished quests, in percent.
function Quests.boost(done: Done): number
	local total = 0
	for id in byId do
		if done[id] then
			total += Config.Quests.List[id].Boost or 0
		end
	end
	return total
end

-- Coins paid for one refined ore, with everything a player has counted in.
function Quests.coinsPerOre(levels: Upgrades.Levels, owned: Building.Owned, done: Done): number
	return Upgrades.coinsPerOre(levels, Building.bonus(owned) + Quests.boost(done))
end

-- What a quest pays, in words, such as "150 Coins and the title Stargazer".
function Quests.describeReward(quest: Quest): string
	local numbers = Quests.numbers(quest)
	local parts = { `{numbers.Coins} Coins` }
	if numbers.Boost then
		table.insert(parts, `+{numbers.Boost}% Coins for good`)
	end
	if numbers.Title then
		table.insert(parts, `the title "{numbers.Title}"`)
	end
	return table.concat(parts, " and ")
end

return Quests
