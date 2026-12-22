--!strict
--[[
	StormController: what comes with heavy rain, and what it leaves behind.

	- Lightning: a branching bolt far off, a soft flash, and thunder that arrives
	  later the farther away it struck, as it does in real life.
	- Lightning that hits the land: the server picks what it hits (StormService).
	- Grey veils of rain in the distance during a downpour.
	- Ground that turns darker when wet and dries again slowly.
	- A rainbow, when the sun is low and comes out while the air is still wet. It
	  always stands opposite the sun, red on the outside.
]]

local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Planet = require(ReplicatedStorage.Shared.Planet)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local WeatherController = require(script.Parent.WeatherController)
local SoundMix = require(script.Parent.Parent.SoundMix)
local WorldSound = require(script.Parent.Parent.WorldSound)

local StormController = {}

local settings = Config.Weather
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

-- Lightning --------------------------------------------------------------------------------

local SOUND_SPEED = 1225 -- studs per second: 343 m/s, with a stud of 0.28 m
local CLOUD_BASE = 560
local BOLT_COLOR = Color3.fromRGB(226, 232, 255)

local flash: ColorCorrectionEffect
local thunder: { Sound } = {}
local thunderAt = 0

local function segment(parent: Instance, a: Vector3, b: Vector3, width: number)
	local part = Instance.new("Part")
	part.Name = "Bolt"
	part.Material = Enum.Material.Neon
	part.Color = BOLT_COLOR
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Size = Vector3.new(width, width, (b - a).Magnitude + width * 0.5)
	part.CFrame = CFrame.lookAt((a + b) / 2, b)
	part.Parent = parent
end

-- A jagged line from a to b. Side branches run out and stop in the air.
local function bolt(parent: Instance, random: Random, a: Vector3, b: Vector3, width: number, branches: number)
	local pieces = math.max(4, math.floor((b - a).Magnitude / 34))
	local reach = (b - a).Magnitude * 0.055
	local last = a
	for i = 1, pieces do
		local point = a:Lerp(b, i / pieces)
		if i < pieces then
			point += Vector3.new(
				random:NextNumber(-reach, reach),
				random:NextNumber(-8, 8),
				random:NextNumber(-reach, reach)
			)
		end
		segment(parent, last, point, width * (1 - 0.35 * i / pieces))
		if branches > 0 and i > 2 and i < pieces - 2 and random:NextNumber() < branches / pieces then
			local out = Vector3.new(random:NextNumber(-1, 1), 0, random:NextNumber(-1, 1)) * 130
			local tip = point:Lerp(b, random:NextNumber(0.3, 0.6)) + out
			bolt(parent, random, point, tip, width * 0.45, 0)
		end
		last = point
	end
end

local function flicker(strength: number)
	local power = settings.LightningFlash * strength
	-- One bright stroke and a weaker one after it, as real lightning does.
	for i, part in { 1, 0.6 } do
		task.delay((i - 1) * 0.16, function()
			flash.Brightness = power * part
			TweenService
				:Create(flash, TweenInfo.new(if i == 1 then 0.14 else 0.5, Enum.EasingStyle.Quad), { Brightness = 0 })
				:Play()
		end)
	end
end

local function rumble(distance: number)
	local near = distance < 2600
	local volume = settings.ThunderVolume * math.clamp(1.15 - distance / 9000, 0.3, 1)
	thunderAt = thunderAt % #thunder + 1
	local sound = thunder[thunderAt]
	if WorldSound.ready() then
		WorldSound.play(sound, if near then "ThunderNear" else "ThunderFar", volume, 0.9 + math.random() * 0.2)
	else
		-- Until our own thunder is uploaded: Roblox's explosion, slowed right down.
		local boom = Instance.new("Sound")
		boom.SoundId = Config.Sounds.MeteorImpact
		boom.PlaybackSpeed = if near then 0.32 else 0.2
		boom.Volume = volume * 0.6
		boom.SoundGroup = SoundMix.nature()
		boom.Parent = SoundService
		boom:Play()
		Debris:AddItem(boom, 14)
	end
end

