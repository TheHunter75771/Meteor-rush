--!strict
--[[
	WildlifeController: animals near you, on this device only.

	- Birds fly in flocks by day (dark vultures over the canyon).
	- Butterflies flutter over the grass by day.
	- Deer and rabbits graze, wander, and run away when you get close.
	- Fish jump in lakes near you.
	- Tumbleweeds roll through the canyon when it's windy.

	Animals are only for looks: no rewards, no collisions. Amounts are in
	Config.Life, and slow devices get fewer (see NatureController.quality).
]]

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Planet = require(ReplicatedStorage.Shared.Planet)
local PlotSpots = require(ReplicatedStorage.Shared.PlotSpots)
local NatureController = require(script.Parent.NatureController)
local NatureMeshes = require(script.Parent.Parent.NatureMeshes)
local WeatherController = require(script.Parent.WeatherController)

local WildlifeController = {}

local random = Random.new()
local folder: Folder
local UP = Vector3.yAxis
local FLAT = Vector3.new(1, 0, 1)

-- Every moving part goes through one list, moved together once per frame.
local movedParts: { BasePart } = {}
local movedPlaces: { CFrame } = {}

local function move(p: BasePart, cframe: CFrame)
	table.insert(movedParts, p)
	table.insert(movedPlaces, cframe)
end

