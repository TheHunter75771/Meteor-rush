--!strict
--[[
	Animals: what deer and rabbits do all day. They graze, listen, wander a few
	steps, freeze and stare when you come near, and run when you come too close.
	When one deer runs, the others nearby run too.

	DeerRig and RabbitRig turn the numbers from here into moving bodies.
	WildlifeController decides how many there are and when they come and go.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DeerRig = require(script.Parent.DeerRig)
local RabbitRig = require(script.Parent.RabbitRig)

local Animals = {}

type Mode = "Graze" | "Look" | "Walk" | "Flee"
export type Animal = {
	Kind: "Deer" | "Rabbit",
	Deer: DeerRig.Rig?,
	Rabbit: RabbitRig.Rig?,
	Scale: number,
	Position: Vector3,
	Slope: number, -- tilt of the ground, front up is positive
	Heading: number,
	Want: number, -- the heading it turns to
	Speed: number,
	Mode: Mode,
	Until: number, -- when it does something else
	Phase: number, -- how far through a step or hop, 0 to 1
	Seed: number,
	-- Eased numbers for the pose.
	Stride: number,
	Run: number,
	Neck: number,
	Head: number,
	Yaw: number,
	Tail: number,
	Sit: number,
}
export type World = {
	Now: number,
	Player: Vector3,
	Ground: (number, number, number) -> Vector3?, -- x, z and about how high; nil where it can't go
	Move: (BasePart, CFrame) -> (),
}

local random = Random.new()
local FLAT = Vector3.new(1, 0, 1)
local TAU = math.pi * 2
local WALK, RUN = 3.4, 34 -- deer, studs per second
local WALK_CYCLE, RUN_CYCLE = 2.9, 12.5 -- studs for all four feet
-- When each foot lands, as part of a cycle: front right, front left, hind right, hind left.
local WALK_FEET, RUN_FEET = { 0.75, 0.25, 0.5, 0 }, { 0.5, 0.57, 0, 0.05 }

function Animals.deer(parent: Instance, look: DeerRig.Look, position: Vector3): Animal
	local scale = if look == "Buck" then 1.06 elseif look == "Fawn" then 0.6 else 0.95
	scale *= random:NextNumber(0.96, 1.04)
	local animal = Animals.blank("Deer", position, scale)
	animal.Deer = DeerRig.new(parent, look, scale)
	return animal
end

function Animals.rabbit(parent: Instance, position: Vector3): Animal
	local scale = random:NextNumber(0.85, 1.05)
	local animal = Animals.blank("Rabbit", position, scale)
	animal.Rabbit = RabbitRig.new(parent, if random:NextNumber() < 0.65 then "Brown" else "Gray", scale)
	return animal
end

function Animals.blank(kind: "Deer" | "Rabbit", position: Vector3, scale: number): Animal
	local heading = random:NextNumber(0, TAU)
	return {
		Kind = kind,
		Deer = nil,
		Rabbit = nil,
		Scale = scale,
		Position = position,
		Slope = 0,
		Heading = heading,
		Want = heading,
		Speed = 0,
		Mode = "Graze",
		Until = os.clock() + random:NextNumber(2, 8),
		Phase = 0,
		Seed = random:NextNumber(0, 100),
		Stride = 0,
		Run = 0,
		Neck = 0,
		Head = 0,
		Yaw = 0,
		Tail = 0,
		Sit = 0,
	}
end

function Animals.destroy(animal: Animal)
	if animal.Deer then
		DeerRig.destroy(animal.Deer)
	end
	if animal.Rabbit then
		RabbitRig.destroy(animal.Rabbit)
	end
end

local function forward(heading: number): Vector3
	return Vector3.new(-math.sin(heading), 0, -math.cos(heading))
end

local function towards(direction: Vector3): number
	return math.atan2(-direction.X, -direction.Z)
end

-- The short way round from one heading to another.
local function turnTo(from: number, to: number): number
	return (to - from + math.pi) % TAU - math.pi
end

local function ease(value: number, goal: number, rate: number, dt: number): number
	return value + (goal - value) * (1 - math.exp(-rate * dt))
end

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Runs from `danger`, a little to one side.
function Animals.scare(animal: Animal, danger: Vector3, now: number)
	local away = (animal.Position - danger) * FLAT
	local direction = if away.Magnitude > 0.1 then away.Unit else forward(animal.Heading)
	animal.Want = towards(direction) + random:NextNumber(-0.5, 0.5)
	animal.Mode = "Flee"
	animal.Until = now + random:NextNumber(1.8, 3.2)
end

local function decide(animal: Animal, world: World)
	local now, deer = world.Now, animal.Kind == "Deer"
	local away = ((animal.Position - world.Player) * FLAT).Magnitude
	local flee = Config.Life.FleeDistance * (if deer then 1.2 else 0.8)
	if away < flee then
		if animal.Mode ~= "Flee" or now > animal.Until - 0.4 then
			Animals.scare(animal, world.Player, now)
		end
		return
	end
	if animal.Mode ~= "Flee" and away < flee * 1.9 and animal.Mode ~= "Look" then
		-- Someone is coming: stand still and watch them.
		animal.Mode = "Look"
		animal.Until = now + random:NextNumber(2.5, 5)
		return
	end
	if now < animal.Until then
		return
	end
	local roll = random:NextNumber()
	if animal.Mode == "Flee" then
		animal.Mode = "Look"
		animal.Until = now + random:NextNumber(2, 4)
	elseif away < flee * 1.9 then
		-- Still watched: move off calmly.
		animal.Mode = "Walk"
		animal.Want = towards((animal.Position - world.Player) * FLAT) + random:NextNumber(-0.6, 0.6)
		animal.Until = now + random:NextNumber(2, 4)
	elseif animal.Mode ~= "Graze" and roll < 0.75 then
		animal.Mode = "Graze"
		animal.Until = now + random:NextNumber(5, 12)
	elseif roll < 0.6 then
		animal.Mode = "Walk"
		animal.Want = animal.Heading + random:NextNumber(-1.6, 1.6)
		animal.Until = now + random:NextNumber(1.5, 6)
	else
		animal.Mode = "Look"
		animal.Until = now + random:NextNumber(2, 5)
	end
end

-- Moves over the ground at its speed. Turns aside when it can't go on.
local function travel(animal: Animal, world: World, dt: number)
	local turn = turnTo(animal.Heading, animal.Want)
	local quickest = (if animal.Mode == "Flee" then 5 elseif animal.Kind == "Deer" then 1.4 else 3) * dt
	-- Nobody turns on the spot: feet have to be moving.
	local moving = math.clamp(animal.Speed / 2, 0, 1)
	animal.Heading += math.clamp(turn, -quickest, quickest) * moving
	if animal.Speed < 0.05 then
		return
	end
	local direction = forward(animal.Heading)
	local spot = animal.Position + direction * animal.Speed * dt
	local length = (if animal.Kind == "Deer" then 1.2 else 0.5) * animal.Scale
	local ahead = world.Ground(spot.X + direction.X * length, spot.Z + direction.Z * length, animal.Position.Y)
	local behind = world.Ground(spot.X - direction.X * length, spot.Z - direction.Z * length, animal.Position.Y)
	if ahead == nil or (spot * FLAT).Magnitude < Config.Map.HubRadius + 10 then
		-- Water, a cliff or the village is in the way.
		animal.Speed *= 0.5
		animal.Want = animal.Heading + (if animal.Seed % 2 < 1 then 1.3 else -1.3)
		animal.Heading += turnTo(animal.Heading, animal.Want) * 0.35
		return
	end
	local back = behind or animal.Position
	local rise = (ahead.Y - back.Y) / (2 * length)
	animal.Slope = ease(animal.Slope, math.clamp(math.atan(rise), -0.6, 0.6), 10, dt)
	animal.Position = Vector3.new(spot.X, ease(animal.Position.Y, (ahead.Y + back.Y) / 2, 25, dt), spot.Z)
end

-- One foot through its cycle: on the ground it moves back, then it swings forward.
local function footfall(phase: number, down: number, length: number, high: number): (number, number)
	phase %= 1
	if phase < down then
		return length * (0.5 - phase / down), 0
	end
	local t = (phase - down) / (1 - down)
	return length * (smooth(t) - 0.5), math.sin(t * math.pi) * high
end

local function stepDeer(animal: Animal, rig: DeerRig.Rig, world: World, dt: number)
	local now, seed = world.Now, animal.Seed
	local mode = animal.Mode
	local scale = animal.Scale
	local goal = if mode == "Flee" then RUN else (if mode == "Walk" then WALK * scale ^ 0.5 else 0)
	-- While grazing it takes a slow step now and then.
	local nibble = mode == "Graze" and math.sin(now * 0.45 + seed) > 0.8
	if nibble then
		goal = 1.1
	end
	local rate = (if mode == "Flee" then 45 elseif animal.Speed > 8 then 26 else 7) * dt
	animal.Speed += math.clamp(goal - animal.Speed, -rate, rate)
	travel(animal, world, dt)

	animal.Run = ease(animal.Run, if animal.Speed > 9 then 1 else 0, 9, dt)
	animal.Stride = ease(animal.Stride, math.clamp(animal.Speed / 1.1, 0, 1), 6, dt)
	local run, stride = animal.Run, animal.Stride
	local cycle = (WALK_CYCLE + (RUN_CYCLE - WALK_CYCLE) * run) * scale
	animal.Phase = (animal.Phase + animal.Speed * dt / cycle) % 1
	local phase = animal.Phase

	-- Neck, head and looking around.
	local toPlayer = (world.Player - animal.Position) * FLAT
	local watching = mode == "Look" and toPlayer.Magnitude < Config.Life.FleeDistance * 2.6
	local neck, head, yaw = 0, 0, 0
	if mode == "Graze" then
		neck, head = -2.08, 0.62 + math.sin(now * 7 + seed) * 0.035
		yaw = math.sin(now * 0.5 + seed) * 0.35
	elseif watching then
		neck, head = 0.12, -0.05
		yaw = math.clamp(turnTo(animal.Heading, towards(toPlayer)), -1.5, 1.5)
	elseif mode == "Look" then
		neck = 0.08
		-- Holds each direction for a while instead of swinging to and fro.
		yaw = math.noise(math.floor(now * 0.6 + seed) * 7.3, seed) * 2.4
	elseif mode == "Walk" then
		neck = -0.42 + math.sin(phase * TAU * 2) * 0.05
		head = 0.2
	else
		neck, head = -0.35 + math.sin(phase * TAU) * 0.16, 0.12
	end
	animal.Neck = ease(animal.Neck, neck, if mode == "Graze" then 2 else 4.5, dt)
	animal.Head = ease(animal.Head, head, 4, dt)
	animal.Yaw = ease(animal.Yaw, yaw, 4, dt)
	animal.Tail = ease(animal.Tail, if mode == "Flee" then 1 elseif watching then 0.3 else 0, 7, dt)

	-- Legs: walking feet land one by one, running it bounds from hind to front.
	local bob = -0.05 * stride * (1 - run) + math.sin(phase * TAU * 2) * 0.03 * stride * (1 - run)
	local leap = 0
	if run > 0.01 then
		leap = math.max(0, math.sin((phase - 0.2) / 0.36 * math.pi)) * (if phase > 0.2 and phase < 0.56 then 1 else 0)
		leap += math.max(0, math.sin((phase - 0.78) / 0.24 * math.pi)) * (if phase > 0.78 then 0.35 else 0)
		bob += (leap * 1.15 - 0.22) * run
	end
	local pitch = math.sin((phase + 0.02) * TAU) * 0.2 * run
	local legs: { DeerRig.Leg } = {}
	for i = 1, 4 do
		local far, high = footfall(phase - WALK_FEET[i], 0.62, WALK_CYCLE * 0.62, 0.34)
		if run > 0.01 then
			local runFar, runHigh = footfall(phase - RUN_FEET[i], 0.24, 2.6, if i <= 2 then 1.1 else 0.95)
			far += (runFar - far) * run
			high += (runHigh + leap * 1.0 - high) * run
		end
		-- Standing, the feet are never in one neat row.
		local stand = math.sin(seed * (i + 1)) * 0.16
			+ (if i == 1 then animal.Neck * -0.16 elseif i == 2 then animal.Neck * 0.1 else 0)
		legs[i] = { Reach = far * stride + stand * (1 - stride), Lift = math.max(0, high) * stride }
	end

	-- Ears turn to sounds on their own, and point at you when it is watching.
	local flickRight = math.max(0, math.sin(now * 1.3 + seed) * 8 - 7) * math.sin(now * 24)
	local flickLeft = math.max(0, math.sin(now * 1.7 + seed * 2) * 8 - 7) * math.sin(now * 22)
	local listen = if watching then -0.35 elseif mode == "Flee" then 0.8 else 0.1
	local flick = if mode == "Flee" then 0 else math.max(0, math.sin(now * 0.9 + seed * 3) * 6 - 5) * math.sin(now * 17)
	DeerRig.pose(
		rig,
		CFrame.new(animal.Position) * CFrame.Angles(0, animal.Heading, 0) * CFrame.Angles(animal.Slope, 0, 0),
		{
			Bob = bob + math.sin(now * 1.6 + seed) * 0.012,
			Pitch = pitch,
			Neck = animal.Neck,
			Head = animal.Head,
			Yaw = animal.Yaw,
			EarRight = listen + flickRight * 0.5,
			EarLeft = listen + flickLeft * 0.5,
			Tail = animal.Tail + flick * 0.12,
			Legs = legs,
		},
		world.Move
	)
end

local function stepRabbit(animal: Animal, rig: RabbitRig.Rig, world: World, dt: number)
	local now, seed, mode = world.Now, animal.Seed, animal.Mode
	local fleeing = mode == "Flee"
	animal.Run = ease(animal.Run, if fleeing then 1 else 0, 8, dt)
	-- It only moves during a hop. Calm hops have a rest between them.
	local going = fleeing or (mode == "Walk" and math.sin(now * 2.2 + seed) > -0.45)
	local lasts, far = 0.42 - 0.12 * animal.Run, 1.5 + 7 * animal.Run
	if going or animal.Phase > 0 then
		if animal.Phase == 0 and fleeing then
			animal.Want += random:NextNumber(-0.45, 0.45) -- zigzags
		end
		animal.Phase += dt / lasts
		-- Pushes off, flies, and stops when it lands.
		local through = math.clamp((animal.Phase - 0.1) / 0.75, 0, 1)
		animal.Speed = if through > 0 and through < 1 then far * animal.Scale / (lasts * 0.75) else 0
		travel(animal, world, dt)
		if animal.Phase >= 1 then
			animal.Phase = 0
		end
	else
		animal.Speed = 0
	end

	local toPlayer = (world.Player - animal.Position) * FLAT
	local watching = mode == "Look" and toPlayer.Magnitude < Config.Life.FleeDistance * 2
	local upright = mode == "Look" and animal.Phase == 0
	animal.Sit = ease(animal.Sit, if upright then 1 else 0, if fleeing then 14 else 6, dt)
	local head, yaw = 0, 0
	if mode == "Graze" then
		-- Nibbles with quick little nods, and looks up in between.
		local eating = math.sin(now * 0.8 + seed) > -0.4
		head = if eating then -0.62 + math.sin(now * 15) * 0.045 else 0.05
		yaw = math.sin(now * 0.6 + seed) * 0.25
	elseif watching then
		yaw = math.clamp(turnTo(animal.Heading, towards(toPlayer)), -1.1, 1.1)
	elseif mode == "Look" then
		yaw = math.noise(math.floor(now * 0.9 + seed) * 5.1, seed) * 1.8
	end
	animal.Head = ease(animal.Head, head, 7, dt)
	animal.Yaw = ease(animal.Yaw, yaw, 7, dt)
	animal.Tail = ease(animal.Tail, if fleeing then 1 else 0, 8, dt)
	RabbitRig.pose(
		rig,
		CFrame.new(animal.Position) * CFrame.Angles(0, animal.Heading, 0) * CFrame.Angles(animal.Slope, 0, 0),
		{
			Hop = animal.Phase,
			Power = animal.Run,
			Sit = animal.Sit,
			Head = animal.Head,
			Yaw = animal.Yaw,
			Ears = animal.Tail * 0.95 + math.sin(animal.Phase * math.pi) * 0.25 * (1 - animal.Tail),
			Twitch = math.max(0, math.sin(now * 1.4 + seed) * 7 - 6) * math.sin(now * 20),
		},
		world.Move
	)
end

function Animals.step(animals: { Animal }, world: World, dt: number)
	for _, animal in animals do
		local calm = animal.Mode ~= "Flee"
		decide(animal, world)
		if calm and animal.Mode == "Flee" and animal.Kind == "Deer" then
			for _, other in animals do
				if
					other.Kind == "Deer"
					and other.Mode ~= "Flee"
					and (other.Position - animal.Position).Magnitude < 45
				then
					Animals.scare(other, world.Player, world.Now)
				end
			end
		end
		if animal.Deer then
			stepDeer(animal, animal.Deer, world, dt)
		elseif animal.Rabbit then
			stepRabbit(animal, animal.Rabbit, world, dt)
		end
	end
end

return Animals
