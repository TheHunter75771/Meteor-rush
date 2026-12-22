--!strict
--[[
	WorldSound: plays the game's own sounds (footsteps, thunder, the launch).

	They all sit in one file, meshes/sounds/World.ogg, made by
	scripts/make-sounds.py. upload-meshes.cmd uploads it. Until that has
	happened, or while Roblox is still reviewing it, ready() is false and the
	callers use a built-in Roblox sound instead.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local MeshUploads = require(ReplicatedStorage.Shared.MeshUploads)
local Regions = require(ReplicatedStorage.Shared.SoundRegions)

local WorldSound = {}

-- Only the uploader writes MeshUploads, so the table is missing before the first upload.
local uploads: { [string]: string } = (MeshUploads :: any).Sound or {}
local assetId: string? = uploads.World and "rbxassetid://" .. uploads.World

local probe: Sound? = nil
local lastPicked: { [string]: number } = {}

function WorldSound.init()
	if assetId == nil or probe ~= nil then
		return
	end
	-- One silent copy starts the download and tells when it is done.
	local sound = Instance.new("Sound")
	sound.Name = "WorldSounds"
	sound.SoundId = assetId
	sound.Volume = 0
	sound.Parent = SoundService
	probe = sound
end

function WorldSound.ready(): boolean
	return probe ~= nil and probe.IsLoaded and probe.TimeLength > 0
end

-- Whether the uploaded file has this sound. An older upload lacks the newest ones.
function WorldSound.has(name: string): boolean
	local versions = Regions[name]
	return versions ~= nil
		and probe ~= nil
		and WorldSound.ready()
		and probe.TimeLength >= versions[#versions].Max - 0.05
end

-- A sound that plays pieces of the file. Give it to play() again and again.
function WorldSound.create(parent: Instance, near: number, far: number): Sound
	local sound = Instance.new("Sound")
	sound.Name = "WorldSound"
	sound.SoundId = assetId or ""
	sound.PlaybackRegionsEnabled = true
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = near
	sound.RollOffMaxDistance = far
	sound.Parent = parent
	return sound
end

-- Plays a whole built-in sound on a sound from create(), until ours is uploaded.
function WorldSound.playPlain(sound: Sound, id: string, volume: number, speed: number)
	sound.PlaybackRegionsEnabled = false
	sound.SoundId = id
	sound.PlaybackSpeed = speed
	sound.Volume = volume
	sound:Play()
end

-- Plays one version of a sound, never the same version twice in a row.
function WorldSound.play(sound: Sound, name: string, volume: number, speed: number)
	local versions = Regions[name]
	if versions == nil then
		return
	end
	local pick = math.random(#versions)
	if pick == lastPicked[name] then
		pick = pick % #versions + 1
	end
	lastPicked[name] = pick
	if not sound.PlaybackRegionsEnabled then -- it stood in with a built-in sound before
		sound.PlaybackRegionsEnabled = true
		sound.SoundId = assetId or ""
	end
	sound.PlaybackRegion = versions[pick]
	sound.PlaybackSpeed = speed
	sound.Volume = volume
	sound:Play()
end

return WorldSound