local function strike(value: any)
	local camera = Workspace.CurrentCamera
	if typeof(value) ~= "Vector3" or camera == nil or Planet.isAt(camera.CFrame.Position) then
		return
	end
	local distance = value.Y
	local random = Random.new(value.Z)
	local angle = math.rad(value.X)
	local eye = camera.CFrame.Position
	-- Drawn at the edge of the land when it is farther than that: same direction.
	local shown = math.min(distance, 1300)
	local foot = Vector3.new(eye.X + math.cos(angle) * shown, -10, eye.Z + math.sin(angle) * shown)
	if distance < 4500 then
		local model = Instance.new("Model")
		model.Name = "Lightning"
		local start = foot + Vector3.new(random:NextNumber(-160, 160), CLOUD_BASE, random:NextNumber(-160, 160))
		bolt(model, random, start, foot, 3.4, 3)
		model.Parent = folder
		Debris:AddItem(model, 0.3)
	end
	flicker(math.clamp(1.2 - distance / 7500, 0.3, 1))
	task.delay(distance / SOUND_SPEED, rumble, distance)
end

-- A bolt that hits something nearby, with sparks and thunder that comes right after.
local function strikeLand(spot: any, seed: any)
	local camera = Workspace.CurrentCamera
	if typeof(spot) ~= "Vector3" or typeof(seed) ~= "number" or camera == nil then
		return
	end
	if not Planet.sameWorld(spot, camera.CFrame.Position) then
		return
	end
	local random = Random.new(seed)
	local model = Instance.new("Model")
	model.Name = "Lightning"
	local start = spot + Vector3.new(random:NextNumber(-90, 90), CLOUD_BASE, random:NextNumber(-90, 90))
	bolt(model, random, start, spot, 2.6, 4)
	model.Parent = folder
	Debris:AddItem(model, 0.35)

	local point = hidden("StrikePoint", Vector3.one)
	point.Position = spot
	local glow = Instance.new("PointLight")
	glow.Color = BOLT_COLOR
	glow.Range = 60
	glow.Brightness = 8
	glow.Parent = point
	TweenService:Create(glow, TweenInfo.new(0.6), { Brightness = 0 }):Play()
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = "rbxasset://textures/particles/fire_sparks_main.dds"
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 226, 170))
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new(1.6, 0)
	sparks.Lifetime = NumberRange.new(0.5, 1.2)
	sparks.Speed = NumberRange.new(18, 40)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Acceleration = Vector3.new(0, -60, 0)
	sparks.Rate = 0
	sparks.Parent = point
	sparks:Emit(36)
	Debris:AddItem(point, 2)

	local distance = (camera.CFrame.Position - spot).Magnitude
	flicker(math.clamp(1.2 - distance / 900, 0.4, 1))
	task.delay(distance / SOUND_SPEED, rumble, distance)
end

-- Distant rain ---------------------------------------------------------------------------

local veils: { ParticleEmitter } = {}
local veilParts: { Part } = {}
local VEIL_DISTANCE = 130

local function makeVeils()
	for _ = 1, 6 do
		local part = hidden("RainVeil", Vector3.new(120, 30, 120))
		local mist = Instance.new("ParticleEmitter")
		mist.Texture = "rbxasset://textures/particles/smoke_main.dds"
		mist.LightInfluence = 1
		mist.Color = ColorSequence.new(Color3.fromRGB(178, 188, 200))
		mist.Size = NumberSequence.new(34, 46)
		mist.Squash = NumberSequence.new(0.7)
		mist.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.3, 0.9),
			NumberSequenceKeypoint.new(0.7, 0.9),
			NumberSequenceKeypoint.new(1, 1),
		})
		mist.EmissionDirection = Enum.NormalId.Bottom
		mist.Speed = NumberRange.new(9, 14)
		mist.Lifetime = NumberRange.new(2.6, 3.4)
		mist.Rate = 0
		mist.Enabled = false
		mist.Parent = part
		table.insert(veils, mist)
		table.insert(veilParts, part)
	end
end

