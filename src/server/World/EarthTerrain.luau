--!strict
--[[
	EarthTerrain: turns the EarthShape plan into Roblox Terrain (ground, water,
	mountains, the canyon arch).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local EarthShape = require(script.Parent.EarthShape)
local WorldParts = require(script.Parent.WorldParts)

local EarthTerrain = {}

local terrain = Workspace.Terrain

local BOTTOM = -32 -- how deep the ground goes (deeper than any meteor crater)
local CHUNK = 64 -- cells written at once
local BREATH = 0.1 -- seconds of work between pauses

local G = EarthShape.Ground
local MATERIALS: { [number]: Enum.Material } = {
	[G.Grass] = Enum.Material.Grass,
	[G.LeafyGrass] = Enum.Material.LeafyGrass,
	[G.Dirt] = Enum.Material.Mud,
	[G.Sand] = Enum.Material.Sand,
	[G.Sandstone] = Enum.Material.Sandstone,
	[G.Rock] = Enum.Material.Rock,
	[G.Snow] = Enum.Material.Snow,
	[G.Mud] = Enum.Material.Mud,
	[G.Scorched] = Enum.Material.Basalt,
	[G.Trail] = Enum.Material.Ground,
	[G.Limestone] = Enum.Material.Limestone,
	[G.Cobble] = Enum.Material.Cobblestone,
}

local function setColors()
	terrain:SetMaterialColor(Enum.Material.Grass, Color3.fromRGB(98, 118, 60))
	terrain:SetMaterialColor(Enum.Material.LeafyGrass, Color3.fromRGB(78, 99, 50))
	terrain:SetMaterialColor(Enum.Material.Ground, Color3.fromRGB(134, 110, 82))
	terrain:SetMaterialColor(Enum.Material.Mud, Color3.fromRGB(90, 74, 56))
	terrain:SetMaterialColor(Enum.Material.Rock, Color3.fromRGB(150, 148, 144)) -- Studio shows it at about half this
	terrain:SetMaterialColor(Enum.Material.Sand, Color3.fromRGB(184, 162, 124))
	terrain:SetMaterialColor(Enum.Material.Sandstone, Color3.fromRGB(172, 108, 76))
	terrain:SetMaterialColor(Enum.Material.Limestone, Color3.fromRGB(196, 158, 124))
	terrain:SetMaterialColor(Enum.Material.Snow, Color3.fromRGB(235, 240, 248))
	terrain:SetMaterialColor(Enum.Material.Basalt, Color3.fromRGB(62, 56, 58))
	terrain:SetMaterialColor(Enum.Material.CrackedLava, Color3.fromRGB(60, 35, 35))
	terrain:SetMaterialColor(Enum.Material.Pavement, Color3.fromRGB(150, 148, 140))
	-- Blades of grass (Terrain.Decoration and GrassLength) are set in
	-- default.project.json, because game scripts aren't allowed to change them.
	-- Clients change these with the light and the weather (WaterController).
	terrain.WaterColor = Config.Water.DayColor
	terrain.WaterTransparency = Config.Water.Clearness
	terrain.WaterReflectance = Config.Water.Shine
	terrain.WaterWaveSize = Config.Water.CalmWaves
	terrain.WaterWaveSpeed = Config.Water.WaveSpeed
end

-- Canyon cliffs are built up in bands of lighter and darker stone, like real ones.
-- The bands dip and wander a little, so they never look like ruled lines.
local function cliffLayer(cx: number, cz: number, y: number): Enum.Material
	if y < 4 then
		return Enum.Material.Sandstone
	end
	local wander = math.noise(cx / 22, cz / 22, 4.7) * 9
	return if (y + wander) % 17 < 5 then Enum.Material.Limestone else Enum.Material.Sandstone
end

-- Writes one square of the map, x0..x1 by z0..z1 in cells.
local function writeChunk(x0: number, x1: number, z0: number, z1: number)
	local cell = EarthShape.CELL
	local waterLevel = EarthShape.WATER_LEVEL
	local top = 0
	for cx = x0, x1 do
		for cz = z0, z1 do
			top = math.max(top, (EarthShape.cell(cx, cz)))
		end
	end
	local layers = math.ceil((top + cell - BOTTOM) / cell)
	local solids: { { { Enum.Material } } } = {}
	local solidAmounts: { { { number } } } = {}
	local liquidAmounts: { { { number } } } = {}
	for cx = x0, x1 do
		-- One table per layer, then per z.
		local matsX: { { Enum.Material } } = {}
		local solidX: { { number } } = {}
		local liquidX: { { number } } = {}
		local depth = z1 - z0 + 1
		for y = 1, layers do
			matsX[y] = table.create(depth, Enum.Material.Air)
			solidX[y] = table.create(depth, 0)
			liquidX[y] = table.create(depth, 0)
		end
		for cz = z0, z1 do
			local height, code, wet = EarthShape.cell(cx, cz)
			local material = MATERIALS[code]
			local z = cz - z0 + 1
			for y = 1, layers do
				local floor = BOTTOM + (y - 1) * cell
				local solid = math.clamp((height - floor) / cell, 0, 1)
				if solid > 0 then
					matsX[y][z] = if code == G.Sandstone then cliffLayer(cx, cz, floor) else material
					solidX[y][z] = solid
				end
				if wet and solid < 1 then
					liquidX[y][z] = math.clamp((waterLevel - floor) / cell, 0, 1)
				end
				if solid < 1 and floor + cell > math.max(height, waterLevel) then
					break
				end
			end
		end
		table.insert(solids, matsX)
		table.insert(solidAmounts, solidX)
		table.insert(liquidAmounts, liquidX)
	end
	local origin = EarthShape.ORIGIN
	local region = Region3.new(
		Vector3.new(origin + x0 * cell, BOTTOM, origin + z0 * cell),
		Vector3.new(origin + (x1 + 1) * cell, BOTTOM + layers * cell, origin + (z1 + 1) * cell)
	)
	terrain:WriteVoxelChannels(region, cell, {
		SolidMaterial = solids,
		SolidOccupancy = solidAmounts,
		LiquidOccupancy = liquidAmounts,
	})
end

-- A natural rock arch over the canyon trail.
local function buildArch()
	local spot = EarthShape.Sites.Arch.Spot
	local ground = WorldParts.groundAt(spot.x, spot.z)
	local outward = Vector3.new(spot.x, 0, spot.z).Unit
	local across = Vector3.new(-outward.Z, 0, outward.X)
	for i = 0, 20 do
		local a = i / 20 * math.pi
		local thickness = 6 + 3.5 * math.abs(math.cos(a)) + math.noise(i * 0.7, 3.1) * 2
		terrain:FillBall(
			ground
				+ across * math.cos(a) * 25
				+ Vector3.yAxis * (math.sin(a) * 30 - 3)
				+ outward * math.noise(i * 0.4, 9.7) * 5,
			thickness,
			if i % 5 == 2 then Enum.Material.Limestone else Enum.Material.Sandstone
		)
	end
end

function EarthTerrain.build()
	terrain:Clear()
	setColors()
	local started = os.clock()
	local last = EarthShape.CELLS - 1
	for x0 = 0, last, CHUNK do
		for z0 = 0, last, CHUNK do
			writeChunk(x0, math.min(last, x0 + CHUNK - 1), z0, math.min(last, z0 + CHUNK - 1))
			-- Take a breath often. The 3D pieces load meanwhile, and the next ones are only
			-- asked for when this pauses. It also keeps slow computers from timing out.
			if os.clock() - started > BREATH then
				task.wait()
				started = os.clock()
			end
		end
	end
	buildArch()
end

return EarthTerrain
