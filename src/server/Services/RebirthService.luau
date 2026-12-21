--!strict
--[[
	RebirthService: starting over in exchange for buffs that stay for good.

	- Rebirth (RemoteFunction): the client asks, and says how many rebirths it
	  thinks the player has, so a double tap can't buy two. The server checks the
	  player is standing at the gate on their own plot and can pay.
	- What resets is in DataService.startOver. What a rebirth costs and gives is
	  in Config.Rebirth and Shared/Rebirths.
	- Shows each owner's rebirths on the gate at their plot.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Rebirths = require(ReplicatedStorage.Shared.Rebirths)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local MapService = require(script.Parent.MapService)
local PlotService = require(script.Parent.PlotService)
local RefineryService = require(script.Parent.RefineryService)
local StationService = require(script.Parent.StationService)
local TycoonService = require(script.Parent.TycoonService)
local UpgradeService = require(script.Parent.UpgradeService)
local RebirthBuilder = require(script.Parent.Parent.World.RebirthBuilder)

local RebirthService = {}

local STATION = "RebirthGate"
local TESTING = Config.Rebirth.StudioTest and RunService:IsStudio()

local function showGate(player: Player)
	local plot = PlotService.getPlot(player)
	local data = DataService.getData(player)
	if plot and data then
		RebirthBuilder.show(plot, data.Rebirths)
	end
end

local function onRebirth(player: Player, count: unknown): (boolean, string)
	local data = DataService.getData(player)
	if data == nil then
		return false, "Your data is still loading."
	end
	if typeof(count) ~= "number" or count ~= data.Rebirths then
		return false, "That didn't go through. Please try again."
	end
	if not StationService.isNear(player, STATION) then
		return false, "Walk up to the rebirth gate on your plot first."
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
	showGate(player)
	Remotes.get().Notify:FireAllClients(`{player.DisplayName} reached rebirth {data.Rebirths}!`, "good")
	return true, `Rebirth {data.Rebirths}!`
end

function RebirthService.init()
	for _, plot in MapService.getPlots() do
		local gate = plot:FindFirstChild("RebirthGate")
		local pad = gate and gate:FindFirstChild("Pad")
		if pad and pad:IsA("BasePart") then
			StationService.register(STATION, pad, function(player)
				return PlotService.getOwner(plot) == player
			end)
		end
		RebirthBuilder.show(plot, nil)
		plot:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
			if plot:GetAttribute("OwnerUserId") == 0 then
				RebirthBuilder.show(plot, nil)
			end
		end)
	end
	DataService.onLoaded(showGate)
	Remotes.get().Rebirth.OnServerInvoke = onRebirth
end

return RebirthService
