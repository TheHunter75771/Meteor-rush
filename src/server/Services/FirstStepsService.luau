--!strict
--[[
	FirstStepsService: a new player's first meteor.

	It falls right outside the back gate of their plot, just after they spawn, so
	the first thing they see is a star coming down for them to mine. The rest of
	the guide is Elder Maren's radio quests (QuestService) and what the client
	shows about them (FirstStepsController).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local PlotSpots = require(ReplicatedStorage.Shared.PlotSpots)
local Quests = require(ReplicatedStorage.Shared.Quests)
local DataService = require(script.Parent.DataService)
local MeteorService = require(script.Parent.MeteorService)

local FirstStepsService = {}

local function onLoaded(player: Player)
	local data = DataService.getData(player)
	if data == nil or not Quests.isNewPlayer(data.Quests.Done) then
		return
	end
	if player.Character == nil then
		player.CharacterAdded:Wait()
	end
	local giveUpAt = os.clock() + Config.FirstSteps.LandingWait
	while player.Parent and player:GetAttribute("Landed") ~= true and os.clock() < giveUpAt do
		task.wait(0.2) -- they can't see it yet
	end
	task.wait(Config.FirstSteps.MeteorDelay)
	local index = player:GetAttribute("PlotIndex")
	if player.Parent and typeof(index) == "number" then
		MeteorService.spawn("Normal", PlotSpots.workEnd(index), nil, true)
	end
end

function FirstStepsService.init()
	DataService.onLoaded(onLoaded)
end

return FirstStepsService
