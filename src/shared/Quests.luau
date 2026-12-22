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
		Tilly (market seller)     the wiring, traded away years ago
		Odo (farmer)              the old foundation, under the field
		Finn (angler)             the engine, at the bottom of the lake
		Juniper (innkeeper)       the star chart that says where to aim
	Then the player builds the pad and the rocket, to go to the first planet. Until
	that planet exists the rocket can be built but not launched, so nobody here
	promises a flight.

	Maren has one more story after her line (Extra): the ring behind the waterfall,
	which is the rebirth gate. Finding it wakes it up for good (Quests.isGateOpen).

	Each villager gives their quests in order, one at a time. After their last one
	they have a small quest every day, which changes from day to day. Maren's first
	quests come over the radio and lead a new player to their first pickaxe. Never rename a quest
	or villager Id: saves remember them.
]]

local Workspace = game:GetService("Workspace")

local Building = require(script.Parent.Building)
local Community = require(script.Parent.Community)
local Config = require(script.Parent.Config)
local Rebirths = require(script.Parent.Rebirths)
local Book = require(script.Parent.Book)
local Upgrades = require(script.Parent.Upgrades)

local Quests = {}

local GATE_QUEST = "Ring4" -- finding the ring in the cave wakes the rebirth gate

-- What a quest counts.
--   Mine   ore dug out of meteors
--   Break  meteors broken
--   Drop   ore dropped off at the refinery
--   Earn   Coins paid by the refinery
--   MineNight  ore dug at night
--   Shower  meteors broken that fell in a shower, golden ones too
--   Golden  golden meteors broken
--   Visit  going somewhere (Place)
--   Pickaxe  owning this pickaxe or a better one (PickaxeId)
--   Upgrade  having an upgrade (UpgradeId) at the level in Config.Quests
export type Goal =
	"Mine"
	| "MineNight"
	| "Break"
	| "Shower"
	| "Golden"
	| "Drop"
	| "Earn"
	| "Visit"
	| "Pickaxe"
	| "Upgrade"

export type Quest = {
	Id: string,
	Title: string,
	Goal: Goal,
	PickaxeId: string?, -- for the Pickaxe goal
	UpgradeId: string?, -- for the Upgrade goal
	Place: string?, -- for the Visit goal: a name from EarthShape.Sites, or RebirthCave
	Task: string, -- what to do, for the tracker
	Offer: { string }, -- what they say before you accept, a page each
	Remind: string, -- while you're still working on it
	Finish: { string }, -- when you come back
	-- Told over the radio, so a new player can stay at their plot (see QuestService
	-- and FirstStepsController). "Start" = begins by itself. "Both" = also pays by itself.
	Radio: ("Start" | "Both")?,
}

