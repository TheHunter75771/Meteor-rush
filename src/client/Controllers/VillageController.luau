--!strict
--[[
	VillageController: makes the village move.

	- Walkers stroll along the roads and stop to wave when you come close.
	- Walkers turn their head to you as you pass (Config.BodyMotion.Villagers).
	- Anyone you walk up to stops, turns and looks at you. TalkController shows
	  their name and lets you talk to them.
	- Workers do the job named on their VillagerSpot: farming, fishing, sweeping,
	  hammering, selling, chatting, sitting, and children running about.
	- Shopkeepers stand behind their counters and wave.
	- Everyone blinks.
	All of it is drawn on this device only and pauses when the camera is far away.
	Villagers you can hardly see move less often, which saves phones a lot of work.
	(NatureController turns the windmill, because it follows the wind.)
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Layout = require(ReplicatedStorage.Shared.VillageLayout)
local Quests = require(ReplicatedStorage.Shared.Quests)
local WorldEvents = require(ReplicatedStorage.Shared.WorldEvents)
local NatureController = require(script.Parent.NatureController)
local Villager = require(script.Parent.Parent.Villager)
local VillagerBody = require(script.Parent.Parent.VillagerBody)
local VillagerLooks = require(script.Parent.Parent.VillagerLooks)
local VillagerPeople = require(script.Parent.Parent.VillagerPeople)
local VillagerPoses = require(script.Parent.Parent.VillagerPoses)
local VillagerTypes = require(script.Parent.Parent.VillagerTypes)

local player = Players.LocalPlayer

local VillageController = {}

-- How often someone is moved: see due().
type Pace = {
	turn: number, -- spreads the villagers over the frames, so they don't all move in the same one
	waited: number, -- seconds since their last move. Endless until their first one
}

type Walker = {
	villager: Villager.Villager,
	pace: Pace,
	carrying: boolean,
	from: Layout.Node,
	to: Layout.Node,
	along: number, -- studs walked from `from` toward `to`
	side: number, -- how far right of the middle of the road they keep
	position: Vector3?, -- nil until their first step
	facing: Vector3,
	stride: number,
	pauseUntil: number,
	near: boolean, -- you are close, so they have stopped
	look: number, -- 0 = minding their walk, 1 = looking at you
	wave: number,
	greetAgain: number, -- not before this time
	greetUntil: number,
}

type Worker = {
	villager: Villager.Villager,
	pace: Pace,
	job: string,
	spot: CFrame,
	clock: number, -- time spent working. It stops while you are close
	near: boolean,
	look: number, -- 0 = minding their work, 1 = looking at you
	turn: number, -- how far they have turned from their work, in radians
}

type Keeper = {
	villager: Villager.Villager,
	pace: Pace,
	spot: CFrame,
	near: boolean, -- a customer is at the counter
	look: number, -- 0 to 1: how far they have turned to the customer
	wave: number,
	greetUntil: number,
	greetAgain: number,
}

local FLAT = Vector3.new(1, 0, 1)
local FAR = 130 -- beyond this many studs from the camera, villagers move every third frame
local VERY_FAR = 220 -- beyond this, every sixth frame
local BESIDE = 30 -- within this many studs, someone counts as in view even behind the camera
local VIEW = math.cos(math.rad(72)) -- in view = this close to where the camera points (wide phones see 60 degrees)
local SLOW_DEVICE = 0.5 -- at this NatureController.quality() or less, only villagers this close move every frame:
local SLOW_CLOSE = 45
local DETAIL = 90 -- beyond this, eyes, buttons and patterns are hidden
local FINE = 42 -- beyond this, stitches, laces and nails too: they are thinner than a pixel there
local SLOW_DETAIL, SLOW_FINE = 60, 22 -- the same for slow devices
local EDGE = 3 -- studs closer before hidden details come back, so they don't flicker
local AT_ONCE = 2 -- workers made per frame, so a crowd for the northern lights is no hitch
local LEAVE = 3 -- studs past GreetDistance at which they go back to what they were doing
local KIT_WAIT = 90 -- seconds to wait for the modeled pieces before using plain villagers
local SEATED = { Sit = true, Fish = true, GazeSit = true } -- these only turn their head
local PASSING = 0.35 -- how far in front of a walker you must be for them to look at you while walking
local GREET_TIME = 2.6
local EYES = Vector3.new(0, 1.5, 0) -- from the middle of a player to their face
local GREET_REST = 14 -- seconds before the same villager waves again

local walkers: { Walker } = {}
local workers: { [Instance]: Worker } = {}
local keepers: { [Instance]: Keeper } = {}
local groundY = 0

local turns = 0

local function newPace(): Pace
	turns += 1
	return { turn = turns, waited = math.huge }
end

-- Is it this villager's turn to move? Returns the seconds since they last did, or
-- nil when it isn't. Close up it is every frame.
local function due(pace: Pace, at: Vector3, camera: Camera, frame: number, dt: number): number?
	pace.waited += dt
	local first = pace.waited == math.huge -- always runs, so nobody is left in a heap at the origin
	local eye = camera.CFrame
	local away = at + EYES - eye.Position
	local distance = away.Magnitude
	local every = 1
	local behind = distance > BESIDE and away:Dot(eye.LookVector) < distance * VIEW
	if behind or distance > VERY_FAR then
		every = 6
	elseif distance > FAR then
		every = 3
	elseif distance > SLOW_CLOSE and NatureController.quality() <= SLOW_DEVICE then
		every = 2
	end
	if not first and (frame + pace.turn) % every ~= 0 then
		return nil
	end
	local waited = pace.waited
	pace.waited = 0
	return math.min(waited, 0.25) -- after a hitch or a long time away, don't leap ahead
end

-- Walking the roads ------------------------------------------------------------------

local function sameNode(a: Layout.Node, b: Layout.Node): boolean
	return a.ring == b.ring and a.spoke == b.spoke
end

-- The next crossing to walk to. Nobody turns straight back unless they have to.
local function chooseNext(from: Layout.Node, came: Layout.Node?, random: Random): Layout.Node
	local options = {}
	for _, node in Layout.neighbors(from) do
		if came == nil or not sameNode(node, came) then
			table.insert(options, node)
		end
	end
	if #options == 0 then
		return came or from
	end
	return options[random:NextInteger(1, #options)]
end

-- Where a walker is and which way the road runs there. Third result: how long
-- the whole stretch is.
local function onRoad(from: Layout.Node, to: Layout.Node, along: number): (Vector3, Vector3, number)
	local r0, r1 = Layout.walkRadius(from.ring), Layout.walkRadius(to.ring)
	local a0 = math.rad(from.spoke * 30)
	if from.ring ~= to.ring then
		local length = math.abs(r1 - r0)
		local outward = Vector3.new(math.cos(a0), 0, math.sin(a0))
		local direction = if r1 > r0 then 1 else -1
		return outward * (r0 + direction * along), outward * direction, length
	end
	local turn = ((to.spoke - from.spoke + 6) % 12 - 6) * math.rad(30)
	local length = math.abs(turn) * r0
	local angle = a0 + turn * along / length
	local ahead = Vector3.new(-math.sin(angle), 0, math.cos(angle)) * math.sign(turn)
	return Vector3.new(math.cos(angle), 0, math.sin(angle)) * r0, ahead, length
end

-- Names a villager and lets TalkController find them.
local function introduce(villager: Villager.Villager, giverId: any, work: string?, random: Random)
	local model = villager.model
	local giver = if typeof(giverId) == "string" then Quests.giver(giverId) else nil
	if giver then
		model:SetAttribute("Giver", giver.Id)
		model:SetAttribute("DisplayName", giver.Name)
		model:SetAttribute("JobTitle", giver.Role)
	else
		local person = VillagerPeople.new(villager.look, work, random)
		model:SetAttribute("DisplayName", person.Name)
		model:SetAttribute("JobTitle", person.Job)
		model:SetAttribute("Lines", table.concat(person.Lines, "\n"))
	end
	CollectionService:AddTag(model, "Villager")
end

-- Whether you are close enough to stop someone. Leaving takes a few studs more,
-- so nobody flickers between the two at the edge.
local function isNear(position: Vector3, visitor: Vector3?, was: boolean): boolean
	return visitor ~= nil
		and ((visitor - position) * FLAT).Magnitude < Config.Village.GreetDistance + (if was then LEAVE else 0)
end

-- Moves a number toward 1 or 0 at a steady speed.
local function fade(value: number, on: boolean, step: number): number
	return value + math.clamp((if on then 1 else 0) - value, -step, step)
end

local function makeWalkers(folder: Instance, random: Random)
	for i = 1, Config.Village.VillagerCount do
		-- Every fifth walker is a child.
		local look = if i % 5 == 0 then VillagerLooks.child(random) else VillagerLooks.anyone(random)
		local from = { ring = 1 + i % 2, spoke = random:NextInteger(0, 11) }
		local to = chooseNext(from, nil, random)
		local _, ahead, length = onRoad(from, to, 0)
		local villager = Villager.new(look, folder)
		introduce(villager, nil, nil, random)
		table.insert(walkers, {
			villager = villager,
			pace = newPace(),
			carrying = look.Carry == "Basket",
			from = from,
			to = to,
			along = random:NextNumber(0, length),
			side = random:NextNumber(1.2, 3.2),
			facing = ahead,
			stride = random:NextNumber(0, 6),
			pauseUntil = 0,
			near = false,
			look = 0,
			wave = 0,
			greetAgain = 0,
			greetUntil = 0,
		})
	end
end

local function stepWalker(walker: Walker, dt: number, now: number, random: Random, visitor: Vector3?)
	local middle, ahead, length = onRoad(walker.from, walker.to, walker.along)
	-- Keep to the right-hand side of the road.
	local right = ahead:Cross(Vector3.yAxis)
	local top = if middle.Magnitude < Layout.SquareRadius then Layout.SquareTop else Layout.RoadTop
	local target = middle + right * walker.side + Vector3.new(0, groundY + top, 0)
	-- Trail a little behind the exact spot, which rounds off the corners.
	local position = walker.position or target
	local step = (target - position) * (1 - math.exp(-3 * dt))
	local longest = Config.Village.VillagerSpeed * 1.6 * dt
	if step.Magnitude > longest then
		step = step.Unit * longest
	end
	position += step
	walker.position = position

	local toVisitor = if visitor then (visitor - position) * FLAT else nil
	local near = isNear(position, visitor, walker.near)
	if near ~= walker.near then
		walker.near = near
		Villager.ease(walker.villager)
		if near and now > walker.greetAgain then
			walker.greetUntil = now + GREET_TIME
			walker.greetAgain = now + GREET_TIME + GREET_REST
		end
	end
	local talking = walker.villager.model:GetAttribute("Talking") == true
	walker.wave = fade(walker.wave, near and not talking and now < walker.greetUntil, dt * 4)
	local motion = Config.BodyMotion
	local passing = motion.Enabled
		and motion.Villagers
		and toVisitor ~= nil
		and toVisitor.Magnitude < motion.VillagerRange
		and toVisitor:Dot(walker.facing) > toVisitor.Magnitude * PASSING
	walker.look = fade(walker.look, near or passing, dt * 3)

	local wanted = ahead
	if near and toVisitor and toVisitor.Magnitude > 0.5 then
		wanted = toVisitor.Unit
	end
	-- Turn a little at a time. The nudge sideways avoids getting stuck when
	-- they need to turn right round.
	local facing = walker.facing:Lerp(wanted, math.min(1, dt * 6)) + right * 0.001
	walker.facing = facing.Unit

	local pose: VillagerTypes.Pose
	if near then
		pose = if walker.wave > 0.02
			then VillagerPoses.wave(now, walker.wave)
			else VillagerPoses.attend(now, nil, talking)
	elseif now < walker.pauseUntil then
		local clock = now + walker.side * 9
		pose = if WorldEvents.isOn("Aurora") then VillagerPoses.forJob("Gaze", clock) else VillagerPoses.stand(clock)
	else
		local speed = Config.Village.VillagerSpeed
		walker.along += speed * dt
		-- Legs move just fast enough that the feet don't slide. Skirts take shorter steps.
		local steps = if walker.villager.look.Dress then 2.6 else 1.4
		walker.stride += speed * dt * steps / walker.villager.look.Scale
		pose = VillagerPoses.walk(walker.stride, walker.carrying)
		if walker.along >= length then
			local came = walker.from
			walker.from = walker.to
			walker.to = chooseNext(walker.from, came, random)
			walker.along = 0
			-- Stop and look around. Under the northern lights nearly everyone does.
			if WorldEvents.isOn("Aurora") and random:NextNumber() < 0.8 then
				walker.pauseUntil = now + random:NextNumber(8, 20)
			elseif random:NextNumber() < 0.25 then
				walker.pauseUntil = now + random:NextNumber(2, 6)
			end
		end
	end
	local ground = CFrame.lookAt(position, position + walker.facing)
	if visitor and walker.look > 0 then
		Villager.lookAt(walker.villager, ground, pose, visitor + EYES, walker.look)
	end
	Villager.pose(walker.villager, ground, pose)
end

-- Workers and shopkeepers ----------------------------------------------------------------

local function addWorker(marker: Instance, folder: Instance, random: Random)
	local job = marker:GetAttribute("Job")
	if not marker:IsA("BasePart") or typeof(job) ~= "string" or workers[marker] then
		return
	end
	local giver = marker:GetAttribute("Giver")
	local look = if typeof(giver) == "string"
		then VillagerLooks.forGiver(giver, job)
		else VillagerLooks.forJob(job, random)
	local villager = Villager.new(look, folder)
	villager.model:SetAttribute("Job", job)
	introduce(villager, giver, job, random)
	workers[marker] = {
		villager = villager,
		pace = newPace(),
		job = job,
		spot = marker.CFrame,
		clock = random:NextNumber(0, 20), -- so two people doing the same job don't move in step
		near = false,
		look = 0,
		turn = 0,
	}
end

local function removeWorker(marker: Instance)
	local worker = workers[marker]
	if worker then
		worker.villager.model:Destroy()
		workers[marker] = nil
	end
end

-- Finds the water in front of someone fishing.
local function findWater(spot: CFrame): number?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { Workspace.Terrain }
	local over = (spot * CFrame.new(0, 10, -6.5)).Position
	local hit = Workspace:Raycast(over, Vector3.new(0, -40, 0), params)
	return if hit and hit.Material == Enum.Material.Water then hit.Position.Y else nil
end

-- Where someone is while working. Children run round and round in a wobbly circle.
local function placeOf(worker: Worker): CFrame
	if worker.job ~= "Play" then
		return worker.spot
	end
	local angle = worker.clock * 1.1
	local radius = 6 + math.sin(worker.clock * 0.7) * 1.5
	return worker.spot * CFrame.Angles(0, -angle, 0) * CFrame.new(radius, 0, 0) * CFrame.Angles(0, math.pi, 0)
end

local function stepWorker(worker: Worker, dt: number, now: number, visitor: Vector3?)
	local villager, seated = worker.villager, SEATED[worker.job]
	local place = placeOf(worker)
	local near = isNear(place.Position, visitor, worker.near)
	if near ~= worker.near then
		worker.near = near
		Villager.ease(villager)
	end
	if not near then
		worker.clock += dt
	end
	worker.look = fade(worker.look, near, dt * 3)

	-- Turn round to you, and back to work afterwards.
	local wanted = 0
	if near and visitor and not seated then
		local there = place:PointToObjectSpace(visitor)
		wanted = math.atan2(-there.X, -there.Z)
	end
	local toGo = (wanted - worker.turn + math.pi) % (2 * math.pi) - math.pi -- the short way round
	worker.turn += toGo * (1 - math.exp(-7 * dt))
	local ground = place * CFrame.Angles(0, worker.turn, 0)

	if worker.job == "Fish" and villager.waterY == nil then
		villager.waterY = findWater(worker.spot)
	end
	local pose: VillagerTypes.Pose
	if near and not seated then
		pose = VillagerPoses.attend(now, villager.look.Tool, villager.model:GetAttribute("Talking") == true)
	elseif worker.job == "Play" then
		pose = VillagerPoses.walk(worker.clock * 11, false)
		pose.LeftOut = 0.9
		pose.RightOut = 0.9
	else
		pose = VillagerPoses.forJob(worker.job, worker.clock)
	end
	if visitor and worker.look > 0 then
		Villager.lookAt(villager, ground, pose, visitor + EYES, worker.look)
	end
	Villager.pose(villager, ground, pose)
end

local function addKeeper(spot: Instance, folder: Instance, random: Random)
	if not spot:IsA("BasePart") or keepers[spot] then
		return
	end
	local color = spot:GetAttribute("Color")
	local look = if spot:GetAttribute("Merchant")
		then VillagerLooks.merchant()
		else VillagerLooks.shopkeeper(if typeof(color) == "Color3" then color else Color3.new(1, 1, 1), random)
	keepers[spot] = {
		villager = Villager.new(look, folder),
		pace = newPace(),
		spot = spot.CFrame,
		near = false,
		look = 0,
		wave = 0,
		greetUntil = 0,
		greetAgain = 0,
	}
end

local function removeKeeper(spot: Instance)
	local keeper = keepers[spot]
	if keeper then
		keeper.villager.model:Destroy()
		keepers[spot] = nil
	end
end

local function watchTag(tag: string, added: (Instance) -> (), removed: (Instance) -> ())
	CollectionService:GetInstanceAddedSignal(tag):Connect(added)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(removed)
	for _, instance in CollectionService:GetTagged(tag) do
		added(instance)
	end
end

-- ------------------------------------------------------------------------------------------

function VillageController.init()
	local folder = Instance.new("Folder")
	folder.Name = "Villagers"
	folder.Parent = Workspace
	local random = Random.new()
	local waiting: { Instance } = {} -- workers to make, a few per frame

	local function readGround(village: Instance)
		local y = village:GetAttribute("GroundY")
		if typeof(y) == "number" then
			groundY = y
		end
	end
	watchTag("Village", readGround, function() end)
	task.spawn(function()
		-- The server shares the modeled pieces once it has built the world. When some
		-- aren't uploaded it says so, and the plain villagers come right away.
		local giveUpAt = os.clock() + KIT_WAIT
		while not VillagerBody.ready() and os.clock() < giveUpAt do
			if ReplicatedStorage:GetAttribute("NoVillagerKit") then
				break
			end
			task.wait(0.5)
		end
		makeWalkers(folder, random)
		watchTag("VillagerSpot", function(marker)
			table.insert(waiting, marker)
		end, removeWorker)
		watchTag("KeeperSpot", function(spot)
			addKeeper(spot, folder, random)
		end, removeKeeper)
	end)

	-- Hides small details far away and keeps the near ones blinking. Comes before
	-- moving someone, because hidden details are not moved.
	local function tend(villager: Villager.Villager, at: Vector3, eye: Vector3, now: number)
		local slow = NatureController.quality() <= SLOW_DEVICE
		local distance = (at - eye).Magnitude
		local fine = (if slow then SLOW_FINE else FINE) - (if villager.level < 3 then EDGE else 0)
		local detail = (if slow then SLOW_DETAIL else DETAIL) - (if villager.level < 2 then EDGE else 0)
		Villager.setLevel(villager, if distance < fine then 3 elseif distance < detail then 2 else 1)
		Villager.blinkEyes(villager, now)
	end

	local frame = 0
	RunService.Heartbeat:Connect(function(dt)
		for _ = 1, math.min(AT_ONCE, #waiting) do
			local marker = table.remove(waiting, 1) :: Instance
			if CollectionService:HasTag(marker, "VillagerSpot") and marker:IsDescendantOf(Workspace) then
				addWorker(marker, folder, random)
			end
		end
		local camera = Workspace.CurrentCamera
		if camera == nil then
			return
		end
		frame += 1
		-- The village is in the middle of the world.
		local eye = camera.CFrame.Position
		if eye.Magnitude > Config.Village.VillagerRange then
			return
		end
		local now = os.clock()

		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local visitor = if root and root:IsA("BasePart") then root.Position else nil

		for _, walker in walkers do
			local waited = due(walker.pace, walker.position or eye, camera, frame, dt)
			if waited then
				tend(walker.villager, walker.position or eye, eye, now)
				stepWalker(walker, waited, now, random, visitor)
			end
		end
		for _, worker in workers do
			local waited = due(worker.pace, worker.spot.Position, camera, frame, dt)
			if waited then
				tend(worker.villager, worker.spot.Position, eye, now)
				stepWorker(worker, waited, now, visitor)
			end
		end
		for _, keeper in keepers do
			local waited = due(keeper.pace, keeper.spot.Position, camera, frame, dt)
			if waited then
				local near = visitor ~= nil and (visitor - keeper.spot.Position).Magnitude < 24
				-- One wave for someone who walks up, then back to standing around.
				if near and not keeper.near and now > keeper.greetAgain then
					keeper.greetUntil = now + GREET_TIME
					keeper.greetAgain = now + GREET_TIME + GREET_REST
				end
				keeper.near = near
				keeper.look = fade(keeper.look, near, waited * 2)
				keeper.wave = fade(keeper.wave, near and now < keeper.greetUntil, waited * 2)
				local pose = VillagerPoses.wave(now + keeper.spot.Position.X, keeper.wave, true)
				if visitor and keeper.look > 0 then
					Villager.lookAt(keeper.villager, keeper.spot, pose, visitor + EYES, keeper.look)
				end
				tend(keeper.villager, keeper.spot.Position, eye, now)
				Villager.pose(keeper.villager, keeper.spot, pose)
			end
		end

		-- The ring and the loose rock around the meteor in the square.
		for _, part in CollectionService:GetTagged("MonumentSpin") do
			local hub, speed = part:GetAttribute("Hub"), part:GetAttribute("Speed")
			if part:IsA("BasePart") and typeof(hub) == "CFrame" and typeof(speed) == "number" then
				local offset = part:GetAttribute("Offset")
				part.CFrame = hub
					* CFrame.Angles(0, math.rad(now * speed % 360), 0)
					* (if typeof(offset) == "CFrame" then offset else CFrame.identity)
			end
		end
	end)
end

return VillageController
