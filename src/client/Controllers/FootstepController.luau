--!strict
--[[
	FootstepController: footsteps that match the ground.

	A short ray under each player finds what they walk on: grass, dirt, sand,
	stone, wood, metal, snow or shallow water. A step sounds when a foot
	reaches forward and lands, so it fits the walk and the sprint, and other
	players nearby are heard too. The two feet always take turns.

	Roblox speeds the legs up with the walking speed. We are much faster than its
	normal 16, so the legs whirled and the steps rattled. Here your legs keep the
	pace in Config.Footsteps.Pace, with longer strides, and the sound follows.

	The step sounds are our own (see WorldSound). Until they are uploaded,
	Roblox's plain footstep sound stays on, tuned to fit the ground.

	A floor part whose look doesn't match its sound can say so with the
	attribute FloorSound, for example "Stone" on the bed under a cobbled road.

	Where snow lies, every floor crunches, and steps leave footprints in it.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Flood = require(ReplicatedStorage.Shared.Flood)
local WorldSound = require(script.Parent.Parent.WorldSound)
local SnowController = require(script.Parent.SnowController)

local FootstepController = {}

local M = Enum.Material
local FLOORS: { [Enum.Material]: string } = {
	[M.Grass] = "Grass",
	[M.LeafyGrass] = "Grass",
	[M.Ground] = "Dirt",
	[M.Mud] = "Dirt",
	[M.Fabric] = "Dirt",
	[M.Carpet] = "Dirt",
	[M.Sand] = "Sand",
	[M.Salt] = "Sand",
	[M.Snow] = "Snow",
	[M.Wood] = "Wood",
	[M.WoodPlanks] = "Wood",
	[M.Metal] = "Metal",
	[M.DiamondPlate] = "Metal",
	[M.CorrodedMetal] = "Metal",
	[M.Foil] = "Metal",
	-- Everything else is hard and sounds like stone.
}

type Tone = { Speed: number, Low: number, Mid: number, High: number }

-- How Roblox's own footstep is tuned while ours is not uploaded yet.
local TONES: { [string]: Tone } = {
	Grass = { Speed = 0.85, Low = 0, Mid = -14, High = -20 },
	Dirt = { Speed = 0.8, Low = 3, Mid = -8, High = -24 },
	Sand = { Speed = 0.75, Low = -4, Mid = -12, High = -10 },
	Snow = { Speed = 0.7, Low = 0, Mid = -10, High = -14 },
	Stone = { Speed = 1, Low = 0, Mid = 0, High = 0 },
	Wood = { Speed = 0.8, Low = 7, Mid = -2, High = -14 },
	Metal = { Speed = 1.2, Low = -4, Mid = 3, High = 6 },
	Water = { Speed = 0.7, Low = -6, Mid = -4, High = -6 },
}

type Foot = { Part: BasePart, Far: number, Near: number, Forward: boolean }
type Walker = {
	Character: Model,
	Root: BasePart,
	Humanoid: Humanoid,
	Feet: { Foot },
	Sounds: { Sound },
	Next: number,
	Clock: number, -- seconds since the last step
	Falling: number, -- fastest fall since leaving the ground
	Floor: string,
	Left: boolean, -- which foot is next
	Last: number, -- the foot that landed last
	Tone: EqualizerSoundEffect?,
}

local walkers: { [Player]: Walker } = {}

local floorParams = RaycastParams.new()
floorParams.RespectCanCollide = true
floorParams.IgnoreWater = true
local waterParams = RaycastParams.new()
waterParams.FilterType = Enum.RaycastFilterType.Include
waterParams.FilterDescendantsInstances = { Workspace.Terrain }

-- What is under this character, or nil in the air.
local function floorUnder(walker: Walker): string?
	floorParams.FilterDescendantsInstances = { walker.Character }
	local root = walker.Root
	local from = root.Position
	local reach = root.Size.Y / 2 + math.max(walker.Humanoid.HipHeight, 2) + 1.2
	local hit = Workspace:Raycast(from, Vector3.new(0, -reach, 0), floorParams)
	if hit == nil then
		return nil
	end
	local wet = Workspace:Raycast(from, Vector3.new(0, hit.Position.Y - from.Y, 0), waterParams)
	if wet and wet.Material == M.Water and wet.Position.Y - hit.Position.Y > 0.25 then
		return "Water"
	end
	if Flood.depth(hit.Position.Y) > 0.25 then
		return "Water"
	end
	if SnowController.lies(hit) then
		return "Snow"
	end
	local named = hit.Instance:GetAttribute("FloorSound")
	if type(named) == "string" then
		return named
	end
	return FLOORS[hit.Material] or "Stone"
end

local function step(player: Player, walker: Walker, floor: string, strength: number)
	walker.Clock = 0
	walker.Floor = floor
	if floor == "Snow" then
		walker.Left = not walker.Left
		SnowController.footprint(walker.Root, walker.Left)
	end
	local settings = Config.Footsteps
	local volume = settings.Volume * (settings.Loudness[floor] or 1) * strength
	if player ~= Players.LocalPlayer then
		volume *= settings.OtherPlayers
	end
	walker.Next = walker.Next % #walker.Sounds + 1
	WorldSound.play(walker.Sounds[walker.Next], floor, volume, 0.94 + math.random() * 0.12)
end

-- Steps per second at this walking speed.
local function pace(speed: number): number
	local settings = Config.Footsteps.Pace
	local walk, sprint = Config.Player.WalkSpeed, Config.Player.SprintSpeed
	if speed < walk then
		return settings.Walk * math.max(speed / walk, 0.35)
	end
	return settings.Walk + (settings.Sprint - settings.Walk) * math.min((speed - walk) / (sprint - walk), 1.3)
end

-- Your own legs keep that pace. Roblox shows it to the other players too.
local function paceLegs(walker: Walker, speed: number)
	local animator = walker.Humanoid:FindFirstChildOfClass("Animator")
	if animator == nil or speed < 1 then
		return
	end
	for _, track in animator:GetPlayingAnimationTracks() do
		if (track.Name == "RunAnim" or track.Name == "WalkAnim") and track.Length > 0 then
			local wanted = pace(speed) * track.Length / 2 -- one round is two steps
			if math.abs(track.Speed - wanted) > 0.03 then
				track:AdjustSpeed(wanted)
			end
		end
	end
end

-- True in the moment a foot stops reaching forward, which is when it lands.
local function landed(foot: Foot, root: BasePart, direction: Vector3): boolean
	local ahead = (foot.Part.Position - root.Position):Dot(direction)
	if foot.Forward then
		foot.Far = math.max(foot.Far, ahead)
		if ahead < foot.Far - 0.2 then
			foot.Forward = false
			foot.Near = ahead
			return foot.Far > 0
		end
	else
		foot.Near = math.min(foot.Near, ahead)
		if ahead > foot.Near + 0.2 then
			foot.Forward = true
			foot.Far = ahead
		end
	end
	return false
end

-- Roblox's own walking and landing sounds, silent while ours play.
local function tuneDefault(walker: Walker, ours: boolean)
	local settings = Config.Footsteps
	for _, name in { "Running", "Landing" } do
		local sound = walker.Root:FindFirstChild(name) :: any
		if sound and (sound:IsA("Sound") or sound:IsA("AudioPlayer")) then
			sound.Volume = if ours then 0 else settings.DefaultVolume
		end
	end
	local running = walker.Root:FindFirstChild("Running")
	if ours or running == nil or not running:IsA("Sound") then
		return
	end
	local tone = TONES[walker.Floor] or TONES.Stone
	local old = walker.Tone
	local equalizer = if old and old.Parent == running then old else Instance.new("EqualizerSoundEffect")
	equalizer.Parent = running
	walker.Tone = equalizer
	equalizer.LowGain = tone.Low
	equalizer.MidGain = tone.Mid
	equalizer.HighGain = tone.High
	-- This one is a loop of steps, so it can only be tuned to about the right pace.
	running.PlaybackSpeed = tone.Speed * 0.85 * pace(walker.Humanoid.WalkSpeed) / Config.Footsteps.Pace.Walk
end

local function build(character: Model): Walker?
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or root == nil or not root:IsA("BasePart") then
		return nil
	end
	local feet: { Foot } = {}
	for _, names in { { "LeftFoot", "Left Leg" }, { "RightFoot", "Right Leg" } } do
		local part = character:FindFirstChild(names[1]) or character:FindFirstChild(names[2])
		if part and part:IsA("BasePart") then
			table.insert(feet, { Part = part, Far = 0, Near = 0, Forward = false })
		end
	end
	local sounds = {}
	for _ = 1, 4 do -- a step may still ring while the next one starts
		table.insert(sounds, WorldSound.create(root, 8, Config.Footsteps.Range))
	end
	return {
		Character = character,
		Root = root,
		Humanoid = humanoid,
		Feet = feet,
		Sounds = sounds,
		Next = 0,
		Clock = 0,
		Falling = 0,
		Floor = "Stone",
		Left = false,
		Last = 0,
		Tone = nil,
	}
end

local function update(player: Player, walker: Walker, dt: number)
	local velocity = walker.Root.AssemblyLinearVelocity
	local flat = Vector3.new(velocity.X, 0, velocity.Z)
	local speed = flat.Magnitude
	walker.Clock += dt

	local state = walker.Humanoid:GetState()
	local inAir = state == Enum.HumanoidStateType.Freefall or state == Enum.HumanoidStateType.Jumping
	if inAir then
		walker.Falling = math.max(walker.Falling, -velocity.Y)
		return
	elseif walker.Falling > 0 then
		local hard = math.clamp(walker.Falling / 60, 0, 1)
		walker.Falling = 0
		local floor = floorUnder(walker)
		if floor and hard > 0.15 then
			step(player, walker, floor, 1 + hard * 0.8)
			return
		end
	end
	if speed < 2 or walker.Humanoid.Sit or state == Enum.HumanoidStateType.Swimming then
		return
	end

	if player == Players.LocalPlayer then
		paceLegs(walker, speed)
	end
	local down = false
	local direction = flat.Unit
	local between = 1 / pace(speed) -- seconds from one step to the next
	for i, foot in walker.Feet do
		-- The same foot can't land twice in a row, and never much too early.
		if landed(foot, walker.Root, direction) and i ~= walker.Last and walker.Clock > between * 0.6 then
			walker.Last = i
			down = true
		end
	end
	-- Roblox animates far-off players less often, so never go silent for long.
	if down or walker.Clock > between * 1.7 then
		if not down then
			walker.Last = 0
		end
		local floor = floorUnder(walker)
		if floor then
			local effort = math.clamp(speed / Config.Player.WalkSpeed, 0.4, 1.4)
			step(player, walker, floor, 0.55 + effort * 0.45)
		else
			walker.Clock = 0
		end
	end
end

function FootstepController.init()
	WorldSound.init()
	Players.PlayerRemoving:Connect(function(player)
		walkers[player] = nil
	end)

	local checkIn = 0
	RunService.Heartbeat:Connect(function(dt)
		checkIn -= dt
		local check = checkIn <= 0
		if check then
			checkIn = 0.2
		end
		local ours = WorldSound.ready()
		local camera = Workspace.CurrentCamera
		local ears = if camera then camera.CFrame.Position else Vector3.zero
		for _, player in Players:GetPlayers() do
			local walker = walkers[player]
			if walker and (walker.Character ~= player.Character or walker.Root.Parent == nil) then
				walkers[player] = nil
				walker = nil :: any
			end
			if walker == nil then
				local character = player.Character
				if check and character then
					walkers[player] = build(character) :: any
				end
				continue
			end
			if (walker.Root.Position - ears).Magnitude > Config.Footsteps.Range then
				continue
			end
			if check then
				if not ours then
					walker.Floor = floorUnder(walker) or walker.Floor
				end
				tuneDefault(walker, ours)
			end
			if ours and walker.Humanoid.Health > 0 then
				update(player, walker, dt)
			end
		end
	end)
end

return FootstepController
