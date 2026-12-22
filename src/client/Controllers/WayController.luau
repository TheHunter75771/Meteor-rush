--!strict
--[[
	WayController: switches the lights on your own plot that show where to go
	next (see Shared.WayLights). Only for show.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WayLights = require(ReplicatedStorage.Shared.WayLights)

local player = Players.LocalPlayer

local WayController = {}

local function amount(attribute: string): number
	local value = player:GetAttribute(attribute)
	return if typeof(value) == "number" then value else 0
end

local function update(light: Instance)
	if not light:IsA("BasePart") then
		return
	end
	local plot = light:FindFirstAncestorOfClass("Model")
	local index = player:GetAttribute("PlotIndex")
	local mine = index ~= nil and plot ~= nil and plot:GetAttribute("Index") == index
	WayLights.set(light, not mine or WayLights.isOn(light:GetAttribute("When"), amount("Ore"), amount("Coins")))
end

function WayController.init()
	-- Ore and Coins change many times a second, the lights hardly ever.
	local last: string? = nil
	local function refresh()
		local now = `{player:GetAttribute("PlotIndex")} {amount("Ore") > 0} {amount("Coins") > 0}`
		if now == last then
			return
		end
		last = now
		for _, light in CollectionService:GetTagged(WayLights.TAG) do
			update(light)
		end
	end
	for _, attribute in { "Ore", "Coins", "PlotIndex" } do
		player:GetAttributeChangedSignal(attribute):Connect(refresh)
	end
	-- Lights stream in while you walk around.
	CollectionService:GetInstanceAddedSignal(WayLights.TAG):Connect(function(light)
		update(light)
		-- The words can arrive a moment after the sign.
		light.ChildAdded:Connect(function()
			update(light)
		end)
	end)
	refresh()
end

return WayController
