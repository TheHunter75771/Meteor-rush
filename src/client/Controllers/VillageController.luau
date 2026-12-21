--!strict
--[[
	VillageController: makes the village move.

	- Walkers stroll along the roads and stop to wave when you come close.
	- Workers do the job named on their VillagerSpot: farming, fishing, sweeping,
	  hammering, selling, chatting, sitting, and children running about.
	- Shopkeepers stand behind their counters and wave.
	- Everyone blinks, and people who can look up from their work watch you go by.
	- The windmill turns.
	All of it is drawn on this device only and pauses when the camera is far away.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Layout = require(ReplicatedStorage.Shared.VillageLayout)
local Villager = require(script.Parent.Parent.Villager)
local VillagerBody = require(script.Parent.Parent.VillagerBody)
local VillagerLooks = require(script.Parent.Parent.VillagerLooks)
local VillagerPoses = require(script.Parent.Parent.VillagerPoses)
local VillagerTypes = require(script.Parent.Parent.VillagerTypes)

local player = Players.LocalPlayer

local VillageController = {}

type Walker = {
	villager: Villager.Villager,
	carrying: boolean,
	from: Layout.Node,
	to: Layout.Node,
	along: number, -- studs walked from `from` toward `to`
	side: number, -- how far right of the middle of the road they keep
	position: Vector3?, -- nil until their first step
	facing: Vector3,
	stride: number,
	pauseUntil: number,
	wave: number,
	greetAgain: number, -- not before this time
	greetUntil: number,
}

type Worker = {
	villager: Villager.Villager,
	job: string,
	spot: CFrame,
	offset: number, -- so two people doing the same job don't move in step
	glance: number, -- 0 = minding their work, 1 = looking at you
}

type Keeper = { villager: Villager.Villager, spot: CFrame, wave: number }

local FLAT = Vector3.new(1, 0, 1)
local FAR = 130 -- beyond this many studs from the camera, villagers move every third frame
local DETAIL = 90 -- beyond this, eyes and buttons are hidden
local GLANCE = 13 -- studs from which people look up at you
local KIT_WAIT = 90 -- seconds to wait for the modeled pieces before using plain villagers
local LOOKS_UP = { Talk = true, Listen = true, Sit = true, Seller = true, Serve = true, Sweep = true, Fish = true }
local GREET_TIME = 2.6
local EYES = Vector3.new(0, 1.5, 0) -- from the middle of a player to their face
local GREET_REST = 14 -- seconds before the same villager waves again

local walkers: { Walker } = {}
local workers: { [Instance]: Worker } = {}
local keepers: { [Instance]: Keeper } = {}
local groundY = 0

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

local function makeWalkers(folder: Instance, random: Random)
	for i = 1, Config.Village.VillagerCount do
		-- Every fifth walker is a child.
		local look = if i % 5 == 0 then VillagerLooks.child(random) else VillagerLooks.anyone(random)
		local from = { ring = 1 + i % 2, spoke = random:NextInteger(0, 11) }
		local to = chooseNext(from, nil, random)
		local _, ahead, length = onRoad(from, to, 0)
		table.insert(walkers, {
			villager = Villager.new(look, folder),
			carrying = look.Carry == "Basket",
			from = from,
			to = to,
			along = random:NextNumber(0, length),
			side = random:NextNumber(1.2, 3.2),
			facing = ahead,
			stride = random:NextNumber(0, 6),
			pauseUntil = 0,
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
	if toVisitor and toVisitor.Magnitude < Config.Village.GreetDistance and now > walker.greetAgain then
		walker.greetUntil = now + GREET_TIME
		walker.greetAgain = now + GREET_TIME + GREET_REST
	end
	local greeting = now < walker.greetUntil
	walker.wave += math.clamp((if greeting then 1 else 0) - walker.wave, -dt * 4, dt * 4)

	local wanted = ahead
	if greeting and toVisitor and toVisitor.Magnitude > 0.5 then
		wanted = toVisitor.Unit
	end
	-- Turn a little at a time. The nudge sideways avoids getting stuck when
	-- they need to turn right round.
	local facing = walker.facing:Lerp(wanted, math.min(1, dt * 6)) + right * 0.001
	walker.facing = facing.Unit

	local pose: VillagerTypes.Pose
	if greeting or walker.wave > 0.02 then
		pose = VillagerPoses.wave(now, walker.wave)
		if visitor then
			Villager.lookAt(
				walker.villager,
				CFrame.lookAt(position, position + walker.facing),
				pose,
				visitor + EYES,
				walker.wave
			)
		end
	elseif now < walker.pauseUntil then
		pose = VillagerPoses.stand(now + walker.side * 9)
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
			if random:NextNumber() < 0.25 then
				walker.pauseUntil = now + random:NextNumber(2, 6) -- stop and look around
			end
		end
	end
	Villager.pose(walker.villager, CFrame.lookAt(position, position + walker.facing), pose)
end

-- Workers and shopkeepers ----------------------------------------------------------------

local function addWorker(marker: Instance, folder: Instance, random: Random)
	local job = marker:GetAttribute("Job")
	if not marker:IsA("BasePart") or typeof(job) ~= "string" or workers[marker] then
		return
	end
	local villager = Villager.new(VillagerLooks.forJob(job, random), folder)
	villager.model:SetAttribute("Job", job)
	workers[marker] = {
		villager = villager,
		job = job,
		spot = marker.CFrame,
		offset = random:NextNumber(0, 20),
		glance = 0,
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

local function stepWorker(worker: Worker, dt: number, now: number, visitor: Vector3?)
	local time = now + worker.offset
	if worker.job == "Play" then
		-- A child running round and round in a wobbly circle.
		local angle = time * 1.1
		local radius = 6 + math.sin(time * 0.7) * 1.5
		local at = worker.spot * CFrame.Angles(0, -angle, 0) * CFrame.new(radius, 0, 0) * CFrame.Angles(0, math.pi, 0)
		local pose = VillagerPoses.walk(time * 11, false)
		pose.LeftOut = 0.9
		pose.RightOut = 0.9
		Villager.pose(worker.villager, at, pose)
		return
	end
	if worker.job == "Fish" and worker.villager.waterY == nil then
		worker.villager.waterY = findWater(worker.spot)
	end
	local pose = VillagerPoses.forJob(worker.job, time)
	if LOOKS_UP[worker.job] then
		local there = if visitor then worker.spot:PointToObjectSpace(visitor) else nil
		-- Only when you are close and not behind them.
		local near = there ~= nil and there.Magnitude < GLANCE and there.Z < 2
		worker.glance += math.clamp((if near then 1 else 0) - worker.glance, -dt * 1.5, dt * 1.5)
		if visitor and worker.glance > 0 then
			Villager.lookAt(worker.villager, worker.spot, pose, visitor + EYES, worker.glance)
		end
	end
	Villager.pose(worker.villager, worker.spot, pose)
end

local function addKeeper(spot: Instance, folder: Instance, random: Random)
	if not spot:IsA("BasePart") or keepers[spot] then
		return
	end
	local color = spot:GetAttribute("Color")
	local look = VillagerLooks.shopkeeper(if typeof(color) == "Color3" then color else Color3.new(1, 1, 1), random)
	keepers[spot] = { villager = Villager.new(look, folder), spot = spot.CFrame, wave = 0 }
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
			addWorker(marker, folder, random)
		end, removeWorker)
		watchTag("KeeperSpot", function(spot)
			addKeeper(spot, folder, random)
		end, removeKeeper)
	end)

	-- Hides small details far away and keeps the near ones blinking.
	local function tend(villager: Villager.Villager, at: Vector3, eye: Vector3, now: number)
		local near = (at - eye).Magnitude < DETAIL
		Villager.setDetailed(villager, near)
		if near then
			Villager.blinkEyes(villager, now)
		end
	end

	local frame = 0
	RunService.Heartbeat:Connect(function(dt)
		local camera = Workspace.CurrentCamera
		if camera == nil then
			return
		end
		frame += 1
		-- The village is in the middle of the world. The first frames always run,
		-- so nobody is left in a heap at the origin.
		local eye = camera.CFrame.Position
		if frame > 3 and eye.Magnitude > Config.Village.VillagerRange then
			return
		end
		local now = os.clock()
		local slow = frame % 3 == 0 or frame <= 3

		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local visitor = if root and root:IsA("BasePart") then root.Position else nil

		for _, walker in walkers do
			stepWalker(walker, dt, now, random, visitor)
			tend(walker.villager, walker.position or eye, eye, now)
		end
		for _, worker in workers do
			if slow or (worker.spot.Position - eye).Magnitude < FAR then
				stepWorker(worker, dt, now, visitor)
				tend(worker.villager, worker.spot.Position, eye, now)
			end
		end
		for _, keeper in keepers do
			local near = visitor ~= nil and (visitor - keeper.spot.Position).Magnitude < 24
			if slow or near or keeper.wave > 0 then
				keeper.wave += math.clamp((if near then 1 else 0) - keeper.wave, -dt * 3, dt * 3)
				local pose = VillagerPoses.wave(now, keeper.wave)
				if visitor and keeper.wave > 0 then
					Villager.lookAt(keeper.villager, keeper.spot, pose, visitor + EYES, keeper.wave)
				end
				Villager.pose(keeper.villager, keeper.spot, pose)
				tend(keeper.villager, keeper.spot.Position, eye, now)
			end
		end

		for _, blades in CollectionService:GetTagged("WindmillBlades") do
			local hub = blades:GetAttribute("Hub")
			if blades:IsA("Model") and typeof(hub) == "CFrame" then
				blades:PivotTo(hub * CFrame.Angles(0, 0, math.rad(now * Config.Village.WindmillSpeed % 360)))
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
