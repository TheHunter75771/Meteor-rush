--!strict
--[[
	PromptLock: turns every "press F" prompt off while a screen needs the
	player's attention, such as a shop or a talk window.

	Several screens can ask at once. Prompts come back when the last one lets go,
	so use this instead of setting ProximityPromptService.Enabled yourself.
]]

local ProximityPromptService = game:GetService("ProximityPromptService")

local PromptLock = {}

local owners: { [string]: boolean } = {}

function PromptLock.set(owner: string, locked: boolean)
	owners[owner] = if locked then true else nil
	ProximityPromptService.Enabled = next(owners) == nil
end

return PromptLock
