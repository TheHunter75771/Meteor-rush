--!strict
--[[
	WeatherController: wind, rain, snowfall and background sounds on this device.

	The server runs the weather (see SkyService) and publishes how much rain,
	cloud, fog and wind there is. This follows those numbers smoothly and hands
	them to the other controllers: rain(), snow(), snowCover(), clouds(), fog(),
	wet(), gust().

	Rain falls in a grid of squares around the camera. Each square looks for a
	roof, so it stays dry inside while you still see the rain through the door.
	Drops end where they land and splash there. Snowflakes use the same squares, but
	fill the air in them, because they fall so slowly. SkyController draws the clouds and
	the fog, StormController the lightning and what the rain leaves behind, and
	SnowController the snow on the land.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Planet = require(ReplicatedStorage.Shared.Planet)
local Options = require(script.Parent.Parent.Options)
local SoundMix = require(script.Parent.Parent.SoundMix)

local WeatherController = {}

local rng = Random.new()

-- The weather right now --------------------------------------------------------------

local rainNow, cloudsNow, fogNow, wetNow = 0, 0, 0, 0
local snowNow, coverNow = 0, 0
local wind = 3 -- studs per second, before gusts
local gustNow = 0.2
local inside = 0
local windDirection = Vector3.new(0.8, 0, 0.6)

local function published(name: string, fallback: number): number
	local value = Workspace:GetAttribute(name)
	return if typeof(value) == "number" then value else fallback
end

-- How hard it rains, 0 to 1.
function WeatherController.rain(): number
	return rainNow
end

-- How hard it snows, 0 to 1.
function WeatherController.snow(): number
	return snowNow
end

-- How much snow lies on the land, 0 (none) to 1 (all white).
function WeatherController.snowCover(): number
	return coverNow
end

-- How far the clouds have closed, 0 (fair) to 1 (no blue left).
function WeatherController.clouds(): number
	return cloudsNow
end

function WeatherController.fog(): number
	return fogNow
end

-- How wet the ground is, 0 to 1. It dries slowly after the rain.
function WeatherController.wet(): number
	return wetNow
end

-- 1 when the camera is under a roof, 0 outdoors, in between for a moment while you walk in.
function WeatherController.inside(): number
	return inside
end

-- How hard the wind blows right now, 0 (still) to 1.2 (storm), with gusts.
function WeatherController.gust(): number
	return gustNow
end

function WeatherController.windDirection(): Vector3
	return windDirection
end

local paused = false
local onPlanet = false

-- No weather and no birds around the camera while it is in space.
function WeatherController.setPaused(on: boolean)
	paused = on
	if on then
		rainNow, snowNow = 0, 0
	end
end

local function follow(step: number)
	local ease = math.min(1, step * 0.8)
	rainNow += (published("RainAmount", 0) - rainNow) * ease
	snowNow += (published("SnowAmount", 0) - snowNow) * ease
	coverNow += (published("SnowCover", 0) - coverNow) * ease
	cloudsNow += (published("CloudAmount", 0) - cloudsNow) * ease
	fogNow += (published("FogAmount", 0) - fogNow) * ease
	wetNow += (published("GroundWet", 0) - wetNow) * ease
	wind += (published("WindSpeed", 3) - wind) * ease

	-- Gusts and lulls from the shared clock, so everyone feels the same ones.
	-- Slow swells carry quick flurries, and strong wind is more uneven.
	local now = Workspace:GetServerTimeNow() % 36000
	local swell = math.noise(now / 13, 1.7) * 0.9 + math.noise(now / 4.1, 8.3) * 0.5
	local uneven = 0.35 + math.min(wind, 20) / 40
	gustNow = math.clamp(wind / 14 * (1 + swell * uneven), 0, 1.2)
	-- The wind keeps to one side for minutes and swings a little all the time.
	local turn = 0.64 + math.noise(now / 170, 3.1) * 2.2 + math.noise(now / 9, 5.5) * 0.35
	windDirection = Vector3.new(math.cos(turn), 0, math.sin(turn))
	if paused or onPlanet then
		rainNow, snowNow, gustNow = 0, 0, 0
	end
	if onPlanet then
		wetNow, fogNow, coverNow = 0, 0, 0
	end
	-- Moves the clouds, grass, smoke and particles.
	Workspace.GlobalWind = windDirection * gustNow * 14
end

-- Rain ----------------------------------------------------------------------------------

local CELL = 26 -- studs across one square of rain
local REACH = 2 -- squares on each side of the middle one
local HEIGHT = 34 -- how far above the camera the drops start
local SNOW_DEEP = 24 -- studs of air that is filled with snowflakes
local SNOW_SPEED = 6.5 -- studs per second
local SNOW_LIFE = 3.4 -- seconds

type Cell = {
	X: number,
	Z: number,
	Part: Part,
	Drops: ParticleEmitter,
	Air: Part, -- where the snowflakes appear
	Flakes: ParticleEmitter,
	Fall: number,
}

local cells: { Cell } = {}
local rainFolder: Folder
local roofRay = RaycastParams.new()
roofRay.RespectCanCollide = true -- drips through leaves; only something solid stops it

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
	part.Parent = rainFolder
	return part
end

local function makeRain()
	rainFolder = Instance.new("Folder")
	rainFolder.Name = "Rain"
	rainFolder.Parent = Workspace
	for x = -REACH, REACH do
		for z = -REACH, REACH do
			local part = hidden("RainCloud", Vector3.new(CELL, 1, CELL))
			local drops = Instance.new("ParticleEmitter")
			drops.Texture = "rbxasset://textures/particles/SquareParticle.png"
			drops.Color = ColorSequence.new(Color3.fromRGB(206, 212, 218))
			drops.LightInfluence = 0.8
			drops.Squash = NumberSequence.new(3) -- as tall and thin as Roblox allows
			drops.Orientation = Enum.ParticleOrientation.VelocityParallel
			drops.EmissionDirection = Enum.NormalId.Bottom
			drops.SpreadAngle = Vector2.new(1.5, 1.5)
			drops.Rate = 0
			drops.Enabled = false
			drops.Parent = part
			local air = hidden("SnowCloud", Vector3.new(CELL, SNOW_DEEP, CELL))
			local flakes = Instance.new("ParticleEmitter")
			flakes.Texture = "rbxasset://textures/particles/smoke_main.dds" -- small, it is a soft white dot
			flakes.Color = ColorSequence.new(Color3.fromRGB(250, 252, 255))
			flakes.LightInfluence = 0.75
			flakes.Rotation = NumberRange.new(0, 360)
			flakes.RotSpeed = NumberRange.new(-60, 60)
			flakes.EmissionDirection = Enum.NormalId.Bottom
			flakes.SpreadAngle = Vector2.new(14, 14) -- they flutter down, each its own way
			flakes.Lifetime = NumberRange.new(SNOW_LIFE * 0.8, SNOW_LIFE)
			flakes.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.12, 0.15),
				NumberSequenceKeypoint.new(0.85, 0.15),
				NumberSequenceKeypoint.new(1, 1),
			})
			flakes.Rate = 0
			flakes.Enabled = false
			flakes.Parent = air
			table.insert(cells, { X = x, Z = z, Part = part, Drops = drops, Air = air, Flakes = flakes, Fall = 0 })
		end
	end
	-- The squares nearest to you come first, so they are looked at first.
	table.sort(cells, function(a: Cell, b: Cell): boolean
		return a.X * a.X + a.Z * a.Z < b.X * b.X + b.Z * b.Z
	end)
