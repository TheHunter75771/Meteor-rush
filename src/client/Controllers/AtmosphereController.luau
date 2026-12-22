--!strict
--[[
	AtmosphereController: small things that tie the weather to the place you are in.

	- Puddles grow on roads and flat trails while it rains and shrink as they dry.
	- Water runs off the edges of roofs, and keeps dripping for a while afterwards.
	- Strong wind drags low dust over the canyon and dry trails.
	- Sounds echo the way they would here: a steel hall, a canyon, a forest.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Planet = require(ReplicatedStorage.Shared.Planet)
local NatureController = require(script.Parent.NatureController)
local NatureMeshes = require(script.Parent.Parent.NatureMeshes)
local WeatherController = require(script.Parent.WeatherController)

local AtmosphereController = {}

local M = Enum.Material
local settings = Config.Atmosphere
local folder: Folder

local function hidden(name: string, size: Vector3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Parent = folder
	return part
end

-- Puddles -------------------------------------------------------------------------------

local GRID = 11 -- studs between places where a puddle may form
local PUDDLE_COLOR = Color3.fromRGB(48, 50, 48) -- dark: you look through the water at wet ground

type Puddle = {
	Part: BasePart?,
	Rim: BasePart?, -- the soaked ground around it
	Full: Vector3,
	RimFull: Vector3,
	Deep: number,
}

local puddles: { [string]: Puddle } = {}
local groundRay = RaycastParams.new()
groundRay.RespectCanCollide = true
local FLAT = math.cos(math.rad(2.5))

-- Looks for a flat bit of road or trail here. The same spot always gives the same puddle.
local function findPuddle(gridX: number, gridZ: number, eye: Vector3): Puddle
	local random = Random.new(gridX * 7919 + gridZ * 104729)
	local none: Puddle = { Part = nil, Rim = nil, Full = Vector3.zero, RimFull = Vector3.zero, Deep = 1 }
	if random:NextNumber() > settings.PuddleChance then
		return none
	end
	local x = (gridX + random:NextNumber(-0.35, 0.35)) * GRID
	local z = (gridZ + random:NextNumber(-0.35, 0.35)) * GRID
	local hit = Workspace:Raycast(Vector3.new(x, eye.Y + 70, z), Vector3.new(0, -160, 0), groundRay)
	if hit == nil or hit.Normal.Y < FLAT then
		return none
	end
	local bed = hit.Instance:GetAttribute("FloorSound") == "Stone" -- modeled stones lie on top of it
	local paved = bed or hit.Material == M.Cobblestone
	local trail = hit.Instance == Workspace.Terrain and (hit.Material == M.Ground or hit.Material == M.Mud)
	if not paved and not trail then
		return none
	end
	local scale = random:NextNumber(0.45, if paved then 0.95 else 1.3)
	-- Between paving stones the water stands just high enough to join up.
	local lift = if bed then 0.17 else 0.03
	local ground = CFrame.new(hit.Position + Vector3.yAxis * lift) * CFrame.Angles(0, random:NextNumber(0, 6.28), 0)
	local piece = "Puddle" .. random:NextInteger(1, 3)
	local narrow = random:NextNumber(0.62, 1) -- no two have the same shape
	local function layer(at: CFrame, size: number, color: Color3): BasePart?
		local water = NatureMeshes.place(folder, piece, at, size, color, M.SmoothPlastic)
		if water == nil then
			return nil -- not uploaded yet; plain round discs look worse than no puddles
		end
		water.Size *= Vector3.new(1, 1, narrow)
		water.Anchored = true
		water.CanCollide = false
		water.CanQuery = false
		water.CanTouch = false
		water.CastShadow = false
		water.Transparency = 1
		return water
	end
	local puddle = layer(ground, scale, PUDDLE_COLOR)
	if puddle == nil then
		return none
	end
	puddle.Reflectance = 0.2
	local rim: BasePart? = nil
	if trail then
		local soil = Workspace.Terrain:GetMaterialColor(hit.Material)
		rim = layer(ground - Vector3.yAxis * 0.02, scale * 1.3, soil:Lerp(Color3.new(), 0.55))
	end
	-- Shallow ones fill first and dry last.
	return {
		Part = puddle,
		Rim = rim,
		Full = puddle.Size,
		RimFull = if rim then rim.Size else Vector3.zero,
		Deep = random:NextNumber(0.2, 0.6),
	}
end

local function removePuddle(puddle: Puddle)
	if puddle.Part then
		puddle.Part:Destroy()
	end
	if puddle.Rim then
		puddle.Rim:Destroy()
	end
end

local function clearPuddles()
	for _, puddle in puddles do
		removePuddle(puddle)
	end
	table.clear(puddles)
end

local function updatePuddles(eye: Vector3)
	-- Snow lies over the puddles; they come back as it melts.
	local wet = WeatherController.wet() * (1 - math.clamp(WeatherController.snowCover() * 2 - 0.5, 0, 1))
	if wet < 0.15 or settings.PuddleChance <= 0 then
		if next(puddles) then
			clearPuddles()
		end
		return
	end
	local range = settings.PuddleRange * NatureController.quality()
	local steps = math.floor(range / GRID)
	local middleX, middleZ = math.round(eye.X / GRID), math.round(eye.Z / GRID)
	local looked = 0
	for x = middleX - steps, middleX + steps do
		for z = middleZ - steps, middleZ + steps do
			local key = x .. "," .. z
			if puddles[key] == nil and looked < 40 then -- a few at a time
				looked += 1
				puddles[key] = findPuddle(x, z, eye)
			end
		end
	end
	for key, puddle in puddles do
		local part = puddle.Part
		local where = string.split(key, ",")
		local gone =
			math.max(math.abs(tonumber(where[1]) :: number - middleX), math.abs(tonumber(where[2]) :: number - middleZ))
		if gone > steps + 2 then
			removePuddle(puddle)
			puddles[key] = nil
		elseif part then
			local fill = math.clamp((wet - puddle.Deep) / 0.35, 0, 1)
			local spread = Vector3.new(0.45 + 0.55 * fill, 1, 0.45 + 0.55 * fill)
			part.Transparency = 1 - 0.66 * math.min(1, fill * 2.5)
			part.Size = puddle.Full * spread
			local rim = puddle.Rim
			if rim then
				rim.Transparency = 1 - 0.5 * math.min(1, fill * 2.5)
				rim.Size = puddle.RimFull * spread
			end
		end
	end
end

-- Roof edges -----------------------------------------------------------------------------

type Nearby = { Roof: BasePart, Distance: number }
type Eave = { Part: Part, Drops: ParticleEmitter, Roof: BasePart? }
local eaves: { Eave } = {}
local EAVES = 10

local function makeEaves()
	for _ = 1, EAVES do
		local part = hidden("RoofDrips", Vector3.new(0.2, 0.2, 10))
		local drops = Instance.new("ParticleEmitter")
		drops.Texture = "rbxasset://textures/particles/SquareParticle.png"
		drops.Color = ColorSequence.new(Color3.fromRGB(208, 222, 234))
		drops.LightInfluence = 0.8
		drops.Size = NumberSequence.new(0.12)
		drops.Squash = NumberSequence.new(0.6, 2)
		drops.Transparency = NumberSequence.new(0.35)
		drops.Orientation = Enum.ParticleOrientation.VelocityParallel
		drops.EmissionDirection = Enum.NormalId.Bottom
		drops.SpreadAngle = Vector2.zero
		drops.Speed = NumberRange.new(0.5, 1.5)
		drops.Acceleration = Vector3.new(0, -70, 0)
		drops.Rate = 0
		drops.Enabled = false
		drops.Parent = part
		table.insert(eaves, { Part = part, Drops = drops, Roof = nil })
	end
end

local function updateEaves(eye: Vector3)
	-- A stream in heavy rain, slow drops once it has stopped or while snow melts on the roof.
	local thaw = if WeatherController.snowCover() > 0.03 and WeatherController.snow() < 0.05 then 0.1 else 0
	local flow = math.max(WeatherController.rain(), WeatherController.wet() ^ 2 * 0.12, thaw)
	if flow < 0.04 then
		for _, eave in eaves do
			eave.Drops.Enabled = false
		end
		return
	end
	local near: { Nearby } = {}
	for _, roof in CollectionService:GetTagged("DripRoof") do
		if roof:IsA("BasePart") then
			local distance = (roof.Position - eye).Magnitude
			if distance < 90 then
				table.insert(near, { Roof = roof, Distance = distance })
			end
		end
	end
	table.sort(near, function(a: Nearby, b: Nearby): boolean
		return a.Distance < b.Distance
	end)
	local allowed = math.ceil(EAVES * NatureController.quality())
	for i, eave in eaves do
		local pick = if i <= allowed then near[i] else nil
		eave.Drops.Enabled = pick ~= nil
		if pick == nil then
			eave.Roof = nil
			continue
		end
		local roof = pick.Roof
		if eave.Roof ~= roof then
			eave.Roof = roof
			-- The boards slope along X, so the lower end is where the water leaves.
			local out = if roof.CFrame.RightVector.Y < 0 then 1 else -1
			local edge = (roof.CFrame * CFrame.new(out * roof.Size.X / 2, -roof.Size.Y / 2, 0)).Position
			local along = roof.CFrame.LookVector
			eave.Part.Size = Vector3.new(0.2, 0.2, roof.Size.Z)
			eave.Part.CFrame = CFrame.lookAt(edge, edge + along)
			local hit = Workspace:Raycast(edge - Vector3.yAxis * 0.5, Vector3.new(0, -60, 0), groundRay)
			local height = if hit then hit.Distance else 12
			local fall = math.sqrt(2 * height / 70)
			eave.Drops.Lifetime = NumberRange.new(fall * 0.95, fall)
		end
		eave.Drops.Rate = roof.Size.Z * 2.6 * flow
	end
end

-- Dust -------------------------------------------------------------------------------------

local dustPart: Part
local dust: ParticleEmitter

local function makeDust()
	dustPart = hidden("BlowingDust", Vector3.new(130, 2, 130))
	dust = Instance.new("ParticleEmitter")
	dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
	dust.Color = ColorSequence.new(Color3.fromRGB(206, 164, 118))
	dust.LightInfluence = 1
	dust.Size = NumberSequence.new(5, 17)
	dust.Squash = NumberSequence.new(-0.9) -- wide and low
	dust.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.25, 0.86),
		NumberSequenceKeypoint.new(0.6, 0.9),
		NumberSequenceKeypoint.new(1, 1),
	})
	dust.Rotation = NumberRange.new(-8, 8)
	dust.Lifetime = NumberRange.new(2.5, 4)
	dust.Speed = NumberRange.new(0, 1)
	dust.Rate = 0
	dust.Enabled = false
	dust.Parent = dustPart
