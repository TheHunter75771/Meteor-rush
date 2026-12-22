--!strict
--[[
	SlotService: what the main menu may do with save slots.

	SaveSlot (RemoteFunction): list, play, erase or restore a slot. Everything but
	listing works only before the player has started playing, and DataService
	checks that. The client only names a slot. What is in it stays on the server.
	It also says when the loading page is gone (the attribute Landed), so the first
	meteor doesn't fall behind it.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local OnboardingService = require(script.Parent.OnboardingService)
local SaveSlots = require(script.Parent.Parent.SaveSlots)

local SlotService = {}

local WAIT = 0.2 -- seconds between requests

local lastRequest: { [Player]: number } = {}

local function act(player: Player, action: unknown, slot: unknown): (boolean, string)
	if action == "List" then
		OnboardingService.sawMenu(player)
		return true, ""
	elseif action == "Landed" then
		player:SetAttribute("Landed", true)
		return true, ""
	end
	if typeof(slot) ~= "number" or slot % 1 ~= 0 or slot < 1 or slot > Config.SaveSlots.Count then
		return false, "That save doesn't exist."
	end
	local now = os.clock()
	if now - (lastRequest[player] or -math.huge) < WAIT then
		return false, "Not so fast! Try again."
	end
	lastRequest[player] = now

	if action == "Play" then
		if DataService.play(player, slot) then
			return true, ""
		end
		return false, "Your save isn't ready yet. Try again in a moment."
	elseif action == "Erase" then
		if DataService.eraseSlot(player, slot) then
			return true, `Save {slot} is erased.`
		end
	elseif action == "Restore" then
		if DataService.restoreSlot(player, slot) then
			return true, `Save {slot} is back!`
		end
	end
	return false, "That didn't work. Please try again."
end

local function onRequest(player: Player, action: unknown, slot: unknown): (boolean, string, { SaveSlots.SlotInfo })
	local ok, message = act(player, action, slot)
	return ok, message, DataService.listSlots(player)
end

function SlotService.init()
	Remotes.get().SaveSlot.OnServerInvoke = onRequest
	Players.PlayerRemoving:Connect(function(player)
		lastRequest[player] = nil
	end)
end

return SlotService
