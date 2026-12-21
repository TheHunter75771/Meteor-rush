--!strict
--[[
	SwingController: the pickaxe swing every player sees.

	A one-handed overhead chop, built in code (no animation asset to upload):
	  1. Wind-up: the arm lifts the pick high behind the head, the elbow
	     bends, the chest twists back and leans away, the free arm reaches
	     forward for balance.
	  2. Strike: everything snaps forward and down, fast, the wrist flicks
	     the head into the rock, and a trail follows the head with a whoosh.
	  3. Impact: a short hold and a small bounce off the rock.
	  4. Recovery: back to the normal pose, ready for the next swing.

	Faster pickaxes play the same swing faster (it always fits inside the
	pickaxe's cooldown), so nothing gets cut short.

	Your own swing starts the moment you press MINE (no waiting on the
	server), and your character turns to face the meteor. Other players'
	swings start when the server confirms their hit. Hit sparks wait for
	the pickaxe to land (EffectsController asks impactDelay()).

	This only moves body parts on this device. It never changes game state:
	the server still decides every hit. Numbers are in Config.Swing.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Pickaxes = require(ReplicatedStorage.Shared.Pickaxes)

local player = Players.LocalPlayer

local SwingController = {}

-- Joints -----------------------------------------------------------------------
-- Roblox rigs use a Motor6D (older) or an AnimationConstraint (the "Avatar
-- Joint Upgrade") for each joint. Both are turned the same way: the
-- parent-side offset (Motor6D.C0 or Attachment0.CFrame) gets an extra
-- rotation on top of its original value. The walk and idle animations keep
-- playing underneath.

type Joint = {
	base: CFrame,
	set: (CFrame) -> (),
	preRotate: boolean, -- rotate in the parent's space instead of the joint's
}

-- Original offsets, remembered the first time we touch a joint so a swing
-- that starts mid-swing never "bakes in" a bent pose.
local originals: { [Instance]: CFrame } = setmetatable({}, { __mode = "k" }) :: any

local function wrapJoint(instance: Instance?, preRotate: boolean): Joint?
	if instance == nil then
		return nil
	end
	if instance:IsA("Motor6D") then
		local motor = instance
		local base = originals[motor] or motor.C0
		originals[motor] = base
		return {
			base = base,
			set = function(cf: CFrame)
				motor.C0 = cf
			end,
			preRotate = preRotate,
		}
	elseif instance:IsA("Weld") then
		local weld = instance
		local base = originals[weld] or weld.C0
		originals[weld] = base
		return {
			base = base,
			set = function(cf: CFrame)
				weld.C0 = cf
			end,
			preRotate = preRotate,
		}
	elseif instance:IsA("AnimationConstraint") and instance.Attachment0 then
		local attachment = instance.Attachment0 :: Attachment
		local base = originals[attachment] or attachment.CFrame
		originals[attachment] = base
		return {
			base = base,
			set = function(cf: CFrame)
				attachment.CFrame = cf
			end,
			preRotate = preRotate,
		}
	end
	return nil
end

local function findJoint(character: Model, partName: string, jointName: string): Instance?
	local part = character:FindFirstChild(partName)
	return part and part:FindFirstChild(jointName)
end

type Rig = {
	shoulder: Joint?,
	elbow: Joint?,
	waist: Joint?,
	leftShoulder: Joint?,
	grip: Joint?,
}

local function getRig(character: Model): Rig
	local shoulder = findJoint(character, "RightUpperArm", "RightShoulder")
		or findJoint(character, "Torso", "Right Shoulder")
	local leftShoulder = findJoint(character, "LeftUpperArm", "LeftShoulder")
	local pickaxe = character:FindFirstChild("PickaxeModel")
	local handle = pickaxe and pickaxe:FindFirstChild("Handle")
	return {
		shoulder = wrapJoint(shoulder, false),
		elbow = wrapJoint(findJoint(character, "RightLowerArm", "RightElbow"), false),
		waist = wrapJoint(findJoint(character, "UpperTorso", "Waist"), false),
		-- R6 has no LeftUpperArm; its left arm stays still, which is fine.
		leftShoulder = wrapJoint(leftShoulder, false),
		grip = wrapJoint(handle and handle:FindFirstChild("Grip"), true),
	}
end

-- Poses ------------------------------------------------------------------------
-- Angles in degrees. Shoulder X: + lifts the arm forward and up (90 = straight
-- ahead, 180 = straight up). Shoulder Z: + moves the arm out to the side.
-- Elbow X: + bends the forearm up. Grip X: + tips the pick head back,
-- - snaps it forward. Waist X: - leans the chest forward. Waist Y: + turns
-- the right shoulder forward. Left X: + swings the left arm forward.

type Pose = {
	shoulderX: number,
	shoulderZ: number,
	elbow: number,
	grip: number,
	waistX: number,
	waistY: number,
	leftX: number,
	leftZ: number,
}

local REST: Pose = {
	shoulderX = 0,
	shoulderZ = 0,
	elbow = 0,
	grip = 0,
	waistX = 0,
	waistY = 0,
	leftX = 0,
	leftZ = 0,
}

type Key = { at: number, pose: Pose, ease: (number) -> number }

local function easeOutCubic(t: number): number
	return 1 - (1 - t) ^ 3
end
local function easeInCubic(t: number): number
	return t * t * t
end
local function easeOutQuad(t: number): number
	return 1 - (1 - t) * (1 - t)
end
local function easeInOutSine(t: number): number
	return -(math.cos(math.pi * t) - 1) / 2
end

local KEYS: { Key } = {
	-- Wind-up: fast lift that slows at the top (the "hang" before the chop).
	{
		at = Config.Swing.WindupEnd,
		ease = easeOutCubic,
		pose = {
			shoulderX = 172,
			shoulderZ = 12,
			elbow = 70,
			grip = 45,
			waistX = 7,
			waistY = -22,
			leftX = 40,
			leftZ = -18,
		},
	},
	-- Strike: accelerates all the way into the rock.
	{
		at = Config.Swing.ImpactAt,
		ease = easeInCubic,
		pose = {
			shoulderX = 42,
			shoulderZ = 0,
			elbow = 4,
			grip = -55,
			waistX = -15,
			waistY = 16,
			leftX = -25,
			leftZ = -8,
		},
	},
	-- Impact: a tiny bounce off the rock while the hit lands.
	{
		at = Config.Swing.ImpactAt + Config.Swing.HoldFraction,
		ease = easeOutQuad,
		pose = {
			shoulderX = 52,
			shoulderZ = 2,
			elbow = 12,
			grip = -42,
			waistX = -12,
			waistY = 13,
			leftX = -20,
			leftZ = -8,
		},
	},
	-- Recovery: smoothly back to rest.
	{ at = 1, ease = easeInOutSine, pose = REST },
}

local function lerpPose(a: Pose, b: Pose, t: number): Pose
	local function l(x: number, y: number): number
		return x + (y - x) * t
	end
	return {
		shoulderX = l(a.shoulderX, b.shoulderX),
		shoulderZ = l(a.shoulderZ, b.shoulderZ),
		elbow = l(a.elbow, b.elbow),
		grip = l(a.grip, b.grip),
		waistX = l(a.waistX, b.waistX),
		waistY = l(a.waistY, b.waistY),
		leftX = l(a.leftX, b.leftX),
		leftZ = l(a.leftZ, b.leftZ),
	}
end

-- Pose at `progress` (0..1). `from` is where the body was when the swing
-- started, so a swing that starts during the last one blends instead of popping.
local function sample(from: Pose, progress: number): Pose
	local previousAt = 0
	local previousPose = from
	for _, key in KEYS do
		if progress <= key.at then
			local span = key.at - previousAt
			local t = if span > 0 then math.clamp((progress - previousAt) / span, 0, 1) else 1
			return lerpPose(previousPose, key.pose, key.ease(t))
		end
		previousAt = key.at
		previousPose = key.pose
	end
	return REST
end

local function turn(joint: Joint?, x: number, y: number, z: number)
	if joint == nil then
		return
	end
	local rotation = CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
	joint.set(if joint.preRotate then rotation * joint.base else joint.base * rotation)
end

local function apply(rig: Rig, pose: Pose)
	turn(rig.shoulder, pose.shoulderX, 0, pose.shoulderZ)
	turn(rig.elbow, pose.elbow, 0, 0)
	turn(rig.grip, pose.grip, 0, 0)
	turn(rig.waist, pose.waistX, pose.waistY, 0)
	turn(rig.leftShoulder, pose.leftX, 0, pose.leftZ)
end

-- Trail and whoosh ------------------------------------------------------------

local function brighten(color: Color3, amount: number): Color3
	return color:Lerp(Color3.new(1, 1, 1), amount)
end

-- Adds (once per pickaxe model) a trail across the pick head. It is only
-- switched on during the strike.
local function getTrail(character: Model): Trail?
	local pickaxe = character:FindFirstChild("PickaxeModel")
	local head = pickaxe and pickaxe:FindFirstChild("Head")
	if pickaxe == nil or head == nil or not head:IsA("BasePart") then
		return nil
	end
	local existing = head:FindFirstChild("SwingTrail")
	if existing and existing:IsA("Trail") then
		return existing
	end

	-- The head's long side runs along Z: the trail spans tip to tip.
	local reach = head.Size.Z / 2
	local tipA = Instance.new("Attachment")
	tipA.Name = "TrailTipA"
	tipA.Position = Vector3.new(0, 0, reach)
	tipA.Parent = head
	local tipB = Instance.new("Attachment")
	tipB.Name = "TrailTipB"
	tipB.Position = Vector3.new(0, 0, -reach)
	tipB.Parent = head

	local id = pickaxe:GetAttribute("PickaxeId")
	local config = if typeof(id) == "string" then Pickaxes.get(id) else nil
	local color = if config then config.Color else Color3.new(1, 1, 1)

	local trail = Instance.new("Trail")
	trail.Name = "SwingTrail"
	trail.Attachment0 = tipA
	trail.Attachment1 = tipB
	trail.Color = ColorSequence.new(brighten(color, 0.7), color)
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, Config.Swing.TrailTransparency),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.Lifetime = Config.Swing.TrailLifetime
	trail.LightEmission = 0.7
	trail.LightInfluence = 0.3
	trail.MinLength = 0.05
	trail.WidthScale = NumberSequence.new(1, 0.4)
	trail.FaceCamera = false
	trail.Enabled = false
	trail.Parent = head
	return trail
end

local function playWhoosh(character: Model, speed: number, isMe: boolean)
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if hand == nil or not hand:IsA("BasePart") then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = Config.Sounds.Swing
	sound.Volume = if isMe then Config.Swing.WhooshVolume else Config.Swing.WhooshVolume * 0.6
	-- Faster picks whoosh higher. A little random pitch so repeats don't drone.
	sound.PlaybackSpeed = Config.Swing.WhooshPitch * speed * (0.92 + math.random() * 0.16)
	sound.RollOffMinDistance = 8
	sound.RollOffMaxDistance = 80
	sound.Parent = hand
	sound:Play()
	-- The whoosh is cut off with a quick fade so it stays short and punchy.
	local fade = TweenService:Create(
		sound,
		TweenInfo.new(Config.Swing.WhooshLength, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ Volume = 0 }
	)
	fade:Play()
	fade.Completed:Connect(function()
		sound:Destroy()
	end)
end

-- Swings ----------------------------------------------------------------------

type Swing = {
	character: Model,
	start: number,
	duration: number,
	from: Pose,
	current: Pose,
	trail: Trail?,
	whooshed: boolean,
	isMe: boolean,
	face: Vector3?, -- point to turn toward (own character only)
	autoRotate: boolean?, -- Humanoid.AutoRotate before we turned it off
}

local active: { [Model]: Swing } = {}

-- How long a swing lasts for a given player's equipped pickaxe.
local function durationFor(who: Player?): number
	local equipped = who and who:GetAttribute("EquippedPickaxe")
	local pickaxe = if typeof(equipped) == "string" then Pickaxes.get(equipped) else nil
	local cooldown = if pickaxe then pickaxe.SwingCooldown else 0.6
	return math.clamp(cooldown * Config.Swing.CooldownFraction, Config.Swing.MinDuration, Config.Swing.MaxDuration)
end

local function startSwing(character: Model, isMe: boolean, face: Vector3?)
	local who = Players:GetPlayerFromCharacter(character)
	local previous = active[character]
	local swing: Swing = {
		character = character,
		start = os.clock(),
		duration = durationFor(who),
		from = if previous then previous.current else REST,
		current = if previous then previous.current else REST,
		trail = getTrail(character),
		whooshed = false,
		isMe = isMe,
		face = face,
		autoRotate = if previous then previous.autoRotate else nil,
	}
	if previous and previous.trail and previous.trail ~= swing.trail then
		previous.trail.Enabled = false
	end
	if isMe and face and swing.autoRotate == nil then
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			swing.autoRotate = humanoid.AutoRotate
			humanoid.AutoRotate = false
		end
	end
	active[character] = swing
end

local function finishSwing(swing: Swing)
	active[swing.character] = nil
	if swing.trail then
		swing.trail.Enabled = false
	end
	if swing.character.Parent then
		apply(getRig(swing.character), REST)
	end
	if swing.autoRotate ~= nil then
		local humanoid = swing.character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.AutoRotate = swing.autoRotate
		end
	end
end

-- Turns your own character toward the meteor during the wind-up.
local function faceTarget(swing: Swing, dt: number)
	local target = swing.face
	local root = swing.character:FindFirstChild("HumanoidRootPart")
	if target == nil or root == nil or not root:IsA("BasePart") then
		return
	end
	local flat = Vector3.new(target.X, root.Position.Y, target.Z)
	if (flat - root.Position).Magnitude < 0.5 then
		return
	end
	local goal = CFrame.lookAt(root.Position, flat)
	local alpha = 1 - math.exp(-Config.Swing.TurnSpeed * dt)
	root.CFrame = root.CFrame:Lerp(goal, alpha)
end

local function step(dt: number)
	local now = os.clock()
	local camera = Workspace.CurrentCamera
	for character, swing in active do
		if character.Parent == nil then
			active[character] = nil
			continue
		end
		local progress = (now - swing.start) / swing.duration
		if progress >= 1 then
			finishSwing(swing)
			continue
		end

		-- Far-away players: skip the joint work (you can't see it anyway).
		local root = character:FindFirstChild("HumanoidRootPart")
		local far = false
		if camera and root and root:IsA("BasePart") then
			far = (root.Position - camera.CFrame.Position).Magnitude > Config.Swing.MaxAnimateDistance
		end
		if not far then
			swing.current = sample(swing.from, progress)
			apply(getRig(character), swing.current)
		end

		if swing.isMe and progress < Config.Swing.ImpactAt then
			faceTarget(swing, dt)
		end

		local striking = progress >= Config.Swing.WindupEnd * 0.85
			and progress <= Config.Swing.ImpactAt + Config.Swing.HoldFraction
		if swing.trail then
			swing.trail.Enabled = striking and not far
		end
		if not swing.whooshed and progress >= Config.Swing.WindupEnd * 0.9 then
			swing.whooshed = true
			if not far then
				-- Same pitch as the slowest pick at full length, higher when faster.
				playWhoosh(character, Config.Swing.MaxDuration / swing.duration, swing.isMe)
			end
		end
	end
end

-- Public -----------------------------------------------------------------------

-- Seconds from the start of a swing until the pick hits the rock.
function SwingController.impactTime(who: Player?): number
	return durationFor(who) * Config.Swing.ImpactAt
end

-- How long hit effects for `minerUserId` should wait so they land with the pick.
function SwingController.impactDelay(minerUserId: number): number
	local miner = Players:GetPlayerByUserId(minerUserId)
	if miner == player then
		-- Your swing started when you pressed MINE; the server's answer
		-- arrives part-way through it.
		local character = player.Character
		local swing = character and active[character]
		if swing then
			return math.max(0, swing.start + swing.duration * Config.Swing.ImpactAt - os.clock())
		end
		return 0
	end
	return SwingController.impactTime(miner)
end

-- Plays your own swing right away (called by MiningController when it asks
-- the server to mine). `target` is the meteor to turn toward.
function SwingController.playLocal(target: Vector3?)
	local character = player.Character
	if character then
		startSwing(character, true, target)
	end
end

local function watchCharacter(other: Player, character: Model)
	character:GetAttributeChangedSignal("Swings"):Connect(function()
		-- Your own swing already started when you pressed MINE.
		if other ~= player then
			startSwing(character, false, nil)
		end
	end)
end

local function watchPlayer(other: Player)
	other.CharacterAdded:Connect(function(character)
		watchCharacter(other, character)
	end)
	if other.Character then
		watchCharacter(other, other.Character)
	end
end

function SwingController.init()
	for _, other in Players:GetPlayers() do
		watchPlayer(other)
	end
	Players.PlayerAdded:Connect(watchPlayer)
	RunService.RenderStepped:Connect(step)
end

return SwingController
