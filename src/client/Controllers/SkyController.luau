--!strict
--[[
	SkyController: draws the sky on this device.

	- Moves the sun and moon, and blends the light between day, sunset and night
	  (looks are in Config.Worlds.Earth and Config.DayCycle).
	- Fills the night with stars. The big ones are real parts far away, because
	  every meteor falls from one of them (see MeteorFallController).
	- Adds fog and rain clouds for the weather, and the red sky of a meteor
	  shower on top.
	- Switches lanterns and windows on at night (parts tagged NightLamp,
	  NightWindow, or NightLight in the village).
]]

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local DayCycle = require(ReplicatedStorage.Shared.DayCycle)
local Stars = require(ReplicatedStorage.Shared.Stars)

local SkyController = {}

type Look = {
	Brightness: number,
	OutdoorAmbient: Color3,
	AtmosphereDensity: number,
	AtmosphereHaze: number,
	AtmosphereGlare: number,
	AtmosphereColor: Color3,
	AtmosphereDecay: Color3,
	Clouds: number,
}

local function mix(a: Look, b: Look, t: number): Look
	local function number(x: number, y: number): number
		return x + (y - x) * t
	end
	return {
		Brightness = number(a.Brightness, b.Brightness),
		OutdoorAmbient = a.OutdoorAmbient:Lerp(b.OutdoorAmbient, t),
		AtmosphereDensity = number(a.AtmosphereDensity, b.AtmosphereDensity),
		AtmosphereHaze = number(a.AtmosphereHaze, b.AtmosphereHaze),
		AtmosphereGlare = number(a.AtmosphereGlare, b.AtmosphereGlare),
		AtmosphereColor = a.AtmosphereColor:Lerp(b.AtmosphereColor, t),
		AtmosphereDecay = a.AtmosphereDecay:Lerp(b.AtmosphereDecay, t),
		Clouds = number(a.Clouds, b.Clouds),
	}
end

-- Air color during a meteor shower and the warning before it.
local SHOWER_AIR: { [string]: { Color: Color3, Decay: Color3, Density: number } } = {
	Warning = { Color = Color3.fromRGB(220, 80, 60), Decay = Color3.fromRGB(140, 30, 30), Density = 0.4 },
	Active = { Color = Color3.fromRGB(230, 60, 110), Decay = Color3.fromRGB(110, 20, 90), Density = 0.42 },
}

-- Moves `value` towards `target` so it takes about `seconds` to get there.
local function approach(value: number, target: number, dt: number, seconds: number): number
	return value + (target - value) * math.min(1, dt * 3 / seconds)
end

local function getText(name: string, fallback: string): string
	local value = Workspace:GetAttribute(name)
	return if typeof(value) == "string" then value else fallback
end

-- Bright stars ----------------------------------------------------------------------

local starParts: { BasePart } = {}
local starFolder: Folder
local starsShown = false

local function buildStars()
	starFolder = Instance.new("Folder")
	starFolder.Name = "BrightStars"
	for i = 1, Stars.count() do
		local star = Stars.get(i)
		local p = Instance.new("Part")
		p.Name = "Star"
		p.Shape = Enum.PartType.Ball
		p.Size = Vector3.one * star.Size
		p.Color = star.Color
		p.Material = Enum.Material.Neon
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Transparency = 1
		p.Parent = starFolder
		table.insert(starParts, p)
	end
end

-- Keeps the stars around the camera, so you can never walk closer to them.
local function moveStars()
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end
	local from = camera.CFrame.Position
	local places: { CFrame } = {}
	for i = 1, #starParts do
		places[i] = CFrame.new(from + Stars.direction(i) * Config.Stars.Distance)
	end
	Workspace:BulkMoveTo(starParts, places, Enum.BulkMoveMode.FireCFrameChanged)
end

local function updateStars(darkness: number, now: number)
	local visible = darkness > 0.3
	if visible ~= starsShown then
		starsShown = visible
		starFolder.Parent = if visible then Workspace else nil
	end
	if not visible then
		return
	end
	local fade = math.clamp((darkness - 0.3) / 0.6, 0, 1)
	for i, p in starParts do
		-- Each star twinkles at its own pace.
		local twinkle = 0.12 + 0.12 * math.sin(now * (1.1 + i % 7 * 0.35) + i * 1.7)
		p.Transparency = 1 - fade * (1 - twinkle)
	end
end

-- Lamps -------------------------------------------------------------------------------

local LAMP_TAGS = { "NightLamp", "NightWindow", "NightLight" } -- NightLight: the village
local lampsOn = true

