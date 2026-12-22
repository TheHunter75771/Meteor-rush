--!strict
--[[
	WaterController: moves the water near you, on this device only.

	- The water's color, clearness and waves follow the light and the weather.
	- Foam laps along the shores and swirls under the waterfall.
	- Lines of foam drift down the river, so you can see it flow.
	- Rings spread on the lakes: many in the rain, one now and then when it's dry.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Planet = require(ReplicatedStorage.Shared.Planet)
local DayCycle = require(ReplicatedStorage.Shared.DayCycle)
local NatureMeshes = require(script.Parent.Parent.NatureMeshes)
local NatureController = require(script.Parent.NatureController)
local WeatherController = require(script.Parent.WeatherController)

local WaterController = {}

local FOAM = Color3.fromRGB(226, 236, 236)
local settings = Config.Water
local random = Random.new()
local folder: Folder

-- Color and waves ----------------------------------------------------------------------

local rain = 0 -- how rainy the water looks, 0..1

local function updateLook()
	local terrain = Workspace.Terrain
	rain = WeatherController.rain()
	local dark = DayCycle.darkness(DayCycle.hour())
	terrain.WaterColor = settings.DayColor:Lerp(settings.RainColor, rain):Lerp(settings.NightColor, dark)
	terrain.WaterReflectance = settings.Shine
	terrain.WaterTransparency = settings.Clearness + (settings.RainClearness - settings.Clearness) * rain
	local wind = math.clamp(WeatherController.gust(), 0, 1)
	terrain.WaterWaveSize = settings.CalmWaves + (settings.WindyWaves - settings.CalmWaves) * wind
end

-- Shore foam ---------------------------------------------------------------------------

type Foam = { Part: BasePart, Rest: CFrame, Out: Vector3, Phase: number, Clear: number }

local lapping: { Foam } = {}
local known: { [Instance]: Foam } = {}
local swirling: { [Instance]: CFrame } = {}

local function pickFoam(eye: Vector3)
	table.clear(lapping)
	local range = settings.FoamRange * NatureController.quality()
	for _, part in CollectionService:GetTagged("ShoreFoam") do
		if not part:IsA("BasePart") then
			continue
		end
		local foam = known[part]
		if foam == nil then
			local out = part:GetAttribute("Out")
			if typeof(out) ~= "Vector3" then
				continue
			end
			local at = part.Position
			foam = {
				Part = part,
				Rest = part.CFrame,
				Out = out,
				-- Neighbors are nearly in step, so a wave seems to run along the shore.
				Phase = at.X * 0.045 + at.Z * 0.06,
				Clear = part.Transparency,
			}
			known[part] = foam
		end
		if (foam.Rest.Position - eye).Magnitude < range then
			table.insert(lapping, foam)
		end
	end
	for part in known do
		if part.Parent == nil then -- streamed out
			known[part] = nil
		end
	end
	for part in swirling do
		if part.Parent == nil then
			swirling[part] = nil
		end
	end
	for _, part in CollectionService:GetTagged("FallFoam") do
		if part:IsA("BasePart") and swirling[part] == nil then
			swirling[part] = part.CFrame
		end
	end
end

local function lap(now: number, eye: Vector3, parts: { BasePart }, places: { CFrame })
	local reach = 0.35 + WeatherController.gust() * 0.5
	for _, foam in lapping do
		-- Runs up the shore quickly, drags back slowly and thins out as it goes.
		local t = (now * 0.24 + foam.Phase) % 1
		local away = if t < 0.35 then 1 - t / 0.35 else (t - 0.35) / 0.65
		away = away * away * (3 - 2 * away)
		foam.Part.Transparency = foam.Clear + 0.35 * away
		table.insert(parts, foam.Part)
		table.insert(places, foam.Rest + foam.Out * (away * 2 - 1) * reach)
	end
	local index = 0
	for part, rest in swirling do
		index += 1
		if part:IsA("BasePart") and (rest.Position - eye).Magnitude < 260 then
			local sway = math.sin(now * 1.7 + index * 2)
			local at = rest * CFrame.new(sway * 0.4, 0, math.cos(now * 1.3 + index) * 0.4)
			table.insert(parts, part)
			table.insert(places, at * CFrame.Angles(0, math.sin(now * 0.5 + index) * 0.12, 0))
		end
	end
end

-- River --------------------------------------------------------------------------------

type Path = { Points: { Vector3 }, Starts: { number }, Length: number }
type Streak = { Part: BasePart, Path: Path?, At: number, Side: number, Age: number, Life: number, Speed: number }

local rivers: { Path } = {}
local streaks: { Streak } = {}
local surface = -2
local activePath: Path? = nil
local activeAt = 0

local function readRivers(paths: Instance)
	local level = paths:GetAttribute("Surface")
	surface = if typeof(level) == "number" then level else surface
	for _, value in paths:GetChildren() do
		if not value:IsA("StringValue") then
			continue
		end
		local path: Path = { Points = {}, Starts = {}, Length = 0 }
		for x, z in value.Value:gmatch("([%-%d%.]+),([%-%d%.]+)") do
			local point = Vector3.new(tonumber(x) or 0, surface + 0.07, tonumber(z) or 0)
			local before = path.Points[#path.Points]
			if before then
				path.Length += (point - before).Magnitude
			end
			table.insert(path.Points, point)
			table.insert(path.Starts, path.Length)
		end
		if #path.Points > 2 then
			table.insert(rivers, path)
		end
	end
end

-- The spot `distance` studs down the river, facing downstream.
local function along(path: Path, distance: number): CFrame
	local i = 1
	while i < #path.Points - 1 and path.Starts[i + 1] < distance do
		i += 1
	end
	local a, b = path.Points[i], path.Points[i + 1]
	local c = path.Points[math.min(i + 2, #path.Points)]
	local t = math.clamp((distance - path.Starts[i]) / math.max(path.Starts[i + 1] - path.Starts[i], 0.1), 0, 1)
	-- Turns gradually into the next stretch instead of snapping.
	local ahead = (b - a).Unit:Lerp(if c == b then (b - a).Unit else (c - b).Unit, t)
	local at = a:Lerp(b, t)
	return CFrame.lookAt(at, at + ahead)
end

local function findRiver(eye: Vector3)
	local best = 170
	activePath = nil
	for _, path in rivers do
		for i, point in path.Points do
			local distance = (point - eye).Magnitude
			if distance < best then
				best = distance
				activePath = path
				activeAt = path.Starts[i]
			end
		end
	end
end

local function drift(dt: number, parts: { BasePart }, places: { CFrame })
	local wanted = math.floor(settings.StreamFoam * NatureController.quality())
	for i, streak in streaks do
		streak.Age += dt
		local path = streak.Path
		if path == nil or streak.Age > streak.Life or streak.At > path.Length then
			-- Start over somewhere on the stretch near the player.
			path = if i <= wanted then activePath else nil
			streak.Path = path
			if path == nil then
				streak.Part.Transparency = 1
				continue
			end
			streak.At = math.clamp(activeAt + random:NextNumber(-110, 100), 0, path.Length)
			streak.Side = random:NextNumber(-5, 5)
			streak.Age = 0
			streak.Life = random:NextNumber(5, 9)
			-- The middle of a river runs faster than its edges.
			streak.Speed = settings.StreamSpeed * (1.25 - math.abs(streak.Side) * 0.12)
		end
		local current = path :: Path
		streak.At += streak.Speed * dt
		local fade = math.clamp(math.min(streak.Age, streak.Life - streak.Age) / 1.4, 0, 1)
		streak.Part.Transparency = 1 - 0.5 * fade
		table.insert(parts, streak.Part)
		table.insert(places, along(current, streak.At) * CFrame.new(streak.Side, i * 0.002, 0))
	end
end

local function makeStreaks()
	for i = 1, settings.StreamFoam do
		local piece = "FoamStream" .. (i % 3 + 1)
		local part = NatureMeshes.place(folder, piece, CFrame.identity, 1, FOAM, Enum.Material.SmoothPlastic)
		if part == nil then
			return -- not uploaded yet
		end
		part.Name = "StreamFoam"
		part.Transparency = 1
		part.CastShadow = false
		table.insert(streaks, { Part = part, Path = nil, At = 0, Side = 0, Age = 0, Life = 0, Speed = 0 })
	end
end

-- Rings on the lakes ---------------------------------------------------------------------

local function makeRings(): (Part, ParticleEmitter)
	local p = Instance.new("Part")
	p.Name = "WaterRings"
	p.Size = Vector3.new(60, 0.05, 60)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	local rings = Instance.new("ParticleEmitter")
	rings.Texture = "rbxasset://textures/particles/explosion01_shockwave_main.dds"
	rings.Color = ColorSequence.new(Color3.fromRGB(206, 222, 226))
	rings.LightInfluence = 1
	-- Lies flat: it faces the way it moves, which is up, too slowly to notice.
	rings.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
	rings.EmissionDirection = Enum.NormalId.Top
	rings.Speed = NumberRange.new(0.01)
	rings.SpreadAngle = Vector2.zero
	rings.Rotation = NumberRange.new(0, 360)
	rings.Lifetime = NumberRange.new(0.8, 1.5)
	rings.Size = NumberSequence.new(0.2, 2.4)
	rings.Transparency = NumberSequence.new(0.55, 1)
	rings.Rate = 0
	rings.Parent = p
	p.Parent = folder
	return p, rings
end

local function updateRings(part: Part, rings: ParticleEmitter, eye: Vector3)
	local nearest: BasePart? = nil
	local best = 260
	for _, marker in CollectionService:GetTagged("FishWater") do
		if marker:IsA("BasePart") then
			local distance = (marker.Position - eye).Magnitude
			if distance < best then
				best = distance
				nearest = marker
			end
		end
	end
	if nearest == nil then
		rings.Rate = 0
		return
	end
	-- As close to the player as fits inside the lake (the marker's radius is 60% of it).
	local radius = (tonumber(nearest:GetAttribute("Radius")) or 12) / 0.6
	local wide = math.min(60, radius)
	local room = math.max(0, radius * 0.8 - wide * 0.71)
	local toEye = (eye - nearest.Position) * Vector3.new(1, 0, 1)
	local shift = if toEye.Magnitude > room and room > 0 then toEye.Unit * room else toEye
	part.Size = Vector3.new(wide, 0.05, wide)
	part.CFrame = CFrame.new(nearest.Position + (if room > 0 then shift else Vector3.zero) + Vector3.yAxis * 0.1)
	rings.Rate = (0.5 + settings.RainRings * rain) * NatureController.quality()
end

function WaterController.init()
	if Config.Map.World ~= "Earth" then
		return
	end
	folder = Instance.new("Folder")
	folder.Name = "WaterLife"
	folder.Parent = Workspace
	local ringPart, rings = makeRings()
	local paths = ReplicatedStorage:FindFirstChild("WaterPaths")
	if paths then
		readRivers(paths)
		makeStreaks()
	end

	local slow, fast = 0.5, 0
	RunService.RenderStepped:Connect(function(dt)
		local camera = Workspace.CurrentCamera
		if camera == nil then
			return
		end
		local eye = camera.CFrame.Position
		if Planet.isAt(eye) then
			if slow < 1 then -- just arrived
				local terrain = Workspace.Terrain
				local water = Config.Planet.Water
				terrain.WaterColor = water.Color
				terrain.WaterTransparency = water.Clearness
				terrain.WaterReflectance = water.Shine
				terrain.WaterWaveSize = water.Waves
				rings.Rate = 0
				slow = 1 -- Earth's water is back at once when you are
			end
			return
		end
		slow += dt
		if slow >= 0.5 then
			updateLook()
			pickFoam(eye)
			findRiver(eye)
			updateRings(ringPart, rings, eye)
			slow = 0
		end
		-- 30 times a second is smooth enough for foam.
		fast += dt
		if fast < 1 / 30 then
			return
		end
		local parts: { BasePart } = {}
		local places: { CFrame } = {}
		lap(os.clock(), eye, parts, places)
		drift(fast, parts, places)
		fast = 0
		if #parts > 0 then
			Workspace:BulkMoveTo(parts, places, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end)
end

return WaterController
