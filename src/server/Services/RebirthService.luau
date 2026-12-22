--!strict
--[[
	RebirthService: starting over in exchange for buffs that stay for good.

	- Rebirth (RemoteFunction): the client asks, and says how many rebirths it
	  thinks the player has, so a double tap can't buy two. The server checks the
	  player has woken the gate (Quests.isGateOpen), is standing at it and can pay.
	- What resets is in DataService.startOver. What a rebirth costs and gives is
	  in Config.Rebirth and Shared/Rebirths.
	- The gate is in the cave behind the waterfall (World/RebirthCave). Afterwards
	  the player comes out at their own plot, where there is work to do.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Quests = require(ReplicatedStorage.Shared.Quests)
local Rebirths = require(ReplicatedStorage.Shared.Rebirths)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local PlotService = require(script.Parent.PlotService)
local RefineryService = require(script.Parent.RefineryService)
local StationService = require(script.Parent.StationService)
local TycoonService = require(script.Parent.TycoonService)
local UpgradeService = require(script.Parent.UpgradeService)

local RebirthService = {}

local STATION = "RebirthGate"
local TESTING = Config.Rebirth.StudioTest and RunService:IsStudio()

local function onRebirth(player: Player, count: unknown): (boolean, string)
	local data = DataService.getData(player)
	if data == nil then
		return false, "Your data is still loading."
	end
	if typeof(count) ~= "number" or count ~= data.Rebirths then
		return false, "That didn't go through. Please try again."
	end
	if not StationService.isNear(player, STATION) then
		return false, "Walk up to the rebirth gate first."
	end
	if not TESTING and not Quests.isGateOpen(data.Quests, data.Rebirths) then
		return false, "The ring is asleep. Elder Maren knows its story."
	end
	local cost = Rebirths.cost(data.Rebirths)
	if cost == nil then
		return false, "You have every rebirth there is!"
	end
	if not TESTING and data.Coins < cost then
		return false, `You need {cost - data.Coins} more Coins.`
	end

	-- Nothing from here to sync() may wait, or a save could catch it halfway.
	DataService.startOver(data, TESTING)
	RefineryService.clear(player)
	DataService.sync(player)

	TycoonService.refresh(player)
	UpgradeService.refresh(player)
	PlotService.sendHome(player)
	Remotes.get().Notify:FireAllClients(`{player.DisplayName} reached rebirth {data.Rebirths}!`, "good", "Info")
	return true, `Rebirth {data.Rebirths}!`
end

function RebirthService.init()
	for _, gate in CollectionService:GetTagged(STATION) do
		local pad = gate:FindFirstChild("Pad")
		if pad and pad:IsA("BasePart") then
			StationService.register(STATION, pad)
		end
	end
	Remotes.get().Rebirth.OnServerInvoke = onRebirth
end

return RebirthService
