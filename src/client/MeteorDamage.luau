--!strict
--[[
	MeteorDamage: what a meteor looks like as it gets mined. Used by
	EffectsController on every hit.

	- surfacePoint(): where the pickaxe actually touches the rock. It casts a
	  ray at the visible rock mesh (not the invisible ball around it), so hit
	  marks, sparks and shards sit right on the stone.
	- onHit(): leaves a glowing impact mark there, then grows glowing cracks
	  out from the spots you hit. The more health a meteor has lost, the more
	  it is cracked; a nearly dead meteor is covered in them. Cracks follow
	  the real bumps of the rock.
	- Below Config.Cracks.CrumbleBelow health, chunks break off with some
	  hits and the meteor glows brighter.

	Everything here is created on this device only. The server still decides
	every hit. Numbers are in Config.Cracks.
]]

local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local MeteorDamage = {}

local random = Random.new()

type Tip = {
	position: Vector3,
	normal: Vector3,
	heading: Vector3,
	width: number,
}

type State = {
	rock: BasePart,
	tips: { Tip },
	segments: number,
	marks: number,
	hits: number,
	nextTip: number,
	baseBrightness: number?,
}

local states: { [BasePart]: State } = {}

-- The visible rock of a meteor: its mesh if it has one, else the ball itself.
local function getRock(meteor: BasePart): BasePart
	local rock = meteor:FindFirstChild("Rock")
	if rock and rock:IsA("BasePart") then
		return rock
	end
	return meteor
end

local function getState(meteor: BasePart): State
	local state = states[meteor]
	if state == nil then
		local created: State = {
			rock = getRock(meteor),
			tips = {},
			segments = 0,
			marks = 0,
			hits = 0,
			nextTip = 0,
			baseBrightness = nil,
		}
		state = created
		states[meteor] = created
		meteor.Destroying:Once(function()
			states[meteor] = nil
		end)
	end
	return state :: State
end

local function glowColor(meteor: BasePart): Color3
	local light = meteor:FindFirstChildOfClass("PointLight")
	return if light then light.Color else Color3.fromRGB(255, 140, 50)
end

local function extent(rock: BasePart): number
	return math.max(rock.Size.X, rock.Size.Y, rock.Size.Z)
end

-- Casts a ray from outside the rock straight at its center, along the line
-- from the center through `toward`. Returns the point and surface normal
-- where it touches the rock.
local function castAtRock(rock: BasePart, toward: Vector3): (Vector3?, Vector3?)
	local center = rock.Position
	local offset = toward - center
	if offset.Magnitude < 0.01 then
		offset = Vector3.yAxis
	end
	local origin = center + offset.Unit * extent(rock) * 1.2
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { rock }
	local result = Workspace:Raycast(origin, center - origin, params)
	if result then
		return result.Position, result.Normal
	end
	return nil, nil
end

-- Where a pickaxe coming from `from` touches the meteor's rock. Falls back to
-- the ball's surface if the ray misses.
function MeteorDamage.surfacePoint(meteor: BasePart, from: Vector3): (Vector3, Vector3)
	local rock = getRock(meteor)
	local point, normal = castAtRock(rock, from)
	if point and normal then
		return point, normal
	end
	local direction = from - meteor.Position
	direction = if direction.Magnitude > 0.01 then direction.Unit else Vector3.yAxis
	return meteor.Position + direction * meteor.Size.X / 2, direction
end

-- Impact marks ---------------------------------------------------------------

local function addMark(meteor: BasePart, state: State, point: Vector3, normal: Vector3)
	if state.marks >= Config.Effects.MaxCracksPerMeteor then
		return
	end
	state.marks += 1
	local scale = extent(state.rock) / 10
	local glow = glowColor(meteor)

	local mark = Instance.new("Part")
	mark.Name = "Crack"
	mark.Shape = Enum.PartType.Cylinder
	mark.Anchored = true
	mark.CanCollide = false
	mark.CanQuery = false
	mark.CanTouch = false
	mark.CastShadow = false
	mark.Material = Enum.Material.Neon
	mark.Color = glow:Lerp(Color3.new(1, 1, 1), 0.35)
	local width = Config.Cracks.MarkSize * scale * (0.8 + random:NextNumber() * 0.5)
	mark.Size = Vector3.new(0.06, width, width * (1 + random:NextNumber() * 0.4))
	-- Flat disc lying on the surface, sunk a little so it reads as a dent.
	mark.CFrame = CFrame.lookAt(point - normal * 0.03, point + normal)
		* CFrame.Angles(0, math.rad(90), 0)
		* CFrame.Angles(random:NextNumber() * math.pi, 0, 0)
	mark.Parent = meteor
	-- Flashes white-hot, then cools to an ember.
	TweenService:Create(mark, TweenInfo.new(1.2), { Color = glow:Lerp(Color3.new(0, 0, 0), 0.45) }):Play()
