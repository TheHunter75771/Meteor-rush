--!strict
--[[
	BodyController: players' bodies react to the world around them.

	- Feet stand on slopes, steps, rocks and small stones instead of floating or sinking in, and
	  the hips sink a little so that the lower foot reaches the ground.
	- Heads turn to what is close: a falling meteor, a villager, another player, a
	  meteor on the ground, or the thing you could use right now.
	- Your free (left) hand reaches for a thing when you use it. The pickaxe hand is
	  never touched, and while a pickaxe swings the animation has the head too.

	Everything is drawn on this device only, on top of the animations (see BodyRig),
	for the few players closest to the camera. The server and the hits know nothing
	of it. All numbers, and the switch that turns it off, are in Config.BodyMotion.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local BodyRig = require(script.Parent.Parent.BodyRig)
local StepStones = require(script.Parent.Parent.StepStones)
local NatureController = require(script.Parent.NatureController)
local SwingController = require(script.Parent.SwingController)

local player = Players.LocalPlayer
local settings = Config.BodyMotion

local BodyController = {}

type Foot = {
	Rise: number, -- studs above (or below) flat ground, smoothed
	Normal: Vector3, -- of the ground, smoothed
}

type Body = {
	Character: Model,
	Rig: BodyRig.Rig,
	Left: Foot,
	Right: Foot,
	Ground: number, -- 0 = in the air or sitting, 1 = on its feet
	Drop: number,
	Target: Thing?,
	Yaw: number,
	Pitch: number,
	Look: number,
}

-- Something worth a look. `Part` moves along with it.
type Thing = { Part: BasePart, Range: number, Owner: Instance? }

local CHECK_EVERY = 0.25 -- seconds between choosing who is moved and what they look at
local READ_EVERY = 1 -- seconds between reading the joints again
local SLOW_DEVICE = 0.5 -- NatureController.quality() at or below this is a slow device
local KEEP_LOOKING = 1.25 -- a thing in view is kept until it is this much farther away or to the side
local EYES = 0.2 -- studs from the middle of the head up to the eyes
local TOES = 0.4 -- where the heel and toes touch the ground, as a share of the foot's length
local EDGE = 0.3 -- toes this much higher than the slope says (as a share of the foot) means a step
local OFF_GROUND = 0.9 -- this much of a leg above the floor counts as in the air

-- What the legs do in these is up to the animation.
local NOT_STANDING: { [Enum.HumanoidStateType]: boolean } = {
	[Enum.HumanoidStateType.Jumping] = true,
	[Enum.HumanoidStateType.Freefall] = true,
	[Enum.HumanoidStateType.Flying] = true,
	[Enum.HumanoidStateType.Swimming] = true,
	[Enum.HumanoidStateType.Climbing] = true,
	[Enum.HumanoidStateType.Seated] = true,
	[Enum.HumanoidStateType.PlatformStanding] = true,
	[Enum.HumanoidStateType.FallingDown] = true,
	[Enum.HumanoidStateType.Ragdoll] = true,
	[Enum.HumanoidStateType.Dead] = true,
}

local bodies: { [Player]: Body } = {}
local on = settings.Enabled
local shown: { [ProximityPrompt]: boolean } = {} -- the prompts on your screen

local floorParams = RaycastParams.new()
floorParams.FilterType = Enum.RaycastFilterType.Exclude
floorParams.RespectCanCollide = true
floorParams.IgnoreWater = true

-- Your hand
local reachAt: Vector3? = nil
local reachStart = 0
local reachUntil = 0 -- when the arm starts to come back

-- Moves a value toward its goal, the same at every frame rate.
local function follow(speed: number, dt: number): number
	return 1 - math.exp(-speed * dt)
end

local function release(who: Player)
	local body = bodies[who]
	if body then
		bodies[who] = nil
		if body.Character.Parent then
			BodyRig.release(body.Rig)
		end
	end
end

-- Who and what ----------------------------------------------------------------------

-- Picks the players closest to the camera.
local function choose(eye: Vector3, readAgain: boolean)
	local slow = NatureController.quality() <= SLOW_DEVICE
	local range = if slow then settings.SlowRange else settings.Range
	type Near = { Who: Player, Character: Model, Distance: number }
	local near: { Near } = {}
	local everyone: { Instance } = {}
	for _, who in Players:GetPlayers() do
		local character = who.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if character == nil or root == nil or not root:IsA("BasePart") then
			continue
		end
		table.insert(everyone, character)
		local distance = (root.Position - eye).Magnitude
		if distance < range then
			-- You always come first.
			table.insert(near, { Who = who, Character = character, Distance = if who == player then 0 else distance })
		end
	end
	floorParams.FilterDescendantsInstances = everyone -- nobody stands on somebody's hat
	table.sort(near, function(a: Near, b: Near)
		return a.Distance < b.Distance
	end)

	local keep: { [Player]: boolean } = {}
	for i = 1, math.min(#near, if slow then settings.SlowPlayers else settings.Players) do
		local who, character = near[i].Who, near[i].Character
		local body = bodies[who]
		if body and body.Character ~= character then
			release(who)
			body = nil :: any
		end
		if body == nil or readAgain then
			local rig = BodyRig.read(character, if body then body.Rig else nil)
			if rig == nil then
				continue
			elseif body then
				body.Rig = rig
			else
				bodies[who] = {
					Character = character,
					Rig = rig,
					Left = { Rise = 0, Normal = Vector3.yAxis },
					Right = { Rise = 0, Normal = Vector3.yAxis },
					Ground = 0,
					Drop = 0,
					Target = nil,
					Yaw = 0,
					Pitch = 0,
					Look = 0,
				}
			end
		end
		keep[who] = true
	end
	for who in bodies do
		if not keep[who] then
			release(who)
		end
	end
end

local function promptPart(prompt: ProximityPrompt): BasePart?
	local parent = prompt.Parent
	if parent and parent:IsA("Attachment") then
		parent = parent.Parent
	end
	return if parent and parent:IsA("BasePart") then parent else nil
end

-- Everything near the camera that somebody might look at.
local function findThings(eye: Vector3): { Thing }
	local things: { Thing } = {}
	local ranges = settings.LookRanges
	local reach = settings.Range
	local function add(part: Instance?, range: number, owner: Instance?)
		if part and part:IsA("BasePart") and (part.Position - eye).Magnitude < reach + range then
			table.insert(things, { Part = part, Range = range, Owner = owner })
		end
	end
	local falling = Workspace:FindFirstChild("FallingMeteors")
	for _, star in if falling then falling:GetChildren() else {} do
		add(star, ranges.Falling)
	end
	local map = Workspace:FindFirstChild("Map")
	local meteors = map and map:FindFirstChild("Meteors")
	for _, meteor in if meteors then meteors:GetChildren() else {} do
		if meteor:IsA("BasePart") and meteor:GetAttribute("Landed") == true then
			add(meteor, ranges.Meteor + meteor.Size.X / 2)
		end
	end
	for _, villager in CollectionService:GetTagged("Villager") do
		if villager:IsA("Model") then
			add(villager.PrimaryPart, ranges.Villager)
		end
	end
	for _, who in Players:GetPlayers() do
		local character = who.Character
		-- The body and not the "Head": some hats bring a second part with that name.
		add(character and character:FindFirstChild("UpperTorso"), ranges.Player, who)
	end
	for prompt in shown do
		add(promptPart(prompt), ranges.Item, prompt)
	end
	return things
end

-- Where to look at a thing: at people's faces, at the near side of big rocks.
local function lookPoint(thing: Thing, from: Vector3): Vector3
	local part, owner = thing.Part, thing.Owner
	local at = part.Position
	if owner and owner:IsA("Player") then
		return at + Vector3.new(0, part.Size.Y, 0)
	end
	return Vector3.new(at.X, math.clamp(from.Y, at.Y - part.Size.Y / 2, at.Y + part.Size.Y / 2), at.Z):Lerp(at, 0.5)
end

-- The angles to a point, from where the body faces. Left and up are positive.
local function anglesTo(root: BasePart, eyes: Vector3, point: Vector3): (number, number)
	local there = root.CFrame:VectorToObjectSpace(point - eyes)
	local flat = math.sqrt(there.X ^ 2 + there.Z ^ 2)
	return math.atan2(-there.X, -there.Z), math.atan2(there.Y, flat)
end

-- How close and how straight ahead a thing is: 0 is best, nil is out of view.
local function interest(who: Player, body: Body, thing: Thing): number?
	local owner = thing.Owner
	if owner == who or thing.Part.Parent == nil then
		return nil
	end
	if owner and owner:IsA("ProximityPrompt") and who ~= player then
		return nil -- only you see your prompts
	end
	local eyes = body.Rig.Joints.Neck.Part.Position
	local yaw = anglesTo(body.Rig.Root, eyes, thing.Part.Position)
	local slack = if thing == body.Target then KEEP_LOOKING else 1
	local far = (thing.Part.Position - eyes).Magnitude / (thing.Range * slack)
	local aside = math.abs(yaw) / (math.rad(settings.LookAngle) * slack)
	if far > 1 or aside > 1 then
		return nil
	end
	return (far + aside * 0.5) / slack
end

local function chooseTarget(who: Player, body: Body, things: { Thing })
	-- The list is new each time, so find the old thing in it first.
	local old = body.Target
	body.Target = nil
	if old then
		for _, thing in things do
			if thing.Part == old.Part and thing.Owner == old.Owner then
				body.Target = thing
				break
			end
		end
	end
	local best: Thing?, lowest = nil, math.huge
	for _, thing in things do
		local score = interest(who, body, thing)
		if score and score < lowest then
			best, lowest = thing, score
		end
	end
	body.Target = best
end

-- Every frame -----------------------------------------------------------------------

-- Finds the ground under a foot, at the heel and at the toes. `level` is how high flat
-- ground would be.
local function feel(foot: Foot, part: BasePart, rig: BodyRig.Rig, ahead: Vector3, level: number, dt: number)
	local up, down = settings.StepUp * rig.Leg, settings.StepDown * rig.Leg
	local half = rig.Root.CFrame.LookVector * part.Size.Z * TOES
	local top = math.max(rig.Root.Position.Y, level + up + 0.1)
	local function probe(at: Vector3): (Vector3, Vector3)
		local from = Vector3.new(at.X, top, at.Z)
		local hit = Workspace:Raycast(from, Vector3.new(0, level - down - top, 0), floorParams)
		if hit and hit.Position.Y - level < up then
			return hit.Position, hit.Normal
		end
		return Vector3.new(at.X, level, at.Z), Vector3.yAxis
	end
	local middle = part.Position + ahead
	local heel, heelNormal = probe(middle - half)
	local toes, toesNormal = probe(middle + half)
	local rise = (heel.Y + toes.Y) / 2 - level
	local normal = (heelNormal + toesNormal) / 2
	local along = toes - heel
	local long = half.Magnitude * 2
	local climb = -normal:Dot(half) * 2 / math.max(normal.Y, 0.1) -- from heel to toes, if it were one slope
	if math.abs(along.Y - climb) > long * EDGE or math.abs(along.Y) > long * math.tan(math.rad(settings.MaxTilt)) then
		-- Not a slope but the edge of a step or a rock. Stand flat on top of it.
		rise = math.max(heel.Y, toes.Y) - level
		normal = Vector3.yAxis
	else
		-- The heel and toes give the slope forward, the ground itself the one sideways.
		local line = along.Unit
		normal = (normal - line * normal:Dot(line)).Unit
	end
	if settings.Stones then
		-- Small loose stones lift the foot as it is, tilted like the ground around them.
		local under = Vector3.new(middle.X, level + rise, middle.Z)
		local forward = half - normal * half:Dot(normal)
		local sole = CFrame.lookAt(under, under + forward, normal)
		local size = Vector2.new(part.Size.X, part.Size.Z) * TOES
		rise += StepStones.lift(sole, size, level + up)
	end
	local share = follow(settings.FootSpeed, dt)
	foot.Rise += (rise - foot.Rise) * share
	foot.Normal = foot.Normal:Lerp(normal, share).Unit
end

-- How far the sole turns to the slope, and how high that puts the ankle.
local function planFoot(foot: Foot, rig: BodyRig.Rig, ground: number): BodyRig.FootPlan
	local up = Vector3.yAxis
	local axis = up:Cross(foot.Normal)
	local angle = math.min(math.asin(math.clamp(axis.Magnitude, 0, 1)), math.rad(settings.MaxTilt)) * ground
	local tilt = if angle > 1e-3 then CFrame.fromAxisAngle(axis.Unit, angle) else CFrame.identity
	return { Rise = foot.Rise * ground + rig.Ankle * (1 / math.cos(angle) - 1), Tilt = tilt }
end

local function isStanding(rig: BodyRig.Rig, level: number, ahead: Vector3): boolean
	if rig.Humanoid.Sit or rig.Humanoid.Health <= 0 or NOT_STANDING[rig.Humanoid:GetState()] then
		return false
	end
	-- Other players' states don't always reach us, so check the floor as well.
	local from = rig.Root.Position + ahead
	local reach = from.Y - level + OFF_GROUND * rig.Leg
	return Workspace:Raycast(from, Vector3.new(0, -reach, 0), floorParams) ~= nil
end

-- How far your arm is stretched out, 0 to 1.
local function reachNow(now: number): number
	if reachAt == nil then
		return 0
	end
	local share = math.min((now - reachStart) / settings.ReachIn, 1 - (now - reachUntil) / settings.ReachOut, 1)
	if share <= 0 and now > reachUntil then
		reachAt = nil
	end
	share = math.clamp(share, 0, 1)
	return share * share * (3 - 2 * share)
end

local function move(who: Player, body: Body, dt: number, now: number)
	local rig = body.Rig
	local root = rig.Root
	if root.Parent == nil or root.Anchored then
		-- Anchored: a film or a cutscene has this body.
		BodyRig.release(rig)
		return
	end
	local velocity = root.AssemblyLinearVelocity
	local flat = Vector3.new(velocity.X, 0, velocity.Z)
	local ahead = flat * math.min(dt, 0.05)
	local level = root.Position.Y - root.Size.Y / 2 - rig.Humanoid.HipHeight

	-- Feet
	local left: BodyRig.FootPlan?, right: BodyRig.FootPlan? = nil, nil
	local standing = settings.Feet and isStanding(rig, level, ahead)
	body.Ground += ((if standing then 1 else 0) - body.Ground) * follow(12, dt)
	if standing then
		feel(body.Left, rig.Joints.LeftAnkle.Part, rig, ahead, level, dt)
		feel(body.Right, rig.Joints.RightAnkle.Part, rig, ahead, level, dt)
	end
	if body.Ground > 0.01 then
		left = planFoot(body.Left, rig, body.Ground)
		right = planFoot(body.Right, rig, body.Ground)
		local running = math.clamp(flat.Magnitude / Config.Player.SprintSpeed, 0, 1)
		local lowest = math.min(0, body.Left.Rise, body.Right.Rise)
		local drop = lowest * body.Ground * (1 + (settings.RunningHips - 1) * running)
		body.Drop += (drop - body.Drop) * follow(settings.HipSpeed, dt)
	else
		body.Drop = 0
	end

	-- Head
	local target = body.Target
	local looking = target ~= nil
		and target.Part.Parent ~= nil
		and rig.Humanoid.Health > 0
		and not SwingController.isSwinging(body.Character)
	if target and looking then
		local eyes = rig.Joints.Neck.Part.Position + Vector3.new(0, EYES, 0)
		local yaw, pitch = anglesTo(root, eyes, lookPoint(target, eyes))
		local turn, nod = math.rad(settings.MaxTurn), math.rad(settings.MaxNod)
		local share = follow(settings.HeadSpeed, dt)
		body.Yaw += (math.clamp(yaw, -turn, turn) - body.Yaw) * share
		body.Pitch += (math.clamp(pitch, -nod, nod) - body.Pitch) * share
	end
	body.Look += ((if looking then settings.LookShare else 0) - body.Look) * follow(settings.HeadSpeed, dt)
	if body.Look < 0.005 then
		-- The next look starts from straight ahead.
		body.Look, body.Yaw, body.Pitch = 0, 0, 0
	end

	BodyRig.apply(rig, {
		Forward = ahead,
		Drop = body.Drop,
		Left = left,
		Right = right,
		Yaw = body.Yaw,
		Pitch = body.Pitch,
		Look = body.Look,
		Hand = if who == player then reachAt else nil,
		Reach = if who == player then reachNow(now) else 0,
	})
end

-- Your hand -------------------------------------------------------------------------

local function reachFor(prompt: ProximityPrompt, hold: number)
	local part = promptPart(prompt)
	local body = bodies[player]
	if part == nil or body == nil or not settings.Hands then
		return
	end
	local model = part:FindFirstAncestorOfClass("Model")
	if model and CollectionService:HasTag(model, "Villager") then
		return -- you talk to people, you don't grab them
	end
	-- Not across your chest or behind your back: the arm points as far as it can.
	local parent = prompt.Parent
	local at = if parent and parent:IsA("Attachment") then parent.WorldPosition else part.Position
	local place = body.Rig.Root.CFrame
	local there = place:PointToObjectSpace(at)
	local now = os.clock()
	if reachAt == nil then
		reachStart = now
	end
	reachAt = place * Vector3.new(math.min(there.X, 0.5), math.clamp(there.Y, -1, 2.5), math.min(there.Z, -1))
	reachUntil = math.max(now + settings.ReachIn, reachStart + settings.ReachIn) + hold
end

local function watchPrompts()
	ProximityPromptService.PromptShown:Connect(function(prompt)
		shown[prompt] = true
	end)
	ProximityPromptService.PromptHidden:Connect(function(prompt)
		shown[prompt] = nil
	end)
	ProximityPromptService.PromptButtonHoldBegan:Connect(function(prompt, who)
		if who == player then
			reachFor(prompt, prompt.HoldDuration)
		end
	end)
	ProximityPromptService.PromptButtonHoldEnded:Connect(function(_, who)
		if who == player then
			reachUntil = math.min(reachUntil, os.clock() + settings.ReachHold)
		end
	end)
	ProximityPromptService.PromptTriggered:Connect(function(prompt, who)
		if who == player then
			reachFor(prompt, settings.ReachHold)
		end
	end)
end

function BodyController.init()
	if not settings.Enabled then
		return
	end
	watchPrompts()
	if settings.Feet and settings.Stones then
		StepStones.init()
	end
	Players.PlayerRemoving:Connect(function(who)
		bodies[who] = nil
	end)
	if RunService:IsStudio() then
		UserInputService.InputBegan:Connect(function(input, typing)
			if input.KeyCode == settings.ToggleKey and not typing then
				on = not on
				print("[BodyController] Bodies that react to the world: " .. (if on then "on" else "off"))
				for who in bodies do
					release(who)
				end
			end
		end)
	end

	local checkIn, readIn = 0, 0
	-- After the animations, before physics: Roblox's place for changing joints.
	RunService.PreSimulation:Connect(function(dt)
		local camera = Workspace.CurrentCamera
		if not on or camera == nil then
			return
		end
		checkIn -= dt
		readIn -= dt
		if checkIn <= 0 then
			checkIn = CHECK_EVERY
			local eye = camera.CFrame.Position
			choose(eye, readIn <= 0)
			if readIn <= 0 then
				readIn = READ_EVERY
			end
			if settings.Heads and next(bodies) then
				local things = findThings(eye)
				for who, body in bodies do
					chooseTarget(who, body, things)
				end
			end
		end
		local now = os.clock()
		for who, body in bodies do
			move(who, body, dt, now)
		end
	end)
end

return BodyController
