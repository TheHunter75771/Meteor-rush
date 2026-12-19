--!strict
--[[
	MeteorService: drops meteors into the impact zone on a timer.

	Every Config.Meteor.SpawnInterval seconds a wave of meteors falls from the
	sky (more meteors when more players are in the server). Each meteor has
	Health; mining removes Health and gives ore. Several players can mine the
	same meteor at once. When Health reaches 0 the meteor breaks.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local MapService = require(script.Parent.MapService)

export type Meteor = {
	Id: string,
	Part: Part,
	Health: number,
	MaxHealth: number,
	Radius: number,
	Landed: boolean,
	Crater: Part?,
}

local MeteorService = {}

local meteors: { [string]: Meteor } = {}
local nextId = 0
local random = Random.new()

local function countActive(): number
	local n = 0
	for _ in meteors do
		n += 1
	end
	return n
end

local function pickLandingSpot(radius: number): Vector3
	local zone = Config.Map.MeteorZoneRadius - radius
	local best = Vector3.zero
	for _ = 1, 12 do
		-- Uniform random point inside a circle.
		local r = zone * math.sqrt(random:NextNumber())
		local theta = random:NextNumber() * math.pi * 2
		local candidate = Vector3.new(math.cos(theta) * r, radius * 0.7, math.sin(theta) * r)
		best = candidate
		local clear = true
		for _, other in meteors do
			if
				(other.Part.Position * Vector3.new(1, 0, 1) - candidate * Vector3.new(1, 0, 1)).Magnitude
				< other.Radius + radius + 6
			then
				clear = false
				break
			end
		end
		if clear then
			break
		end
	end
	return best
end

local function updateHealthBar(meteor: Meteor)
	meteor.Part:SetAttribute("Health", meteor.Health)
	local gui = meteor.Part:FindFirstChild("HealthBar")
	local back = gui and gui:FindFirstChild("Back")
	local fill = back and back:FindFirstChild("Fill")
	if fill and fill:IsA("Frame") then
		fill.Size = UDim2.fromScale(math.clamp(meteor.Health / meteor.MaxHealth, 0, 1), 1)
	end
end

local function makeHealthBar(part: Part, radius: number)
	local gui = Instance.new("BillboardGui")
	gui.Name = "HealthBar"
	gui.Size = UDim2.fromOffset(120, 14)
	gui.StudsOffset = Vector3.new(0, radius + 2, 0)
	gui.MaxDistance = 120
	gui.Enabled = false -- shown once the meteor lands
	gui.Parent = part

	local back = Instance.new("Frame")
	back.Name = "Back"
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
	back.BorderSizePixel = 0
	back.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = back

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(255, 170, 40)
	fill.BorderSizePixel = 0
	fill.Parent = back
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0.5, 0)
	fillCorner.Parent = fill
end

local function removeMeteor(meteor: Meteor, broken: boolean)
	if meteors[meteor.Id] == nil then
		return
	end
	meteors[meteor.Id] = nil
	local part = meteor.Part
	part:SetAttribute("Health", 0)
	local crater = meteor.Crater
	if crater then
		local fade = TweenService:Create(crater, TweenInfo.new(3), { Transparency = 1 })
		fade:Play()
		fade.Completed:Once(function()
			crater:Destroy()
		end)
	end
	local tween =
		TweenService:Create(part, TweenInfo.new(broken and 0.3 or 1.5), { Size = Vector3.one * 0.5, Transparency = 1 })
	tween:Play()
	tween.Completed:Once(function()
		part:Destroy()
	end)
end

local function spawnMeteor()
	nextId += 1
	local id = "M" .. nextId
	local size = random:NextNumber(Config.Meteor.MinSize, Config.Meteor.MaxSize)
	local radius = size / 2
	local health = random:NextInteger(Config.Meteor.MinHealth, Config.Meteor.MaxHealth)
	local landing = pickLandingSpot(radius)

	local part = Instance.new("Part")
	part.Name = "Meteor"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * size
	part.Material = Enum.Material.Basalt
	part.Color = Color3.fromRGB(80, 60, 55)
	part.Anchored = true
	part.CanCollide = false
	part.CFrame = CFrame.new(landing + Vector3.new(0, Config.Meteor.FallHeight, 0))
	part:SetAttribute("MeteorId", id)
	part:SetAttribute("Health", health)
	part:SetAttribute("MaxHealth", health)

	local fire = Instance.new("Fire")
	fire.Size = size
	fire.Heat = 15
	fire.Parent = part

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 140, 50)
	light.Range = size * 2
	light.Brightness = 2
	light.Parent = part

	makeHealthBar(part, radius)
	part.Parent = MapService.getMeteorFolder()

	local meteor: Meteor = {
		Id = id,
		Part = part,
		Health = health,
		MaxHealth = health,
		Radius = radius,
		Landed = false,
	}
	meteors[id] = meteor

	local fall = TweenService:Create(
		part,
		TweenInfo.new(Config.Meteor.FallTime, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ CFrame = CFrame.new(landing) }
	)
	fall:Play()
	fall.Completed:Once(function()
		if meteors[id] == nil then
			return
		end
		meteor.Landed = true
		part.CanCollide = true
		part:SetAttribute("Landed", true)
		fire.Size = size * 0.4
		local bar = part:FindFirstChild("HealthBar")
		if bar and bar:IsA("BillboardGui") then
			bar.Enabled = true
		end

		-- Scorched crater under the meteor (removed when the meteor goes).
		local crater = Instance.new("Part")
		crater.Name = "Crater"
		crater.Shape = Enum.PartType.Cylinder
		crater.Anchored = true
		crater.CanCollide = false
		crater.CanQuery = false
		crater.Material = Enum.Material.CrackedLava
		crater.Color = Color3.fromRGB(40, 25, 25)
		crater.Size = Vector3.new(0.2, size * 2.2, size * 2.2)
		crater.CFrame = CFrame.new(landing.X, 0.15, landing.Z) * CFrame.Angles(0, 0, math.rad(90))
		crater.Parent = MapService.getMeteorFolder()
		meteor.Crater = crater

		Remotes.get().MeteorLanded:FireAllClients(landing, size)
	end)

	task.delay(Config.Meteor.Lifetime, function()
		removeMeteor(meteor, false)
	end)
