--!strict
--[[
	SwingController: the pickaxe swing every player sees.

	A one-handed overhead chop, played as a real Roblox animation:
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

	The trail, whoosh and turning are visual only. Nothing here changes game
	state: the server still decides every hit. Numbers are in Config.Swing.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local KeyframeSequenceProvider = game:GetService("KeyframeSequenceProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local Pickaxes = require(ReplicatedStorage.Shared.Pickaxes)
local Rebirths = require(ReplicatedStorage.Shared.Rebirths)

local player = Players.LocalPlayer

local SwingController = {}

-- Animation ------------------------------------------------------------------
-- The swing is a real Roblox animation (src/shared/Animations/PickaxeSwing,
-- made by scripts/make-swing-animation.py), played through the Animator, so
-- it blends with walking and works with every joint type.
--
-- Config.Swing.AnimationId is the uploaded animation ("rbxassetid://...").
-- While it is blank, Studio makes a temporary id from the file so you can
-- test right away. Live servers need the uploaded id (see README).

local animationId: string? = nil

local function getAnimationId(): string?
	if animationId then
		return animationId
	end
	if Config.Swing.AnimationId ~= "" then
		animationId = Config.Swing.AnimationId
	elseif RunService:IsStudio() then
		local animations = ReplicatedStorage.Shared:FindFirstChild("Animations")
		local sequence = animations and animations:FindFirstChild("PickaxeSwing")
		if sequence and sequence:IsA("KeyframeSequence") then
			animationId = KeyframeSequenceProvider:RegisterKeyframeSequence(sequence)
		end
	else
		warn("[Meteor Rush] Config.Swing.AnimationId is blank, so the pickaxe swing can't play here.")
		animationId = ""
	end
	return if animationId ~= "" then animationId else nil
end

-- A temporary Studio id only exists on this device, so every client plays
-- other players' swings itself. An uploaded id replicates on its own.
local function usingTemporaryId(): boolean
	return Config.Swing.AnimationId == ""
end

local tracks: { [Animator]: AnimationTrack } = setmetatable({}, { __mode = "k" }) :: any

local function playAnimation(character: Model, duration: number)
	local id = getAnimationId()
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if id == nil or animator == nil then
		return
	end
	local track = tracks[animator]
	if track == nil then
		local animation = Instance.new("Animation")
		animation.AnimationId = id
		local loaded = animator:LoadAnimation(animation)
		loaded.Priority = Enum.AnimationPriority.Action
		loaded.Looped = false
		tracks[animator] = loaded
		track = loaded
	end
	local playing = track :: AnimationTrack
	-- A short blend in, so a swing that starts during the last one doesn't pop.
	playing:Play(0.05, 1, Config.Swing.AnimationLength / duration)
end

-- Trail and whoosh ------------------------------------------------------------

local function brighten(color: Color3, amount: number): Color3
	return color:Lerp(Color3.new(1, 1, 1), amount)
end

-- Adds (once per pickaxe model) a trail across the pick head. It is only
-- switched on during the strike.
local function getTrail(character: Model): Trail?
	local pickaxe = character:FindFirstChild("PickaxeModel")
	local head = pickaxe and pickaxe:FindFirstChild("PickHead")
	if pickaxe == nil or head == nil or not head:IsA("BasePart") then
		return nil
	end
	local owner = Players:GetPlayerFromCharacter(character)
	local worn = owner and owner:GetAttribute("WornTrail")
	local look = if typeof(worn) == "string" then Cosmetics.trail(worn) else nil
	local lookId = if look then look.Id else ""
	local existing = head:FindFirstChild("SwingTrail")
	if existing and existing:IsA("Trail") then
		if existing:GetAttribute("Look") == lookId then
			return existing
		end
		-- They put on a different trail since the last swing.
		existing:Destroy()
		for _, name in { "TrailTipA", "TrailTipB" } do
			local tip = head:FindFirstChild(name)
			if tip then
				tip:Destroy()
			end
		end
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
	trail:SetAttribute("Look", lookId)
	trail.Color = if look then Cosmetics.trailColor(look) else ColorSequence.new(brighten(color, 0.7), color)
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, Config.Swing.TrailTransparency),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.Lifetime = Config.Swing.TrailLifetime * (if look then look.Length else 1)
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
	local cooldown = Rebirths.cooldown(if pickaxe then pickaxe.SwingCooldown else 0.6, Rebirths.of(who))
	return math.clamp(cooldown * Config.Swing.CooldownFraction, Config.Swing.MinDuration, Config.Swing.MaxDuration)
end

local function startSwing(character: Model, isMe: boolean, face: Vector3?)
	local who = Players:GetPlayerFromCharacter(character)
	local previous = active[character]
	local swing: Swing = {
		character = character,
		start = os.clock(),
		duration = durationFor(who),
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
	-- Your own swing replicates to everyone through the Animator. Other
	-- players' swings are played here only while using the temporary
	-- Studio id, which other devices can't see.
	if isMe or usingTemporaryId() then
		playAnimation(character, swing.duration)
	end
end

local function finishSwing(swing: Swing)
	active[swing.character] = nil
	if swing.trail then
		swing.trail.Enabled = false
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

		-- Far-away players: skip the trail and whoosh (you can't see them anyway).
		local root = character:FindFirstChild("HumanoidRootPart")
		local far = false
		if camera and root and root:IsA("BasePart") then
			far = (root.Position - camera.CFrame.Position).Magnitude > Config.Swing.MaxAnimateDistance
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

-- Is this character swinging right now?
function SwingController.isSwinging(character: Model): boolean
	return active[character] ~= nil
end

-- Plays your own swing right away (called by MiningController when it asks
-- the server to mine). `target` is the meteor to turn toward.
function SwingController.playLocal(target: Vector3?)
	local character = player.Character
	if character then
		startSwing(character, true, target)
	end
end

-- Plays a swing for a character that isn't a player's, for the trailer mode.
function SwingController.playFor(character: Model)
	startSwing(character, false, nil)
	if not usingTemporaryId() then
		playAnimation(character, durationFor(nil))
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
