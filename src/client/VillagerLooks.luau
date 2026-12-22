--!strict
-- VillagerLooks: decides who the villagers are: age, hair, clothes and tools.

local VillagerTypes = require(script.Parent.VillagerTypes)

type Look = VillagerTypes.Look

local VillagerLooks = {}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Colors people could dye wool and linen with, a little washed out.
local SHIRTS = {
	rgb(214, 202, 178), -- linen
	rgb(196, 182, 152),
	rgb(146, 74, 62), -- madder red
	rgb(84, 108, 136), -- woad blue
	rgb(106, 122, 86), -- moss
	rgb(186, 146, 82), -- ochre
	rgb(118, 92, 116), -- plum
	rgb(168, 108, 76), -- rust
	rgb(92, 124, 122),
}
local BOTTOMS = {
	rgb(92, 74, 58),
	rgb(72, 74, 84),
	rgb(108, 98, 82),
	rgb(74, 84, 68),
	rgb(104, 66, 58),
	rgb(66, 80, 100),
}
local ACCENTS = { rgb(150, 62, 52), rgb(74, 98, 128), rgb(188, 148, 76), rgb(88, 108, 76), rgb(110, 82, 108) }
local SKINS = {
	rgb(238, 200, 170),
	rgb(226, 182, 146),
	rgb(204, 156, 116),
	rgb(172, 122, 86),
	rgb(130, 88, 62),
	rgb(94, 64, 48),
}
local HAIR =
	{ rgb(44, 32, 26), rgb(84, 56, 38), rgb(122, 82, 50), rgb(168, 134, 90), rgb(118, 68, 46), rgb(28, 25, 26) }
local DARK_HAIR = { rgb(28, 24, 24), rgb(44, 32, 26), rgb(62, 42, 32) }
local GRAY_HAIR = { rgb(176, 172, 166), rgb(206, 202, 194), rgb(138, 134, 130) }
local EYES = { rgb(82, 56, 36), rgb(62, 44, 32), rgb(84, 118, 146), rgb(92, 116, 78), rgb(108, 82, 50) }
local DARK_EYES = { rgb(58, 40, 30), rgb(82, 56, 36) }

local MENS_HAIR = { "Short", "Quiff", "Curly", "Short", "Bald" }
local WOMENS_HAIR = { "Long", "Bob", "Bun", "Braid", "Ponytail", "Curly", "Puff" }
-- Hair that fits under a hat.
local UNDER_HATS = { Short = true, Ring = true, Braid = true, Bald = true }