end

local function spawnWave()
	local playerCount = #Players:GetPlayers()
	if playerCount == 0 then
		return
	end
	local count = Config.Meteor.PerWave + math.floor(playerCount / Config.Meteor.ExtraPerPlayers)
	local spawned = 0
	for _ = 1, count do
		if countActive() >= Config.Meteor.MaxActive then
			break
		end
		spawnMeteor()
		spawned += 1
	end
	if spawned > 0 then
		Remotes.get().Notify
			:FireAllClients(if spawned == 1 then "A meteor is falling!" else `{spawned} meteors are falling!`, "info")
	end
end

-- Finds a landed meteor by id, or nil.
function MeteorService.get(id: string): Meteor?
	local meteor = meteors[id]
	if meteor and meteor.Landed and meteor.Health > 0 then
		return meteor
	end
	return nil
end

-- Distance from a point to the meteor's surface (0 if inside).
function MeteorService.distanceTo(meteor: Meteor, position: Vector3): number
	return math.max(0, (meteor.Part.Position - position).Magnitude - meteor.Radius)
end

-- The closest landed meteor within `range` studs of `position`, or nil.
function MeteorService.findNearest(position: Vector3, range: number): Meteor?
	local best: Meteor? = nil
	local bestDistance = range
	for _, meteor in meteors do
		if meteor.Landed and meteor.Health > 0 then
			local distance = MeteorService.distanceTo(meteor, position)
			if distance <= bestDistance then
				best = meteor
				bestDistance = distance
			end
		end
	end
	return best
end

-- Removes up to `amount` Health. Returns how much was removed and whether the meteor broke.
function MeteorService.damage(meteor: Meteor, amount: number): (number, boolean)
	local dealt = math.min(amount, meteor.Health)
	meteor.Health -= dealt
	updateHealthBar(meteor)
	if meteor.Health <= 0 then
		removeMeteor(meteor, true)
		return dealt, true
	end
	return dealt, false
end

function MeteorService.init()
	task.spawn(function()
		task.wait(Config.Meteor.FirstSpawnDelay)
		while true do
			spawnWave()
			task.wait(Config.Meteor.SpawnInterval)
		end
	end)
end

return MeteorService
