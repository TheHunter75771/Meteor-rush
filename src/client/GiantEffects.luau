--!strict
--[[
	GiantEffects: the big moments of a giant meteor. Only looks and sounds, on
	this device. EffectsController calls it on top of the normal effects.

	- incoming(): a far-off roll of thunder when the warning starts.
	- landed(): a wall of dust and glowing boulders thrown out of the crater.
	- layerBroke(): the layer bursts into plates that fly off all around, with a
	  shock ring. The last one is the core, which goes up in gold.

	Amounts are in Config.Giant.Effects. Sounds come from the game's own file
	(WorldSound), or a slowed-down Roblox explosion until that is uploaded.
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local WorldSound = require(script.Parent.WorldSound)

local GiantEffects = {}

local settings = Config.Giant.Effects
local random = Random.new()

local DUST_TEXTURE = "rbxasset://textures/particles/explosion01_smoke_main.dds"
local SPARK_TEXTURE = "rbxasset://textures/particles/fire_sparks_main.dds"
local HOT = Color3.fromRGB(255, 96, 50)
local GOLD = Color3.fromRGB(255, 208, 84)
local ROCK = Color3.fromRGB(62, 48, 54)

-- `position` nil = heard everywhere.
local function boom(name: string, position: Vector3?, volume: number, speed: number)
	local parent: Instance = SoundService
	if position then
		local attachment = Instance.new("Attachment")
		attachment.WorldPosition = position
		attachment.Parent = Workspace.Terrain
		Debris:AddItem(attachment, 14)
		parent = attachment
	end
	local sound = WorldSound.create(parent, 60, settings.HearRange)
	if WorldSound.has(name) then
		WorldSound.play(sound, name, volume, speed)
	else
		sound.PlaybackRegionsEnabled = false
		sound.SoundId = Config.Sounds.MeteorImpact
		sound.PlaybackSpeed = speed * 0.3
		sound.Volume = volume * 0.6
		sound:Play()
	end
	Debris:AddItem(sound, 14)
end

-- A burst of particles all around a point.
local function puff(position: Vector3, texture: string, color: Color3, count: number, speed: number, size: number)
	local attachment = Instance.new("Attachment")
	attachment.WorldPosition = position
	attachment.Parent = Workspace.Terrain
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = texture
	emitter.Color = ColorSequence.new(color)
	emitter.LightEmission = if texture == SPARK_TEXTURE then 1 else 0
	emitter.Lifetime = NumberRange.new(1, 2.2)
	emitter.Speed = NumberRange.new(speed * 0.4, speed)
	emitter.Drag = 2
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Size = if texture == SPARK_TEXTURE
		then NumberSequence.new(size, 0)
		else NumberSequence.new(size * 0.5, size * 1.5)
	emitter.Transparency = NumberSequence.new(0.35, 1)
	emitter.RotSpeed = NumberRange.new(-40, 40)
	emitter.Rate = 0
	emitter.Parent = attachment
	emitter:Emit(count)
	Debris:AddItem(attachment, 3)
end

local function shockRing(center: Vector3, color: Color3, from: number, to: number, seconds: number, folder: Instance)
	local ring = Instance.new("Part")
	ring.Name = "GiantRing"
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Material = Enum.Material.Neon
	ring.Color = color
	ring.Transparency = 0.45
	ring.Size = Vector3.new(0.5, from, from)
	ring.CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = folder
	TweenService:Create(ring, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.1, to, to),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ring, seconds + 0.1)
end

-- A flying piece of rock with one glowing side. It passes through everything, so
-- it can never push a player around.
local function throw(
	position: Vector3,
	direction: Vector3,
	size: Vector3,
	speed: number,
	glow: Color3,
	folder: Instance
)
	local facing = CFrame.lookAt(position, position + direction) * CFrame.Angles(0, 0, random:NextNumber(0, 6.28))
	local plate = Instance.new("Part")
	plate.Name = "GiantPlate"
	plate.Size = size
	plate.CFrame = facing
	plate.Color = ROCK:Lerp(Color3.new(0, 0, 0), random:NextNumber(0, 0.3))
	plate.Material = Enum.Material.Basalt
	plate.CanCollide = false
	plate.CanQuery = false
	plate.CanTouch = false
	local inside = Instance.new("Part")
	inside.Name = "Hot"
	inside.Size = Vector3.new(size.X * 0.86, size.Y * 0.86, size.Z * 0.4)
	inside.CFrame = facing * CFrame.new(0, 0, size.Z * 0.4)
	inside.Color = glow
	inside.Material = Enum.Material.Neon
	inside.CanCollide = false
	inside.CanQuery = false
	inside.CanTouch = false
	inside.CastShadow = false
	inside.Massless = true
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = plate
	weld.Part1 = inside
	weld.Parent = plate
	inside.Parent = plate
	plate.Parent = folder
	plate.AssemblyLinearVelocity = direction * speed * random:NextNumber(0.7, 1.2)
		+ Vector3.new(0, random:NextNumber(25, 50), 0)
	plate.AssemblyAngularVelocity = random:NextUnitVector() * random:NextNumber(2, 6)
	TweenService:Create(inside, TweenInfo.new(2.4), { Color = Color3.fromRGB(70, 30, 26) }):Play()
	Debris:AddItem(plate, 3.2)
end

local function flash(position: Vector3, color: Color3)
	local attachment = Instance.new("Attachment")
	attachment.WorldPosition = position
	attachment.Parent = Workspace.Terrain
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 60
	light.Brightness = 8
	light.Parent = attachment
	TweenService:Create(light, TweenInfo.new(0.7), { Brightness = 0 }):Play()
	Debris:AddItem(attachment, 0.8)
end

function GiantEffects.incoming()
	boom("ThunderFar", nil, settings.IncomingVolume, 0.75)
end

function GiantEffects.landed(ground: Vector3, folder: Instance)
	local rim = Config.Giant.CraterWidth / 2
	boom("ThunderNear", ground, settings.BoomVolume, 0.8)
	flash(ground + Vector3.new(0, 10, 0), HOT)
	shockRing(ground + Vector3.new(0, 1.5, 0), HOT, rim, rim * 9, 1.4, folder)
	-- A wall of dust all around the rim.
	for i = 1, settings.DustPuffs do
		local angle = i / settings.DustPuffs * math.pi * 2
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		puff(ground + out * rim + Vector3.new(0, 3, 0), DUST_TEXTURE, Color3.fromRGB(126, 104, 92), 5, 22, 12)
	end
	for i = 1, settings.Boulders do
		local angle = i / settings.Boulders * math.pi * 2 + random:NextNumber(-0.2, 0.2)
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local size = random:NextNumber(2.5, 5.5)
		throw(ground + out * rim * 0.7, out, Vector3.new(size, size * 0.8, size * 0.7), 45, HOT, folder)
	end
end

-- `radius` is the size of the rock before the layer came off.
function GiantEffects.layerBroke(center: Vector3, radius: number, isCore: boolean, folder: Instance)
	local glow = if isCore then GOLD else HOT
	boom("ThunderNear", center, settings.BoomVolume * (if isCore then 1 else 0.7), if isCore then 0.85 else 1.15)
	flash(center + Vector3.new(0, radius + 4, 0), glow)
	shockRing(center, glow, radius * 2, radius * (if isCore then 12 else 6), if isCore then 1.3 else 0.8, folder)
	local count = settings.Plates
	for i = 1, count do
		-- Spread evenly over the top and the sides (nothing flies into the ground).
		local up = 1 - (i - 0.5) / count * 1.25
		local angle = i * 2.39996
		local flat = math.sqrt(math.max(0, 1 - up * up))
		local direction = Vector3.new(math.cos(angle) * flat, up, math.sin(angle) * flat).Unit
		local width = radius * random:NextNumber(0.35, 0.6)
		local size = Vector3.new(width, width * random:NextNumber(0.6, 1), radius * 0.13)
		throw(center + direction * radius * 0.95, direction, size, if isCore then 60 else 38, glow, folder)
	end
	puff(center, DUST_TEXTURE, Color3.fromRGB(110, 88, 84), 16, radius * 2.2, radius * 0.6)
	puff(center, SPARK_TEXTURE, glow, if isCore then 90 else 40, radius * 3.5, 1.6)
end

return GiantEffects
