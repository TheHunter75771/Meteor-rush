--!strict
-- VillagerLooks: picks clothes, hair and tools for villagers.

local Villager = require(script.Parent.Villager)

local VillagerLooks = {}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local SHIRTS = {
	rgb(178, 76, 70),
	rgb(76, 122, 170),
	rgb(92, 142, 88),
	rgb(206, 160, 76),
	rgb(140, 100, 164),
	rgb(226, 214, 190),
	rgb(196, 118, 72),
	rgb(84, 148, 150),
}
local TROUSERS = { rgb(84, 66, 52), rgb(70, 74, 92), rgb(104, 96, 84), rgb(66, 84, 70), rgb(120, 62, 62) }
local SKINS = { rgb(244, 208, 174), rgb(224, 178, 138), rgb(190, 138, 98), rgb(146, 98, 68), rgb(98, 66, 48) }
local HAIR =
	{ rgb(50, 36, 28), rgb(120, 76, 42), rgb(206, 164, 90), rgb(176, 176, 178), rgb(166, 78, 44), rgb(30, 28, 32) }
local STYLES = { "Short", "Long", "Bun", "Short", "Bald" }

local function pick<T>(list: { T }, random: Random): T
	return list[random:NextInteger(1, #list)]
end

-- Everyday clothes.
function VillagerLooks.anyone(random: Random): Villager.Look
	local style = pick(STYLES, random)
	local shirt = pick(SHIRTS, random)
	local roll = random:NextNumber()
	return {
		Shirt = shirt,
		Trousers = pick(TROUSERS, random),
		Skin = pick(SKINS, random),
		Hair = pick(HAIR, random),
		HairStyle = style :: any,
		Hat = if roll < 0.18 then "Straw" elseif roll < 0.32 then "Cap" elseif roll < 0.4 then "Hood" else nil,
		Beard = (style == "Short" or style == "Bald") and random:NextNumber() < 0.45,
		Dress = (style == "Long" or style == "Bun") and random:NextNumber() < 0.6,
		Vest = if random:NextNumber() < 0.35 then shirt:Lerp(Color3.new(), 0.45) else nil,
		Scarf = if random:NextNumber() < 0.3 then pick(SHIRTS, random) else nil,
		Carry = if random:NextNumber() < 0.28 then "Satchel" elseif random:NextNumber() < 0.3 then "Basket" else nil,
		Scale = random:NextNumber(0.94, 1.06),
	}
end

function VillagerLooks.child(random: Random): Villager.Look
	local look = VillagerLooks.anyone(random)
	look.Beard = false
	look.Carry = nil
	look.HairStyle = pick({ "Short", "Long", "Bun" }, random) :: any
	look.Scale = random:NextNumber(0.62, 0.7)
	return look
end

function VillagerLooks.shopkeeper(color: Color3, random: Random): Villager.Look
	local look = VillagerLooks.anyone(random)
	look.Shirt = color
	look.Hat = nil
	look.Vest = nil
	look.Scarf = nil
	look.Carry = nil
	look.Apron = true
	look.Scale = 1
	return look
end

-- Clothes for the jobs named on VillagerSpot markers.
function VillagerLooks.forJob(job: string, random: Random): Villager.Look
	if job == "Play" then
		return VillagerLooks.child(random)
	end
	local look = VillagerLooks.anyone(random)
	look.Scale = 1
	if job == "Hoe" or job == "Pick" then
		look.Hat = "Straw"
		look.Carry = nil
		look.Tool = if job == "Hoe" then "Hoe" else nil
	elseif job == "Sweep" then
		look.Tool = "Broom"
		look.Carry = nil
		look.Apron = true
	elseif job == "Fish" then
		look.Tool = "Rod"
		look.Hat = "Straw"
		look.Dress = false
		look.Carry = nil
	elseif job == "Smith" then
		look.Tool = "Hammer"
		look.Shirt = rgb(92, 78, 70)
		look.HairStyle = "Bald"
		look.Beard = true
		look.Hat = nil
		look.Scarf = nil
		look.Dress = false
		look.Carry = nil
		look.Apron = true
	elseif job == "Seller" then
		look.Apron = true
		look.Carry = nil
		look.Hat = if random:NextNumber() < 0.5 then "Chef" else "Cap"
	elseif job == "Serve" then
		look.Apron = true
		look.Carry = nil
		look.Tool = "Mug"
	elseif job == "Sit" then
		look.Dress = false
		look.Carry = nil
	end
	return look
end

return VillagerLooks
