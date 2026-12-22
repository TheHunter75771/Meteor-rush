--!strict
--[[
	WorldEventController: says once what a world event brings, and keeps a small chip
	at the side while it is on, with the time left and the way there.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Planet = require(ReplicatedStorage.Shared.Planet)
local WorldEvents = require(ReplicatedStorage.Shared.WorldEvents)
local EventChip = require(script.Parent.Parent.EventChip)
local Look = require(script.Parent.Parent.Look)
local HudController = require(script.Parent.HudController)

local WorldEventController = {}

local player = Players.LocalPlayer

local NEAR = 45 -- studs: close enough to need no arrow

type Style = { Title: string, Note: string, Color: Color3, Icon: string }
local LOOKS: { [WorldEvents.Event]: Style } = {
	Aurora = {
		Title = "Northern lights",
		Note = `+{Config.WorldEvents.Aurora.OreBonus}% ore from every hit`,
		Color = Color3.fromRGB(110, 240, 180),
		Icon = "Aurora",
	},
	Bloom = {
		Title = "Crystal bloom",
		Note = `gather up to {Config.WorldEvents.Bloom.MaxEach} crystals`,
		Color = Color3.fromRGB(196, 140, 255),
		Icon = "Shard",
	},
	Merchant = {
		Title = "Merchant",
		Note = "rare goods in the village",
		Color = Color3.fromRGB(255, 205, 60),
		Icon = "Bag3",
	},
}

local function getSpot(): Vector3?
	local value = Workspace:GetAttribute("WorldEventSpot")
	return if typeof(value) == "Vector3" then value else nil
end

-- The planet is too far away to take part.
local function isAway(): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root ~= nil and root:IsA("BasePart") and Planet.isAt(root.Position)
end

function WorldEventController.init()
	local chips: { [WorldEvents.Event]: EventChip.Chip } = {}
	for event, look in LOOKS do
		chips[event] = EventChip.new(event .. "Chip", 6, Look.icon(look.Icon), look.Color)
	end
	local on: WorldEvents.Event? = nil
	local told: WorldEvents.Event? = nil

	local function refresh()
		if on then
			local near = if on == "Bloom" then Config.WorldEvents.Bloom.Reach else NEAR
			chips[on].set(LOOKS[on].Title, WorldEvents.timeLeft(), getSpot(), near)
		end
	end

	local function update()
		local event = WorldEvents.current()
		on = if isAway() then nil else event
		for name, chip in chips do
			chip.setOpen(name == on)
		end
		refresh()
		if on and told ~= on then
			local look = LOOKS[on]
			HudController.notify(`{look.Title}: {look.Note}!`, "info")
		end
		told = if event == nil then nil elseif on then on else told
	end
	Workspace:GetAttributeChangedSignal("WorldEvent"):Connect(update)
	player:GetAttributeChangedSignal("World"):Connect(function()
		task.wait(0.5) -- once the character has arrived
		update()
	end)
	update()

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		if on == nil then
			return
		end
		chips[on].point(getSpot())
		elapsed += dt
		if elapsed >= 0.25 then
			elapsed = 0
			refresh()
		end
	end)
end

return WorldEventController