local function pick<T>(list: { T }, random: Random): T
	return list[random:NextInteger(1, #list)]
end

local function chance(random: Random, share: number): boolean
	return random:NextNumber() < share
end

local function wearHat(look: Look, hat: any)
	look.Hat = hat
	if not UNDER_HATS[look.HairStyle] then
		look.HairStyle = if look.Torso == "Woman" then "Braid" else "Short"
	end
end

-- Small things that make people different up close. They come from a copy of the
-- random numbers, so everything else about a person stays the same.
local function finish(look: Look, skin: number, old: boolean, original: Random)
	local random = original:Clone()
	random:NextNumber()
	local woman = look.Torso == "Woman"
	if chance(random, 0.55) then
		look.Pattern = if chance(random, 0.5) then "Check" else "Stripe"
	end
	if chance(random, 0.35) then
		look.Patch = if chance(random, 0.5) then "Left" else "Right"
	end
	look.Freckles = skin <= 3 and not old and chance(random, 0.4)
	look.Earrings = woman and chance(random, 0.6)
	look.Necklace = woman and chance(random, 0.5)
	if chance(random, 0.5) then
		look.Feather = pick(ACCENTS, random)
	end
end

-- Someone with plain clothes and nothing in their hands.
local function person(woman: boolean, old: boolean, random: Random): Look
	local skin = random:NextInteger(1, #SKINS)
	local dark = skin >= 4
	local style = pick(if woman then WOMENS_HAIR else MENS_HAIR, random)
	if style == "Puff" and not dark then
		style = "Curly"
	end
	if old then
		style = if woman then "Bun" else pick({ "Ring", "Ring", "Short", "Bald" }, random)
	end
	local look: Look = {
		Shirt = pick(SHIRTS, random),
		Trousers = pick(BOTTOMS, random),
		Skin = SKINS[skin],
		Hair = pick(if old then GRAY_HAIR elseif dark then DARK_HAIR else HAIR, random),
		Eyes = pick(if dark then DARK_EYES else EYES, random),
		Accent = pick(ACCENTS, random),
		Head = if old then "Old" elseif woman then "Woman" elseif chance(random, 0.4) then "Broad" else "Man",
		Torso = if woman then "Woman" else "Man",
		HairStyle = style :: any,
		Beard = if woman
			then nil
			elseif old then pick({ "Long", "Short", "Moustache" } :: { any }, random)
			elseif chance(random, 0.55) then pick({ "Short", "Short", "Moustache", "Long" } :: { any }, random)
			else nil,
		Dress = woman and (old or chance(random, 0.7)),
		Rolled = not old and chance(random, 0.5),
		Scale = (if woman then 0.93 else 0.98) * random:NextNumber(0.96, 1.04) * (if old then 0.96 else 1),
		Build = if woman then random:NextNumber(0.96, 1.1) else random:NextNumber(0.94, 1.14),
		HeadScale = 0.84,
		Stoop = if old then random:NextNumber(0.1, 0.18) else 0,
	}
	finish(look, skin, old, random)
	return look
end

-- Everyday clothes.
function VillagerLooks.anyone(random: Random): Look
	local woman, old = chance(random, 0.5), chance(random, 0.18)
	local look = person(woman, old, random)
	if old and woman then
		look.Shawl = pick(ACCENTS, random)
	elseif chance(random, 0.45) then
		look.Vest = pick(BOTTOMS, random)
	elseif not woman and chance(random, 0.4) then
		look.Suspenders = true
	elseif chance(random, 0.3) then
		look.Scarf = true
	end
	if chance(random, 0.35) then
		wearHat(look, if woman then "Kerchief" else pick({ "Cap", "Cap", "Straw" } :: { any }, random))
	end
	if chance(random, 0.25) then
		look.Carry = "Basket"
	elseif not look.Shawl and chance(random, 0.3) then
		look.Carry = "Satchel"
	end
	return look
end

function VillagerLooks.child(random: Random): Look
	local girl = chance(random, 0.5)
	local look = person(girl, false, random)
	look.Head = "Child"
	look.HairStyle =
		pick((if girl then { "Pigtails", "Ponytail", "Bob" } else { "Mop", "Curly", "Mop" }) :: { any }, random)
	look.Beard = nil
	look.Suspenders = not girl and chance(random, 0.6)
	look.Rolled = true
	look.Scale = random:NextNumber(0.62, 0.7)
	look.Build = 1
	look.HeadScale = 1.06
	look.Earrings, look.Necklace = false, false
	return look
end

function VillagerLooks.shopkeeper(color: Color3, random: Random): Look
	local look = person(chance(random, 0.5), false, random)
	local hue, saturation, value = color:ToHSV()
	look.Shirt = pick({ SHIRTS[1], SHIRTS[2] }, random)
	local cloth = Color3.fromHSV(hue, saturation * 0.6, value * 0.75) -- the shop's color, but washed out
	look.Apron = cloth
	look.Accent = cloth
	look.Rolled = true
	look.Scale = 1
	return look
end

-- The traveling merchant always looks the same, so people know who is back.
function VillagerLooks.merchant(): Look
	local look = person(false, false, Random.new(11))
	look.Head = "Broad"
	look.Skin = SKINS[4]
	look.Hair = DARK_HAIR[2]
	look.HairStyle = "Short"
	look.Beard = "Long"
	look.Shirt = rgb(84, 58, 112)
	look.Trousers = rgb(52, 46, 66)
	look.Vest = rgb(46, 38, 62)
	look.Accent = rgb(214, 168, 74)
	look.Scarf = true
	look.Suspenders = false
	look.Rolled = false
	look.Carry = "Satchel"
	look.Hat = "Cap"
	look.Scale, look.Build = 1.03, 1.12
	return look
end

-- Clothes for the jobs named on VillagerSpot markers.
function VillagerLooks.forJob(job: string, random: Random): Look
	if job == "Play" or job == "GazeChild" then
		return VillagerLooks.child(random)
	elseif job == "Smith" then
		local look = person(false, false, random)
		look.Head = "Broad"
		look.HairStyle = "Bald"
		look.Beard = "Long"
		look.Shirt = rgb(150, 138, 118)
		look.Trousers = rgb(62, 56, 52)
		look.Apron = rgb(98, 68, 46)
		look.LeatherApron = true
		look.Rolled = true
		look.Tool = "Hammer"
		look.Scale, look.Build = 1.03, 1.18
		return look
	elseif job == "Elder" then
		local look = person(true, true, random)
		look.Skin = SKINS[3]
		look.Hair = GRAY_HAIR[2]
		look.Shirt = rgb(84, 92, 128)
		look.Trousers = rgb(62, 60, 86)
		look.Shawl = rgb(188, 148, 76)
		look.Accent = rgb(188, 148, 76)
		look.Scale, look.Build, look.Stoop = 0.95, 1, 0.12
		return look
	elseif job == "Fish" then
		local look = person(false, chance(random, 0.6), random)
		look.Vest = pick(BOTTOMS, random)
		look.Stoop = 0
		look.Tool = "Rod"
		wearHat(look, "Straw")
		return look
	elseif job == "Hoe" or job == "Pick" then
		local look = person(chance(random, 0.5), false, random)
		look.Rolled = true
		look.Suspenders = look.Torso == "Man"
		look.Tool = if job == "Hoe" then "Hoe" else nil
		wearHat(look, "Straw")
		return look
	elseif job == "Sweep" then
		local look = person(chance(random, 0.6), false, random)
		look.Apron = SHIRTS[1]
		look.Tool = "Broom"
		look.Rolled = true
		wearHat(look, if look.Torso == "Woman" then "Kerchief" else "Cap")
		return look
	elseif job == "Skins" then
		local look = person(true, false, random)
		look.Shirt = rgb(92, 58, 128)
		look.Apron = rgb(188, 148, 76)
		look.Accent = rgb(120, 200, 220)
		look.Rolled = true
		wearHat(look, "Kerchief")
		return look
	elseif job == "Seller" or job == "Serve" then
		local look = person(chance(random, 0.5), false, random)
		look.Apron = pick({ SHIRTS[1], rgb(128, 72, 60), rgb(84, 104, 88) }, random)
		look.Rolled = true
		if job == "Serve" then
			look.Tool = "Mug"
		elseif chance(random, 0.5) then
			wearHat(look, "Baker")
		end
		return look
	end
	local look = VillagerLooks.anyone(random)
	look.Carry = nil
	if job == "Sit" or job == "GazeSit" then
		look.Dress = false
	end
	return look
end

-- The villagers who give quests always look like this.
local GIVERS: { [string]: { [string]: any } } = {
	Elder = { Earrings = true },
	Smith = { Skin = SKINS[3], Hair = HAIR[1], Pattern = "Check", Patch = "Left" },
	Seller = {
		Head = "Woman",
		Torso = "Woman",
		HairStyle = "Braid",
		Skin = SKINS[2],
		Hair = HAIR[5],
		Shirt = SHIRTS[6],
		Trousers = BOTTOMS[4],
		Accent = ACCENTS[2],
		Apron = SHIRTS[1],
		Dress = true,
		Hat = "Kerchief",
		Pattern = "Stripe",
		Freckles = true,
		Earrings = true,
		Necklace = true,
	},
	Farmer = {
		Head = "Broad",
		Torso = "Man",
		HairStyle = "Short",
		Beard = "Moustache",
		Skin = SKINS[4],
		Hair = HAIR[1],
		Shirt = SHIRTS[5],
		Trousers = BOTTOMS[1],
		Accent = ACCENTS[3],
		Suspenders = true,
		Hat = "Straw",
		Build = 1.14,
		Pattern = "Check",
		Patch = "Left",
	},
	Angler = {
		Head = "Old",
		Torso = "Man",
		HairStyle = "Short",
		Beard = "Long",
		Skin = SKINS[1],
		Hair = GRAY_HAIR[1],
		Shirt = SHIRTS[4],
		Trousers = BOTTOMS[2],
		Accent = ACCENTS[2],
		Vest = BOTTOMS[3],
		Hat = "Straw",
		Pattern = "Stripe",
		Patch = "Right",
		Feather = ACCENTS[1],
	},
	Innkeeper = {
		Head = "Woman",
		Torso = "Woman",
		HairStyle = "Puff",
		Skin = SKINS[5],
		Hair = DARK_HAIR[1],
		Shirt = SHIRTS[7],
		Trousers = BOTTOMS[6],
		Accent = ACCENTS[3],
		Apron = rgb(84, 104, 88),
		Dress = true,
		Earrings = true,
		Necklace = true,
	},
}
-- Left out of the list above means they don't have it.
local OPTIONAL = {
	"Beard",
	"Hat",
	"Dress",
	"Vest",
	"Suspenders",
	"Apron",
	"Scarf",
	"Shawl",
	"Pattern",
	"Patch",
	"Freckles",
	"Earrings",
	"Necklace",
	"Feather",
}

function VillagerLooks.forGiver(giver: string, job: string): Look
	local look = VillagerLooks.forJob(job, Random.new(7))
	local set = GIVERS[giver]
	if set and set.Head then
		for _, name in OPTIONAL do
			(look :: any)[name] = nil
		end
		look.Scale = if set.Torso == "Woman" then 0.95 else 1
		look.Build = 1.02
	end
	for name, value in set or {} do
		(look :: any)[name] = value
	end
	return look
end

return VillagerLooks
