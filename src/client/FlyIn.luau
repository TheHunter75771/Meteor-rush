--!strict
--[[
	FlyIn: the see-through look of a bought piece while it flies into place.

	Only this device sees it: it uses LocalTransparencyModifier, so glass keeps
	its own look and nothing changes on the server.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local FlyIn = {}

-- How see-through a part is on its way: `t` goes from 0 (start) to 1 (in place).
-- It fades in as a ghost, stays a ghost while it flies, and turns solid as it lands.
function FlyIn.fade(t: number): number
	local tuning = Config.FlyIn
	local modifier
	if t < tuning.AppearBy then
		modifier = 1 - (1 - tuning.Ghost) * t / tuning.AppearBy
	elseif t < tuning.SolidFrom then
		modifier = tuning.Ghost
	else
		modifier = tuning.Ghost * (1 - (t - tuning.SolidFrom) / (1 - tuning.SolidFrom))
	end
	-- In steps, so a big piece doesn't change every part on every frame.
	return math.clamp(math.round(modifier * 25) / 25, 0, 1)
end

function FlyIn.show(part: BasePart, modifier: number)
	if part.LocalTransparencyModifier ~= modifier then
		part.LocalTransparencyModifier = modifier
	end
end

-- Screens and painted signs don't fade with their part, so they wait until it
-- is solid. Hides the one given, and returns a function that shows it again.
function FlyIn.holdBack(thing: Instance): (() -> ())?
	if thing:IsA("SurfaceGui") and thing.Enabled then
		thing.Enabled = false
		return function()
			thing.Enabled = true
		end
	elseif thing:IsA("Decal") then
		thing.LocalTransparencyModifier = 1
		return function()
			thing.LocalTransparencyModifier = 0
		end
	end
	return nil
end

return FlyIn