local function updateVeils(eye: Vector3)
	local power = math.clamp((WeatherController.rain() - 0.3) / 0.6, 0, 1)
	local blown = WeatherController.windDirection() * WeatherController.gust() * 5
	for i, mist in veils do
		mist.Enabled = power > 0
		if power > 0 then
			local angle = i / #veils * math.pi * 2
			local away = Vector3.new(math.cos(angle), 0, math.sin(angle)) * VEIL_DISTANCE
			veilParts[i].CFrame = CFrame.new(eye + away + Vector3.yAxis * 22)
			mist.Rate = 1.6 * power
			mist.Acceleration = blown
		end
	end
end

-- Wet and snowy ground ------------------------------------------------------------------------------

local M = Enum.Material
-- How much darker each kind of ground gets. Sand and earth soak up the most.
local SOAKS: { [Enum.Material]: number } = {
	[M.Grass] = 0.6,
	[M.LeafyGrass] = 0.6,
	[M.Ground] = 1,
	[M.Mud] = 0.8,
	[M.Sand] = 1,
	[M.Rock] = 0.9,
	[M.Slate] = 0.9,
	[M.Sandstone] = 1,
	[M.Limestone] = 0.9,
	[M.Basalt] = 0.7,
	[M.Cobblestone] = 0.9,
	[M.Pavement] = 0.9,
}
-- How much of each kind of ground the snow hides. Canyon walls are too steep to hold much.
local HOLDS: { [Enum.Material]: number } = {
	[M.Grass] = 1,
	[M.LeafyGrass] = 0.95,
	[M.Ground] = 0.78,
	[M.Mud] = 0.8,
	[M.Sand] = 0.7,
	[M.Rock] = 0.5,
	[M.Sandstone] = 0.3,
	[M.Limestone] = 0.4,
	[M.Basalt] = 0.35,
	[M.Cobblestone] = 0.75,
	[M.Pavement] = 0.75,
}
local SNOW = Color3.fromRGB(240, 245, 252)
local WET_STEPS = 8 -- the ground changes in this many small steps
local SNOW_STEPS = 24
local dryColors: { [Enum.Material]: Color3 } = {}
local wetStep, snowStep = 0, 0

local function updateGround()
	local terrain = Workspace.Terrain
	local step = math.round(WeatherController.wet() * WET_STEPS)
	local white = math.round(WeatherController.snowCover() * SNOW_STEPS)
	if step == wetStep and white == snowStep then
		return
	end
	wetStep, snowStep = step, white
	for material, soaks in SOAKS do
		if dryColors[material] == nil then
			dryColors[material] = terrain:GetMaterialColor(material)
		end
		local shade = 1 - settings.WetGround * soaks * step / WET_STEPS
		local dry = dryColors[material]
		local damp = Color3.new(dry.R * shade, dry.G * shade, dry.B * shade)
		local covered = (HOLDS[material] or 0) * settings.Snow.Whiteness * white / SNOW_STEPS
		terrain:SetMaterialColor(material, damp:Lerp(SNOW, covered))
	end
end

-- Rainbow -----------------------------------------------------------------------------------

local BOW_DISTANCE = 700
local BOW_ANGLE = math.rad(42) -- where raindrops send the light back
local BAND = 5 -- studs across one color
local BOW_COLORS = {
	Color3.fromRGB(255, 70, 60),
	Color3.fromRGB(255, 150, 50),
	Color3.fromRGB(255, 235, 80),
	Color3.fromRGB(90, 220, 110),
	Color3.fromRGB(80, 150, 255),
	Color3.fromRGB(150, 90, 235),
}
local BOW_PIECES = 4

local bowPart: Part? = nil
local bowBeams: { Beam } = {}
local bowGlow = 0
local rained = 0 -- 1 in the rain, then down to 0. Melting snow wets the ground too, but makes no bow.

