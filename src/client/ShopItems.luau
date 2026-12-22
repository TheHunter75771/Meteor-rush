--!strict
--[[
	ShopItems: what the zoom-in shops sell, and what to say about each item.

	Works out the stats, how they compare with what you have now, and what the
	buy button should say. No screens or camera here, only the facts, so the
	Pickaxe Shop and the Backpack Shop can share one screen.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Pickaxes = require(ReplicatedStorage.Shared.Pickaxes)
local Rebirths = require(ReplicatedStorage.Shared.Rebirths)

local player = Players.LocalPlayer

local ShopItems = {}

export type Item = {
	Key: string, -- matches the ShopItem attribute on the display in the shop
	Name: string,
	Color: Color3,
	Price: number,
	Pickaxe: Config.PickaxeConfig?,
	Level: number?, -- for backpacks
}

export type Stat = {
	Label: string,
	Text: string,
	Share: number, -- how full the bar is, 0 to 1
	Mine: number, -- the same for what you have now
	Change: number, -- compared with what you have now (0 = the same)
	ChangeText: string,
}

-- Equip and Buy can be pressed. The rest only say why there is nothing to do.
export type State = "Buy" | "Short" | "Equip" | "InUse" | "Outgrown" | "Locked"

function ShopItems.coins(): number
	local coins = player:GetAttribute("Coins")
	return if typeof(coins) == "number" then coins else 0
end

local function ownsPickaxe(id: string): boolean
	local owned = player:GetAttribute("OwnedPickaxes")
	return typeof(owned) == "string" and table.find(owned:split(","), id) ~= nil
end

local function equippedPickaxe(): Config.PickaxeConfig?
	local id = player:GetAttribute("EquippedPickaxe")
	return if typeof(id) == "string" then Pickaxes.get(id) else nil
end

local function backpackLevel(): number
	local level = player:GetAttribute("UpgradeBackpack")
	return if typeof(level) == "number" then level else 1
end

function ShopItems.list(shopId: string): { Item }
	local list: { Item } = {}
	local rebirths = Rebirths.of(player)
	if shopId == "PickaxeShop" then
		for _, pickaxe in Pickaxes.sorted() do
			table.insert(list, {
				Key = "Pickaxe" .. pickaxe.Id,
				Name = pickaxe.DisplayName,
				Color = pickaxe.Color,
				Price = Rebirths.price(pickaxe.Price, rebirths),
				Pickaxe = pickaxe,
			})
		end
	elseif shopId == "BackpackShop" then
		local upgrade = Config.Upgrades.Backpack
		for level, info in upgrade.Levels do
			table.insert(list, {
				Key = "Backpack" .. level,
				Name = `Backpack Lv {level}`,
				Color = Config.ShopView.BackpackColors[level] or upgrade.Color,
				Price = Rebirths.price(info.Price, rebirths),
				Level = level,
			})
		end
	end
	return list
end

function ShopItems.state(item: Item): State
	if item.Pickaxe then
		if player:GetAttribute("EquippedPickaxe") == item.Pickaxe.Id then
			return "InUse"
		elseif ownsPickaxe(item.Pickaxe.Id) then
			return "Equip"
		end
	else
		local ahead = (item.Level or 1) - backpackLevel()
		if ahead == 0 then
			return "InUse"
		elseif ahead < 0 then
			return "Outgrown"
		elseif ahead > 1 then
			return "Locked" -- backpacks are bought in order
		end
	end
	return if ShopItems.coins() >= item.Price then "Buy" else "Short"
end

function ShopItems.isOwned(item: Item): boolean
	local state = ShopItems.state(item)
	return state == "InUse" or state == "Equip" or state == "Outgrown"
end

-- The item to look at first: the next one you don't own, or the one you use
-- when you own them all.
function ShopItems.firstIndex(list: { Item }): number
	for i, item in list do
		if not ShopItems.isOwned(item) then
			return i
		end
	end
	for i, item in list do
		if ShopItems.state(item) == "InUse" then
			return i
		end
	end
	return 1
end

local function round(value: number): number
	return math.floor(value * 10 + 0.5) / 10
end

-- How much of its bar a value fills. Ore grows many times over from the first item to the
-- last, so its bars are steeper at the start: every upgrade is a step you can see.
local function share(value: number, best: number, steep: boolean?): number
	if steep then
		return math.clamp(math.log(1 + value) / math.log(1 + best), 0, 1)
	end
	return math.clamp(value / best, 0, 1)
end

local function stat(label: string, value: number, mine: number, best: number, steep: boolean?): Stat
	local change = round(round(value) - round(mine))
	return {
		Label = label,
		Text = tostring(round(value)),
		Share = share(value, best, steep),
		Mine = share(mine, best, steep),
		Change = change,
		ChangeText = if change > 0 then `+{change}` else tostring(change),
	}
end

function ShopItems.stats(item: Item): { Stat }
	local pickaxe = item.Pickaxe
	if pickaxe then
		local mine = equippedPickaxe() or pickaxe
		local ore, mineOre = pickaxe.Damage * pickaxe.OreYield, mine.Damage * mine.OreYield
		local speed = Rebirths.speed(Rebirths.of(player))
		local hits, mostOre, perSecond = 0, 0, 0
		for _, other in Config.Pickaxes do
			mostOre = math.max(mostOre, other.Damage * other.OreYield)
			hits = math.max(hits, speed / other.SwingCooldown)
			perSecond = math.max(perSecond, other.Damage * other.OreYield * speed / other.SwingCooldown)
		end
		return {
			stat("Ore per hit", ore, mineOre, mostOre, true),
			stat("Hits per second", speed / pickaxe.SwingCooldown, speed / mine.SwingCooldown, hits),
			stat(
				"Ore per second",
				ore * speed / pickaxe.SwingCooldown,
				mineOre * speed / mine.SwingCooldown,
				perSecond,
				true
			),
		}
	end
	local levels = Config.Upgrades.Backpack.Levels
	local mine = levels[backpackLevel()].Value
	return { stat("Ore it can carry", levels[item.Level or 1].Value, mine, levels[#levels].Value, true) }
end

-- One extra line about the item.
function ShopItems.note(item: Item): string
	local pickaxe = item.Pickaxe
	if pickaxe then
		local needed = Pickaxes.get(Config.Weather.Obsidian.Pickaxe)
		return if needed and pickaxe.Order >= needed.Order
			then "Breaks Obsidian meteors!"
			else "Too weak for Obsidian meteors"
	end
	return Config.Upgrades.Backpack.Description
end

return ShopItems