end

local SAMPLES = { { 0, 0 }, { 0.36, 0.36 }, { -0.36, 0.36 }, { 0.36, -0.36 }, { -0.36, -0.36 } }

-- How far the drops of a square can fall: 0 when a roof is above the camera's rain.
local function fallHeight(x: number, z: number, top: number): number
	local heights: { number } = {}
	for _, spot in SAMPLES do
		local from = Vector3.new(x + spot[1] * CELL, top + 90, z + spot[2] * CELL)
		local hit = Workspace:Raycast(from, Vector3.new(0, -240, 0), roofRay)
		local height = if hit then hit.Position.Y else top - 60
		-- A hill higher than the cloud square is not a roof.
		if hit and hit.Instance == Workspace.Terrain then
			height = math.min(height, top - 8)
		end
		table.insert(heights, height)
	end
	table.sort(heights)
	-- The second highest, so one lamp post doesn't stop the rain of a whole square.
	return math.max(0, top - heights[4])
end

-- Low graphics thins the rain, but never so far that a storm looks dry.
local function rainShare(): number
	return math.max(0.35, Options.quality())
end

local turnOf = 1 -- which square is measured next
local lastX, lastZ = math.huge, math.huge -- the middle square last time

local function updateRain(eye: Vector3, look: Vector3)
	local raining = rainNow > 0.02
	local snowing = snowNow > 0.02
	local power = rainNow ^ 0.8
	-- Drizzle is fine and slow; in a downpour the drops are big and fast.
	local speed = 52 + 40 * rainNow
	local blown = windDirection * gustNow * 14 * 0.8
	local velocity = Vector3.new(blown.X, -speed, blown.Z)
	local down = -velocity.Unit
	local side = down:Cross(Vector3.zAxis).Unit
	local slant = CFrame.fromMatrix(Vector3.zero, side, down)
	-- Squares stay put in the world and move on as you do, a little ahead of you.
	local ahead = eye + look * Vector3.new(16, 0, 16)
	local middleX, middleZ = math.round(ahead.X / CELL), math.round(ahead.Z / CELL)
	local moved = middleX ~= lastX or middleZ ~= lastZ
	lastX, lastZ = middleX, middleZ
	local top = eye.Y + HEIGHT
	-- Snowflakes are light: the wind carries them further than it carries rain. While you
	-- are indoors they fall straight down, or they would drift in through the walls.
	local carried = windDirection * gustNow * 14 * (1 - inside)
	local fall = Vector3.new(carried.X, -SNOW_SPEED, carried.Z)
	local snowDown = -fall.Unit
	local snowSlant = CFrame.fromMatrix(Vector3.zero, snowDown:Cross(Vector3.zAxis).Unit, snowDown)
	local sink = SNOW_SPEED * SNOW_LIFE

	for i, cell in cells do
		local drops = cell.Drops
		if not raining and not snowing then
			drops.Enabled = false
			cell.Flakes.Enabled = false
			lastX = math.huge
			continue
		end
		local x, z = (middleX + cell.X) * CELL, (middleZ + cell.Z) * CELL
		if moved or i == 1 or (i - turnOf) % #cells < 8 then
			cell.Fall = fallHeight(x, z, top)
		end
		local far = math.max(math.abs(cell.X), math.abs(cell.Z)) == REACH
		local open = cell.Fall > 2
		cell.Flakes.Enabled = snowing and open
		if snowing and open then
			local floor = top - cell.Fall
			-- Flakes that sink into a hillside are out of sight, but none may come through a roof.
			local lowest = if floor > eye.Y - 2 then floor + sink else math.max(floor, eye.Y - 12)
			local middle = Vector3.new(x, lowest + SNOW_DEEP / 2, z)
			cell.Air.CFrame = snowSlant + middle - carried * (SNOW_LIFE / 2)
			cell.Flakes.Speed = NumberRange.new(fall.Magnitude * 0.8, fall.Magnitude * 1.15)
			cell.Flakes.Size = NumberSequence.new(0.2 + 0.16 * snowNow)
			cell.Flakes.Rate = Config.Weather.Snow.Flakes / 9 * snowNow ^ 0.8 * (if far then 0.6 else 1) * rainShare()
		end
		drops.Enabled = raining and open
		if not drops.Enabled then
			continue
		end
		-- Start upwind, so the drops land on this square.
		local lead = blown * (math.min(cell.Fall, HEIGHT) / speed)
		cell.Part.CFrame = slant + Vector3.new(x - lead.X, top, z - lead.Z)
		local life = math.min(cell.Fall / speed, 1.3)
		drops.Speed = NumberRange.new(speed * 0.93, speed * 1.07)
		drops.Lifetime = NumberRange.new(life * 0.94, life)
		-- Fine streaks, not sticks: many thin, faint ones.
		drops.Size = NumberSequence.new(0.15 + 0.12 * rainNow)
		drops.Transparency = NumberSequence.new(0.74 - 0.14 * rainNow)
		drops.Rate = Config.Weather.RainRate / 9 * power * (if far then 0.6 else 1) * rainShare()
	end
	turnOf = turnOf % #cells + 8
