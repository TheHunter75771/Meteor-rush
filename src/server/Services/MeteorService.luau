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
local Workspace = game:GetService("Workspace")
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
	Crater: Crater?,
}

-- The terrain under a crater, saved so it can be put back when the meteor goes.
type Crater = {
	Region: Region3,
	Materials: { { { Enum.Material } } },
	Occupancies: { { { number } } },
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
-- meteors, and off rock outcrops). Returns the ground point.
local function pickLandingSpot(radius: number, near: boolean): Vector3
	local inner = Config.Map.HubRadius + radius * 3.4 + 4
	local outer = if near then inner + Config.Meteor.NearZoneWidth else Config.Map.ArenaRadius - radius - 12
	local spot = Vector3.zero
	for _ = 1, 15 do
		-- Uniform random point in the ring.
		local r = math.sqrt(random:NextNumber(inner * inner, outer * outer))
		local theta = random:NextNumber() * math.pi * 2
		spot = Vector3.new(math.cos(theta) * r, 0, math.sin(theta) * r)
		local clear = not MapService.isNearBeacon(spot, 34) and not MapService.isBlocked(spot, radius * 3.4)
		if clear then
			for _, other in meteors do
				local flat = other.Part.Position * Vector3.new(1, 0, 1)
				-- Far enough apart that their craters never overlap.
				if (flat - spot).Magnitude < (other.Radius + radius) * 3.4 + 8 then
					clear = false
					break
				end
			end
		end
		if clear then
			break
		end
	end
	local ground = MapService.groundAt(spot.X, spot.Z)
	return ground
end

local function updateHealthBar(meteor: Meteor)
	meteor.Part:SetAttribute("Health", meteor.Health)
	local gui = meteor.Part:FindFirstChild("HealthBar")
	local back = gui and gui:FindFirstChild("Back")
	local fill = back and back:FindFirstChild("Fill")
	if fill and fill:IsA("Frame") then
		fill.Size = UDim2.fromScale(math.clamp(meteor.Health / meteor.MaxHealth, 0, 1), 1)
	end
	local value = back and back:FindFirstChild("Value")
	if value and value:IsA("TextLabel") then
		value.Text = `{meteor.Health} / {meteor.MaxHealth}`
	end
end

local function makeHealthBar(part: Part, radius: number, color: Color3)
	local gui = Instance.new("BillboardGui")
	gui.Name = "HealthBar"
	-- Sized in studs, so it shrinks with distance like part of the meteor.
	gui.Size = UDim2.fromScale(math.max(4, radius * 1.5), 1.1)
	gui.StudsOffset = Vector3.new(0, radius + 2, 0)
	gui.LightInfluence = 0
	gui.MaxDistance = 70
	gui.Enabled = false -- shown once the meteor lands
	gui.Parent = part

	local back = Instance.new("Frame")
	back.Name = "Back"
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Color3.fromRGB(20, 18, 28)
	back.BackgroundTransparency = 0.15
	back.BorderSizePixel = 0
	back.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.3, 0)
	corner.Parent = back
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(0, 0, 0)
	stroke.Thickness = 1.5
	stroke.Parent = back
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0.15, 0)
	padding.PaddingBottom = UDim.new(0.15, 0)
	padding.PaddingLeft = UDim.new(0.02, 0)
	padding.PaddingRight = UDim.new(0.02, 0)
	padding.Parent = back

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.new(1, 1, 1)
	fill.BorderSizePixel = 0
	fill.Parent = back
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0.3, 0)
	fillCorner.Parent = fill
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.35), color:Lerp(Color3.new(0, 0, 0), 0.25))
	gradient.Rotation = 90
	gradient.Parent = fill

	local label = Instance.new("TextLabel")
	label.Name = "Value"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.Text = ""
	label.ZIndex = 2
	label.Parent = back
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
		-- The crater stays a while, then the ground heals.
		task.delay(Config.Meteor.CraterHealDelay, function()
			Workspace.Terrain:WriteVoxels(crater.Region, 4, crater.Materials, crater.Occupancies)
		end)
	end
	for _, child in part:GetChildren() do
		if child:IsA("BasePart") then
			TweenService:Create(child, TweenInfo.new(0.3), { Transparency = 1 }):Play()
		end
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

