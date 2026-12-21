--!strict
--[[
	Options: the settings this player has chosen, for any client code to read.

	SettingsController shows and saves them. Heavy effects ask Options.quality(),
	or NatureController.quality(), how much they may draw.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Settings = require(ReplicatedStorage.Shared.Settings)

local Options = {}

local current = Settings.defaults()
local listeners: { (Settings.Settings) -> () } = {}

function Options.get(): Settings.Settings
	return current
end

function Options.set(settings: Settings.Settings)
	current = settings
	for _, listener in listeners do
		task.spawn(listener, settings)
	end
end

-- Runs `listener` now and after every change.
function Options.onChanged(listener: (Settings.Settings) -> ())
	table.insert(listeners, listener)
	task.spawn(listener, current)
end

-- How much to draw, 0 to 1. `measured` is what this device seems to manage; it
-- only counts while graphics is on Auto.
function Options.quality(measured: number?): number
	if current.Graphics == "Low" then
		return Config.Settings.LowQuality
	elseif current.Graphics == "Full" then
		return 1
	end
	return measured or 1
end

return Options
