--!strict
-- Helpers for reading pickaxe data out of Config.

local Config = require(script.Parent.Config)

local Pickaxes = {}

function Pickaxes.get(id: string): Config.PickaxeConfig?
	return Config.Pickaxes[id]
end

-- All pickaxes in shop order (cheapest first).
function Pickaxes.sorted(): { Config.PickaxeConfig }
	local list: { Config.PickaxeConfig } = {}
	for _, pickaxe in Config.Pickaxes do
		table.insert(list, pickaxe)
	end
	table.sort(list, function(a: Config.PickaxeConfig, b: Config.PickaxeConfig)
		return a.Order < b.Order
	end)
	return list
end

return Pickaxes