end

-- Cracks -----------------------------------------------------------------------

local function turnAround(heading: Vector3, normal: Vector3, angle: number): Vector3
	return (heading * math.cos(angle) + normal:Cross(heading) * math.sin(angle)).Unit
end

local function flatten(vector: Vector3, normal: Vector3): Vector3?
	local flat = vector - normal * vector:Dot(normal)
	if flat.Magnitude < 1e-3 then
		return nil
	end
	return flat.Unit
end

local function newTip(position: Vector3, normal: Vector3, width: number): Tip?
	local heading = flatten(random:NextUnitVector(), normal)
	if heading == nil then
		return nil
	end
	return { position = position, normal = normal, heading = heading, width = width }
end

-- Grows one tip by one segment. Returns false if the crack ran off the rock.
local function grow(meteor: BasePart, state: State, tip: Tip): boolean
	local rock = state.rock
	local step = extent(rock) * Config.Cracks.StepLength
	local guess = tip.position + tip.heading * step
	local point, normal = castAtRock(rock, guess)
	if point == nil or normal == nil then
		return false
	end
	local length = (point - tip.position).Magnitude
	-- A big jump means the ray found the far side of a dent: stop here.
	if length < 0.02 or length > step * 2.5 then
		return false
	end

	local segment = Instance.new("Part")
	segment.Name = "Vein" -- EffectsController makes Veins pulse with light
	segment.Anchored = true
	segment.CanCollide = false
	segment.CanQuery = false
	segment.CanTouch = false
	segment.CastShadow = false
	segment.Material = Enum.Material.Neon
	segment.Color = glowColor(meteor)
	local averageNormal = (tip.normal + normal).Unit
	segment.Size = Vector3.new(tip.width, 0.06, length + tip.width * 0.6)
	local middle = (tip.position + point) / 2
	segment.CFrame = CFrame.lookAt(middle - averageNormal * 0.01, point, averageNormal)
	segment.Parent = meteor
	state.segments += 1

	-- Next heading: keep going the same way along the surface, with a wobble
	-- so it zig-zags like a real crack.
	local heading = flatten(point - tip.position, normal) or tip.heading
	local wobble = math.rad(Config.Cracks.Wobble)
	tip.heading = turnAround(heading, normal, random:NextNumber(-wobble, wobble))
	tip.position = point
	tip.normal = normal

	-- Sometimes split off a thinner branch.
	if random:NextNumber() < Config.Cracks.BranchChance and #state.tips < Config.Cracks.MaxTips then
		local side = if random:NextNumber() < 0.5 then -1 else 1
		table.insert(state.tips, {
			position = point,
			normal = normal,
			heading = turnAround(tip.heading, normal, side * random:NextNumber(0.6, 1.1)),
			width = math.max(tip.width * 0.65, 0.04),
		})
	end
	return true
end

-- How many crack segments a meteor should show for the health it has lost.
local function targetSegments(meteor: BasePart, state: State): number
	local health = meteor:GetAttribute("Health")
	local maxHealth = meteor:GetAttribute("MaxHealth")
	local lost = 0
	if typeof(health) == "number" and typeof(maxHealth) == "number" and maxHealth > 0 then
		lost = math.clamp(1 - health / maxHealth, 0, 1)
	end
	local max = Config.Cracks.MaxSegments
	-- The first hits always show a little crack, even on a tough meteor.
	local early = math.min(state.hits * Config.Cracks.SegmentsPerHit, Config.Cracks.EarlySegments)
	return math.min(max, math.max(math.floor(lost * max), early))
end

