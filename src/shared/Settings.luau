--!strict
--[[
	Settings: what a player can change in the settings menu, and which values count.

	Used by the client (Options, SettingsController) and by the server, which checks
	everything a client sends before saving it (SettingsService). Settings belong
	to the player, not to a save slot.
]]

local Config = require(script.Parent.Config)

export type Graphics = "Auto" | "Low" | "Full"
export type UiSize = "Small" | "Normal" | "Big"
export type Settings = {
	Effects: number, -- loudness of game sounds, 0 to STEPS
	Nature: number, -- loudness of wind, rain, birds and thunder, 0 to STEPS
	Graphics: Graphics,
	UiSize: UiSize,
}

local Settings = {}

Settings.STEPS = 10

function Settings.defaults(): Settings
	return table.clone(Config.Settings.Defaults) :: any
end

local function loudness(value: unknown, fallback: number): number
	if typeof(value) ~= "number" or value ~= value then
		return fallback
	end
	return math.clamp(math.round(value), 0, Settings.STEPS)
end

-- Turns anything into settings that are safe to use. Whatever is missing or
-- wrong becomes the normal value.
function Settings.clean(raw: unknown): Settings
	local clean = Settings.defaults()
	if typeof(raw) ~= "table" then
		return clean
	end
	local values = raw :: { [any]: unknown }
	clean.Effects = loudness(values.Effects, clean.Effects)
	clean.Nature = loudness(values.Nature, clean.Nature)
	local graphics, size = values.Graphics, values.UiSize
	if graphics == "Auto" or graphics == "Low" or graphics == "Full" then
		clean.Graphics = graphics :: Graphics
	end
	if size == "Small" or size == "Normal" or size == "Big" then
		clean.UiSize = size :: UiSize
	end
	return clean
end

return Settings
