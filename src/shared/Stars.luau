--!strict
--[[
	Stars: where the big bright stars are in the sky. Server and clients build
	the same list, so when the server says "this meteor falls from star 12",
	everyone sees it leave that star.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

export type Star = { Direction: Vector3, Size: number, Color: Color3 }

local Stars = {}

local COLORS = {
	Color3.fromRGB(255, 255, 255),
	Color3.fromRGB(200, 222, 255),
	Color3.fromRGB(170, 205, 255),
	Color3.fromRGB(255, 236, 196),
	Color3.fromRGB(255, 208, 170),
}

local list: { Star } = {}
do
	local random = Random.new(Config.Decor.Seed)
	for _ = 1, math.max(1, Config.Stars.Count) do
		-- High enough to clear the mountains, spread evenly over the sky.
		local y = random:NextNumber(math.sin(math.rad(24)), 0.97)
		local flat = math.sqrt(1 - y * y)
		local angle = random:NextNumber(0, math.pi * 2)
		-- Mostly small, a few really bright ones.
		local size = 0.55 + random:NextNumber() ^ 3 * 1.3
		table.insert(list, {
			Direction = Vector3.new(math.cos(angle) * flat, y, math.sin(angle) * flat),
			Size = Config.Stars.Size * size,
			Color = COLORS[random:NextInteger(1, #COLORS)],
		})
	end
end

function Stars.count(): number
	return #list
end

function Stars.get(index: number): Star
	return list[math.clamp(index, 1, #list)]
end

-- Unit vector from anyone on the ground towards the star.
function Stars.direction(index: number): Vector3
	return Stars.get(index).Direction
end

return Stars