local function setLamp(lamp: Instance)
	if not lamp:IsA("BasePart") then
		return
	end
	if lamp:HasTag("NightWindow") then
		lamp.Material = if lampsOn then Enum.Material.Neon else Enum.Material.Glass
		lamp.Color = if lampsOn then Color3.fromRGB(255, 196, 120) else Color3.fromRGB(120, 150, 170)
		return
	end
	lamp.Material = if lampsOn then Enum.Material.Neon else Enum.Material.Glass
	local glow = lamp:FindFirstChildOfClass("PointLight")
	if glow then
		glow.Enabled = lampsOn
	end
end

local function setLamps(on: boolean)
	if on == lampsOn then
		return
	end
	lampsOn = on
	for _, tag in LAMP_TAGS do
		for _, lamp in CollectionService:GetTagged(tag) do
			setLamp(lamp)
		end
	end
end

local function watchLamps()
	for _, tag in LAMP_TAGS do
		-- Lamps can stream in at any time while you walk around.
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(lamp)
			setLamp(lamp)
			-- Its light can arrive a moment after the part.
			lamp.ChildAdded:Connect(function()
				setLamp(lamp)
			end)
		end)
		for _, lamp in CollectionService:GetTagged(tag) do
			setLamp(lamp)
		end
	end
end

function SkyController.init()
	local world = Config.Worlds[Config.Map.World]
	local day: Look = world
	local sunset: Look = Config.DayCycle.Sunset
	local night: Look = Config.DayCycle.Night

	local atmosphere = Lighting:WaitForChild("Atmosphere", 10)
	local sky = Lighting:FindFirstChildOfClass("Sky")
	if sky then
		sky.StarCount = Config.Stars.SkyStars
	end
	buildStars()
	watchLamps()

	local shower = 0 -- how red the sky is, 0..1
	local showerAir = SHOWER_AIR.Warning
	local fog, rain = 0, 0

	local function updateAir(dt: number)
		local hour = DayCycle.hour()
		local darkness = DayCycle.darkness(hour)
		local look = mix(day, sunset, DayCycle.glow(hour))
		look = mix(look, night, darkness)

		local weather = getText("Weather", "Clear")
		fog = approach(fog, if weather == "Fog" then 1 else 0, dt, 10)
		rain = approach(rain, if weather == "Rain" then 1 else 0, dt, 8)
		-- A soft haze hangs over the land around sunrise.
		local dawn = if DayCycle.enabled() then math.clamp(1 - math.abs(hour - 6.6) / 1.4, 0, 1) else 0
		look.AtmosphereDensity += fog * 0.24 + rain * 0.08 + dawn * 0.07
		look.AtmosphereHaze += fog * 2.2 + rain * 1.2 + dawn * 0.8
		look.Clouds += (0.95 - look.Clouds) * rain + 0.2 * fog
		look.Brightness *= 1 - rain * 0.35 - fog * 0.15
		local grey = Color3.fromRGB(165, 172, 182):Lerp(Color3.fromRGB(62, 70, 96), darkness)
		look.AtmosphereColor = look.AtmosphereColor:Lerp(grey, math.max(fog, rain) * 0.7)

		local phase = getText("ShowerPhase", "Idle")
		showerAir = SHOWER_AIR[phase] or showerAir
		shower = approach(shower, if SHOWER_AIR[phase] then 1 else 0, dt, 3)
		look.AtmosphereColor = look.AtmosphereColor:Lerp(showerAir.Color, shower)
		look.AtmosphereDecay = look.AtmosphereDecay:Lerp(showerAir.Decay, shower)
		look.AtmosphereDensity += (showerAir.Density - look.AtmosphereDensity) * shower

		Lighting.ClockTime = hour
		Lighting.Brightness = look.Brightness
		Lighting.OutdoorAmbient = look.OutdoorAmbient
		if atmosphere and atmosphere:IsA("Atmosphere") then
			atmosphere.Density = math.min(look.AtmosphereDensity, 0.6)
			atmosphere.Haze = look.AtmosphereHaze
			atmosphere.Glare = look.AtmosphereGlare
			atmosphere.Color = look.AtmosphereColor
			atmosphere.Decay = look.AtmosphereDecay
		end
		local clouds = Workspace.Terrain:FindFirstChildOfClass("Clouds")
		if clouds then
			clouds.Cover = math.clamp(look.Clouds, 0, 1)
			clouds.Color = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(95, 104, 130), math.max(darkness, rain * 0.6))
		end
		updateStars(darkness, os.clock())
		setLamps(darkness > 0.35)
	end

	updateAir(10) -- jump straight to the right sky when you join
	local elapsed = 0
	RunService.RenderStepped:Connect(function(dt)
		if starsShown then
			moveStars()
		end
		elapsed += dt
		if elapsed >= 0.1 then
			updateAir(elapsed)
			elapsed = 0
		end
	end)
end

return SkyController