local function bit(size: Vector3, color: Color3, shape: Enum.PartType?, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Size = size
	p.Color = color
	p.Shape = shape or Enum.PartType.Block
	p.Material = material or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = folder
	return p
end

local groundRay = RaycastParams.new()
groundRay.FilterType = Enum.RaycastFilterType.Include

-- Dry, gentle ground at (x, z), or nil (water, cliffs, plots, not loaded yet).
local function groundAt(x: number, z: number, nearY: number): Vector3?
	if PlotSpots.distance(x, z) < 4 then
		return nil
	end
	groundRay.FilterDescendantsInstances = { Workspace.Terrain }
	local hit = Workspace:Raycast(Vector3.new(x, nearY + 60, z), Vector3.yAxis * -140, groundRay)
	if hit == nil or hit.Material == Enum.Material.Water or hit.Normal.Y < 0.72 then
		return nil
	end
	return hit.Position
end

local function wanted(count: number): number
	return math.floor(count * Config.Life.Amount * NatureController.quality() + 0.5)
end

-- Birds --------------------------------------------------------------------------------

type Piece = { Part: BasePart, Offset: CFrame }
type Bird = {
	-- Offsets go from the bird's middle to a body piece, or from a wing's hinge to a wing piece.
	Body: { Piece },
	Left: { Piece },
	Right: { Piece },
	Sit: { Piece }, -- the whole bird standing with folded wings; empty if it only flies
	Sitting: boolean,
	Offset: Vector3,
	Phase: number,
}
type Flock = { Birds: { Bird }, Center: Vector3, Radius: number, Angle: number, Speed: number, Height: number }

local flocks: { Flock } = {}

-- Feather colors: back and wings, breast, and the long wing feathers.
type Plumage = { Back: Color3, Belly: Color3, Tips: Color3 }

local HORN = Color3.fromRGB(44, 38, 34) -- beak, eyes and feet

local function makeBird(
	kind: "Songbird" | "Hawk",
	plumage: Plumage,
	scale: number,
	offset: Vector3,
	stands: boolean
): Bird
	local bird: Bird = {
		Body = {},
		Left = {},
		Right = {},
		Sit = {},
		Sitting = false,
		Offset = offset,
		Phase = random:NextNumber(0, 6),
	}
	local function feathers(list: { Piece }, piece: string, color: Color3)
		local p = NatureMeshes.place(folder, piece, CFrame.identity, scale, color, Enum.Material.Fabric)
		if p then
			table.insert(list, { Part = p, Offset = NatureMeshes.offset(piece, scale) })
		end
	end
	if NatureMeshes.has(kind .. "Back") then
		feathers(bird.Body, kind .. "Back", plumage.Back)
		feathers(bird.Body, kind .. "Belly", plumage.Belly)
		feathers(bird.Body, kind .. "Beak", HORN)
		feathers(bird.Left, kind .. "Left", plumage.Back)
		feathers(bird.Left, kind .. "LeftTips", plumage.Tips)
		feathers(bird.Right, kind .. "Right", plumage.Back)
		feathers(bird.Right, kind .. "RightTips", plumage.Tips)
		if stands and NatureMeshes.has(kind .. "SitBack") then
			feathers(bird.Sit, kind .. "SitBack", plumage.Back)
			feathers(bird.Sit, kind .. "SitBelly", plumage.Belly)
			feathers(bird.Sit, kind .. "SitBeak", HORN)
			feathers(bird.Sit, kind .. "SitWings", plumage.Back:Lerp(plumage.Tips, 0.6))
			for _, piece in bird.Sit do
				piece.Part.Transparency = 1
			end
		end
		return bird
	end
	local wing = Vector3.new(1.9, 0.12, 0.8) * scale
	table.insert(bird.Body, {
		Part = bit(Vector3.new(0.6, 0.5, 1.9) * scale, plumage.Back),
		Offset = CFrame.identity,
	})
	table.insert(bird.Left, { Part = bit(wing, plumage.Tips), Offset = CFrame.new(-0.95 * scale, 0, 0) })
	table.insert(bird.Right, { Part = bit(wing, plumage.Tips), Offset = CFrame.new(0.95 * scale, 0, 0) })
	return bird
end

-- Puts a bird at `place` with its wings raised by `flap` radians and folded back by `fold`.
local function pose(bird: Bird, place: CFrame, flap: number, fold: number)
	local hinge = place * CFrame.new(0, 0.1, -0.1)
	for _, piece in bird.Body do
		move(piece.Part, place * piece.Offset)
	end
	for _, piece in bird.Left do
		move(piece.Part, hinge * CFrame.Angles(0, fold, -flap) * piece.Offset)
	end
	for _, piece in bird.Right do
		move(piece.Part, hinge * CFrame.Angles(0, -fold, flap) * piece.Offset)
	end
end

-- Swaps between the standing bird and the flying one.
local function setSitting(bird: Bird, sitting: boolean)
	if bird.Sitting == sitting or #bird.Sit == 0 then
		return
	end
	bird.Sitting = sitting
	for _, piece in bird.Sit do
		piece.Part.Transparency = if sitting then 0 else 1
	end
	for _, list in { bird.Body, bird.Left, bird.Right } do
		for _, piece in list do
			piece.Part.Transparency = if sitting then 1 else 0
		end
	end
end

local function dropBird(bird: Bird)
	for _, list in { bird.Body, bird.Left, bird.Right, bird.Sit } do
		for _, piece in list do
			piece.Part:Destroy()
		end
	end
end

local FLOCKS: { Plumage } = {
	-- Gulls, white with dark wing ends.
	{ Back = Color3.fromRGB(206, 210, 214), Belly = Color3.fromRGB(240, 240, 236), Tips = Color3.fromRGB(70, 72, 78) },
	-- Swallows.
	{ Back = Color3.fromRGB(52, 66, 98), Belly = Color3.fromRGB(222, 206, 182), Tips = Color3.fromRGB(38, 42, 54) },
}
local HAWKS: Plumage =
	{ Back = Color3.fromRGB(104, 76, 54), Belly = Color3.fromRGB(206, 186, 154), Tips = Color3.fromRGB(56, 44, 36) }

local function makeFlock(center: Vector3, canyon: boolean): Flock
	local plumage = if canyon then HAWKS else FLOCKS[random:NextInteger(1, #FLOCKS)]
	local scale = if canyon then 1.7 else 1
	local birds: { Bird } = {}
	for i = 1, Config.Life.BirdsPerFlock do
		-- A loose V shape.
		local side = if i % 2 == 0 then 1 else -1
		local row = i // 2
		local offset = Vector3.new(side * row * 4, random:NextNumber(-1.5, 1.5), row * 3.6) * scale
		table.insert(birds, makeBird(if canyon then "Hawk" else "Songbird", plumage, scale, offset, false))
	end
	return {
		Birds = birds,
		Center = center,
		Radius = random:NextNumber(45, 85),
		Angle = random:NextNumber(0, 6.28),
		Speed = random:NextNumber(17, 24) / (if canyon then 1.6 else 1),
		Height = random:NextNumber(42, 66),
	}
end

local function dropFlock(flock: Flock)
	for _, bird in flock.Birds do
		dropBird(bird)
	end
end

local function flyFlock(flock: Flock, now: number, dt: number)
	flock.Angle += flock.Speed / flock.Radius * dt
	local around = Vector3.new(math.cos(flock.Angle), 0, math.sin(flock.Angle))
	local ahead = Vector3.new(-around.Z, 0, around.X)
	local lead = flock.Center + around * flock.Radius + UP * (flock.Height + math.sin(now * 0.4) * 5)
	-- Leans into the turn.
	local frame = CFrame.lookAt(lead, lead + ahead) * CFrame.Angles(0, 0, 0.22)
	for _, bird in flock.Birds do
		local body = frame * CFrame.new(bird.Offset + UP * math.sin(now * 1.1 + bird.Phase) * 0.8)
		-- Flaps for a while, then glides.
		local gliding = math.sin(now * 0.5 + bird.Phase) > 0.35
		local flap = if gliding then 0.12 else math.sin(now * 11 + bird.Phase) * 0.7
		pose(bird, body, flap, 0)
	end
end

-- Birds in the grass ------------------------------------------------------------------------

type GroundBird = { Bird: Bird, Position: Vector3, Heading: number, Away: Vector3 }
type GroundGroup = { Birds: { GroundBird }, Center: Vector3, LeftAt: number? }

local groups: { GroundGroup } = {}
local SMALL_BIRDS: { Plumage } = {
	-- Sparrow, bluebird, blackbird and robin.
	{ Back = Color3.fromRGB(122, 94, 68), Belly = Color3.fromRGB(206, 192, 168), Tips = Color3.fromRGB(70, 54, 42) },
	{ Back = Color3.fromRGB(74, 106, 150), Belly = Color3.fromRGB(190, 128, 86), Tips = Color3.fromRGB(44, 54, 78) },
	{ Back = Color3.fromRGB(44, 42, 46), Belly = Color3.fromRGB(58, 54, 56), Tips = Color3.fromRGB(30, 29, 32) },
	{ Back = Color3.fromRGB(104, 94, 84), Belly = Color3.fromRGB(186, 98, 56), Tips = Color3.fromRGB(62, 56, 52) },
}

local function makeGroup(player: Vector3): GroundGroup?
	local a, away = random:NextNumber(0, 6.28), random:NextNumber(38, 80)
	local center = groundAt(player.X + math.cos(a) * away, player.Z + math.sin(a) * away, player.Y)
	if center == nil then
		return nil
	end
	local plumage = SMALL_BIRDS[random:NextInteger(1, #SMALL_BIRDS)]
	local group: GroundGroup = { Birds = {}, Center = center, LeftAt = nil }
	for _ = 1, random:NextInteger(3, 6) do
		local x, z = center.X + random:NextNumber(-5, 5), center.Z + random:NextNumber(-5, 5)
		local spot = groundAt(x, z, center.Y)
		if spot then
			table.insert(group.Birds, {
				Bird = makeBird("Songbird", plumage, 0.55, Vector3.zero, true),
				Position = spot,
				Heading = random:NextNumber(0, 6.28),
				Away = Vector3.new(random:NextNumber(-1, 1), random:NextNumber(0.55, 0.9), random:NextNumber(-1, 1)),
			})
		end
	end
	return group
end

local function dropGroup(group: GroundGroup)
	for _, item in group.Birds do
		dropBird(item.Bird)
	end
end

-- Pecks and hops until you come close, then the whole group bursts into the air.
-- Returns false when it has flown away.
local function stepGroup(group: GroundGroup, player: Vector3, now: number, dt: number): boolean
	if group.LeftAt == nil and ((player - group.Center) * FLAT).Magnitude < Config.Life.FleeDistance * 0.8 then
		group.LeftAt = now
		local flee = ((group.Center - player) * FLAT + Vector3.new(0.01, 0, 0)).Unit
		for _, item in group.Birds do
			item.Away = (item.Away * 0.6 + flee * 1.1).Unit
		end
	end
	local leftAt = group.LeftAt
	for _, item in group.Birds do
		local phase = item.Bird.Phase
		if leftAt then
			setSitting(item.Bird, false)
			local flown = math.max(0, now - leftAt - phase * 0.05) -- they don't all start at once
			item.Position += item.Away * math.min(flown * 30, 26) * dt
			local place = CFrame.lookAt(item.Position, item.Position + item.Away)
			pose(item.Bird, place, math.sin(now * 26 + phase) * 0.95, 0)
		else
			local beat = (now * 0.45 + phase) % 3
			if beat < dt * 0.5 then
				item.Heading += random:NextNumber(-1.2, 1.2)
			end
			local hop = 0
			if beat > 2.4 then -- a couple of quick hops
				hop = math.abs(math.sin(beat * 16)) * 0.22
				item.Position += Vector3.new(-math.sin(item.Heading), 0, -math.cos(item.Heading)) * dt * 1.4
			end
			local peck = if beat < 1.3 then math.max(0, math.sin(beat * 13)) * 0.8 else -0.25
			local place = CFrame.new(item.Position + UP * (0.28 + hop))
				* CFrame.Angles(0, item.Heading, 0)
				* CFrame.Angles(-peck, 0, 0)
			setSitting(item.Bird, true)
			if item.Bird.Sitting then
				-- It tips forward around its feet.
				local feet = CFrame.new(item.Position + UP * hop)
					* CFrame.Angles(0, item.Heading, 0)
					* CFrame.Angles(math.min(-peck, 0), 0, 0)
				for _, piece in item.Bird.Sit do
					move(piece.Part, feet * piece.Offset)
				end
			else
				pose(item.Bird, place, -0.2, 1.25) -- wings folded back along the body
			end
		end
	end
	return leftAt == nil or now - leftAt < 5
end

-- Butterflies -----------------------------------------------------------------------------

type Butterfly = { Left: Part, Right: Part, Home: Vector3, Phase: number }

local butterflies: { Butterfly } = {}
local BUTTERFLY_COLORS = {
	Color3.fromRGB(255, 170, 60),
	Color3.fromRGB(110, 170, 255),
	Color3.fromRGB(255, 240, 130),
	Color3.fromRGB(240, 130, 210),
}

local function flyButterfly(b: Butterfly, now: number)
	local t = now * 0.7 + b.Phase
	local position = b.Home
		+ Vector3.new(
			math.sin(t) * 5 + math.sin(t * 2.3) * 2,
			2.6 + math.sin(t * 3.1) * 0.9 + math.sin(now * 9 + b.Phase) * 0.15,
			math.cos(t * 0.8) * 5
		)
	local heading = Vector3.new(math.cos(t), 0, -math.sin(t * 0.8))
	local frame = CFrame.lookAt(position, position + heading + UP * 0.2)
	local flap = 0.3 + math.abs(math.sin(now * 12 + b.Phase)) * 1.1
	move(b.Left, frame * CFrame.Angles(0, 0, -flap) * CFrame.new(-0.35, 0, 0))
	move(b.Right, frame * CFrame.Angles(0, 0, flap) * CFrame.new(0.35, 0, 0))
end

-- Deer and rabbits ---------------------------------------------------------------------------

type Limb = { Part: Part, Offset: CFrame, Leg: number } -- Leg: 0 = body, 1 or -1 = legs that swing
type Animal = {
	Kind: "Deer" | "Rabbit",
	Limbs: { Limb },
	Position: Vector3,
	Heading: number,
	Target: Vector3?,
	Speed: number,
	RestUntil: number,
	Stride: number,
	Head: { Limb }, -- parts that dip down to graze
	Graze: number,
}

local animals: { Animal } = {}

local function makeAnimal(kind: "Deer" | "Rabbit", position: Vector3): Animal
	local limbs: { Limb } = {}
	local head: { Limb } = {}
	local function add(list: { Limb }, size: Vector3, x: number, y: number, z: number, color: Color3, leg: number?)
		local p = bit(size, color)
		table.insert(list, { Part = p, Offset = CFrame.new(x, y, z), Leg = leg or 0 })
	end
	if kind == "Deer" then
		local coat = Color3.fromRGB(random:NextInteger(150, 172), 108, 70)
		local dark = coat:Lerp(Color3.new(0, 0, 0), 0.35)
		local cream = Color3.fromRGB(238, 224, 200)
		add(limbs, Vector3.new(1.7, 1.8, 3.8), 0, 3.4, 0, coat)
		add(limbs, Vector3.new(1.3, 0.3, 3), 0, 2.5, 0, cream)
		add(limbs, Vector3.new(0.6, 0.9, 0.4), 0, 3.9, 2, cream)
		for _, x in { -0.55, 0.55 } do
			for _, z in { -1.4, 1.4 } do
				add(limbs, Vector3.new(0.42, 2.7, 0.42), x, 1.35, z, dark, if x * z > 0 then 1 else -1)
			end
		end
		add(head, Vector3.new(0.75, 2, 0.8), 0, 4.8, -1.9, coat)
		add(head, Vector3.new(0.95, 0.95, 1.7), 0, 5.9, -2.5, coat)
		add(head, Vector3.new(0.5, 0.45, 0.35), 0, 5.75, -3.45, Color3.fromRGB(40, 32, 30))
		for _, x in { -1, 1 } do
			add(head, Vector3.new(0.65, 0.3, 0.2), x * 0.7, 6.4, -2, dark)
		end
		if random:NextNumber() < 0.5 then
			for _, x in { -1, 1 } do
				add(head, Vector3.new(0.18, 1.6, 0.18), x * 0.45, 7.1, -2.1, cream)
				add(head, Vector3.new(0.8, 0.16, 0.16), x * 0.8, 7.4, -2.1, cream)
			end
		end
	else
		local shades = { Color3.fromRGB(168, 140, 112), Color3.fromRGB(232, 228, 220), Color3.fromRGB(120, 108, 100) }
		local coat = shades[random:NextInteger(1, #shades)]
		add(limbs, Vector3.new(0.95, 0.95, 1.5), 0, 0.7, 0, coat)
		add(limbs, Vector3.new(0.45, 0.45, 0.45), 0, 0.9, 0.9, Color3.fromRGB(245, 242, 238))
		for _, x in { -0.35, 0.35 } do
			add(limbs, Vector3.new(0.3, 0.35, 0.8), x, 0.18, 0.4, coat)
			add(head, Vector3.new(0.2, 0.95, 0.12), x * 0.6, 1.95, -0.75, coat)
		end
		add(head, Vector3.new(0.75, 0.7, 0.8), 0, 1.2, -0.95, coat)
	end
	return {
		Kind = kind,
		Limbs = limbs,
		Position = position,
		Heading = random:NextNumber(0, 6.28),
		Target = nil,
		Speed = 0,
		RestUntil = os.clock() + random:NextNumber(1, 5),
		Stride = 0,
		Head = head,
		Graze = 0,
	}
end

local function dropAnimal(animal: Animal)
	for _, list in { animal.Limbs, animal.Head } do
		for _, limb in list do
			limb.Part:Destroy()
		end
	end
end

local function stepAnimal(animal: Animal, player: Vector3, now: number, dt: number)
	local deer = animal.Kind == "Deer"
	local away = (animal.Position - player) * FLAT
	local scared = away.Magnitude < Config.Life.FleeDistance * (if deer then 1.2 else 0.8)
	if scared and animal.Speed < 10 then
		-- Bolts away from you, a little to one side.
		local direction = if away.Magnitude > 0.1 then away.Unit else Vector3.xAxis
		direction = CFrame.Angles(0, random:NextNumber(-0.6, 0.6), 0) * direction
		animal.Target = animal.Position + direction * random:NextNumber(45, 75)
		animal.Speed = if deer then 38 else 30
	elseif animal.Target == nil and now > animal.RestUntil then
		local angle = random:NextNumber(0, 6.28)
		animal.Target = animal.Position + Vector3.new(math.cos(angle), 0, math.sin(angle)) * random:NextNumber(8, 24)
		animal.Speed = if deer then 5 else 9
	end

	local target = animal.Target
	local hop = 0
	if target then
		local toTarget = (target - animal.Position) * FLAT
		local step = animal.Speed * dt
		local direction = if toTarget.Magnitude > 0.01 then toTarget.Unit else Vector3.zAxis
		local nextSpot = animal.Position + direction * step
		local ground = groundAt(nextSpot.X, nextSpot.Z, animal.Position.Y)
		local inHub = (nextSpot * FLAT).Magnitude < Config.Map.HubRadius + 10
		if toTarget.Magnitude < step + 0.5 or ground == nil or inHub then
			-- Arrived, or water, a cliff or the village is in the way.
			animal.Target = nil
			animal.Speed = 0
			animal.RestUntil = now + (if scared then 0 else random:NextNumber(3, 9))
		else
			animal.Position = ground
			-- Turn smoothly towards where it is going.
			local goal = math.atan2(-direction.X, -direction.Z)
			local delta = (goal - animal.Heading + math.pi) % (2 * math.pi) - math.pi
			animal.Heading += delta * math.min(1, dt * 9)
			animal.Stride += step * (if deer then 0.75 else 0.9)
			hop = math.abs(math.sin(animal.Stride)) * (if deer then animal.Speed / 30 else 0.4 + animal.Speed / 25)
		end
	end

	-- Head down to eat while standing still.
	local grazing = animal.Target == nil and math.sin(now * 0.7 + animal.Heading * 3) > -0.2
	animal.Graze += ((if grazing then 1 else 0) - animal.Graze) * math.min(1, dt * 3)

	local base = CFrame.new(animal.Position + UP * hop) * CFrame.Angles(0, animal.Heading, 0)
	for _, limb in animal.Limbs do
		if limb.Leg == 0 then
			move(limb.Part, base * limb.Offset)
		else
			-- Legs swing from the hip.
			local swing = if animal.Target then math.sin(animal.Stride) * 0.65 * limb.Leg else 0
			local hip = UP * limb.Part.Size.Y / 2
			move(limb.Part, base * limb.Offset * CFrame.new(hip) * CFrame.Angles(swing, 0, 0) * CFrame.new(-hip))
		end
	end
	local neck = if deer then CFrame.new(0, 3.9, -1.6) else CFrame.new(0, 0.9, -0.6)
	local dip = neck * CFrame.Angles(-animal.Graze * (if deer then 1.5 else 0.5), 0, 0) * neck:Inverse()
	for _, limb in animal.Head do
		move(limb.Part, base * dip * limb.Offset)
	end
end

-- Fish ------------------------------------------------------------------------------------------

local function splash(position: Vector3, amount: number)
	local attachment = Instance.new("Attachment")
	attachment.Position = position -- Terrain sits at the origin
	attachment.Parent = Workspace.Terrain
	local drops = Instance.new("ParticleEmitter")
	drops.Color = ColorSequence.new(Color3.fromRGB(225, 242, 255))
	drops.Size = NumberSequence.new(0.5, 0.1)
	drops.Transparency = NumberSequence.new(0.2, 1)
	drops.Lifetime = NumberRange.new(0.4, 0.8)
	drops.Speed = NumberRange.new(6, 13)
	drops.SpreadAngle = Vector2.new(40, 40)
	drops.Acceleration = Vector3.new(0, -32, 0)
	drops.Rate = 0
	drops.Parent = attachment
	drops:Emit(amount)
	local sound = Instance.new("Sound")
	sound.SoundId = Config.Sounds.Splash
	sound.Volume = 0.12
	sound.PlaybackSpeed = 1.6
	sound.RollOffMaxDistance = 110
	sound.Parent = attachment
	sound:Play()
	Debris:AddItem(attachment, 3)
end

local function jumpFish(lake: BasePart)
	local reach = lake:GetAttribute("Radius")
	local radius = if typeof(reach) == "number" then reach else 10
	local angle, distance = random:NextNumber(0, 6.28), radius * math.sqrt(random:NextNumber())
	local from = lake.Position + Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance)
	local turn = random:NextNumber(0, 6.28)
	local direction = Vector3.new(math.cos(turn), 0, math.sin(turn))
	local colors = { Color3.fromRGB(255, 150, 70), Color3.fromRGB(150, 180, 200), Color3.fromRGB(120, 200, 150) }
	local color = colors[random:NextInteger(1, #colors)]
	local body = bit(Vector3.new(0.55, 0.95, 2.1), color, nil, Enum.Material.Glass)
	local tail = bit(Vector3.new(0.15, 1.1, 0.8), color:Lerp(Color3.new(0, 0, 0), 0.25))
	splash(from, 10)
	local started = os.clock()
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		local t = (os.clock() - started) / 0.95
		if t >= 1 then
			connection:Disconnect()
			body:Destroy()
			tail:Destroy()
			splash(from + direction * 7, 14)
			return
		end
		local position = from + direction * 7 * t + UP * math.sin(t * math.pi) * 4.4
		local slope = direction * 7 + UP * math.cos(t * math.pi) * 13.8
		body.CFrame = CFrame.lookAt(position, position + slope)
		tail.CFrame = body.CFrame * CFrame.Angles(0, math.sin(t * 30) * 0.5, 0) * CFrame.new(0, 0, 1.4)
	end)
end

-- Tumbleweeds --------------------------------------------------------------------------------------

type Weed = { Parts: { Part }, Turns: { CFrame }, Position: Vector3, Roll: number, Size: number }

local weeds: { Weed } = {}

local function makeWeed(position: Vector3): Weed
	local size = random:NextNumber(2.4, 3.8)
	local parts: { Part } = {}
	local turns: { CFrame } = {}
	-- A tangle of thin hoops made from crossed sticks.
	for i = 1, 7 do
		table.insert(
			parts,
			bit(Vector3.new(0.22, size, size * 0.72), Color3.fromRGB(176, 142, 92), nil, Enum.Material.Grass)
		)
		table.insert(turns, CFrame.Angles(i * 0.9, i * 1.7, i * 0.4))
	end
	return { Parts = parts, Turns = turns, Position = position, Roll = 0, Size = size }
end

local function dropWeed(weed: Weed)
	for _, p in weed.Parts do
		p:Destroy()
	end
end

-- Returns false when it got stuck.
local function rollWeed(weed: Weed, dt: number): boolean
	local direction = WeatherController.windDirection()
	local step = (4 + WeatherController.gust() * 14) * dt
	local spot = weed.Position + direction * step
	local ground = groundAt(spot.X, spot.Z, weed.Position.Y)
	if ground == nil then
		return false
	end
	weed.Position = ground
	weed.Roll += step / (weed.Size / 2)
	local bounce = math.abs(math.sin(weed.Roll * 0.8)) * 1.4
	local axis = UP:Cross(direction)
	local base = CFrame.new(ground + UP * (weed.Size / 2 + bounce)) * CFrame.fromAxisAngle(axis, weed.Roll)
	for i, p in weed.Parts do
		move(p, base * weed.Turns[i])
	end
	return true
end

-- Coming and going -----------------------------------------------------------------------------------

-- A ground spot `near` to `far` studs from the player, or nil.
local function spotAround(player: Vector3, near: number, far: number): Vector3?
	for _ = 1, 6 do
		local angle, distance = random:NextNumber(0, 6.28), random:NextNumber(near, far)
		local x, z = player.X + math.cos(angle) * distance, player.Z + math.sin(angle) * distance
		if x * x + z * z > (Config.Map.HubRadius + 20) ^ 2 then
			local ground = groundAt(x, z, player.Y)
			if ground then
				return ground
			end
		end
	end
	return nil
end

-- Once a second: remove what is too far away and add what is missing.
local function populate(player: Vector3)
	local region = NatureController.regionAt(player)
	local night = Workspace:GetAttribute("IsNight") == true
	local weather = Workspace:GetAttribute("Weather")
	local raining = weather == "Rain" or weather == "Snow" -- birds shelter from both
	local cold = raining or WeatherController.snowCover() > 0.2
	local range = Config.Life.Range

	for i = #flocks, 1, -1 do
		if
			night
			or raining
			or ((flocks[i].Center - player) * FLAT).Magnitude > range * 2.2
			or i > wanted(Config.Life.BirdFlocks)
		then
			dropFlock(flocks[i])
			table.remove(flocks, i)
		end
	end
	for i = #groups, 1, -1 do
		if night or ((groups[i].Center - player) * FLAT).Magnitude > range then
			dropGroup(groups[i])
			table.remove(groups, i)
		end
	end
	if not night and not raining and region ~= "Hub" and #groups < wanted(Config.Life.GroundBirds) then
		local group = makeGroup(player)
		if group then
			table.insert(groups, group)
		end
	end
	if not night and not raining and #flocks < wanted(Config.Life.BirdFlocks) then
		local angle = random:NextNumber(0, 6.28)
		local center = Vector3.new(player.X, player.Y, player.Z)
			+ Vector3.new(math.cos(angle), 0, math.sin(angle)) * random:NextNumber(range * 0.5, range * 1.2)
		table.insert(flocks, makeFlock(center, region == "Canyon"))
	end

	local flutter = not night and not cold and region ~= "Canyon" and region ~= "Hub"
	for i = #butterflies, 1, -1 do
		local b = butterflies[i]
		if not flutter or (b.Home - player).Magnitude > 70 or i > wanted(Config.Life.Butterflies) then
			b.Left:Destroy()
			b.Right:Destroy()
			table.remove(butterflies, i)
		end
	end
	if flutter and #butterflies < wanted(Config.Life.Butterflies) then
		local home = spotAround(player, 12, 48)
		if home then
			local color = BUTTERFLY_COLORS[random:NextInteger(1, #BUTTERFLY_COLORS)]
			table.insert(butterflies, {
				Left = bit(Vector3.new(0.7, 0.06, 0.8), color),
				Right = bit(Vector3.new(0.7, 0.06, 0.8), color),
				Home = home,
				Phase = random:NextNumber(0, 60),
			})
		end
	end

	local counts: { [string]: number } = { Deer = 0, Rabbit = 0 }
	local limits: { [string]: number } = { Deer = wanted(Config.Life.Deer), Rabbit = wanted(Config.Life.Rabbits) }
	for i = #animals, 1, -1 do
		local animal = animals[i]
		local kind = animal.Kind
		if (animal.Position - player).Magnitude > range * 1.35 or counts[kind] >= limits[kind] then
			dropAnimal(animal)
			table.remove(animals, i)
		else
			counts[kind] += 1
		end
	end
	if region == "Forest" or region == "Meadow" or region == "Lake" then
		-- Appear at the edge of view, never right in front of you.
		if counts.Deer < limits.Deer and region ~= "Meadow" then
			local spot = spotAround(player, range * 0.7, range)
			if spot then
				table.insert(animals, makeAnimal("Deer", spot))
			end
		end
		if counts.Rabbit < limits.Rabbit then
			local spot = spotAround(player, range * 0.5, range * 0.8)
			if spot then
				table.insert(animals, makeAnimal("Rabbit", spot))
			end
		end
	end

	local windy = region == "Canyon" and Workspace:GetAttribute("Weather") == "Breezy"
	for i = #weeds, 1, -1 do
		if (weeds[i].Position - player).Magnitude > range * 1.2 then
			dropWeed(weeds[i])
			table.remove(weeds, i)
		end
	end
	if windy and #weeds < wanted(Config.Life.Tumbleweeds) then
		-- Start upwind, so they roll past you.
		local upwind = player - WeatherController.windDirection() * range * 0.7
		local ground = groundAt(upwind.X + random:NextNumber(-40, 40), upwind.Z + random:NextNumber(-40, 40), player.Y)
		if ground then
			table.insert(weeds, makeWeed(ground))
		end
	end
end

local nextFish = 0

local function maybeFish(player: Vector3, now: number)
	if now < nextFish or wanted(1) == 0 then
		return
	end
	nextFish = now + Config.Life.FishJumpEvery * random:NextNumber(0.5, 1.5)
	for _, lake in CollectionService:GetTagged("FishWater") do
		if lake:IsA("BasePart") and (lake.Position - player).Magnitude < 170 then
			jumpFish(lake)
			return
		end
	end
end

function WildlifeController.init()
	if Config.Map.World ~= "Earth" or Config.Life.Amount <= 0 then
		return
	end
	folder = Instance.new("Folder")
	folder.Name = "Wildlife"
	folder.Parent = Workspace

	local elapsed = 0
	RunService.RenderStepped:Connect(function(dt)
		local character = Players.LocalPlayer.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root == nil or not root:IsA("BasePart") then
			return
		end
		local player = root.Position
		if Planet.isAt(player) then
			return -- animals live on Earth
		end
		local now = os.clock()
		elapsed += dt
		if elapsed >= 1 then
			elapsed = 0
			populate(player)
			maybeFish(player, now)
		end

		table.clear(movedParts)
		table.clear(movedPlaces)
		-- A long frame (a hitch) must not make animals teleport.
		local step = math.min(dt, 0.1)
		for _, flock in flocks do
			flyFlock(flock, now, step)
		end
		for i = #groups, 1, -1 do
			if not stepGroup(groups[i], player, now, step) then
				dropGroup(groups[i])
				table.remove(groups, i)
			end
		end
		for _, b in butterflies do
			flyButterfly(b, now)
		end
		for _, animal in animals do
			stepAnimal(animal, player, now, step)
		end
		for i = #weeds, 1, -1 do
			if not rollWeed(weeds[i], step) then
				dropWeed(weeds[i])
				table.remove(weeds, i)
			end
		end
		if #movedParts > 0 then
			Workspace:BulkMoveTo(movedParts, movedPlaces, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end)
end

return WildlifeController
