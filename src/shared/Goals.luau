--!strict
--[[
	Goals: the next thing a player can save up for, for the tracker on the screen.

	It is always the cheapest one they don't have yet: the next pickaxe, a level of
	a shop upgrade or machine, a warehouse piece, or a rebirth once the ring is awake.
	The server charges and checks everything itself, so this only has to be right for
	the screen.
]]

local Building = require(script.Parent.Building)
local Pickaxes = require(script.Parent.Pickaxes)
local Rebirths = require(script.Parent.Rebirths)
local Upgrades = require(script.Parent.Upgrades)

local Goals = {}

export type Goal = {
	Name: string,
	Price: number,
	Place: string, -- a shop's Id, "Base" or "RebirthCave"
}

export type Owner = {
	Rebirths: number,
	Upgrades: Upgrades.Levels,
	Pickaxes: { [string]: boolean },
	Building: Building.Owned,
	GateOpen: boolean, -- the rebirth ring is awake
}

function Goals.next(owner: Owner): Goal?
	local best: Goal? = nil
	local function consider(name: string, price: number, place: string)
		if best == nil or price < best.Price then
			best = { Name = name, Price = price, Place = place }
		end
	end

	for _, pickaxe in Pickaxes.sorted() do
		if not owner.Pickaxes[pickaxe.Id] then
			consider(pickaxe.DisplayName, Rebirths.price(pickaxe.Price, owner.Rebirths), "PickaxeShop")
			break
		end
	end
	for _, upgrade in Upgrades.sorted() do
		local level = Upgrades.levelOf(owner.Upgrades, upgrade.Id)
		local nextLevel = upgrade.Levels[level + 1]
		if nextLevel and Upgrades.isUnlocked(owner.Upgrades, upgrade.Id) then
			-- The first level of a machine is building it.
			local name = if upgrade.InRefinery and level == 1
				then upgrade.DisplayName
				else `{upgrade.DisplayName} level {level + 1}`
			consider(name, Rebirths.price(nextLevel.Price, owner.Rebirths), upgrade.Station or "Base")
		end
	end
	for _, piece in Building.available(owner.Building) do
		consider(piece.DisplayName, Rebirths.price(piece.Price, owner.Rebirths), "Base")
	end
	local rebirth = Rebirths.cost(owner.Rebirths)
	if owner.GateOpen and rebirth then
		consider(`Rebirth {owner.Rebirths + 1}`, rebirth, "RebirthCave")
	end
	return best
end

return Goals