-- Digs a real crater into the terrain: a bowl lined with scorched rock and a
-- raised rim. Because it is terrain, it follows slopes and blends with the
-- ground. The old terrain is saved so it can be restored later.
local function digCrater(ground: Vector3, size: number): Crater
	local terrain = Workspace.Terrain
	local reach = size * 1.7
	local region = Region3.new(ground - Vector3.one * reach, ground + Vector3.one * reach):ExpandToGrid(4)
	local materials, occupancies = terrain:ReadVoxels(region, 4)
	-- Scorched lining that sticks up a little (this becomes the rim)...
	terrain:FillBall(ground - Vector3.new(0, size * 0.2, 0), size * 0.95, Enum.Material.CrackedLava)
	-- ...then scoop out the bowl.
	terrain:FillBall(ground + Vector3.new(0, size * 0.45, 0), size * 0.75, Enum.Material.Air)
	return {
		Region = region,
		Materials = materials :: any,
		Occupancies = occupancies :: any,
	}
end

local function detailPart(
	parent: Part,
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	cframe: CFrame,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material
	p.Shape = shape or Enum.PartType.Block
	p.CFrame = cframe
	p.Anchored = false
	p.CanCollide = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = false
	-- Tapping a lump counts as tapping the meteor.
	p:SetAttribute("MeteorId", parent:GetAttribute("MeteorId"))
	p.Parent = parent
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = parent
	weld.Part1 = p
	weld.Parent = p
	return p
end

-- Lumps, cracks and glowing veins so the meteor isn't a plain ball.
local function decorateMeteor(part: Part, radius: number, look: { rock: Color3, material: Enum.Material, glow: Color3 })
	local center = part.CFrame
	local function randomDirection(): Vector3
		return random:NextUnitVector()
	end
	for _ = 1, random:NextInteger(5, 8) do
		local dir = randomDirection()
		local lumpSize = radius * random:NextNumber(0.6, 1.0)
		detailPart(
			part,
			"Lump",
			Vector3.one * lumpSize,
			look.rock:Lerp(Color3.new(0, 0, 0), random:NextNumber(0.05, 0.3)),
			look.material,
			center + dir * radius * 0.62,
			Enum.PartType.Ball
		)
	end
	-- Glowing cracks: thin lines that wander across the surface. Each crack is
	-- a chain of short segments, each lying flat on the sphere, so nothing
	-- sticks out.
	local veinColor = look.glow:Lerp(Color3.new(0, 0, 0), 0.15)
	for _ = 1, random:NextInteger(4, 6) do
		local dir = randomDirection()
		local heading = dir:Cross(randomDirection()).Unit
		local step = 0.28 -- radians of the sphere per segment
		for _ = 1, random:NextInteger(4, 7) do
			local surface = center.Position + dir * radius * 1.005
			local length = radius * step * 1.15
			detailPart(
				part,
				"Vein",
				Vector3.new(0.14, 0.06, length),
				veinColor,
				Enum.Material.Neon,
				CFrame.lookAt(surface, surface + heading, dir)
			)
			-- Walk along the surface, wobbling a little like a real crack.
			local nextDir = (dir * math.cos(step) + heading * math.sin(step)).Unit
			local wobble = random:NextNumber(-0.5, 0.5)
			heading = (heading * math.cos(step) - dir * math.sin(step)).Unit
			heading = (heading + nextDir:Cross(heading) * wobble).Unit
			heading = (heading - nextDir * heading:Dot(nextDir)).Unit
			dir = nextDir
		end
	end
	-- A few flat rock plates, like the crust is splitting.
	for _ = 1, 3 do
		local dir = randomDirection()
		local at = center.Position + dir * radius * 0.9
		detailPart(
			part,
			"Plate",
			Vector3.new(radius * 0.7, radius * 0.5, 0.4),
			look.rock:Lerp(Color3.new(1, 1, 1), 0.08),
			Enum.Material.Slate,
			CFrame.lookAt(at, at + dir) * CFrame.Angles(0, 0, random:NextNumber(0, math.pi))
		)
	end
end

local function makeSmokeTrail(part: Part, size: number): ParticleEmitter
	local smoke = Instance.new("ParticleEmitter")
	smoke.Name = "SmokeTrail"
	smoke.Texture = "rbxasset://textures/particles/explosion01_smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(70, 60, 60), Color3.fromRGB(40, 35, 40))
	smoke.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.4),
		NumberSequenceKeypoint.new(1, 1),
	})
	smoke.Size = NumberSequence.new(size * 0.5, size * 1.3)
	smoke.Lifetime = NumberRange.new(1.2, 2.2)
	smoke.Rate = 45
	smoke.Speed = NumberRange.new(1, 3)
	smoke.SpreadAngle = Vector2.new(20, 20)
	smoke.RotSpeed = NumberRange.new(-30, 30)
	smoke.Parent = part
	return smoke