end

-- Something solid above the camera. A hillside or a leafy tree doesn't count.
local function underRoof(eye: Vector3): boolean
	local character = Players.LocalPlayer.Character
	roofRay.FilterDescendantsInstances = if character then { character, rainFolder } else { rainFolder }
	local hit = Workspace:Raycast(eye, Vector3.yAxis * 90, roofRay)
	return hit ~= nil and hit.Instance ~= Workspace.Terrain
end

-- Splashes ------------------------------------------------------------------------------

type Splash = { Spot: Attachment, Spray: ParticleEmitter }
local splashes: { Splash } = {}
local splashAt = 0
local splashDebt = 0

local function makeSplashes()
	local holder = hidden("RainSplashes", Vector3.one)
	for _ = 1, 10 do
		local spot = Instance.new("Attachment")
		spot.Parent = holder
		local spray = Instance.new("ParticleEmitter")
		spray.Texture = "rbxasset://textures/particles/SquareParticle.png"
		spray.Color = ColorSequence.new(Color3.fromRGB(214, 226, 238))
		spray.LightInfluence = 0.8
		spray.Size = NumberSequence.new(0.09, 0.03)
		spray.Transparency = NumberSequence.new(0.35, 0.9)
		spray.Lifetime = NumberRange.new(0.14, 0.26)
		spray.Speed = NumberRange.new(4, 8)
		spray.SpreadAngle = Vector2.new(55, 55)
		spray.Acceleration = Vector3.new(0, -45, 0)
		spray.EmissionDirection = Enum.NormalId.Top
		spray.Rate = 0
		spray.Parent = spot
		table.insert(splashes, { Spot = spot, Spray = spray })
	end
