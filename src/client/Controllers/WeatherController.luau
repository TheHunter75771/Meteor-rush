--!strict
--[[
	WeatherController: wind, rain and background sounds on this device.

	The server picks the weather (Workspace attribute "Weather"); the fog and
	clouds are drawn by SkyController. Rain only falls in a box around the
	camera and stops when there is a roof over your head.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local WeatherController = {}

local wind = 3 -- studs per second right now
local windDirection = Vector3.new(0.8, 0, 0.6)

-- How hard the wind blows right now, 0 (still) to 1 (strong), with gusts.
function WeatherController.gust(): number
	return math.clamp(wind / 14 * (0.75 + 0.35 * math.sin(os.clock() * 0.45) * math.sin(os.clock() * 0.17)), 0, 1.2)
end

function WeatherController.windDirection(): Vector3
	return windDirection
end

local function getWeather(): string
	local value = Workspace:GetAttribute("Weather")
	return if typeof(value) == "string" then value else "Clear"
end

local function loop(id: string, speed: number): Sound?
	if id == "" then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Looped = true
	sound.Volume = 0
	sound.PlaybackSpeed = speed
	sound.Parent = SoundService
	return sound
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
	elseif sound.Volume <= 0.001 and volume == 0 and sound.IsPlaying then
		sound:Stop()
	end
end

local function makeRain(): (Part, ParticleEmitter)
	local cloud = Instance.new("Part")
	cloud.Name = "Rain"
	cloud.Size = Vector3.new(90, 1, 90)
	cloud.Anchored = true
	cloud.CanCollide = false
	cloud.CanQuery = false
	cloud.CanTouch = false
	cloud.Transparency = 1
	local drops = Instance.new("ParticleEmitter")
	drops.Texture = "rbxasset://textures/particles/SquareParticle.png"
	drops.Color = ColorSequence.new(Color3.fromRGB(190, 212, 235))
	drops.LightInfluence = 0.6
	drops.Size = NumberSequence.new(0.5)
	drops.Squash = NumberSequence.new(3) -- tall and thin
	drops.Transparency = NumberSequence.new(0.55)
	drops.Orientation = Enum.ParticleOrientation.VelocityParallel
	drops.EmissionDirection = Enum.NormalId.Bottom
	drops.Speed = NumberRange.new(75, 90)
	drops.Lifetime = NumberRange.new(0.6, 0.75)
	drops.Rate = 0
	drops.Enabled = false
	drops.Parent = cloud
	cloud.Parent = Workspace
	return cloud, drops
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
	local rainPart, rain = makeRain()
	local windSound = loop(Config.Sounds.Wind, 1)
	local rainSound = loop(Config.Sounds.Rain, 1)
	local birds = loop(Config.Sounds.Birds, 1)
	local crickets = loop(Config.Sounds.Crickets, 1)
	local stream = loop(Config.Sounds.Stream, 1)
	local volumes = Config.AmbientVolume

	local roofRay = RaycastParams.new()
	roofRay.FilterType = Enum.RaycastFilterType.Exclude

	local elapsed = 0
	local wetness = 0 -- how hard it rains, 0..1
	RunService.Heartbeat:Connect(function(dt)
		local camera = Workspace.CurrentCamera
		if camera == nil then
			return
		end
		local eye = camera.CFrame.Position
		if rain.Enabled then
			-- A little ahead of the camera, so running never outpaces the rain.
			rainPart.CFrame = CFrame.new(eye + camera.CFrame.LookVector * Vector3.new(20, 0, 20) + Vector3.yAxis * 32)
		end
		elapsed += dt
		if elapsed < 0.25 then
			return
		end
		local step = elapsed
		elapsed = 0

		local weather = getWeather()
		wind += ((Config.Weather.Wind[weather] or 3) - wind) * math.min(1, step * 0.4)
		local turn = os.clock() * 0.01
		windDirection = Vector3.new(math.cos(turn), 0, math.sin(turn))
		-- Moves the clouds, grass, smoke and particles.
		Workspace.GlobalWind = windDirection * wind

		wetness += ((if weather == "Rain" then 1 else 0) - wetness) * math.min(1, step * 0.5)
		local character = Players.LocalPlayer.Character
		roofRay.FilterDescendantsInstances = if character then { character } else {}
		local above = Workspace:Raycast(eye, Vector3.yAxis * 60, roofRay)
		-- Rain drips through trees; only a real roof keeps it out.
		local covered = above ~= nil and not (above.Instance.Parent :: Instance):HasTag("SwayTree")
		rain.Enabled = wetness > 0.05 and not covered
		rain.Rate = Config.Weather.RainRate * wetness
		rain.Acceleration = windDirection * wind * 2

		local night = Workspace:GetAttribute("IsNight") == true
		local calm = 1 - wetness
		fade(windSound, volumes.Wind * WeatherController.gust(), step)
		fade(rainSound, volumes.Rain * wetness * (if covered then 0.5 else 1), step)
		fade(birds, if night then 0 else volumes.Birds * calm, step)
		fade(crickets, if night then volumes.Crickets * calm else 0, step)
		if stream then
			fade(stream, volumes.Stream * math.clamp(1 - nearestStream(eye) / 110, 0, 1), step)
		end
	end)
end

return WeatherController
