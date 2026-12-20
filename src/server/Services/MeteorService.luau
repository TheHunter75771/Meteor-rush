--!strict
--[[
	MeteorService: drops meteors anywhere in the wilds on a timer.

	Every Config.Meteor.SpawnInterval seconds a wave of meteors falls from the
	sky (more meteors when more players are in the server). ShowerService also
	calls MeteorService.spawn() to rain Shower and Golden meteors. Each meteor has
	Health; mining removes Health and gives ore. Several players can mine the
	same meteor at once. When Health reaches 0 the meteor breaks.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local MapService = require(script.Parent.MapService)

export type MeteorKind = "Normal" | "Shower" | "Golden"

export type Meteor = {
	Id: string,
	Kind: MeteorKind,
	OreMultiplier: number,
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

-- A random spot in the wilds (outside the hub, away from beacons and other
-- meteors). Returns the ground point and the ground's surface normal.
local function pickLandingSpot(radius: number): (Vector3, Vector3)
	local inner = Config.Map.HubRadius + radius + 8
	local outer = Config.Map.ArenaRadius - radius - 12
	local spot = Vector3.zero
	for _ = 1, 15 do
		-- Uniform random point in the ring.
		local r = math.sqrt(random:NextNumber(inner * inner, outer * outer))
		local theta = random:NextNumber() * math.pi * 2
		spot = Vector3.new(math.cos(theta) * r, 0, math.sin(theta) * r)
		local clear = not MapService.isNearBeacon(spot, 24)
		if clear then
			for _, other in meteors do
				local flat = other.Part.Position * Vector3.new(1, 0, 1)
				if (flat - spot).Magnitude < other.Radius + radius + 8 then
					clear = false
					break
				end
			end
		end
		if clear then
			break
		end
	end
	return MapService.groundAt(spot.X, spot.Z)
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

local KIND_LOOKS: { [MeteorKind]: { rock: Color3, material: Enum.Material, fire: Color3, fire2: Color3, glow: Color3 } } =
	{
		Normal = {
			rock = Color3.fromRGB(80, 60, 55),
			material = Enum.Material.Basalt,
			fire = Color3.fromRGB(236, 139, 70),
			fire2 = Color3.fromRGB(139, 80, 55),
			glow = Color3.fromRGB(255, 140, 50),
		},
		Shower = {
			rock = Color3.fromRGB(55, 65, 110),
			material = Enum.Material.Basalt,
			fire = Color3.fromRGB(90, 170, 255),
			fire2 = Color3.fromRGB(60, 80, 200),
			glow = Color3.fromRGB(90, 170, 255),
		},
		Golden = {
			rock = Color3.fromRGB(230, 180, 60),
			material = Enum.Material.Foil,
			fire = Color3.fromRGB(255, 220, 90),
			fire2 = Color3.fromRGB(255, 150, 40),
			glow = Color3.fromRGB(255, 210, 80),
		},
	}

-- Drops one meteor of the given kind somewhere in the wilds.
function MeteorService.spawn(kind: MeteorKind)
	nextId += 1
	local id = "M" .. nextId
	local look = KIND_LOOKS[kind]
	local sizeScale = if kind == "Golden" then 1.4 else 1
	local size = random:NextNumber(Config.Meteor.MinSize, Config.Meteor.MaxSize) * sizeScale
	local radius = size / 2
	local health = random:NextInteger(Config.Meteor.MinHealth, Config.Meteor.MaxHealth)
	if kind == "Golden" then
		health = math.floor(health * Config.Shower.GoldenHealthMultiplier)
	end
	local oreMultiplier = if kind == "Golden"
		then Config.Shower.GoldenOreMultiplier
		elseif kind == "Shower" then Config.Shower.ShowerOreMultiplier
		else 1

	local ground, normal = pickLandingSpot(radius)
	local landing = ground + Vector3.new(0, radius * 0.7, 0)
	-- Fall at an angle from a random direction, so it streaks across the sky.
	local streak = random:NextNumber() * math.pi * 2
	local start = landing + Vector3.new(math.cos(streak) * 70, Config.Meteor.FallHeight, math.sin(streak) * 70)

	local part = Instance.new("Part")
	part.Name = "Meteor"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * size
	part.Material = look.material
	part.Color = look.rock
	part.Anchored = true
	part.CanCollide = false
	part.CFrame = CFrame.new(start)
	part:SetAttribute("MeteorId", id)
	part:SetAttribute("Kind", kind)
	part:SetAttribute("Health", health)
	part:SetAttribute("MaxHealth", health)

	local fire = Instance.new("Fire")
	fire.Size = size
	fire.Heat = 15
	fire.Color = look.fire
	fire.SecondaryColor = look.fire2
	fire.Parent = part

	local glow = Instance.new("PointLight")
	glow.Color = look.glow
	glow.Range = size * 2.5
	glow.Brightness = 2
	glow.Parent = part

	if kind == "Golden" then
		local sparkles = Instance.new("Sparkles")
		sparkles.SparkleColor = look.glow
		sparkles.Parent = part
		local label = Instance.new("BillboardGui")
		label.Name = "KindLabel"
		label.Size = UDim2.fromOffset(160, 30)
		label.StudsOffset = Vector3.new(0, radius + 4.5, 0)
		label.MaxDistance = 250
		label.Parent = part
		local text = Instance.new("TextLabel")
		text.Size = UDim2.fromScale(1, 1)
		text.BackgroundTransparency = 1
		text.Text = `GOLDEN x{Config.Shower.GoldenOreMultiplier}`
		text.TextScaled = true
		text.Font = Enum.Font.FredokaOne
		text.TextColor3 = look.glow
		text.TextStrokeTransparency = 0.2
		text.Parent = label
	end

	makeHealthBar(part, radius)
	part.Parent = MapService.getMeteorFolder()

	local meteor: Meteor = {
		Id = id,
		Kind = kind,
		OreMultiplier = oreMultiplier,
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

		-- Scorched crater under the meteor, lying flat on the slope.
		local crater = Instance.new("Part")
		crater.Name = "Crater"
		crater.Shape = Enum.PartType.Cylinder
		crater.Anchored = true
		crater.CanCollide = false
		crater.CanQuery = false
		crater.Material = Enum.Material.CrackedLava
		crater.Color = Color3.fromRGB(40, 25, 25)
		crater.Size = Vector3.new(0.3, size * 2.2, size * 2.2)
		crater.CFrame = CFrame.lookAt(ground + normal * 0.1, ground + normal * 2) * CFrame.Angles(0, math.rad(90), 0)
		crater.Parent = MapService.getMeteorFolder()
		meteor.Crater = crater

		Remotes.get().MeteorLanded:FireAllClients(ground, size, kind)
	end)

	task.delay(Config.Meteor.Lifetime, function()
		removeMeteor(meteor, false)
	end)
end

function MeteorService.countActive(): number
	return countActive()
end

local showerActive = false

-- ShowerService turns this on so regular waves pause during a shower.
function MeteorService.setShowerActive(active: boolean)
	showerActive = active
end

local function spawnWave()
	local playerCount = #Players:GetPlayers()
	if playerCount == 0 or showerActive then
		return
	end
	local count = Config.Meteor.PerWave + math.floor(playerCount / Config.Meteor.ExtraPerPlayers)
	local spawned = 0
	for _ = 1, count do
		if countActive() >= Config.Meteor.MaxActive then
			break
		end
		MeteorService.spawn("Normal")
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