end

local function updateSplashes(eye: Vector3, look: Vector3, dt: number)
	if rainNow < 0.05 then
		splashDebt = 0
		return
	end
	splashDebt = math.min(splashDebt + Config.Weather.Splashes * rainNow * rainShare() * dt, 5)
	while splashDebt >= 1 do
		splashDebt -= 1
		-- Mostly in front of you and near, where you can see them.
		local angle = math.atan2(look.Z, look.X) + (rng:NextNumber() - 0.5) * 2.4
		local away = 4 + 44 * rng:NextNumber() ^ 1.4
		local from = eye + Vector3.new(math.cos(angle) * away, 60, math.sin(angle) * away)
		local hit = Workspace:Raycast(from, Vector3.new(0, -160, 0), roofRay)
		if hit then
			splashAt = splashAt % #splashes + 1
			local splash = splashes[splashAt]
			splash.Spot.WorldPosition = hit.Position + Vector3.yAxis * 0.05
			splash.Spray:Emit(if rainNow > 0.6 then 5 else 3)
		end
	end
end

-- Sounds --------------------------------------------------------------------------------

local function loop(id: string, speed: number): Sound?
	if id == "" then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Looped = true
	sound.Volume = 0
	sound.PlaybackSpeed = speed
	sound.SoundGroup = SoundMix.nature()
	sound.Parent = SoundService
	return sound
end

-- Walls and a roof take the bright part out of a sound.
local function muffle(sound: Sound?): EqualizerSoundEffect
	local effect = Instance.new("EqualizerSoundEffect")
	effect.LowGain = 0
	effect.MidGain = 0
	effect.HighGain = 0
	effect.Parent = sound
	return effect
end

-- Fades a looping sound, and stops it when it is silent to save power.
local function fade(sound: Sound?, volume: number, dt: number)
	if sound == nil then
		return
	end
	volume *= Config.AmbientVolume.Master
	sound.Volume += (volume - sound.Volume) * math.min(1, dt * 1.2)
	if sound.Volume > 0.001 and not sound.IsPlaying then
		sound:Play()
	elseif sound.Volume <= 0.001 and volume < 0.001 and sound.IsPlaying then
		sound:Stop()
	end
end

local function nearestStream(from: Vector3): number
	local best = math.huge
	for _, marker in CollectionService:GetTagged("StreamSound") do
		if marker:IsA("BasePart") then
			best = math.min(best, (marker.Position - from).Magnitude)
		end
	end
	return best
end

function WeatherController.init()
	if Config.Map.World ~= "Earth" then
		return
	end
	makeRain()
	makeSplashes()
	local windSound = loop(Config.Sounds.Wind, 1)
	local rainSound = loop(Config.Sounds.Rain, 1)
	local birds = loop(Config.Sounds.Birds, 1)
	local crickets = loop(Config.Sounds.Crickets, 1)
	local stream = loop(Config.Sounds.Stream, 1)
	local muffles = { muffle(windSound), muffle(rainSound) }
	local volumes = Config.AmbientVolume

	follow(10) -- the right weather from the first moment
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		local camera = Workspace.CurrentCamera
		if camera == nil then
			return
		end
		local eye, look = camera.CFrame.Position, camera.CFrame.LookVector
		updateSplashes(eye, look, dt)
		elapsed += dt
		if elapsed < 0.12 then
			return
		end
		local step = elapsed
		elapsed = 0

		onPlanet = Planet.isAt(eye)
		follow(step)
		local covered = underRoof(eye)
		updateRain(eye, look)
		inside += ((if covered then 1 else 0) - inside) * math.min(1, step * 3)
		for _, effect in muffles do
			effect.MidGain = -5 * inside
			effect.HighGain = -16 * inside
		end

		local night = Workspace:GetAttribute("IsNight") == true
		local quiet = paused or onPlanet
		local calm = if quiet then 0 else math.clamp(1 - rainNow * 2.5 - math.max(snowNow * 2.5, coverNow), 0, 1) -- animals go quiet early
		local open = 1 - inside * 0.4
		fade(windSound, volumes.Wind * gustNow * open, step)
		fade(rainSound, volumes.Rain * rainNow ^ 0.7 * open, step)
		fade(birds, if night then 0 else volumes.Birds * calm * (1 - cloudsNow * 0.4), step)
		fade(crickets, if night then volumes.Crickets * calm else 0, step)
		if stream and quiet then
			fade(stream, 0, step)
		elseif stream then
			fade(stream, volumes.Stream * math.clamp(1 - nearestStream(eye) / 110, 0, 1), step)
		end
	end)
end

return WeatherController
