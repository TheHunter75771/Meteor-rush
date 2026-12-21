--!strict
--[[
	Claims: rewards players collect with the Claim remote.

	Each kind of reward adds its own handler here. The client only names the
	kind. The handler checks that something is waiting and pays it. It must not
	wait for anything between checking and paying, or it could pay twice.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)

export type Handler = (player: Player, data: DataService.PlayerData) -> (boolean, string)

local Claims = {}

local handlers: { [string]: Handler } = {}

function Claims.add(what: string, handler: Handler)
	handlers[what] = handler
	Remotes.get().Claim.OnServerInvoke = function(player: Player, asked: unknown): (boolean, string)
		local found = if typeof(asked) == "string" then handlers[asked] else nil
		if found == nil then
			return false, "That can't be collected."
		end
		local data = DataService.getData(player)
		if data == nil then
			return false, "Your data is still loading."
		end
		return found(player, data)
	end
end

return Claims
