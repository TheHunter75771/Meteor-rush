--!strict
--[[
	SkyLifeController: things to look up at, on this device only.

	- Hot-air balloons drift slowly around the map. Their burners glow at night.
	- Little shooting stars streak across the night sky. (Real meteors are much
	  bigger, brighter and slower; see MeteorFallController.)
	- Mist rises off the lakes at night and in the early morning.
]]

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Planet = require(ReplicatedStorage.Shared.Planet)
local DayCycle = require(ReplicatedStorage.Shared.DayCycle)
local NatureController = require(script.Parent.NatureController)
local WeatherController = require(script.Parent.WeatherController)

local SkyLifeController = {}

local random = Random.new()
local folder: Folder
local M = Enum.Material

local function bit(size: Vector3, color: Color3, material: Enum.Material, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Size = size
	p.Color = color
	p.Material = material
	p.Shape = shape or Enum.PartType.Block
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = folder
	return p
end

-- Hot-air balloons --------------------------------------------------------------------

type Balloon = { Parts: { BasePart }, Offsets: { CFrame }, Flame: Part, Light: PointLight, Index: number }

local balloons: { Balloon } = {}
local BALLOON_COLORS = {
	{ Color3.fromRGB(226, 78, 66), Color3.fromRGB(250, 226, 170) },
	{ Color3.fromRGB(64, 132, 196), Color3.fromRGB(246, 200, 86) },
	{ Color3.fromRGB(110, 170, 92), Color3.fromRGB(246, 240, 226) },
	{ Color3.fromRGB(150, 98, 186), Color3.fromRGB(250, 170, 120) },
}
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90))

local function makeBalloon(index: number)
	local colors = BALLOON_COLORS[(index - 1) % #BALLOON_COLORS + 1]
	local parts: { BasePart } = {}
	local offsets: { CFrame } = {}
	local function add(p: Part, offset: CFrame): Part
		table.insert(parts, p)
		table.insert(offsets, offset)
		return p
	end
	-- The envelope: a stack of rings that follows a balloon's outline.
	local widths = { 7, 12, 18, 23, 26, 27, 26, 22, 15 }
	for i, width in widths do
		local color = colors[if i % 3 == 0 then 2 else 1]
		local ring = bit(Vector3.new(3.4, width, width), color, M.Fabric, Enum.PartType.Cylinder)
		add(ring, CFrame.new(0, 9 + i * 3.2, 0) * UPRIGHT)
	end
	add(bit(Vector3.new(4.4, 3.4, 4.4), Color3.fromRGB(150, 108, 66), M.WoodPlanks), CFrame.new(0, 0, 0))
	add(bit(Vector3.new(4.9, 0.5, 4.9), Color3.fromRGB(96, 66, 44), M.Wood), CFrame.new(0, 1.8, 0))
	for _, x in { -1, 1 } do
		for _, z in { -1, 1 } do
			local rope = bit(Vector3.new(0.15, 9, 0.15), Color3.fromRGB(90, 76, 60), M.Fabric)
			add(rope, CFrame.new(x * 2.4, 6.2, z * 2.4) * CFrame.Angles(z * 0.09, 0, -x * 0.09))
		end
	end
	local flame = add(bit(Vector3.new(1.2, 2.4, 1.2), Color3.fromRGB(255, 170, 70), M.Neon), CFrame.new(0, 7.4, 0))
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 170, 90)
	light.Range = 45
	light.Brightness = 0
	light.Parent = flame
	table.insert(balloons, { Parts = parts, Offsets = offsets, Flame = flame, Light = light, Index = index })
end

