--!strict
--[[
	SkyController: draws the sky on this device.

	- Moves the sun and moon, and blends the light between day, sunset and night
	  (looks are in Config.Worlds.Earth and Config.DayCycle).
	- Fills the night with stars. The big ones are real parts far away, because
	  every meteor falls from one of them (see MeteorFallController).
	- Adds clouds, fog and grey light for the weather, and the red sky of a meteor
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
local WorldEvents = require(ReplicatedStorage.Shared.WorldEvents)
local NatureController = require(script.Parent.NatureController)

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
	Warning = { Color = Color3.fromRGB(214, 128, 92), Decay = Color3.fromRGB(140, 66, 48), Density = 0.34 },
	Active = { Color = Color3.fromRGB(222, 108, 72), Decay = Color3.fromRGB(126, 48, 44), Density = 0.36 },
}

-- Light that reaches places which can't see the sky (deep woods, rooms), as a share
-- of the light outside. Without it they are pitch black.
local SHADE_LIGHT = 0.9
-- Deep in the woods your eyes open up, as they do in life: shade gets this much more light.
local WOODS_SHADE = 0.45
local WOODS_EXPOSURE = 0.3

local function lightShade(outside: Color3, share: number?)
	Lighting.OutdoorAmbient = outside
	Lighting.Ambient = Color3.new():Lerp(outside, share or SHADE_LIGHT)
end

local AURORA_LIGHT = Color3.fromRGB(70, 150, 132)

-- Moves `value` towards `target` so it takes about `seconds` to get there.
local function approach(value: number, target: number, dt: number, seconds: number): number
	return value + (target - value) * math.min(1, dt * 3 / seconds)
end

local function getText(name: string, fallback: string): string
	local value = Workspace:GetAttribute(name)
	return if typeof(value) == "string" then value else fallback
end

-- One of the weather numbers from the server (see SkyService), 0 to 1.
local function getAmount(name: string): number
	local value = Workspace:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

-- While the camera is in space the sky has no air, and the sun is low and bright.
local SPACE_HOUR = 16
local SPACE_LIGHT = Color3.fromRGB(52, 58, 80)
local inSpace = false
local redraw: (() -> ())? = nil
local planetLook: Config.WorldLook? = nil
local planetHour = 0

function SkyController.setSpace(on: boolean)
	inSpace = on
	if redraw then
		redraw()
	end
end

-- Shows the sky of another planet, or Earth's again (nil). It always stays the same
-- hour there, and Earth's weather and showers don't reach it.
function SkyController.setPlanet(look: Config.WorldLook?)
	planetLook = look
	planetHour = if look then look.ClockTime else 0
	if redraw then
		redraw()
	end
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
	local fog, rain, cloudy = 0, 0, 0
	local snow, cover = 0, 0 -- falling, and lying on the land
	local aurora = 0 -- northern lights, 0..1
	local shade = 0 -- a cloud in front of the sun, 0..1
	local woods = 0 -- trees all around the camera, 0..1
	local gloomy = false
	local softness = Lighting.ShadowSoftness
	local firstClouds = Workspace.Terrain:FindFirstChildOfClass("Clouds")
	local thickness = if firstClouds then firstClouds.Density else 0.6
	local tint = Instance.new("ColorCorrectionEffect")
	tint.Name = "WeatherTint" -- colors go a little dull under a grey sky
	tint.Parent = Lighting

	local function updateAir(dt: number)
		if inSpace then
			Lighting.ClockTime = SPACE_HOUR
			Lighting.Brightness = 2.1 -- more burns out the white ship and the bright side of a world
			lightShade(SPACE_LIGHT)
			Lighting.ExposureCompensation = 0
			tint.Saturation = 0
			tint.Contrast = 0
			if atmosphere and atmosphere:IsA("Atmosphere") then
				atmosphere.Density = 0
				atmosphere.Haze = 0
				atmosphere.Glare = 0
			end
			updateStars(0, 0)
			return
		end
		local there = planetLook
		if there then
			Lighting.ClockTime = planetHour
			Lighting.Brightness = there.Brightness
			lightShade(there.OutdoorAmbient, there.AmbientShare)
			Lighting.ExposureCompensation = there.Exposure or 0
			Lighting.ShadowSoftness = softness
			tint.Saturation = there.Saturation or 0
			tint.Contrast = 0
			if atmosphere and atmosphere:IsA("Atmosphere") then
				atmosphere.Density = there.AtmosphereDensity
				atmosphere.Haze = there.AtmosphereHaze
				atmosphere.Glare = there.AtmosphereGlare
				atmosphere.Color = there.AtmosphereColor
				atmosphere.Decay = there.AtmosphereDecay
			end
			local clouds = Workspace.Terrain:FindFirstChildOfClass("Clouds")
			if clouds then
				clouds.Cover = there.Clouds
			end
			updateStars(1, os.clock())
			return
		end
		local hour = DayCycle.hour()
		local darkness = DayCycle.darkness(hour)
		local look = mix(day, sunset, DayCycle.glow(hour))
		look = mix(look, night, darkness)

		fog = approach(fog, getAmount("FogAmount"), dt, 4)
		rain = approach(rain, getAmount("RainAmount"), dt, 4)
		snow = approach(snow, getAmount("SnowAmount"), dt, 4)
		cover = approach(cover, getAmount("SnowCover"), dt, 4)
		cloudy = approach(cloudy, getAmount("CloudAmount"), dt, 4)
		-- A soft haze hangs over the land around sunrise.
		local dawn = if DayCycle.enabled() then math.clamp(1 - math.abs(hour - 6.6) / 1.4, 0, 1) else 0
		-- Fog, heavy rain and thick snow hide the distance.
		look.AtmosphereDensity += fog * 0.26 + rain * 0.1 + snow * 0.15 + dawn * 0.07
		look.AtmosphereHaze += fog * 2.4 + rain * 1.2 + snow * 1.8 + cloudy * 0.4 + dawn * 0.8
		look.AtmosphereGlare *= 1 - math.max(cloudy, fog)
		look.Clouds += (0.97 - look.Clouds) * cloudy + 0.1 * fog
		-- Clouds take the sun away but spread its light, so shadows go soft and faint.
		look.Brightness *= (1 - cloudy * 0.42) * (1 - rain * 0.2) * (1 - fog * 0.2)
		-- Now and then a passing cloud covers the sun, and the land dims for a while.
		local drifting = math.noise((Workspace:GetServerTimeNow() % 36000) / 26, 6.4) + look.Clouds * 0.35
		local passing = math.clamp((drifting - 0.25) / 0.2, 0, 1) * (1 - cloudy) * (1 - darkness) * (1 - fog)
		shade = approach(shade, passing, dt, 5)
		look.Brightness *= 1 - 0.4 * shade
		local grey = Color3.fromRGB(176, 178, 180):Lerp(Color3.fromRGB(62, 70, 96), darkness)
		local soft = grey:Lerp(Color3.new(), 0.12 + rain * 0.1)
		look.OutdoorAmbient = look.OutdoorAmbient:Lerp(soft, cloudy * 0.65 * (1 - darkness * 0.6))
		look.AtmosphereColor = look.AtmosphereColor:Lerp(grey, math.max(fog, cloudy * 0.6, rain * 0.8) * 0.8)
		-- The far side of the air has to turn grey as well, or rain looks like deep blue water.
		local greyFar = Color3.fromRGB(138, 141, 144):Lerp(Color3.fromRGB(40, 45, 62), darkness)
		look.AtmosphereDecay = look.AtmosphereDecay:Lerp(greyFar, math.max(fog, cloudy * 0.8, rain, snow) * 0.9)
		-- Snowy air is pale, and white land throws the light back up, also at night.
		local pale = Color3.fromRGB(214, 222, 234):Lerp(Color3.fromRGB(84, 96, 128), darkness)
		look.AtmosphereColor = look.AtmosphereColor:Lerp(pale, snow * 0.8)
		look.OutdoorAmbient = look.OutdoorAmbient:Lerp(pale, cover * (0.16 + 0.1 * darkness))

		local phase = getText("ShowerPhase", "Idle")
		showerAir = SHOWER_AIR[phase] or showerAir
		shower = approach(shower, if SHOWER_AIR[phase] then 1 else 0, dt, 3)
		-- The burning sky glows more quietly at night, so it doesn't look like neon.
		local ember = showerAir.Color:Lerp(Color3.new(), darkness * 0.5)
		local emberFar = showerAir.Decay:Lerp(Color3.new(), darkness * 0.45)
		look.AtmosphereColor = look.AtmosphereColor:Lerp(ember, shower * 0.85)
		look.AtmosphereDecay = look.AtmosphereDecay:Lerp(emberFar, shower * 0.85)
		look.AtmosphereDensity += (showerAir.Density - look.AtmosphereDensity) * shower

		-- Northern lights clear the sky and color the land a little.
		aurora = approach(aurora, if WorldEvents.isOn("Aurora") then darkness else 0, dt, 6)
		look.OutdoorAmbient = look.OutdoorAmbient:Lerp(AURORA_LIGHT, aurora * 0.45)
		look.Clouds *= 1 - 0.9 * aurora
		look.AtmosphereHaze *= 1 - 0.5 * aurora

		Lighting.ClockTime = hour
		Lighting.Brightness = look.Brightness
		-- Nights in the woods are light enough already.
		woods = approach(woods, NatureController.woods() * (1 - darkness), dt, 3)
		lightShade(look.OutdoorAmbient, SHADE_LIGHT + WOODS_SHADE * woods)
		Lighting.ShadowSoftness = softness + (1 - softness) * math.max(cloudy, fog, shade * 0.6)
		-- Your eyes get used to the dark: gloomy days and nights are shown a little brighter.
		Lighting.ExposureCompensation = 0.18 * math.max(cloudy * 0.6, rain) + 0.6 * darkness + WOODS_EXPOSURE * woods
		tint.Saturation = -0.16 * math.max(cloudy, fog) * (1 - shower)
		tint.Contrast = -0.08 * darkness -- keeps shapes visible in the dark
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
			-- Rain clouds are thick and dark underneath.
			clouds.Density = thickness + (0.95 - thickness) * math.max(cloudy * 0.6, rain, snow * 0.7)
			local heavy = math.max(darkness, cloudy * 0.3, rain * 0.8)
			clouds.Color = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(95, 104, 130), heavy)
		end
		updateStars(darkness * (1 - 0.75 * math.max(cloudy, fog * 0.6)), os.clock())
		-- People light their lamps in a dark storm too, and when it snows hard.
		gloomy = math.max(rain, snow) > (if gloomy then 0.55 else 0.8)
		setLamps(darkness > 0.35 or gloomy)
	end

	redraw = function()
		updateAir(0)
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
