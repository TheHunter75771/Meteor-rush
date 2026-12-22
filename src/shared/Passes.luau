--!strict
--[[
	Passes: which game passes a player has, and what they change.

	Also the products, which can be bought again and again.

	PassService (server) sets an attribute on the player for each pass they own.
	Clients can read it. If a client changes its own copy, the server never sees it.
]]

local Config = require(script.Parent.Config)
local Rebirths = require(script.Parent.Rebirths)
local Upgrades = require(script.Parent.Upgrades)

local Passes = {}

function Passes.get(key: string): Config.GamePassConfig?
	for _, pass in Config.GamePasses do
		if pass.Key == key then
			return pass
		end
	end
	return nil
end

function Passes.attribute(key: string): string
	return "Pass" .. key
end

function Passes.has(player: Player, key: string): boolean
	return player:GetAttribute(Passes.attribute(key)) == true
end

function Passes.product(key: string): Config.ProductConfig?
	for _, product in Config.Products do
		if product.Key == key then
			return product
		end
	end
	return if Config.StarterBundle.Key == key then Config.StarterBundle else nil
end

-- Coins in a Coin pack or the Starter Bundle for a player whose refinery earns this much. PassService
-- keeps the player's "RefineryIncome" attribute up to date for the shop.
function Passes.packCoins(product: Config.ProductConfig, coinsPerSecond: number): number
	local coins = coinsPerSecond * (product.Minutes or 0) * 60
	return math.max(product.MinCoins or 0, math.floor(coins / 10 + 0.5) * 10)
end

-- How much more ore a player gets from every hit.
function Passes.oreMultiplier(player: Player): number
	return if Passes.has(player, "DoubleOre") then Config.PassPerks.OreMultiplier else 1
end

-- Ore per second the player's refinery handles, with rebirths and passes counted in.
function Passes.refinerySpeed(player: Player, levels: Upgrades.Levels): number
	local speed = Rebirths.refineryRate(levels, Rebirths.of(player))
	return if Passes.has(player, "DoubleOre") then speed * Config.PassPerks.RefineryMultiplier else speed
end

return Passes
