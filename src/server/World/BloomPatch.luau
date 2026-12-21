--!strict
--[[
	BloomPatch: what grows around the crystals of a canyon bloom.

	A great cluster in the middle, glowing veins that run out from it over the
	ground, little crystals and shining flowers. None of it can be gathered; it
	makes the place easy to find and worth the walk. BloomService says where, and
	the client lets light rise from the middle (see BloomController).
]]

local CollectionService = game:GetService("CollectionService")

local EarthDecor = require(script.Parent.EarthDecor)
local NatureKit = require(script.Parent.NatureKit)
local WorldParts = require(script.Parent.WorldParts)

local BloomPatch = {}

local M = Enum.Material
local GLOWS = {
	Color3.fromRGB(70, 200, 255),
	Color3.fromRGB(150, 90, 255),
	Color3.fromRGB(255, 90, 200),
	Color3.fromRGB(70, 255, 190),
}
local STEM = Color3.fromRGB(58, 96, 104)
local VEINS, STEPS = 7, 11 -- veins, and pieces in each
local FLOWERS, SPROUTS = 24, 26

type Ground = (x: number, z: number) -> Vector3
type IsFree = (x: number, z: number, room: number) -> boolean

local function polar(middle: Vector3, angle: number, away: number): (number, number)
	return middle.X + math.cos(angle) * away, middle.Z + math.sin(angle) * away
end

-- A flat piece of glowing ground between two points.
local function vein(parent: Instance, from: Vector3, to: Vector3, width: number, color: Color3)
	local along = to - from
	local strip = WorldParts.detail(
		parent,
		"BloomVein",
		Vector3.new(width, 0.16, along.Magnitude + width * 0.6),
		CFrame.lookAt(from + along / 2, to),
		color,
		M.Neon
	)
	strip.Transparency = 0.1
end

-- A little crystal that pushes out of the ground at a slant.
local function sprout(parent: Instance, random: Random, ground: Vector3, color: Color3, scale: number)
	local at = CFrame.new(ground)
		* CFrame.Angles(0, random:NextNumber(0, 6.28), 0)
		* CFrame.Angles(random:NextNumber(-0.3, 0.3), 0, random:NextNumber(-0.3, 0.3))
	local shade = color:Lerp(Color3.new(), 0.1)
	local look = if random:NextNumber() < 0.4 then M.Neon else M.Glass
	NatureKit.place(parent, "Crystal" .. random:NextInteger(1, 2), at, Vector3.one * scale, shade, look)
end

function BloomPatch.build(parent: Instance, middle: Vector3, reach: number, groundAt: Ground, isFree: IsFree)
	local random = Random.new()

	-- The great cluster, with four smaller ones leaning on it.
	EarthDecor.crystals(parent, random, middle - Vector3.new(0, 0.6, 0), 2.7, true)
	for k = 0, 3 do
		local x, z = polar(middle, k * 1.6 + 0.4, 5.6)
		EarthDecor.crystals(parent, random, groundAt(x, z) - Vector3.new(0, 0.4, 0), random:NextNumber(0.9, 1.4), false)
	end
	NatureKit.solid(parent, Vector3.new(6, 9, 6), CFrame.new(middle + Vector3.new(0, 4, 0)))
	local heart = WorldParts.detail(
		parent,
		"BloomHeart",
		Vector3.new(26, 1, 26),
		CFrame.new(middle + Vector3.new(0, 1.5, 0)),
		GLOWS[2],
		M.SmoothPlastic,
		{ Transparency = 1 }
	)
	CollectionService:AddTag(heart, "BloomHeart")

	-- Veins of light, crooked and thinner the farther out they get.
	for i = 1, VEINS do
		local angle = (i + random:NextNumber(-0.25, 0.25)) / VEINS * math.pi * 2
		local last = middle
		for step = 1, STEPS do
			-- Crooked, but not so much that far steps jump sideways.
			angle += random:NextNumber(-0.2, 0.2) * 3 / (step + 2)
			local x, z = polar(middle, angle, 3 + step * 2.9)
			if not isFree(x, z, 1.5) then
				break
			end
			local point = groundAt(x, z)
			local color = GLOWS[i % #GLOWS + 1]
			vein(parent, last, point, 0.3 - step * 0.02, color)
			if step % 4 == 0 then
				-- A side branch.
				local bx, bz = polar(point, angle + (if (i + step // 4) % 2 == 0 then 0.8 else -0.8), 3.4)
				if isFree(bx, bz, 1.5) then
					vein(parent, point, groundAt(bx, bz), 0.1, color)
				end
			end
			if step > 1 then
				sprout(parent, random, point, color, random:NextNumber(0.16, 0.34))
			end
			last = point
		end
	end

	-- Shining flowers and small crystals, thickest near the middle.
	for i = 1, FLOWERS + SPROUTS do
		local away = 6 + random:NextNumber() ^ 1.5 * (reach * 0.75 - 6)
		local x, z = polar(middle, random:NextNumber(0, math.pi * 2), away)
		if not isFree(x, z, 2.5) then
			continue
		end
		local at = CFrame.new(groundAt(x, z)) * CFrame.Angles(0, random:NextNumber(0, 6.28), 0)
		local glow = GLOWS[random:NextInteger(1, #GLOWS)]
		if i <= FLOWERS then
			local kind = if i % 2 == 0 then "Daisy" else "Poppy"
			local size = Vector3.new(1.05, 0.8, 1.05) * random:NextNumber(0.9, 1.3)
			NatureKit.place(parent, kind .. "Stems", at, size, STEM, M.Grass)
			NatureKit.place(parent, kind .. "Petals", at, size, glow, M.Neon)
			NatureKit.place(parent, kind .. "Hearts", at, size, Color3.new(1, 1, 1), M.Neon)
		else
			sprout(parent, random, at.Position, glow, random:NextNumber(0.2, 0.42))
		end
	end
end

return BloomPatch