export type Giver = {
	Id: string,
	Name: string,
	Role: string,
	Needs: string?, -- a quest that must be done before this villager has any
	Locked: string?, -- what they say until then
	Idle: string, -- when all their quests are done
	Line: { Quest },
	Extra: { Quest }?, -- a second story after the line, which unlocks no rocket piece
	Daily: { Quest }, -- after those: one a day, in turn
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
				Radio = "Both",
				Task = "Mine ore from a meteor",
				Offer = {
					"Hello? Does this old radio still work? It's Maren, from the village. You must be the new miner!",
					"Stars keep falling here, and nobody can tell me why. Go and dig some ore out of one.",
				},
				Remind = "Any meteor outside the village will do. Follow the glowing dots if you can't see one.",
				Finish = {
					"Hold it up to the radio... there. Do you hear that? It hums. Rock doesn't hum!",
				},
			},
			{
				Id = "Elder2",
				Title = "A home for the ore",
				Goal = "Drop",
				Radio = "Both",
				Task = "Drop off ore at your refinery",
				Offer = {
					"Fill your backpack, then carry the ore to the drop pad on your plot. The belt turns it into Coins.",
				},
				Remind = "Walk onto the drop pad at the back of your plot with ore in your backpack.",
				Finish = {
					"I can hear your belt running from here! It's good to have a miner again.",
				},
			},
			{
				Id = "Elder3",
				Title = "Honest pay",
				Goal = "Earn",
				Radio = "Both",
				Task = "Earn Coins from your refinery",
				Offer = {
					"Bring it another load while it works. Save the Coins, and you can buy a better pickaxe.",
				},
				Remind = "Your refinery pays when the ore reaches the vault at the front.",
				Finish = {
					"Well earned. And the hum got louder when your belt started, as if the stones were answering.",
				},
			},
			{
				Id = "Elder4",
				Title = "The right tool",
				Goal = "Pickaxe",
				PickaxeId = "Iron",
				Radio = "Start",
				Task = "Buy the Iron Pick at the Pickaxe Shop",
				Offer = {
					"That rusty pick won't get to the heart of a meteor. Go to the village and buy an Iron Pick.",
					"Then come and see me. I'm by the big meteor in the middle of the square.",
				},
				Remind = "The Pickaxe Shop has a blue sign and stands right on the square.",
				Finish = {
					"So that's the face behind the voice! I'm Maren. I have watched this sky for seventy years.",
					"And that pick will bite. Bram next door will be pleased to see good iron being used.",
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
					"Bram the blacksmith, Tilly at the market, Odo at the farm, Finn at the pond, Juniper at the inn. Tell them Maren says it's time.",
				},
			},
		},
		Extra = {
			{
				Id = "Ring1",
				Title = "The second song",
				Goal = "MineNight",
				Task = "Mine ore at night",
				Offer = {
					"There is something I left out. My grandmother told it only once, in a whisper.",
					"At night the stones sing a second song, lower than the first. She said it was calling a ring. Go and listen for me.",
				},
				Remind = "After sunset, when the valley is quiet. Dig, and listen.",
				Finish = {
					"Low and slow, like somebody breathing in their sleep? Then the ring is real.",
					"The old miners walked into it worn out and came out new. They lost all they carried, and every swing after that was stronger.",
				},
			},
			{
				Id = "Ring2",
				Title = "Grandmother's lookout",
				Goal = "Visit",
				Place = "Tower",
				Task = "Find the old watchtower in the forest",
				Offer = {
					"They hid it, so that nobody would step in by accident. My grandmother was the last one who knew where.",
					"She used to sit at the watchtower in the forest and look out over the valley. See what she was looking at.",
				},
				Remind = "It's deep in the forest. Look for a tower above the trees.",
				Finish = {
					"She carved a wavy line and a circle into the wood? And the circle is BEHIND the line?",
					"Water. It's behind falling water! There is only one waterfall in this valley.",
				},
			},
			{
				Id = "Ring3",
				Title = "Something to wake it",
				Goal = "Break",
				Task = "Break meteors all the way open",
				Offer = {
					"It has slept for a hundred years, so a polite knock won't do. It needs to hear its own song, and loudly.",
					"Break more meteors open. Let the hearts ring through you until you hum like they do.",
				},
				Remind = "A few more. I can't hear you humming yet.",
				Finish = {
					"Oh my. My teacup is shaking on its saucer. You're ready.",
				},
			},
			{
				Id = "Ring4",
				Title = "Behind the falling water",
				Goal = "Visit",
				Place = "RebirthCave",
				Task = "Swim through the waterfall and find the ring",
				Offer = {
					"Follow the river up to where it falls off the mountain. Don't stop at the water. Swim straight through it.",
					"The ring will know you. But don't step in lightly: it takes your Coins and all you have built, and gives you strength for good.",
				},
				Remind = "The waterfall is past the lake, at the edge of the valley. Go right through the water.",
				Finish = {
					"It woke up for you! A hundred years, and it woke up.",
					"It will stay awake for you now. Go back whenever you're ready to start again, stronger. The first miners did it many times.",
				},
			},
		},
		Daily = {
			{
				Id = "ElderDayA",
				Title = "Fresh stones",
				Goal = "Mine",
				Task = "Mine ore from meteors",
				Offer = {
					"The hum changes a little every day. Bring me fresh stones, so I can write it down.",
				},
				Remind = "Any stones will do, as long as they fell lately.",
				Finish = {
					"Hmm. A little higher than yesterday. Thank you.",
				},
			},
			{
				Id = "ElderDayB",
				Title = "Hearts of stone",
				Goal = "Break",
				Task = "Break meteors all the way open",
				Offer = {
					"I'm counting the hearts today. Break a few meteors for me and tell me what you hear.",
				},
				Remind = "All the way down to the heart, remember.",
				Finish = {
					"The same song as ever. I'll add it to my book.",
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
		Idle = "The frame is ready. Tilly, Odo, Finn and Juniper each know where another piece of the pad went.",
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
		Daily = {
			{
				Id = "SmithDayA",
				Title = "More for the forge",
				Goal = "Drop",
				Task = "Drop off ore at your refinery",
				Offer = {
					"The forge is hungry again. Run some ore through your refinery for me.",
				},
				Remind = "Keep it coming.",
				Finish = {
					"That will keep the fire busy until tomorrow.",
				},
			},
			{
				Id = "SmithDayB",
				Title = "Break them down",
				Goal = "Break",
				Task = "Break meteors for Bram",
				Offer = {
					"I need offcuts today, all shapes. Break some open for me.",
				},
				Remind = "A few more should do it.",
				Finish = {
					"Perfect. Even the splinters are worth keeping.",
				},
			},
		},
	},
	{
		Id = "Seller",
		Name = "Tilly",
		Role = "Market seller",
		Needs = "Elder5",
		Locked = "Fresh food, friend! If you're after stories, Elder Maren by the monument has more than I do.",
		Idle = "The wiring is waiting for the pad. If anybody asks, I drove a hard bargain for it.",
		Line = {
			{
				Id = "Seller1",
				Title = "Fair trade",
				Goal = "Drop",
				Task = "Drop off ore at your refinery",
				Offer = {
					"Maren sent you? About the pad? Oh dear. Then I have something to own up to.",
					"My great-grandfather traded its wiring away. For a cow! I'd like to buy it back, but first I need something to trade.",
					"Put some ore through your refinery. Metal always sells.",
				},
				Remind = "Ore first, then trading. That's how it works.",
				Finish = {
					"Lovely. I know just who wants metal like that.",
				},
			},
			{
				Id = "Seller2",
				Title = "Good business",
				Goal = "Earn",
				Task = "Earn Coins from your refinery",
				Offer = {
					"Traders only take you seriously if you look successful.",
					"Keep that refinery of yours busy for a while. Word gets around.",
				},
				Remind = "A busy refinery is the best advertising there is.",
				Finish = {
					"Three people asked me about you this morning. It's working.",
				},
			},
			{
				Id = "Seller3",
				Title = "A bigger bag",
				Goal = "Upgrade",
				UpgradeId = "Backpack",
				Task = "Get a bigger backpack at the Backpack Shop",
				Offer = {
					"You can't carry a deal home in a lunch bag.",
					"Go to the Backpack Shop across the square and get yourself a proper one.",
				},
				Remind = "The Backpack Shop has a purple sign.",
				Finish = {
					"Now you look like somebody who means business.",
				},
			},
			{
				Id = "Seller4",
				Title = "The trader's cabin",
				Goal = "Visit",
				Place = "Cabin",
				Task = "Find the cabin in the forest",
				Offer = {
					"I found out who has the wiring! The family built a cabin in the forest, out past the beacon.",
					"They left it years ago, but a trader never throws anything away. Go and have a look around.",
				},
				Remind = "Follow the arrow into the forest. It's a wooden cabin with a clearing around it.",
				Finish = {
					"You found it? Copper, as thick as my thumb, and it still hums!",
					"They left a note. 'Not for sale. Well, maybe for the right price.' Typical.",
				},
			},
			{
				Id = "Seller5",
				Title = "One last trade",
				Goal = "Drop",
				Task = "Drop off ore at your refinery",
				Offer = {
					"I wrote to them. They'll give up the wiring for one big load of metal.",
					"It's a lot, I know. But it's cheaper than a cow, these days.",
				},
				Remind = "One big load, all through your refinery.",
				Finish = {
					"Done, and signed! The wiring comes home at last.",
					"Great-grandfather would be furious. He loved that cow.",
					"You bargain like one of the family now. That makes you a Trader.",
				},
			},
		},
		Daily = {
			{
				Id = "SellerDayA",
				Title = "Market day",
				Goal = "Earn",
				Task = "Earn Coins from your refinery",
				Offer = {
					"It's market day! Go and make some money, so you can come back and spend it.",
				},
				Remind = "Coins, friend, coins!",
				Finish = {
					"There's the sound I like. Here's your share.",
				},
			},
			{
				Id = "SellerDayB",
				Title = "Special order",
				Goal = "Drop",
				Task = "Drop off ore at your refinery",
				Offer = {
					"I have a special order for metal, and it's due today. Can you help?",
				},
				Remind = "The customer is waiting.",
				Finish = {
					"Delivered on time. You're a treasure.",
				},
			},
		},
	},
	{
		Id = "Farmer",
		Name = "Odo",
		Role = "Farmer",
		Needs = "Elder5",
		Locked = "Mind the carrots. If you're new, Elder Maren by the monument is the one to talk to.",
		Idle = "The old foundation is clean and level. Best thing that ever grew in this field.",
		Line = {
			{
				Id = "Farmer1",
				Title = "Rocks in the wheat",
				Goal = "Break",
				Task = "Break meteors for Odo",
				Offer = {
					"Maren told you about the pad? Then you'll want what's under my field. But I can't dig with rocks raining on my head.",
					"Break up some of those meteors out there. Fewer rocks, happier farmer.",
				},
				Remind = "I can still hear them landing.",
				Finish = {
					"Quieter already. Even the sheep have calmed down.",
				},
			},
			{
				Id = "Farmer2",
				Title = "The far field",
				Goal = "Visit",
				Place = "Farm",
				Task = "Find the old farm in the meadow",
				Offer = {
					"My grandmother worked another farm, out in the meadow. She helped take the pad apart, you know.",
					"She painted a mark on the barn there, to remember where the stones went. Go and look for it.",
				},
				Remind = "The meadow is where the flowers and the beehives are. Look for the barn.",
				Finish = {
					"A circle with six lines? That's this field, seen from above!",
					"I've been ploughing around it my whole life.",
				},
			},
			{
				Id = "Farmer3",
				Title = "Heavy ground",
				Goal = "Mine",
				Task = "Mine ore from meteors",
				Offer = {
					"The stones down there are heavy, and my plough is only wood. I need metal for a better one.",
					"Dig me some good meteor ore. Bram will do the rest.",
				},
				Remind = "Good solid ore, please. No dust.",
				Finish = {
					"That's the stuff. Bram says the new plough cuts through anything.",
				},
			},
			{
				Id = "Farmer4",
				Title = "Carrying stones",
				Goal = "Upgrade",
				UpgradeId = "Backpack",
				Task = "Get a bigger backpack at the Backpack Shop",
				Offer = {
					"There are tons of earth to move. With that bag, we'd be here until next harvest.",
					"Get a bigger one, and then we'll dig.",
				},
				Remind = "One size up from what you'd think you need.",
				Finish = {
					"You could fit a sheep in that! Please don't.",
				},
			},
			{
				Id = "Farmer5",
				Title = "Under the field",
				Goal = "Break",
				Task = "Break meteors for Odo",
				Offer = {
					"This is it. We're nearly down to the stones, but meteors keep landing where I want to dig.",
					"Clear out as many as you can, and I'll have it open by the time you're back.",
				},
				Remind = "Keep going! I can see the corner of something.",
				Finish = {
					"Look at it! Six lines, and a circle as wide as a barn. The old foundation, without a crack in it.",
					"And the soil on top of it is full of meteor dust. I'll send some for your washer. Your ore will be worth more, for good.",
				},
			},
		},
		Daily = {
			{
				Id = "FarmerDayA",
				Title = "Clear the field",
				Goal = "Break",
				Task = "Break meteors for Odo",
				Offer = {
					"They've been at it again all night. Would you clear a few away?",
				},
				Remind = "Not on the carrots, please.",
				Finish = {
					"Much better. Take this, and have an apple too.",
				},
			},
			{
				Id = "FarmerDayB",
				Title = "Feed for the soil",
				Goal = "Mine",
				Task = "Mine ore from meteors",
				Offer = {
					"The dust in that ore is the best feed there is for the soil. Could you dig me some?",
				},
				Remind = "The dusty kind, if you can.",
				Finish = {
					"The cabbages will be the size of wagons.",
				},
			},
		},
	},
	{
		Id = "Angler",
		Name = "Finn",
		Role = "Angler",
		Needs = "Elder5",
		Locked = "Shh. Talk to Elder Maren first. And quietly.",
		Idle = "The engine is drying out in the shed. It still smells of fish.",
		Line = {
			{
				Id = "Angler1",
				Title = "The old dock",
				Goal = "Visit",
				Place = "Dock",
				Task = "Find the dock at the big lake",
				Offer = {
					"Shh. Sit down. So Maren wants the engine? I know where it is. Everybody who fishes does.",
					"There's a big lake far outside the village, with an old dock. Go to the end of it and look down.",
				},
				Remind = "Follow the river down to the water.",
				Finish = {
					"You saw it, then. Something big and shiny, that never rusts.",
					"When they took the pad apart, nobody wanted that thing in their barn. So they sank it.",
				},
			},
			{
				Id = "Angler2",
				Title = "The right bait",
				Goal = "Mine",
				Task = "Mine ore from meteors",
				Offer = {
					"Now, how do you catch an engine? Same as a fish. You find out what it likes.",
					"I dropped a bit of meteor ore in the water once, and the whole thing lit up. Bring me more.",
				},
				Remind = "Little pieces, big pieces, it isn't fussy.",
				Finish = {
					"Watch the water... There. It's glowing. It knows its own kind.",
				},
			},
			{
				Id = "Angler3",
				Title = "Chain and hooks",
				Goal = "Visit",
				Place = "Mine",
				Task = "Find the old mine in the canyon",
				Offer = {
					"My line won't hold that. We need real chain, the kind miners used.",
					"There's an old mine out in the canyon. See if they left any behind.",
				},
				Remind = "The canyon is all red rock and cactus. The mine is at the far end.",
				Finish = {
					"That's chain! You could lift a whale with that. Not that I've ever had to.",
				},
			},
			{
				Id = "Angler4",
				Title = "A light on the water",
				Goal = "Upgrade",
				UpgradeId = "Beacons",
				Task = "Unlock an Ore Beacon at the Upgrade Shop",
				Offer = {
					"We'll be pulling at night, when the lake is still. I want a light to work by.",
					"Those beacons shine right across the valley. Get one going for us. The Upgrade Shop sells them.",
				},
				Remind = "The Upgrade Shop has a green sign.",
				Finish = {
					"I can see it from here. It even makes the fish look good.",
				},
			},
			{
				Id = "Angler5",
				Title = "The big catch",
				Goal = "Drop",
				Task = "Drop off ore at your refinery",
				Offer = {
					"Everything's ready. We need a weight on the other end of the chain, and it has to be heavy.",
					"Run a mountain of ore through your refinery. I'll use the bars.",
				},
				Remind = "Heavier. It's a very big fish.",
				Finish = {
					"Pull! Pull! PULL... There she is. An engine, after all these years, and not a spot of rust on it.",
					"Best catch of my life, and I can't even eat it. You've earned a name for this one: Deep Diver.",
				},
			},
		},
		Daily = {
			{
				Id = "AnglerDayA",
				Title = "Bait for tomorrow",
				Goal = "Mine",
				Task = "Mine ore from meteors",
				Offer = {
					"I'm out of bait. The sparkly kind. Would you?",
				},
				Remind = "No hurry. The fish aren't going anywhere.",
				Finish = {
					"That'll do nicely. Shh, now.",
				},
			},
			{
				Id = "AnglerDayB",
				Title = "New weights",
				Goal = "Drop",
				Task = "Drop off ore at your refinery",
				Offer = {
					"I lost all my weights to a pike. Put some ore through your refinery, and I'll use the bars.",
				},
				Remind = "It was a very big pike.",
				Finish = {
					"Good and heavy. Let it try that again.",
				},
			},
		},
	},
	{
		Id = "Innkeeper",
		Name = "Juniper",
		Role = "Innkeeper",
		Needs = "Elder5",
		Locked = "Welcome, welcome! Have you met Elder Maren yet? You should start there.",
		Idle = "The star chart hangs over the fireplace now. Come and look at it whenever you like.",
		Line = {
			{
				Id = "Innkeeper1",
				Title = "Night shift",
				Goal = "MineNight",
				Task = "Mine ore at night",
				Offer = {
					"You want the star chart? A traveler paid for a room with it, long ago. But it's blank! Paper as empty as a plate after supper.",
					"They said it only wakes up for somebody who knows the night. So go and work a night out there.",
				},
				Remind = "It has to be dark. The stars come out after sunset.",
				Finish = {
					"You have starlight in your hair. And look, a dot on the paper! Just one.",
				},
			},
			{
				Id = "Innkeeper2",
				Title = "When it rains stars",
				Goal = "Shower",
				Task = "Break meteors from a shower",
				Offer = {
					"One dot isn't much of a map. Let's try something bigger.",
					"When the sky turns red and the shower comes, be out there in the middle of it. Break some of the ones that fall.",
				},
				Remind = "Watch the timer for the next shower. The ones that fall in it are blue or golden.",
				Finish = {
					"Five more dots! They're in the shape of a hook. Or a ladle. I'm hungry.",
				},
			},
			{
				Id = "Innkeeper3",
				Title = "The observatory",
				Goal = "Visit",
				Place = "Observatory",
				Task = "Find the observatory on the hill",
				Offer = {
					"I can't read stars, but there's an observatory on a hill outside the village. The traveler was on the way there.",
					"Take a look through the big telescope and find me that ladle.",
				},
				Remind = "It's the round building on the hill.",
				Finish = {
					"So the dots are real stars, and there's a gap in the middle of them?",
					"Then that's where it was. The place all of this came from.",
				},
			},
			{
				Id = "Innkeeper4",
				Title = "A piece of gold",
				Goal = "Golden",
				Task = "Break a golden meteor",
				Offer = {
					"The last part of the chart is a small golden sun. I think it wants to see a real one.",
					"Golden meteors only fall in showers, and not many of them. They're tough, too.",
				},
				Remind = "Showers only, and look for the gold glow.",
				Finish = {
					"Warm, like bread out of the oven. And there it is, the last line on the chart!",
				},
			},
			{
				Id = "Innkeeper5",
				Title = "Where to aim",
				Goal = "Mine",
				Task = "Mine ore for one last look",
				Offer = {
					"The chart shows the way, but it fades every morning. We need enough of that humming ore around it to keep it awake.",
					"Bring in a really good haul, and it will never go blank again.",
				},
				Remind = "More! It's still blinking.",
				Finish = {
					"Look at it shine! Every star, and one little line from here to there.",
					"So that's where to aim. Whoever drew this wanted to be found.",
					"I'll have a copy sent to your refinery. The machines seem to like the hum, and you'll earn more for good.",
				},
			},
		},
		Daily = {
			{
				Id = "InnkeeperDayA",
				Title = "Late hours",
				Goal = "MineNight",
				Task = "Mine ore at night",
				Offer = {
					"The night guests want a story. Go and work a while in the dark, and bring me one.",
				},
				Remind = "Wait for the stars to come out.",
				Finish = {
					"Ha! That one will keep them up until breakfast.",
				},
			},
			{
				Id = "InnkeeperDayB",
				Title = "Full house",
				Goal = "Earn",
				Task = "Earn Coins from your refinery",
				Offer = {
					"The inn is full, and everybody wants to hear about your refinery. Give me something to brag about.",
				},
				Remind = "I've told them you're the best. No pressure.",
				Finish = {
					"I told them double. They believed me.",
				},
			},
		},
	},
} :: { Giver }

local byId: { [string]: Quest } = {}
local dailies: { [string]: boolean } = {}
for _, giver in Quests.Givers do
	for _, list in { giver.Line, giver.Extra or {}, giver.Daily } do
		for _, quest in list do
			assert(byId[quest.Id] == nil, `Two quests are called {quest.Id}`)
			assert(Config.Quests.List[quest.Id], `{quest.Id} has no numbers in Config.Quests.List`)
			byId[quest.Id] = quest
			dailies[quest.Id] = list == giver.Daily
		end
	end
end

export type Done = { [string]: boolean }
export type Active = { [string]: number } -- quest id -> how far along
export type State = {
	Done: Done, -- story quests handed in
	Active: Active,
	Daily: { [string]: number }, -- villager id -> the day their last daily quest was handed in
}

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

-- Days since 1970, the same for every server. Daily quests change at midnight UTC.
function Quests.today(): number
	return math.floor(Workspace:GetServerTimeNow() / 86400)
end

function Quests.isDaily(quest: Quest): boolean
	return dailies[quest.Id]
end

-- The quest this villager is on for a player: the first one of their story not
-- handed in yet, then their second story, then today's daily quest. nil when that
-- is done too.
function Quests.current(giver: Giver, state: State): Quest?
	for _, quest in giver.Line do
		if not state.Done[quest.Id] then
			return quest
		end
	end
	-- One taken on an earlier day can still be finished.
	for _, quest in giver.Daily do
		if state.Active[quest.Id] then
			return quest
		end
	end
	for _, quest in giver.Extra or {} do
		if not state.Done[quest.Id] then
			return quest
		end
	end
	local today = Quests.today()
	if (state.Daily[giver.Id] or 0) >= today then
		return nil
	end
	return giver.Daily[today % #giver.Daily + 1]
end

-- The story quest that comes right after this one, if any.
function Quests.following(giver: Giver, quest: Quest): Quest?
	local story = table.clone(giver.Line)
	table.move(giver.Extra or {}, 1, #(giver.Extra or {}), #story + 1, story)
	local index = table.find(story, quest)
	return if index then story[index + 1] else nil
end

-- Whether the rebirth gate is awake for a player. Finding it is enough, before the
-- reward is taken. Anyone who has been through it already never has to find it.
function Quests.isGateOpen(state: State, rebirths: number): boolean
	return rebirths > 0 or state.Done[GATE_QUEST] == true or (state.Active[GATE_QUEST] or 0) >= 1
end

-- Whether a villager's whole story line is done.
function Quests.isLineDone(giver: Giver, done: Done): boolean
	return done[giver.Line[#giver.Line].Id] == true
end

function Quests.isOpen(giver: Giver, done: Done): boolean
	return giver.Needs == nil or done[giver.Needs] == true
end

-- The radio quest a player is on, if any: the first steps of a new player.
function Quests.radio(state: State): (Giver?, Quest?)
	for _, giver in Quests.Givers do
		local quest = Quests.current(giver, state)
		if quest and quest.Radio and Quests.isOpen(giver, state.Done) then
			return giver, quest
		end
	end
	return nil, nil
end

-- True until the very first quest is done.
function Quests.isNewPlayer(done: Done): boolean
	return not done[Quests.Givers[1].Line[1].Id]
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
function Quests.progress(
	quest: Quest,
	counted: number,
	ownedPickaxes: { [string]: boolean },
	levels: Upgrades.Levels
): number
	if quest.Goal == "Upgrade" then
		local wanted = Quests.numbers(quest).Level or 1
		return if Upgrades.levelOf(levels, quest.UpgradeId or "") >= wanted then 1 else 0
	end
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
-- `pages` is the finished pages of their collection book.
-- `extraPercent` is any other bonus, such as the worn skin's.
function Quests.coinsPerOre(
	levels: Upgrades.Levels,
	owned: Building.Owned,
	done: Done,
	rebirths: number,
	pages: { [string]: boolean },
	extraPercent: number?
): number
	local bonus = Building.bonus(owned) + Quests.boost(done) + Book.bonus(pages) + (extraPercent or 0)
	return Upgrades.coinsPerOre(levels, bonus) * Rebirths.coins(rebirths) * Community.multiplier()
end

-- Coins the player's refinery makes in this many minutes, to the nearest 10.
-- Rewards that should stay worth doing for everyone are counted this way.
function Quests.refineryCoins(
	minutes: number,
	levels: Upgrades.Levels,
	owned: Building.Owned,
	done: Done,
	rebirths: number,
	pages: { [string]: boolean }
): number
	local perSecond = Rebirths.refineryRate(levels, rebirths) * Quests.coinsPerOre(levels, owned, done, rebirths, pages)
	return math.floor(perSecond * minutes * 60 / 10 + 0.5) * 10
end

-- Coins for a daily quest. It grows with the player's refinery, so it stays worth doing.
function Quests.dailyCoins(
	levels: Upgrades.Levels,
	owned: Building.Owned,
	done: Done,
	rebirths: number,
	pages: { [string]: boolean }
): number
	return Quests.refineryCoins(Config.Quests.DailyMinutes, levels, owned, done, rebirths, pages)
end

-- What a quest pays, in words, such as "150 Coins and the title Stargazer".
function Quests.describeReward(quest: Quest, dailyCoins: number): string
	local numbers = Quests.numbers(quest)
	local parts = { `{if Quests.isDaily(quest) then dailyCoins else numbers.Coins or 0} Coins` }
	if Quests.isDaily(quest) then
		table.insert(parts, `{Config.Cosmetics.DailyQuestShards} Star Shards`)
	end
	if numbers.Boost then
		table.insert(parts, `+{numbers.Boost}% Coins for good`)
	end
	if numbers.Title then
		table.insert(parts, `the title "{numbers.Title}"`)
	end
	return table.concat(parts, " and ")
end

return Quests
