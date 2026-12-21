--!strict
--[[
	PlanetTerrain: turns the PlanetShape plan into Roblox Terrain.

	A terrain material has one color for the whole map, so the planet only uses
	materials that Earth doesn't. It never clears the terrain: Earth is there too.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local PlanetShape = require(script.Parent.PlanetShape)

local PlanetTerrain = {}

local terrain = Workspace.Terrain
local settings = Config.Planet

local CELL = 4
local CHUNK = 24 -- cells written at once: small, so one doesn't make the server stutter
local THICK = 44 -- studs of ground under the flat level, deeper than any crater

local M = Enum.Material
local MATERIALS: { [PlanetShape.Ground]: Enum.Material } = {
	Dust = M.Slate,
	Dark = M.Asphalt,
	Pale = M.Salt,
	Ice = M.Glacier,
	Moss = M.Concrete,
	Coral = M.Ice,
	Paving = M.Brick,
}
-- What a fresh crater is lined with, for MeteorService.
PlanetTerrain.Scorched = M.Asphalt
PlanetTerrain.Molten = M.Glacier

local function setColors()
	terrain:SetMaterialColor(M.Slate, Color3.fromRGB(112, 80, 148))
	terrain:SetMaterialColor(M.Asphalt, Color3.fromRGB(66, 48, 94))
	terrain:SetMaterialColor(M.Salt, Color3.fromRGB(164, 132, 192))
	terrain:SetMaterialColor(M.Glacier, Color3.fromRGB(86, 206, 214))
	terrain:SetMaterialColor(M.Concrete, Color3.fromRGB(44, 122, 128))
	terrain:SetMaterialColor(M.Ice, Color3.fromRGB(206, 122, 168))
	terrain:SetMaterialColor(M.Brick, Color3.fromRGB(126, 112, 150))
end

-- Writes one square, x0..x1 by z0..z1 in cells from the corner.
local function writeChunk(corner: Vector3, x0: number, x1: number, z0: number, z1: number)
	local wide, deep = x1 - x0 + 1, z1 - z0 + 1
	local heights: { { number } } = {}
	local grounds: { { Enum.Material } } = {}
	local top = 0
	local half = PlanetShape.REACH
	for x = 1, wide do
		local heightsX: { number } = {}
		local groundsX: { Enum.Material } = {}
		for z = 1, deep do
			local px, pz = (x0 + x - 0.5) * CELL - half, (z0 + z - 0.5) * CELL - half
			local height, ground = PlanetShape.at(px, pz)
			-- Round, not square: nothing outside the ring of mountains.
			height = if px * px + pz * pz > half * half then -1 else math.max(CELL, THICK + height)
			heightsX[z] = height
			groundsX[z] = MATERIALS[ground]
			top = math.max(top, height)
		end
		heights[x], grounds[x] = heightsX, groundsX
	end
	local layers = math.ceil(top / CELL)
	if layers == 0 then
		return
	end
	local materials: { { { Enum.Material } } } = {}
	local amounts: { { { number } } } = {}
	for x = 1, wide do
		local matsX: { { Enum.Material } } = {}
		local amountsX: { { number } } = {}
		for y = 1, layers do
			local matsY: { Enum.Material } = {}
			local amountsY: { number } = {}
			for z = 1, deep do
				local solid = math.clamp((heights[x][z] - (y - 1) * CELL) / CELL, 0, 1)
				matsY[z] = if solid > 0 then grounds[x][z] else M.Air
				amountsY[z] = solid
			end
			matsX[y], amountsX[y] = matsY, amountsY
		end
		materials[x], amounts[x] = matsX, amountsX
	end
	local low = corner + Vector3.new(x0 * CELL, 0, z0 * CELL)
	terrain:WriteVoxels(
		Region3.new(low, low + Vector3.new(wide * CELL, layers * CELL, deep * CELL)),
		CELL,
		materials,
		amounts
	)
end

function PlanetTerrain.build()
	setColors()
	local half = PlanetShape.REACH
	local corner = settings.Center + Vector3.new(-half, settings.Ground - THICK, -half)
	-- Terrain is written in blocks of 4 studs, so the planet has to line up with them.
	corner = Vector3.new(
		math.round(corner.X / CELL) * CELL,
		math.round(corner.Y / CELL) * CELL,
		math.round(corner.Z / CELL) * CELL
	)
	local last = math.ceil(half * 2 / CELL) - 1
	local started = os.clock()
	for x0 = 0, last, CHUNK do
		for z0 = 0, last, CHUNK do
			writeChunk(corner, x0, math.min(last, x0 + CHUNK - 1), z0, math.min(last, z0 + CHUNK - 1))
			if os.clock() - started > 0.05 then
				task.wait() -- players are already on Earth while this runs
				started = os.clock()
			end
		end
	end
end

return PlanetTerrain