end

local function updateDust(eye: Vector3, region: string)
	local blow = math.clamp((WeatherController.gust() - 0.55) / 0.5, 0, 1)
	-- Wet or snowed-in dust stays down.
	local dry = 1 - math.clamp((WeatherController.wet() + WeatherController.snowCover()) * 4, 0, 1)
	local power = if region == "Canyon" then blow * dry * NatureController.quality() else 0
	dust.Enabled = power > 0.02
	if not dust.Enabled then
		return
	end
	local direction = WeatherController.windDirection()
	local hit = Workspace:Raycast(eye, Vector3.new(0, -90, 0), groundRay)
	local ground = if hit then hit.Position.Y else eye.Y - 8
	dustPart.CFrame = CFrame.new(eye.X - direction.X * 30, ground + 2, eye.Z - direction.Z * 30)
	dust.Acceleration = direction * 12 * WeatherController.gust()
	dust.Rate = settings.Dust * power
end

-- Echo --------------------------------------------------------------------------------------

local echoWanted = Enum.ReverbType.NoReverb
local echoFor = 0

local function updateEcho(eye: Vector3, region: string, step: number)
	local echo = Enum.ReverbType.NoReverb
	if WeatherController.inside() > 0.5 then
		local hit = Workspace:Raycast(eye, Vector3.new(0, 80, 0), groundRay)
		local high = hit ~= nil and hit.Distance > 14
		echo = if high then settings.Echo.Hall else settings.Echo.Room
	else
		echo = settings.Echo[region] or echo
	end
	-- Wait a moment, so walking along a border doesn't flip it back and forth.
	if echo ~= echoWanted then
		echoWanted = echo
		echoFor = 0
	end
	echoFor += step
	if echoFor > 0.8 and SoundService.AmbientReverb ~= echo then
		SoundService.AmbientReverb = echo
	end
end

function AtmosphereController.init()
	if Config.Map.World ~= "Earth" then
		return
	end
	folder = Instance.new("Folder")
	folder.Name = "Atmosphere"
	folder.Parent = Workspace
	makeEaves()
	makeDust()

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		local camera = Workspace.CurrentCamera
		if elapsed < 0.4 or camera == nil then
			return
		end
		local eye = camera.CFrame.Position
		local region = if Planet.isAt(eye) then "Planet" else NatureController.regionAt(eye)
		updatePuddles(eye)
		updateEaves(eye)
		updateDust(eye, region)
		updateEcho(eye, region, elapsed)
		elapsed = 0
	end)
end

return AtmosphereController
