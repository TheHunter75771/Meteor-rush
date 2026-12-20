--!strict
--[[
	BeaconController: shows which ore beacons YOU have unlocked.

	Beacons unlock nearest-first from your plot through the "Ore Beacons"
	upgrade. Locked beacons look dim and grey on your screen and their sign
	says how to unlock them. (Each player sees their own locks; the server
	does the real check when you step on one.)
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Upgrades = require(ReplicatedStorage.Shared.Upgrades)

local player = Players.LocalPlayer

local BeaconController = {}

local UNLOCKED_COLOR = Color3.fromRGB(80, 200, 255)
local LOCKED_COLOR = Color3.fromRGB(90, 90, 100)

local function myPlotPosition(): Vector3?
	local index = player:GetAttribute("PlotIndex")
	local map = Workspace:FindFirstChild("Map")
	local plots = map and map:FindFirstChild("Plots")
	local plot = plots and typeof(index) == "number" and plots:FindFirstChild("Plot" .. index)
	local floor = plot and plot:FindFirstChild("Floor")
	return if floor and floor:IsA("BasePart") then floor.Position else nil
end

local function levels(): Upgrades.Levels
	local value = player:GetAttribute("UpgradeBeacons")
	return { Beacons = if typeof(value) == "number" then value else 1 }
end

local function beacons(): { Model }
	local list: { Model } = {}
	local map = Workspace:FindFirstChild("Map")
	local folder = map and map:FindFirstChild("Beacons")
	if folder then
		for _, child in folder:GetChildren() do
			if child:IsA("Model") and child:FindFirstChild("Pad") then
				table.insert(list, child)
			end
		end
	end
	return list
end

-- True if this beacon pad is unlocked for the local player.
function BeaconController.isUnlocked(pad: BasePart): boolean
	local plotPosition = myPlotPosition()
	if plotPosition == nil then
		return false
	end
	local positions: { Vector3 } = {}
	for _, beacon in beacons() do
		local other = beacon:FindFirstChild("Pad")
		if other and other:IsA("BasePart") then
			table.insert(positions, other.Position)
		end
	end
	return Upgrades.isBeaconUnlocked(levels(), plotPosition, pad.Position, positions)
end

local function refresh()
	for _, beacon in beacons() do
		local pad = beacon:FindFirstChild("Pad")
		if pad == nil or not pad:IsA("BasePart") then
			continue
		end
		local unlocked = BeaconController.isUnlocked(pad)
		pad.Color = if unlocked then UNLOCKED_COLOR else LOCKED_COLOR
		local column = beacon:FindFirstChild("LightColumn")
		if column and column:IsA("BasePart") then
			column.Transparency = if unlocked then 0.7 else 0.93
		end
		local core = beacon:FindFirstChild("Core")
		if core and core:IsA("BasePart") then
			core.Color = if unlocked then Color3.fromRGB(120, 220, 255) else LOCKED_COLOR
		end
		for _, child in beacon:GetChildren() do
			if child.Name == "RingSegment" and child:IsA("BasePart") then
				child.Transparency = if unlocked then 0 else 0.7
			end
		end
		local hint = pad:FindFirstChild("Hint")
		local panel = hint and hint:FindFirstChild("Panel")
		local title = panel and panel:FindFirstChild("Label")
		local subtitle = panel and panel:FindFirstChild("Subtitle")
		if title and title:IsA("TextLabel") then
			title.Text = if unlocked then "ORE BEACON" else "LOCKED BEACON"
			title.TextColor3 = if unlocked then UNLOCKED_COLOR else Color3.fromRGB(255, 120, 120)
		end
		if subtitle and subtitle:IsA("TextLabel") then
			subtitle.Text = if unlocked then "Step on to send ore home" else "Unlock in UPGRADES (Ore Beacons)"
		end
	end
end

function BeaconController.init()
	player:GetAttributeChangedSignal("UpgradeBeacons"):Connect(refresh)
	player:GetAttributeChangedSignal("PlotIndex"):Connect(refresh)
	refresh()
	-- Beacons may stream in late on big maps; refresh a few more times.
	task.spawn(function()
		for _ = 1, 5 do
			task.wait(2)
			refresh()
		end
	end)
end

return BeaconController
