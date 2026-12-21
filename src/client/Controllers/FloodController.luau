--!strict
--[[
	FloodController: the flood water, drawn on this device.

	The server only says how high the water stands (Shared.Flood). It is one flat
	muddy sheet over the whole map, so it fills the dips and riverbanks first, and
	the plots and the village only in a long storm. It never touches the terrain,
	so nothing has to be put back afterwards and it costs almost nothing.

	- Rings from the rain, foam and broken boards drifting along near the camera.
	- Boats and lily pads (tag "Floats") rise with the water.
	- Deep water slows you down and splashes. It never hurts, blocks or carries
	  anyone away.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Planet = require(ReplicatedStorage.Shared.Planet)
local Flood = require(ReplicatedStorage.Shared.Flood)
local NatureController = require(script.Parent.NatureController)
local NatureMeshes = require(script.Parent.Parent.NatureMeshes)
local SprintController = require(script.Parent.SprintController)
local WeatherController = require(script.Parent.WeatherController)

local FloodController = {}

local settings = Config.Weather.Flood
local player = Players.LocalPlayer
local random = Random.new()

local MUD = Color3.fromRGB(106, 102, 86)
local FOAM = Color3.fromRGB(196, 188, 168)
local BOARD = Color3.fromRGB(112, 84, 58)
local LAKES = -2 -- where lakes and rivers normally stand
local SHEET = 2048 -- the largest a part can be, and wider than the land

local folder: Folder
local sheet: Part
local ringPart: Part
local rings: ParticleEmitter
local splashPart: Part
local splash: ParticleEmitter
local shown = settings.Lowest -- the level on screen, gliding after the server's

local function part(name: string, size: Vector3, transparency: number): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = transparency
	p.Parent = folder
	return p
end

local function build()
	sheet = part("Flood", Vector3.new(SHEET, 0.1, SHEET), 0.22)
	sheet.Color = MUD
	sheet.Material = Enum.Material.SmoothPlastic
	sheet.Reflectance = 0.3 -- shows the grey sky, or it looks like mud

	ringPart = part("FloodRings", Vector3.new(80, 0.05, 80), 1)
	rings = Instance.new("ParticleEmitter")
	rings.Texture = "rbxasset://textures/particles/explosion01_shockwave_main.dds"
	rings.Color = ColorSequence.new(Color3.fromRGB(214, 210, 196))
	rings.LightInfluence = 1
	-- Lies flat: it faces the way it moves, which is up, too slowly to notice.
	rings.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
	rings.EmissionDirection = Enum.NormalId.Top
	rings.Speed = NumberRange.new(0.01)
	rings.SpreadAngle = Vector2.zero
	rings.Lifetime = NumberRange.new(0.7, 1.3)
	rings.Size = NumberSequence.new(0.2, 2.2)
	rings.Transparency = NumberSequence.new(0.5, 1)
	rings.Rate = 0
	rings.Parent = ringPart

	splashPart = part("FloodSplash", Vector3.new(2.4, 0.1, 2.4), 1)
	splash = Instance.new("ParticleEmitter")
	splash.Texture = "rbxasset://textures/particles/smoke_main.dds"
	splash.Color = ColorSequence.new(FOAM)
	splash.LightInfluence = 1
	splash.Size = NumberSequence.new(0.5, 1.3)
	splash.Transparency = NumberSequence.new(0.45, 1)
	splash.Lifetime = NumberRange.new(0.3, 0.6)
	splash.Speed = NumberRange.new(4, 8)
	splash.SpreadAngle = Vector2.new(50, 50)
	splash.Acceleration = Vector3.new(0, -30, 0)
	splash.Rate = 0
	splash.Parent = splashPart
end

-- Things that drift by ------------------------------------------------------------------

type Drift =
	{ Part: BasePart, At: Vector3, Turn: number, Spin: number, Board: boolean, Middle: CFrame, Placed: boolean }

local drifts: { Drift } = {}
local DRIFTS = 14
local DRIFT_RANGE = 90

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.FilterDescendantsInstances = { Workspace.Terrain }
groundParams.IgnoreWater = true

local function flooded(x: number, z: number): boolean
	local hit = Workspace:Raycast(Vector3.new(x, 60, z), Vector3.new(0, -120, 0), groundParams)
	return hit ~= nil and shown - hit.Position.Y > 0.35
end

local function makeDrifts()
	for i = 1, DRIFTS do
		local isBoard = i % 3 == 0
		local name = if isBoard then "Board" .. (i % 2 + 1) else "FoamStream" .. (i % 3 + 1)
		local color = if isBoard then BOARD else FOAM
		local material = if isBoard then Enum.Material.Wood else Enum.Material.SmoothPlastic
		local scale = if isBoard then 0.7 else 0.9
		local p = NatureMeshes.place(folder, name, CFrame.identity, scale, color, material)
		local middle = CFrame.identity
		if p then
			middle = NatureMeshes.offset(name, scale)
			if isBoard then
				middle = CFrame.Angles(math.rad(90), 0, 0) * middle -- lying flat
			end
		elseif isBoard then
			local plain = part("FloodBoard", Vector3.new(4, 0.2, 0.7), 0)
			plain.Color = color
			plain.Material = Enum.Material.WoodPlanks
			p = plain
		else
			continue -- no foam before the meshes are uploaded
		end
		local piece = p :: BasePart
		piece.Name = "FloodDrift"
		piece.Transparency = 1
		piece.CastShadow = false
		table.insert(drifts, {
			Part = piece,
			At = Vector3.zero,
			Turn = random:NextNumber(0, 6.28),
			Spin = random:NextNumber(-0.25, 0.25),
			Board = isBoard,
			Middle = middle,
			Placed = false,
		})
	end
end

local function updateDrifts(eye: Vector3, dt: number)
	local flow = WeatherController.windDirection() * (0.8 + WeatherController.gust() * 0.12)
	local parts: { BasePart } = {}
	local places: { CFrame } = {}
	local now = os.clock()
	for i, drift in drifts do
		drift.At += Vector3.new(flow.X, 0, flow.Z) * dt * (if drift.Board then 0.7 else 1)
		drift.Turn += drift.Spin * dt
		-- One at a time gets checked, so this never adds up to many rays.
		if math.floor(now * 8) % #drifts + 1 == i then
			local away = (drift.At - eye) * Vector3.new(1, 0, 1)
			if not drift.Placed or away.Magnitude > DRIFT_RANGE or not flooded(drift.At.X, drift.At.Z) then
				local angle, far = random:NextNumber(0, 6.28), random:NextNumber(12, DRIFT_RANGE * 0.9)
				drift.At = Vector3.new(eye.X + math.cos(angle) * far, 0, eye.Z + math.sin(angle) * far)
				drift.Placed = flooded(drift.At.X, drift.At.Z)
				drift.Part.Transparency = if not drift.Placed then 1 elseif drift.Board then 0 else 0.35
			end
		end
		if drift.Placed then
			local bob = math.sin(now * 1.3 + i) * 0.05
			table.insert(parts, drift.Part)
			table.insert(
				places,
				CFrame.new(drift.At.X, shown + 0.07 + bob, drift.At.Z)
					* CFrame.Angles(0, drift.Turn, if drift.Board then bob else 0)
					* drift.Middle
			)
		end
	end
	if #parts > 0 then
		Workspace:BulkMoveTo(parts, places, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- Boats and lily pads -------------------------------------------------------------------

local homes: { [BasePart]: CFrame } = {}
local lifted = 0

local function lift()
	local height = math.max(0, shown - LAKES)
	if math.abs(height - lifted) < 0.02 and not (height == 0 and lifted > 0) then
		return
	end
	lifted = height
	local parts: { BasePart } = {}
	local places: { CFrame } = {}
	for _, item in CollectionService:GetTagged("Floats") do
		if item:IsA("BasePart") then
			local home = homes[item]
			if home == nil then
				home = item.CFrame
				homes[item] = home
			end
			table.insert(parts, item)
			table.insert(places, home + Vector3.yAxis * height)
		end
	end
	if #parts > 0 then
		Workspace:BulkMoveTo(parts, places, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- Wading ----------------------------------------------------------------------------------

local function wade()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid == nil or root == nil or not root:IsA("BasePart") then
		splash.Rate = 0
		return
	end
	-- In the air the last speed stays, so jumping is no way around it.
	if humanoid.FloorMaterial == Enum.Material.Air then
		splash.Rate = 0
		return
	end
	local feet = root.Position.Y - root.Size.Y / 2 - math.max(humanoid.HipHeight, 2)
	local depth = Flood.depth(feet)
	local deep = math.clamp((depth - 0.4) / 2, 0, 1)
	SprintController.setWading(1 - settings.Slow * math.round(deep * 10) / 10)

	local speed = (root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude
	splash.Rate = if depth > 0.2 and speed > 4 then 26 else 0
	splashPart.CFrame = CFrame.new(root.Position.X, shown + 0.1, root.Position.Z)
end

function FloodController.init()
	if Config.Map.World ~= "Earth" or not settings.Enabled then
		return
	end
	folder = Instance.new("Folder")
	folder.Name = "FloodWater"
	build()
	makeDrifts()
	shown = Flood.level()

	local slow = 0
	RunService.Heartbeat:Connect(function(dt)
		local camera = Workspace.CurrentCamera
		if camera == nil then
			return
		end
		if not Flood.active() and shown <= Flood.level() + 0.05 then
			-- Dry: everything is put away.
			if folder.Parent then
				folder.Parent = nil
				shown = LAKES
				lift()
				shown = settings.Lowest
				SprintController.setWading(1)
			end
			return
		end
		if folder.Parent == nil then
			folder.Parent = Workspace
			shown = Flood.level()
		end
		shown += (Flood.level() - shown) * math.min(1, dt * 0.8)
		local eye = camera.CFrame.Position
		sheet.CFrame = CFrame.new(0, shown - 0.05, 0)
		updateDrifts(eye, dt)
		slow += dt
		if slow >= 0.2 then
			slow = 0
			ringPart.CFrame = CFrame.new(eye.X, shown + 0.03, eye.Z)
			rings.Rate = (if Planet.isAt(eye) then 0 else 90) * WeatherController.rain() * NatureController.quality()
			lift()
			wade()
		end
	end)
end

return FloodController