end

-- Drops one meteor of the given kind somewhere in the wilds.
-- `near` = land just outside the hub, a short walk from the plots.
function MeteorService.spawn(kind: MeteorKind, near: boolean?)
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

	local ground = pickLandingSpot(radius, near == true)
	-- Sits down in its crater.
	local landing = ground + Vector3.new(0, radius * 0.45, 0)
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
		label.Size = UDim2.fromScale(9, 1.8)
		label.StudsOffset = Vector3.new(0, radius + 3.5, 0)
		label.LightInfluence = 0
		label.MaxDistance = 180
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

	makeHealthBar(part, radius, look.glow)
	decorateMeteor(part, radius, look)
	local smoke = makeSmokeTrail(part, size)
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
		updateHealthBar(meteor)
		part.CanCollide = true
		part:SetAttribute("Landed", true)
		fire.Size = size * 0.4
		local bar = part:FindFirstChild("HealthBar")
		if bar and bar:IsA("BillboardGui") then
			bar.Enabled = true
		end

		-- Wisps of smoke keep rising after it lands.
		smoke.Rate = 5
		meteor.Crater = digCrater(ground, size)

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

local function countNear(): number
	local n = 0
	for _, meteor in meteors do
		local flat = meteor.Part.Position * Vector3.new(1, 0, 1)
		if flat.Magnitude < Config.Map.HubRadius + 40 + Config.Meteor.NearZoneWidth then
			n += 1
		end
	end
	return n
end

local function spawnWave()
	local playerCount = #Players:GetPlayers()
	if playerCount == 0 or showerActive then
		return
	end
	local count = Config.Meteor.PerWave + math.floor(playerCount / Config.Meteor.ExtraPerPlayers)
	-- Keep a few meteors close to the hub at all times, so nobody (especially a
	-- new player) has to cross the whole map to find their first one.
	local nearbyNow = countNear()
	local spawned = 0
	for _ = 1, count do
		if countActive() >= Config.Meteor.MaxActive then
			break
		end
		local near = nearbyNow < Config.Meteor.NearMinimum
		if near then
			nearbyNow += 1
		end
		MeteorService.spawn("Normal", near)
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
	-- A player who joins with no meteor nearby gets one dropped close to the
	-- hub a few seconds after they arrive.
	Players.PlayerAdded:Connect(function()
		task.wait(Config.Meteor.JoinMeteorDelay)
		if countNear() == 0 and countActive() < Config.Meteor.MaxActive then
			MeteorService.spawn("Normal", true)
			Remotes.get().Notify:FireAllClients("A meteor is falling near the hub!", "info")
		end
	end)

	task.spawn(function()
		task.wait(Config.Meteor.FirstSpawnDelay)
		while true do
			spawnWave()
			task.wait(Config.Meteor.SpawnInterval)
		end
	end)
end

return MeteorService
