--!strict
--[[
	NatureController: small movements that make the land feel alive, on this
	device only.

	- Trees near you sway in the wind (harder when it's breezy).
	- The windmill turns, faster in strong wind.
	- Leaves drift down in the wind (see Leaves).
	- Fireflies come out at night.

	It also measures how fast the device runs. NatureController.quality() drops
	from 1 towards 0.25 on slow devices, and wildlife uses it too. The graphics
	setting can fix it at low or full (see Options).
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Planet = require(ReplicatedStorage.Shared.Planet)
local Leaves = require(script.Parent.Parent.Leaves)
local Options = require(script.Parent.Parent.Options)
local WeatherController = require(script.Parent.WeatherController)

local NatureController = {}

export type Region = "Hub" | "Forest" | "Lake" | "Canyon" | "Meadow"

local WOODS_RANGE = 45 -- studs: trees closer than this count as woods around you

local BEHIND = 25 -- studs behind the camera where trees stop moving (their crowns reach that far)

local quality = 1

function NatureController.quality(): number
	return Options.quality(quality)
end

-- Which part of the map a point is in. (The server's EarthShape has the exact
-- borders; this quick version is close enough for leaves and animals.)
function NatureController.regionAt(position: Vector3): Region
	if (position * Vector3.new(1, 0, 1)).Magnitude < Config.Map.HubRadius then
		return "Hub"
	end
	local degrees = math.deg(math.atan2(position.Z, position.X)) % 360
	if degrees < 90 then
		return "Forest"
	elseif degrees < 180 then
		return "Lake"
	elseif degrees < 270 then
		return "Canyon"
	end
	return "Meadow"
end

-- Swaying trees ---------------------------------------------------------------------

type Tree = { Base: Vector3, Leaves: { BasePart }, Rest: { CFrame }, Phase: number }

type Candidate = { Model: Instance, Trunk: BasePart, Distance: number }

local swaying: { [Instance]: Tree } = {}

-- How deep the camera is in the woods: 0 in the open, 1 with trees close all around.
local woods = 0

function NatureController.woods(): number
	return woods
end

local function rest(tree: Tree)
	for i, leaf in tree.Leaves do
		if leaf.Parent then
			leaf.CFrame = tree.Rest[i]
		end
	end
end

local function pickTrees(eye: Vector3)
	local near: { Candidate } = {}
	local close = 0
	for _, model in CollectionService:GetTagged("SwayTree") do
		local trunk = model:FindFirstChild("Trunk")
		if trunk and trunk:IsA("BasePart") then
			local distance = (trunk.Position - eye).Magnitude
			close += math.max(0, 1 - distance / WOODS_RANGE)
			if distance < Config.Life.SwayRange then
				table.insert(near, { Model = model, Trunk = trunk, Distance = distance })
			end
		end
	end
	woods = math.clamp((close - 0.7) / 1.8, 0, 1)
	table.sort(near, function(a: Candidate, b: Candidate)
		return a.Distance < b.Distance
	end)
	local keep: { [Instance]: boolean } = {}
	for i = 1, math.min(#near, math.floor(Config.Life.SwayTrees * NatureController.quality())) do
		local pick = near[i]
		keep[pick.Model] = true
		local known = swaying[pick.Model]
		-- Leaves can stream in after the trunk; start over when more arrive.
		local count = 0
		for _, child in pick.Model:GetChildren() do
			if child ~= pick.Trunk and child:IsA("BasePart") and child.Name ~= "Bark" then
				count += 1
			end
		end
		if known and #known.Leaves == count then
			continue
		end
		if known then
			rest(known)
		end
		local leaves: { BasePart } = {}
		local places: { CFrame } = {}
		for _, child in pick.Model:GetChildren() do
			if child ~= pick.Trunk and child:IsA("BasePart") and child.Name ~= "Bark" then
				table.insert(leaves, child)
				table.insert(places, child.CFrame)
			end
		end
		local position = pick.Trunk.Position
		swaying[pick.Model] = {
			Base = position - Vector3.yAxis * pick.Trunk.Size.X / 2,
			Leaves = leaves,
			Rest = places,
			Phase = position.X * 0.13 + position.Z * 0.07,
		}
	end
	for model, tree in swaying do
		if not keep[model] then
			rest(tree)
			swaying[model] = nil
		end
	end
end

-- Moving leaves also makes their shadow be drawn anew, so trees behind you wait.
local function sway(now: number, view: CFrame)
	local gust = WeatherController.gust()
	local direction = WeatherController.windDirection()
	local up = Vector3.yAxis
	local axis = up:Cross(direction)
	local parts: { BasePart } = {}
	local places: { CFrame } = {}
	for _, tree in swaying do
		if (tree.Base - view.Position):Dot(view.LookVector) < -BEHIND then
			continue
		end
		-- Bends downwind and wobbles; leaves shake a bit out of step.
		local lean = gust * 0.022 + math.sin(now * 1.3 + tree.Phase) * (0.006 + gust * 0.02)
		for i, leaf in tree.Leaves do
			if leaf.Parent then
				local flutter = math.sin(now * 2.7 + tree.Phase + i) * (0.003 + gust * 0.008)
				local pivot = CFrame.new(tree.Base)
				local bend = pivot * CFrame.fromAxisAngle(axis, lean + flutter) * pivot:Inverse()
				table.insert(parts, leaf)
				table.insert(places, bend * tree.Rest[i])
			end
		end
	end
	if #parts > 0 then
		Workspace:BulkMoveTo(parts, places, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- Windmill --------------------------------------------------------------------------

local millAngle = 0

local function turnWindmills(eye: Vector3, dt: number)
	millAngle += dt * (0.25 + WeatherController.gust() * 1.1)
	for _, model in CollectionService:GetTagged("WindmillBlades") do
		if not model:IsA("Model") then
			continue
		end
		local start = model:GetAttribute("StartPivot")
		if typeof(start) ~= "CFrame" then
			if model.PrimaryPart == nil then
				continue -- not streamed in yet
			end
			start = model:GetPivot()
			model:SetAttribute("StartPivot", start)
		end
		local pivot = start :: CFrame
		if (pivot.Position - eye).Magnitude < 650 then
			model:PivotTo(pivot * CFrame.Angles(0, 0, millAngle))
		end
	end
end

-- Things in the air --------------------------------------------------------------------

local function airEmitter(name: string, size: Vector3): (Part, ParticleEmitter)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	local emitter = Instance.new("ParticleEmitter")
	emitter.Rate = 0
	emitter.Parent = p
	p.Parent = Workspace
	return p, emitter
end

function NatureController.init()
	if Config.Map.World ~= "Earth" then
		return
	end
	local flyPart, flies = airEmitter("Fireflies", Vector3.new(90, 9, 90))
	flies.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	flies.Color = ColorSequence.new(Color3.fromRGB(214, 255, 110))
	flies.LightEmission = 1
	flies.LightInfluence = 0
	flies.Size = NumberSequence.new(0.5)
	-- Blink on and off a few times.
	flies.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.15, 0),
		NumberSequenceKeypoint.new(0.35, 1),
		NumberSequenceKeypoint.new(0.55, 0),
		NumberSequenceKeypoint.new(0.75, 1),
		NumberSequenceKeypoint.new(0.88, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	flies.Lifetime = NumberRange.new(5, 8)
	flies.Speed = NumberRange.new(0.6, 2)
	flies.SpreadAngle = Vector2.new(180, 180)

	local slow, swayTime, frames, frameTime = 0, 0, 0, 0
	RunService.RenderStepped:Connect(function(dt)
		local camera = Workspace.CurrentCamera
		if camera == nil then
			return
		end
		local eye = camera.CFrame.Position
		local away = Planet.isAt(eye)
		local gust = WeatherController.gust()
		turnWindmills(eye, dt)
		Leaves.step(eye, gust, WeatherController.windDirection(), dt)

		-- 20 times a second is smooth enough for leaves.
		swayTime += dt
		if swayTime >= 0.05 then
			swayTime = 0
			sway(os.clock(), camera.CFrame)
		end

		frames += 1
		frameTime += dt
		slow += dt
		if slow < 1 then
			return
		end
		slow = 0
		pickTrees(eye)

		local region = NatureController.regionAt(eye)
		local night = Workspace:GetAttribute("IsNight") == true
		local weather = Workspace:GetAttribute("Weather")
		local cold = weather == "Rain" or weather == "Snow" or WeatherController.snowCover() > 0.2
		local share = if away then 0 else (0.4 + gust * 0.6) * (1 - WeatherController.snowCover())
		Leaves.setPlace(region, share * NatureController.quality())
		flyPart.CFrame = CFrame.new(eye - Vector3.yAxis * 4)
		local flyPlace = region ~= "Canyon" and region ~= "Hub" and not away
		flies.Rate = if night and flyPlace and not cold then 9 * NatureController.quality() else 0

		-- Every few seconds, check whether the device keeps up.
		if frameTime > 5 then
			local fps = frames / frameTime
			if fps < Config.Life.SlowFps then
				quality = math.max(0.25, quality - 0.25)
			elseif fps > Config.Life.SlowFps + 18 then
				quality = math.min(1, quality + 0.05)
			end
			frames, frameTime = 0, 0
		end
	end)
end

return NatureController
