--!strict
--[[
	SoundMix: the two volume settings.

	Every sound belongs to a group: Nature (wind, rain, birds, thunder) or
	Effects (everything else). New sounds land in Effects by themselves, so
	code that plays one doesn't need to do anything. A nature sound says so with
	`sound.SoundGroup = SoundMix.nature()`.

	A cutscene can hush the world, to make the moment after it hit harder. Its own
	sounds are in a third group (SoundMix.film()) that isn't hushed and follows the
	Effects setting.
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
local film = makeGroup("Film")

local effectsVolume, natureVolume = 1, 1 -- what the player has set
local hushed = 0

local function apply()
	effects.Volume = effectsVolume * (1 - hushed)
	nature.Volume = natureVolume * (1 - hushed)
	film.Volume = effectsVolume
end

function SoundMix.nature(): SoundGroup
	return nature
end

function SoundMix.film(): SoundGroup
	return film
end

-- How quiet the world is: 0 = as loud as ever, 1 = silent. Put it back to 0 afterward.
function SoundMix.hush(amount: number)
	if amount ~= hushed then
		hushed = amount
		apply()
	end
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
		effectsVolume = settings.Effects / Settings.STEPS
		natureVolume = settings.Nature / Settings.STEPS
		apply()
	end)
end

return SoundMix