local function growCracks(meteor: BasePart, state: State, point: Vector3, normal: Vector3)
	-- Every few hits a new crack starts at the hit spot and runs both ways
	-- through it. In between, the existing cracks grow longer.
	local scale = extent(state.rock) / 10
	local startNew = #state.tips == 0
		or (state.hits % Config.Cracks.NewCrackEvery == 1 and #state.tips < Config.Cracks.MaxTips - 1)
	if startNew then
		local width = Config.Cracks.Width * scale * random:NextNumber(0.8, 1.2)
		local first = newTip(point, normal, width)
		if first then
			table.insert(state.tips, first)
			table.insert(state.tips, {
				position = point,
				normal = normal,
				heading = -first.heading,
				width = width,
			})
		end
	end

	local target = targetSegments(meteor, state)
	local budget = Config.Cracks.MaxSegmentsPerHit
	while state.segments < target and budget > 0 and #state.tips > 0 do
		-- Take turns between crack ends, so every crack keeps getting longer.
		state.nextTip = state.nextTip % #state.tips + 1
		local bestIndex = state.nextTip
		local tip = state.tips[bestIndex]
		if not grow(meteor, state, tip) then
			table.remove(state.tips, bestIndex)
		end
		budget -= 1
	end
end

-- Crumbling --------------------------------------------------------------------

local function crumble(meteor: BasePart, state: State, point: Vector3, normal: Vector3, effectsFolder: Instance)
	local health = meteor:GetAttribute("Health")
	local maxHealth = meteor:GetAttribute("MaxHealth")
	if typeof(health) ~= "number" or typeof(maxHealth) ~= "number" or maxHealth <= 0 then
		return
	end
	local fraction = health / maxHealth
	local threshold = Config.Cracks.CrumbleBelow
	if fraction >= threshold then
		return
	end
	-- 0 at the threshold, 1 when the meteor is about to break.
	local low = math.clamp((threshold - fraction) / threshold, 0, 1)

	-- Glow brighter the closer it is to breaking.
	local light = meteor:FindFirstChildOfClass("PointLight")
	if light then
		state.baseBrightness = state.baseBrightness or light.Brightness
		light.Brightness = (state.baseBrightness :: number) * (1 + Config.Cracks.GlowBoost * low)
	end

	-- Sometimes a chunk of rock breaks off and tumbles down.
	if random:NextNumber() > Config.Cracks.ChunkChance then
		return
	end
	local rock = state.rock
	local size = math.min(extent(rock) * Config.Cracks.ChunkSize, Config.Cracks.MaxChunkSize)
		* random:NextNumber(0.7, 1.3)
	local chunk = Instance.new("Part")
	chunk.Name = "BrokenChunk"
	chunk.Size = Vector3.new(size, size * random:NextNumber(0.6, 0.9), size * random:NextNumber(0.7, 1.1))
	chunk.Material = Enum.Material.Basalt
	-- Painted rock meshes report a plain Color, so use a dark stone color,
	-- except on Golden and rare meteors (gold, ice) and part-built ones (their own color).
	local kind = meteor:GetAttribute("Kind")
	local ownRock = kind == "Golden"
		or kind == "Planet"
		or (typeof(kind) == "string" and Config.RareMeteors[kind] ~= nil)
	local plainRock = rock == meteor or ownRock
	chunk.Color = if plainRock then rock.Color else Color3.fromRGB(55, 42, 38)
	chunk.CanQuery = false
	chunk.CanTouch = false
	chunk.CFrame = CFrame.new(point + normal * size * 0.5)
		* CFrame.Angles(random:NextNumber(0, 6.28), random:NextNumber(0, 6.28), random:NextNumber(0, 6.28))
	-- A glowing underside, like it was torn out of the hot core.
	local ember = Instance.new("Part")
	ember.Name = "Ember"
	ember.Size = chunk.Size * Vector3.new(0.92, 0.3, 0.92)
	ember.Material = Enum.Material.Neon
	ember.Color = glowColor(meteor)
	ember.CanCollide = false
	ember.CanQuery = false
	ember.CanTouch = false
	ember.Massless = true
	ember.CFrame = chunk.CFrame * CFrame.new(0, -chunk.Size.Y * 0.36, 0)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = chunk
	weld.Part1 = ember
	weld.Parent = chunk
	ember.Parent = chunk
	chunk.AssemblyLinearVelocity = normal * random:NextNumber(6, 10) + Vector3.new(0, random:NextNumber(5, 9), 0)
	chunk.AssemblyAngularVelocity = random:NextUnitVector() * 8
	chunk.Parent = effectsFolder
	TweenService:Create(ember, TweenInfo.new(2), { Color = Color3.fromRGB(40, 30, 28) }):Play()
	Debris:AddItem(chunk, Config.Cracks.ChunkLifetime)
end

-- Public -----------------------------------------------------------------------

-- Takes off every mark and crack made here, for when a giant loses a layer.
function MeteorDamage.clear(meteor: BasePart)
	states[meteor] = nil
	for _, child in meteor:GetChildren() do
		-- The server's own cracks are welded on, not anchored.
		if child:IsA("BasePart") and child.Anchored and (child.Name == "Crack" or child.Name == "Vein") then
			child:Destroy()
		end
	end
end

-- Called for every hit, once the pickaxe lands. `point` and `normal` come
-- from surfacePoint().
function MeteorDamage.onHit(meteor: BasePart, point: Vector3, normal: Vector3, effectsFolder: Instance)
	local state = getState(meteor)
	state.hits += 1
	addMark(meteor, state, point, normal)
	-- Part-built meteors (no mesh) already have cracks that the server opens.
	if state.rock ~= meteor then
		growCracks(meteor, state, point, normal)
	end
	crumble(meteor, state, point, normal, effectsFolder)
end

return MeteorDamage
