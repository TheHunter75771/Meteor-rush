--!strict
--[[
	BuySound: what you hear when you buy something.

	- bought(): two bright coin notes, for every purchase in a shop or on a button.
	- landed(): a soft knock where a new piece of a refinery or rocket sets down.

	Both are our own sounds in World.ogg (see WorldSound). Until the newest file
	is uploaded, quiet built-in sounds stand in.
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local WorldSound = require(script.Parent.WorldSound)

local BuySound = {}

local coins: Sound? = nil

function BuySound.bought()
	local volume = Config.PurchaseSounds.Volume
	if WorldSound.has("Buy") then
		local sound = coins or WorldSound.create(SoundService, 10, 100)
		coins = sound
		WorldSound.play(sound, "Buy", volume, 1)
		return
	end
	-- Two quick ticks, the second one higher.
	for i, speed in { 1.3, 1.75 } do
		task.delay((i - 1) * 0.09, function()
			local tick = Instance.new("Sound")
			tick.SoundId = Config.Sounds.Purchase
			tick.Volume = volume
			tick.PlaybackSpeed = speed
			tick.Parent = SoundService
			tick:Play()
			Debris:AddItem(tick, 2)
		end)
	end
end

-- `range` is how far away it can be heard, in studs.
function BuySound.landed(position: Vector3, range: number)
	local volume = Config.PurchaseSounds.LandVolume
	local spot = Instance.new("Attachment")
	spot.WorldPosition = position
	spot.Parent = Workspace.Terrain
	local sound = WorldSound.create(spot, 25, range)
	if WorldSound.has("Place") then
		WorldSound.play(sound, "Place", volume, 0.95 + math.random() * 0.1)
	else
		sound.PlaybackRegionsEnabled = false
		sound.SoundId = Config.Sounds.BuildThud
		sound.PlaybackSpeed = 0.7
		sound.Volume = volume
		sound:Play()
	end
	Debris:AddItem(spot, 5)
end

return BuySound