local function makeBow()
	local part = hidden("Rainbow", Vector3.one)
	local sweep = math.pi / BOW_PIECES
	for i, color in BOW_COLORS do
		local radius = BOW_DISTANCE * math.sin(BOW_ANGLE) - (i - 1) * BAND
		local ends: { Attachment } = {}
		for k = 0, BOW_PIECES do
			local angle = math.pi - k * sweep
			local at = Vector3.new(math.cos(angle), math.sin(angle), 0)
			local along = Vector3.new(math.sin(angle), -math.cos(angle), 0)
			local spot = Instance.new("Attachment")
			spot.CFrame = CFrame.fromMatrix(at * radius, along, at) -- X runs along the bow
			spot.Parent = part
			ends[k + 1] = spot
		end
		for k = 1, BOW_PIECES do
			local beam = Instance.new("Beam")
			beam.Attachment0 = ends[k]
			beam.Attachment1 = ends[k + 1]
			local bend = 4 / 3 * math.tan(sweep / 4) * radius
			beam.CurveSize0 = bend
			beam.CurveSize1 = bend
			beam.Segments = 14
			beam.Width0 = BAND * 1.25
			beam.Width1 = BAND * 1.25
			beam.FaceCamera = true
			beam.Color = ColorSequence.new(color)
			beam.LightEmission = 0.7
			beam.LightInfluence = 0
			beam.Transparency = NumberSequence.new(1)
			beam.Enabled = false
			beam.Parent = part
			table.insert(bowBeams, beam)
		end
	end
	bowPart = part
end

local function updateBow(eye: Vector3, step: number)
	local sun = Lighting:GetSunDirection()
	local height = math.deg(math.asin(math.clamp(sun.Y, -1, 1)))
	-- Low sun only: from about 42 degrees the bow would be under the horizon.
	local low = math.clamp((height - 2) / 5, 0, 1) * math.clamp((40 - height) / 6, 0, 1)
	rained = if WeatherController.rain() > 0.1 then 1 else math.max(0, rained - step / 150)
	local wetAir = math.clamp((WeatherController.wet() - 0.15) / 0.4, 0, 1) * math.min(1, rained * 3)
	local sunny = math.clamp((0.85 - WeatherController.clouds()) / 0.35, 0, 1)
	local goal = if settings.Rainbow then low * wetAir * sunny else 0
	bowGlow += (goal - bowGlow) * math.min(1, step * 0.35)
	local shown = bowGlow > 0.02
	if not shown then
		if bowPart then
			bowPart.Parent = nil
		end
		return
	end
	if bowPart == nil then
		makeBow()
	end
	local part = bowPart :: Part
	part.Parent = folder
	local ahead = -sun
	local side = ahead:Cross(Vector3.yAxis).Unit
	local up = side:Cross(ahead)
	part.CFrame = CFrame.fromMatrix(eye + ahead * BOW_DISTANCE * math.cos(BOW_ANGLE), side, up)
	local fade = NumberSequence.new(1 - 0.3 * bowGlow)
	for _, beam in bowBeams do
		beam.Enabled = true
		beam.Transparency = fade
	end
end

function StormController.init()
	if Config.Map.World ~= "Earth" then
		return
	end
	folder = Instance.new("Folder")
	folder.Name = "Storm"
	folder.Parent = Workspace
	flash = Instance.new("ColorCorrectionEffect")
	flash.Name = "LightningFlash"
	flash.Parent = Lighting
	WorldSound.init()
	for _ = 1, 3 do -- one may still roll while the next begins
		local clap = WorldSound.create(SoundService, 10, 1000)
		clap.SoundGroup = SoundMix.nature()
		table.insert(thunder, clap)
	end
	makeVeils()
	Workspace:GetAttributeChangedSignal("Lightning"):Connect(function()
		strike(Workspace:GetAttribute("Lightning"))
	end)
	Remotes.get().LightningStrike.OnClientEvent:Connect(strikeLand)

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		local camera = Workspace.CurrentCamera
		elapsed += dt
		if camera == nil then
			return
		end
		local eye = camera.CFrame.Position
		if elapsed < 0.2 then
			-- The bow is as far away as the horizon, so it moves along with you.
			if bowPart and bowPart.Parent then
				local sun = Lighting:GetSunDirection()
				bowPart.CFrame = bowPart.CFrame.Rotation + (eye - sun * BOW_DISTANCE * math.cos(BOW_ANGLE))
			end
			return
		end
		updateVeils(eye)
		updateGround()
		updateBow(eye, elapsed)
		elapsed = 0
	end)
end

return StormController
