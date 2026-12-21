--!strict
--[[
	SoundMix: the two volume settings.

	Every sound belongs to a group: Nature (wind, rain, birds, thunder) or
	Effects (everything else). New sounds land in Effects by themselves, so
	code that plays one doesn't need to do anything. A nature sound says so with
	`sound.SoundGroup = SoundMix.nature()`.
]]

local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Settings = require(game:GetService("ReplicatedStorage").Shared.Settings)
local Options = require(script.Parent.Options)

local SoundMix = {}

local function makeGroup(name: string): SoundGroup
	local group = Instance.new("SoundGroup")
	group.Name = name
	group.Volume = 1
	group.Parent = SoundService
	return group
end

local effects = makeGroup("Effects")
local nature = makeGroup("Nature")

function SoundMix.nature(): SoundGroup
	return nature
end

local function sort(thing: Instance)
	if thing:IsA("Sound") and thing.SoundGroup == nil then
		thing.SoundGroup = effects
	end
end

function SoundMix.init()
	for _, place in { Workspace, SoundService } :: { Instance } do
		place.DescendantAdded:Connect(sort)
		for _, thing in place:GetDescendants() do
			sort(thing)
		end
	end
	Options.onChanged(function(settings)
		effects.Volume = settings.Effects / Settings.STEPS
		nature.Volume = settings.Nature / Settings.STEPS
	end)
end

return SoundMix
