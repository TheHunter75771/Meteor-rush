--!strict
--[[
	BuySound: what you hear when you buy something.

	- bought(): two bright coin notes, for every purchase in a shop or on a button. Call it
	  after the server said yes.
	- landed(): a soft knock where a new piece of a refinery or rocket sets down.

	Both are our own sounds in World.ogg (see WorldSound). Until the newest file
	is uploaded, quiet built-in sounds stand in.
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local UiSound = require(script.Parent.UiSound)
local WorldSound = require(script.Parent.WorldSound)

local BuySound = {}

function BuySound.bought()
	UiSound.play("Buy")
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
		WorldSound.playPlain(sound, Config.Sounds.BuildThud, volume, 0.7)
	end
	Debris:AddItem(spot, 5)
end

return BuySound