local function moveBalloons(night: boolean)
	-- From the server clock, so everyone sees them in the same place.
	local now = Workspace:GetServerTimeNow() % 100000
	local moved: { BasePart } = {}
	local places: { CFrame } = {}
	for _, balloon in balloons do
		local i = balloon.Index
		local radius = 330 + (i * 137) % 260
		local angle = i * 2.4 + now * Config.Life.BalloonSpeed / radius
		local height = 125 + (i * 53) % 60 + math.sin(now * 0.13 + i * 2) * 9
		local position = Vector3.new(math.cos(angle) * radius, height, math.sin(angle) * radius)
		local place = CFrame.new(position)
			* CFrame.Angles(math.sin(now * 0.5 + i) * 0.03, now * 0.03 + i, math.cos(now * 0.4 + i) * 0.03)
		for k, p in balloon.Parts do
			table.insert(moved, p)
			table.insert(places, place * balloon.Offsets[k])
		end
		-- The burner fires in short bursts, which light up the whole balloon.
		local burning = math.sin(now * 0.8 + i * 3) > 0.35
		balloon.Flame.Transparency = if burning then 0.1 else 1
		balloon.Light.Brightness = if burning and night then 3 else 0
	end
	if #moved > 0 then
		Workspace:BulkMoveTo(moved, places, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- Shooting stars -----------------------------------------------------------------------

local function shootingStar()
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end
	local angle, up = random:NextNumber(0, 6.28), random:NextNumber(0.55, 1.1)
	local direction = Vector3.new(math.cos(angle) * math.cos(up), math.sin(up), math.sin(angle) * math.cos(up))
	local from = camera.CFrame.Position + direction * 560
	local side = direction:Cross(Vector3.yAxis).Unit * (if random:NextNumber() < 0.5 then 1 else -1)
	local to = from + side * random:NextNumber(110, 190) - Vector3.yAxis * random:NextNumber(30, 70)
	local head = bit(Vector3.one * 1.1, Color3.fromRGB(235, 244, 255), M.Neon, Enum.PartType.Ball)
	head.CFrame = CFrame.new(from)
	local a, b = Instance.new("Attachment"), Instance.new("Attachment")
	a.Position, b.Position = Vector3.yAxis * 0.5, Vector3.yAxis * -0.5
	a.Parent, b.Parent = head, head
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a, b
	trail.FaceCamera = true
	trail.Lifetime = 0.45
	trail.LightEmission = 1
	trail.LightInfluence = 0
	trail.Color = ColorSequence.new(Color3.fromRGB(210, 230, 255))
	trail.Transparency = NumberSequence.new(0.2, 1)
	trail.WidthScale = NumberSequence.new(1, 0)
	trail.Parent = head
	local seconds = random:NextNumber(0.5, 0.9)
	TweenService:Create(head, TweenInfo.new(seconds, Enum.EasingStyle.Linear), { CFrame = CFrame.new(to) }):Play()
	TweenService
		:Create(head, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Transparency = 1 })
		:Play()
	Debris:AddItem(head, seconds + 0.6)
end

-- Lake mist -------------------------------------------------------------------------------

type Mist = { Part: Part, Emitter: ParticleEmitter, Radius: number }

local mists: { [Instance]: Mist } = {}

local function makeMist(marker: BasePart): Mist
	local reach = marker:GetAttribute("Radius")
	local radius = if typeof(reach) == "number" then reach / 0.6 else 20
	local p = bit(Vector3.new(radius * 1.7, 1, radius * 1.7), Color3.new(1, 1, 1), M.SmoothPlastic)
	p.Transparency = 1
	p.CFrame = CFrame.new(marker.Position + Vector3.yAxis * 1.5)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
	emitter.Color = ColorSequence.new(Color3.fromRGB(222, 232, 242))
	emitter.LightInfluence = 0.9
	emitter.Size = NumberSequence.new(10, 20)
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.3, 0.86),
		NumberSequenceKeypoint.new(0.7, 0.88),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(9, 14)
	emitter.Speed = NumberRange.new(0.2, 0.8)
	emitter.RotSpeed = NumberRange.new(-6, 6)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.Rate = 0
	emitter.Parent = p
	return { Part = p, Emitter = emitter, Radius = radius }
end

local function updateMist(eye: Vector3, hour: number)
	-- Thickest around sunrise, some through the night, gone by mid-morning.
	local dawn = math.clamp(1 - math.abs(hour - 6) / 2, 0, 1)
	local amount = math.max(dawn, DayCycle.darkness(hour) * 0.45) * NatureController.quality()
	for _, marker in CollectionService:GetTagged("FishWater") do
		if marker:IsA("BasePart") and mists[marker] == nil then
			mists[marker] = makeMist(marker)
		end
	end
	for marker, mist in mists do
		if marker.Parent == nil then -- streamed out
			mist.Part:Destroy()
			mists[marker] = nil
		else
			local near = (mist.Part.Position - eye).Magnitude < 420
			mist.Emitter.Rate = if near then amount * math.clamp(mist.Radius / 14, 1, 6) else 0
		end
	end
end

function SkyLifeController.init()
	if Config.Map.World ~= "Earth" then
		return
	end
	folder = Instance.new("Folder")
	folder.Name = "SkyLife"
	folder.Parent = Workspace
	for i = 1, Config.Life.Balloons do
		makeBalloon(i)
	end

	local slow = 0
	local nextStar = 0
	RunService.RenderStepped:Connect(function(dt)
		local night = Workspace:GetAttribute("IsNight") == true
		moveBalloons(night)
		slow += dt
		if slow < 0.5 then
			return
		end
		slow = 0
		local camera = Workspace.CurrentCamera
		if camera == nil then
			return
		end
		local hour = DayCycle.hour()
		if Planet.isAt(camera.CFrame.Position) then
			return
		end
		updateMist(camera.CFrame.Position, hour)
		local now = os.clock()
		if now >= nextStar then
			nextStar = now + Config.Stars.ShootingEvery * random:NextNumber(0.4, 1.6)
			local open = WeatherController.clouds() < 0.55 and WeatherController.fog() < 0.5
			if DayCycle.darkness(hour) > 0.8 and open then
				shootingStar()
			end
		end
	end)
end

return SkyLifeController
