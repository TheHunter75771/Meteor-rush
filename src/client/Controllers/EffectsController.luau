--!strict
--[[
	EffectsController: visual and sound polish. Nothing here changes game
	state; it only reacts to what the server already decided.

	- Meteor lands: shockwave ring, flying rocks, dust, camera shake, boom.
	- Meteor hit: sparks, white flash, small "punch", thud. Your own hits
	  also show "+N ore" and ore chunks flying into you.
	- Meteor breaks: big burst.
	- Pickaxe swing: every client animates every player's arm.
	- Refinery: "+Coins" pop-ups over your refinery, deposit sound.

	All effects are created on this device only and cleaned up quickly, so
	they cost nothing on the server. Amounts are tuned in Config.Effects.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Ui = require(script.Parent.Parent.Ui)

local player = Players.LocalPlayer

local SPARK_TEXTURE = "rbxasset://textures/particles/fire_sparks_main.dds"
local DUST_TEXTURE = "rbxasset://textures/particles/explosion01_smoke_main.dds"
local ORE_COLOR = Color3.fromRGB(190, 120, 255)

local EffectsController = {}

local effectsFolder: Folder

-- Sounds -------------------------------------------------------------------

local function playAt(soundId: string, position: Vector3, volume: number, speed: number?)
	local attachment = Instance.new("Attachment")
	attachment.WorldPosition = position
	attachment.Parent = Workspace.Terrain
	local sound = Instance.new("Sound")
	sound.SoundId = soundId
	sound.Volume = volume
	sound.PlaybackSpeed = speed or 1
	sound.RollOffMaxDistance = 200
	sound.RollOffMinDistance = 10
	sound.Parent = attachment
	sound:Play()
	Debris:AddItem(attachment, 4)
end

local uiSounds: { [string]: Sound } = {}
local function playUi(soundId: string, speed: number?)
	local sound = uiSounds[soundId]
	if sound == nil then
		local s = Instance.new("Sound")
		s.SoundId = soundId
		s.Volume = 0.5
		s.Parent = SoundService
		uiSounds[soundId] = s
		sound = s
	end
	assert(sound, "sound")
	sound.PlaybackSpeed = speed or 1
	SoundService:PlayLocalSound(sound)
end

-- Helpers ------------------------------------------------------------------

-- Emits a one-off burst of particles. With `direction`, the burst sprays out
-- in a cone around that direction instead of in every direction.
local function burst(
	position: Vector3,
	texture: string?,
	color: Color3,
	count: number,
	speed: number,
	size: number,
	direction: Vector3?
)
	local attachment = Instance.new("Attachment")
	attachment.Parent = Workspace.Terrain
	if direction then
		-- An emitter sprays along the attachment's up (+Y) axis by default.
		attachment.WorldCFrame = CFrame.lookAt(position, position + direction) * CFrame.Angles(math.rad(-90), 0, 0)
	else
		attachment.WorldPosition = position
	end
	local emitter = Instance.new("ParticleEmitter")
	if texture then
		emitter.Texture = texture
	end
	emitter.Color = ColorSequence.new(color)
	emitter.LightEmission = 0.6
	emitter.Lifetime = NumberRange.new(0.3, 0.8)
	emitter.Speed = NumberRange.new(speed * 0.5, speed)
	emitter.SpreadAngle = if direction then Vector2.new(35, 35) else Vector2.new(180, 180)
	emitter.Size = NumberSequence.new(size, 0)
	emitter.Transparency = NumberSequence.new(0, 1)
	emitter.Acceleration = Vector3.new(0, -20, 0)
	emitter.Rate = 0
	emitter.Parent = attachment
	emitter:Emit(count)
	Debris:AddItem(attachment, 2)
end

local function findMeteor(meteorId: string): BasePart?
	local map = Workspace:FindFirstChild("Map")
	local folder = map and map:FindFirstChild("Meteors")
	if folder == nil then
		return nil
	end
	for _, child in folder:GetChildren() do
		if child:IsA("BasePart") and child:GetAttribute("MeteorId") == meteorId then
			return child
		end
	end
	return nil
end

local function getRoot(character: Model?): BasePart?
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Camera shake ---------------------------------------------------------------

local shakeUntil = 0
local shakeStrength = 0
local shakeDuration = 1
local shaking = false

-- Wobbles the camera. Overlapping shakes merge into one (strongest wins).
local function shakeCamera(strength: number, duration: number?)
	local length = duration or Config.Effects.CameraShakeTime
	if strength >= shakeStrength * math.max(0, (shakeUntil - os.clock()) / shakeDuration) then
		shakeStrength = strength
		shakeDuration = length
		shakeUntil = os.clock() + length
	end
	if shaking then
		return
	end
	shaking = true
	task.spawn(function()
		while os.clock() < shakeUntil do
			local character = player.Character
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			if humanoid then
				local fade = (shakeUntil - os.clock()) / shakeDuration
				local s = shakeStrength * fade
				humanoid.CameraOffset = Vector3.new(math.random() * 2 - 1, math.random() * 2 - 1, 0) * s
			end
			task.wait()
		end
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.CameraOffset = Vector3.zero
		end
		shakeStrength = 0
		shaking = false
	end)
end

-- Meteor landing ---------------------------------------------------------------

-- Glow color of the impact for each kind of meteor.
local IMPACT_COLORS: { [string]: Color3 } = {
	Normal = Color3.fromRGB(255, 150, 60),
	Shower = Color3.fromRGB(80, 170, 255),
	Golden = Color3.fromRGB(255, 210, 60),
}

-- `position` is the point on the ground where the meteor hit.
local function onMeteorLanded(position: Vector3, size: number, kind: string)
	local ground = position + Vector3.new(0, 0.3, 0)
	local glow = IMPACT_COLORS[kind] or IMPACT_COLORS.Normal

	-- Expanding shockwave ring.
	local ring = Instance.new("Part")
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.Material = Enum.Material.Neon
	ring.Color = glow
	ring.Transparency = 0.2
	ring.Size = Vector3.new(0.3, size, size)
	ring.CFrame = CFrame.new(ground) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = effectsFolder
	TweenService:Create(ring, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.3, size * 6, size * 6),
		Transparency = 1,
	}):Play()
	Debris:AddItem(ring, 0.7)

	-- Rocks thrown out of the impact.
	for _ = 1, Config.Effects.DebrisPerImpact do
		local rock = Instance.new("Part")
		local s = math.random() * 1.2 + 0.5
		rock.Size = Vector3.new(s, s, s)
		rock.Material = Enum.Material.Basalt
		rock.Color = Color3.fromRGB(70, 50, 45)
		rock.CanQuery = false
		rock.CanTouch = false
		rock.CFrame = CFrame.new(ground + Vector3.new(0, size * 0.5, 0))
		local angle = math.random() * math.pi * 2
		rock.AssemblyLinearVelocity = Vector3.new(math.cos(angle) * 30, 35 + math.random() * 25, math.sin(angle) * 30)
		rock.AssemblyAngularVelocity = Vector3.new(math.random() * 10, math.random() * 10, math.random() * 10)
		rock.Parent = effectsFolder
		Debris:AddItem(rock, 2.5)
	end

	burst(ground + Vector3.new(0, 2, 0), DUST_TEXTURE, Color3.fromRGB(140, 110, 100), 20, 25, size * 0.8)
	burst(ground + Vector3.new(0, 2, 0), SPARK_TEXTURE, glow, if kind == "Golden" then 45 else 25, 40, 1.2)
	playAt(Config.Sounds.MeteorImpact, ground, if kind == "Golden" then 0.85 else 1.2)

	local root = getRoot(player.Character)
	if root then
		local distance = (root.Position - ground).Magnitude
		if distance < Config.Effects.CameraShakeRange then
			shakeCamera(Config.Effects.CameraShakeStrength * (1 - distance / Config.Effects.CameraShakeRange))
		end
	end
end

-- Meteor hits ------------------------------------------------------------------

local function showOrePopup(meteor: BasePart, amount: number)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(90, 40)
	gui.StudsOffset = Vector3.new(math.random(-2, 2), meteor.Size.X / 2 + 3, 0)
	gui.AlwaysOnTop = true
	gui.Adornee = meteor
	gui.Parent = player:WaitForChild("PlayerGui")
	local label = Ui.label({
		Name = "Amount",
		Text = `+{amount} ore`,
		Size = UDim2.fromScale(1, 1),
		Color = Color3.fromRGB(220, 170, 255),
		Parent = gui,
	})
	label.TextStrokeTransparency = 0.2
	TweenService:Create(gui, TweenInfo.new(0.8), { StudsOffset = gui.StudsOffset + Vector3.new(0, 4, 0) }):Play()
	TweenService:Create(label, TweenInfo.new(0.8), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	Debris:AddItem(gui, 0.85)
end

local function flyChunksToPlayer(from: Vector3)
	local root = getRoot(player.Character)
	if root == nil then
		return
	end
	for i = 1, Config.Effects.ChunksPerHit do
		local chunk = Instance.new("Part")
		chunk.Size = Vector3.new(0.5, 0.5, 0.5)
		chunk.Shape = Enum.PartType.Ball
		chunk.Material = Enum.Material.Neon
		chunk.Color = ORE_COLOR
		chunk.Anchored = true
		chunk.CanCollide = false
		chunk.CanQuery = false
		chunk.CFrame = CFrame.new(from + Vector3.new(math.random() * 2 - 1, math.random() * 2, math.random() * 2 - 1))
		chunk.Parent = effectsFolder
		task.delay(i * 0.04, function()
			local target = root.Position
			local tween = TweenService:Create(
				chunk,
				TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ CFrame = CFrame.new(target), Size = Vector3.new(0.2, 0.2, 0.2) }
			)
			tween:Play()
			tween.Completed:Once(function()
				chunk:Destroy()
			end)
		end)
	end
end

local cracksPerMeteor: { [BasePart]: number } = {}

-- Glowing crack mark on the meteor's surface where it was hit.
local function addCrack(meteor: BasePart, point: Vector3, normal: Vector3)
	local count = cracksPerMeteor[meteor] or 0
	if count >= Config.Effects.MaxCracksPerMeteor then
		return
	end
	cracksPerMeteor[meteor] = count + 1
	if count == 0 then
		meteor.Destroying:Once(function()
			cracksPerMeteor[meteor] = nil
		end)
	end

	local crack = Instance.new("Part")
	crack.Name = "Crack"
	crack.Shape = Enum.PartType.Cylinder
	crack.Anchored = true
	crack.CanCollide = false
	crack.CanQuery = false
	crack.CanTouch = false
	crack.Material = Enum.Material.Neon
	crack.Color = Color3.fromRGB(255, 120, 40)
	local width = 0.8 + math.random() * 0.8
	crack.Size = Vector3.new(0.15, width, width * (1.5 + math.random()))
	-- Lay the flat disc on the surface (cylinder axis = surface normal).
	crack.CFrame = CFrame.lookAt(point - normal * 0.05, point + normal)
		* CFrame.Angles(0, math.rad(90), 0)
		* CFrame.Angles(math.random() * math.pi, 0, 0)
	crack.Parent = meteor
	local glow = TweenService:Create(crack, TweenInfo.new(1.5), { Color = Color3.fromRGB(150, 50, 20) })
	glow:Play()
end

-- Rock shards that spray out of the hit spot and bounce off the ground.
local function sprayShards(point: Vector3, normal: Vector3, color: Color3)
	for _ = 1, Config.Effects.ShardsPerHit do
		local shard = Instance.new("WedgePart")
		local s = 0.25 + math.random() * 0.45
		shard.Size = Vector3.new(s, s * (0.6 + math.random()), s * (0.8 + math.random()))
		shard.Material = Enum.Material.Basalt
		shard.Color = color:Lerp(Color3.fromRGB(255, 140, 60), math.random() * 0.3)
		shard.CanQuery = false
		shard.CanTouch = false
		shard.CFrame = CFrame.new(point + normal * 0.3)
			* CFrame.Angles(math.random() * 6.28, math.random() * 6.28, math.random() * 6.28)
		local spread = Vector3.new(math.random() - 0.5, math.random() - 0.3, math.random() - 0.5) * 18
		shard.AssemblyLinearVelocity = normal * (14 + math.random() * 12) + spread + Vector3.new(0, 10, 0)
		shard.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 30
		shard.Parent = effectsFolder
		Debris:AddItem(shard, 1.6)
	end
end

local function kickCamera(strength: number)
	if strength > 0 then
		shakeCamera(strength, 0.12)
	end
end

local function onMeteorHit(meteorId: string, minerUserId: number, amount: number, broken: boolean, position: Vector3)
	local meteor = findMeteor(meteorId)
	local miner = Players:GetPlayerByUserId(minerUserId)
	local minerCharacter = miner and miner.Character
	local minerRoot = getRoot(minerCharacter)
	local radius = if meteor then meteor.Size.X / 2 else 3
	local isMe = minerUserId == player.UserId

	-- Wait for the pickaxe to come down so the hit lines up with the swing.
	task.wait(Config.Effects.HitDelay)

	-- Where the pickaxe actually strikes: aim from the meteor's center toward
	-- the pickaxe head (or the miner), and take the point on the surface.
	local aimFrom: Vector3? = nil
	local pickaxe = minerCharacter and minerCharacter:FindFirstChild("PickaxeModel")
	local head = pickaxe and pickaxe:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		aimFrom = head.Position
	elseif minerRoot then
		aimFrom = minerRoot.Position
	end
	local normal = if aimFrom and (aimFrom - position).Magnitude > 0.01
		then (aimFrom - position).Unit
		else Vector3.yAxis
	-- Small jitter so repeated hits don't land on the exact same spot.
	normal = (normal + Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 0.35).Unit
	local hitPoint = position + normal * radius
	local rockColor = if meteor then meteor.Color else Color3.fromRGB(80, 60, 55)

	sprayShards(hitPoint, normal, rockColor)
	burst(hitPoint, SPARK_TEXTURE, Color3.fromRGB(255, 200, 120), 14, 30, 0.8, normal)
	burst(hitPoint, DUST_TEXTURE, Color3.fromRGB(150, 120, 110), 6, 8, 1.6, normal)
	burst(hitPoint, nil, ORE_COLOR, 6, 12, 0.6, normal)
	playAt(Config.Sounds.MineHit, hitPoint, 0.9, 0.85 + math.random() * 0.35)

	if meteor and not broken then
		addCrack(meteor, hitPoint, normal)
		-- Quick white flash and a little squash.
		local highlight = Instance.new("Highlight")
		highlight.FillColor = Color3.new(1, 1, 1)
		highlight.FillTransparency = 0.5
		highlight.OutlineTransparency = 1
		highlight.Parent = meteor
		Debris:AddItem(highlight, 0.07)
		local original = meteor.Size
		meteor.Size = original * 0.93
		TweenService:Create(meteor, TweenInfo.new(0.18, Enum.EasingStyle.Back), { Size = original }):Play()
	end

	if broken then
		for _ = 1, 3 do
			local dir = Vector3.new(math.random() - 0.5, math.random() * 0.8, math.random() - 0.5).Unit
			sprayShards(position + dir * radius * 0.5, dir, rockColor)
		end
		burst(position, SPARK_TEXTURE, Color3.fromRGB(255, 170, 60), 45, 50, 1.6)
		burst(position, nil, ORE_COLOR, 35, 32, 1)
		burst(position, DUST_TEXTURE, Color3.fromRGB(140, 110, 100), 18, 22, radius)
		playAt(Config.Sounds.MeteorBreak, position, 1, 1.3)
		if isMe then
			kickCamera(Config.Effects.HitShake * 3)
		end
	end

	if isMe and amount > 0 then
		if meteor then
			showOrePopup(meteor, amount)
		end
		flyChunksToPlayer(hitPoint)
		kickCamera(Config.Effects.HitShake)
	end
end

-- Pickaxe swings ---------------------------------------------------------------

local swinging: { [Model]: boolean } = {}

-- Roblox characters now use either a Motor6D (older rigs) or an
-- AnimationConstraint (the "Avatar Joint Upgrade") for the shoulder. Both
-- are handled: Motor6D by turning C0, AnimationConstraint by turning the
-- torso-side attachment.
type ArmJoint = { get: () -> CFrame, set: (CFrame) -> () }

local function getShoulder(character: Model): ArmJoint?
	local upperArm = character:FindFirstChild("RightUpperArm")
	local joint = upperArm and upperArm:FindFirstChild("RightShoulder")
	if joint == nil then
		local torso = character:FindFirstChild("Torso")
		joint = torso and torso:FindFirstChild("Right Shoulder")
	end
	if joint and joint:IsA("Motor6D") then
		local motor = joint
		return {
			get = function()
				return motor.C0
			end,
			set = function(cf)
				motor.C0 = cf
			end,
		}
	elseif joint and joint:IsA("AnimationConstraint") and joint.Attachment0 then
		local attachment = joint.Attachment0 :: Attachment
		return {
			get = function()
				return attachment.CFrame
			end,
			set = function(cf)
				attachment.CFrame = cf
			end,
		}
	end
	return nil
end

-- Plays `keyframes` (angle in degrees, duration) by rotating around X.
local function animate(joint: ArmJoint, base: CFrame, keyframes: { { number } }, preRotate: boolean)
	local value = Instance.new("NumberValue")
	value.Value = 0
	value.Changed:Connect(function(angle)
		local rotation = CFrame.Angles(math.rad(angle), 0, 0)
		joint.set(if preRotate then rotation * base else base * rotation)
	end)
	for _, frame in keyframes do
		local tween = TweenService:Create(value, TweenInfo.new(frame[2], Enum.EasingStyle.Quad), { Value = frame[1] })
		tween:Play()
		tween.Completed:Wait()
	end
	joint.set(base)
	value:Destroy()
end

local function playSwing(character: Model)
	if swinging[character] then
		return
	end
	swinging[character] = true

	-- 1. The pickaxe chops in the hand (always works: it's our own weld).
	local pickaxe = character:FindFirstChild("PickaxeModel")
	local handle = pickaxe and pickaxe:FindFirstChild("Handle")
	local grip = handle and handle:FindFirstChild("Grip")
	if grip and grip:IsA("Weld") then
		local weld = grip
		local gripJoint: ArmJoint = {
			get = function()
				return weld.C0
			end,
			set = function(cf)
				weld.C0 = cf
			end,
		}
		task.spawn(animate, gripJoint, weld.C0, { { 75, 0.08 }, { -55, 0.09 }, { 0, 0.14 } }, true)
	end

	-- 2. The arm swings with it.
	local shoulder = getShoulder(character)
	if shoulder then
		animate(shoulder, shoulder.get(), { { 150, 0.08 }, { 40, 0.09 }, { 0, 0.14 } }, false)
	else
		task.wait(0.31)
	end

	swinging[character] = nil
end

local function watchCharacter(character: Model)
	character:GetAttributeChangedSignal("Swings"):Connect(function()
		task.spawn(playSwing, character)
	end)
	character.Destroying:Connect(function()
		swinging[character] = nil
	end)
end

local function watchPlayer(other: Player)
	other.CharacterAdded:Connect(watchCharacter)
	if other.Character then
		watchCharacter(other.Character)
	end
end

-- Refinery and deposits -----------------------------------------------------------

local function myPlot(): Model?
	local index = player:GetAttribute("PlotIndex")
	local map = Workspace:FindFirstChild("Map")
	local plots = map and map:FindFirstChild("Plots")
	local plot = plots and typeof(index) == "number" and plots:FindFirstChild("Plot" .. index)
	return if plot and plot:IsA("Model") then plot else nil
end

local function coinPop(amount: number)
	local plot = myPlot()
	local refinery = plot and plot:FindFirstChild("Refinery")
	if refinery == nil or not refinery:IsA("BasePart") then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(120, 44)
	gui.StudsOffset = Vector3.new(math.random(-2, 2), 7, 0)
	gui.MaxDistance = 120
	gui.Adornee = refinery
	gui.Parent = player:WaitForChild("PlayerGui")
	local label = Ui.label({
		Name = "Coins",
		Text = `+{Ui.formatNumber(amount)} Coins`,
		Size = UDim2.fromScale(1, 1),
		Color = Ui.Colors.Accent,
		Parent = gui,
	})
	label.TextStrokeTransparency = 0.2
	TweenService:Create(gui, TweenInfo.new(1), { StudsOffset = gui.StudsOffset + Vector3.new(0, 5, 0) }):Play()
	TweenService:Create(label, TweenInfo.new(1), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	Debris:AddItem(gui, 1.05)
end

local function watchEconomy()
	local function num(name: string): number
		local v = player:GetAttribute(name)
		return if typeof(v) == "number" then v else 0
	end

	local lastCoins = num("Coins")
	local lastOre = num("Ore")
	local pendingCoins = 0
	local lastPop = 0

	player:GetAttributeChangedSignal("Coins"):Connect(function()
		local coins = num("Coins")
		if coins > lastCoins then
			pendingCoins += coins - lastCoins
		end
		lastCoins = coins
	end)

	player:GetAttributeChangedSignal("Ore"):Connect(function()
		local ore = num("Ore")
		if ore < lastOre then
			-- Ore only goes down when you deposit it.
			playUi(Config.Sounds.Deposit, 1.2)
			-- Burst at whichever drop-off you're standing on: your pad or a beacon.
			local root = getRoot(player.Character)
			local best: BasePart? = nil
			local bestDistance = math.huge
			local function consider(pad: Instance?)
				if root and pad and pad:IsA("BasePart") then
					local distance = (pad.Position - root.Position).Magnitude
					if distance < bestDistance then
						best = pad
						bestDistance = distance
					end
				end
			end
			local plot = myPlot()
			consider(plot and plot:FindFirstChild("DepositPad"))
			local map = Workspace:FindFirstChild("Map")
			local beacons = map and map:FindFirstChild("Beacons")
			if beacons then
				for _, beacon in beacons:GetChildren() do
					consider(beacon:FindFirstChild("Pad"))
				end
			end
			local pad = best
			if pad then
				burst(pad.Position + Vector3.new(0, 1, 0), nil, ORE_COLOR, 25, 15, 0.8)
				if pad.Name == "Pad" then
					-- Beacon: a column of ore shoots up as it beams home.
					burst(
						pad.Position + Vector3.new(0, 4, 0),
						SPARK_TEXTURE,
						Color3.fromRGB(120, 220, 255),
						40,
						50,
						1,
						Vector3.yAxis
					)
				end
			end
		end
		lastOre = ore
	end)

	player:GetAttributeChangedSignal("OwnedPickaxes"):Connect(function()
		playUi(Config.Sounds.Purchase, 0.8)
	end)

	-- Batch refinery income into one pop-up every so often.
	task.spawn(function()
		while true do
			task.wait(0.1)
			if pendingCoins > 0 and os.clock() - lastPop >= Config.Effects.CoinPopMinInterval then
				coinPop(pendingCoins)
				pendingCoins = 0
				lastPop = os.clock()
			end
		end
	end)
end

-- Spin the rings on every beacon (visual only, on this device).
local function spinBeaconRings()
	local angle = 0
	RunService.RenderStepped:Connect(function(dt)
		angle += dt * 0.8
		local map = Workspace:FindFirstChild("Map")
		local beacons = map and map:FindFirstChild("Beacons")
		if beacons == nil then
			return
		end
		for _, beacon in beacons:GetChildren() do
			local hub = beacon:FindFirstChild("RingHub")
			local pad = beacon:FindFirstChild("Pad")
			if hub and hub:IsA("BasePart") and pad and pad:IsA("BasePart") then
				local bob = math.sin(angle * 1.5) * 0.6
				hub.CFrame = CFrame.new(pad.Position + Vector3.new(0, 11.4 + bob, 0)) * CFrame.Angles(0, angle, 0)
			end
		end
	end)
end

-- A bouncing chevron (a "V" pointing down) over your own deposit pad, so
-- you always know which pad is yours.
local function markMyPad()
	local arms: { Part } = {}
	for _ = 1, 2 do
		local arm = Instance.new("Part")
		arm.Name = "MyPadArrow"
		arm.Anchored = true
		arm.CanCollide = false
		arm.CanQuery = false
		arm.CanTouch = false
		arm.CastShadow = false
		arm.Material = Enum.Material.Neon
		arm.Color = Color3.fromRGB(255, 200, 60)
		arm.Size = Vector3.new(0.6, 2.6, 0.6)
		arm.Parent = effectsFolder
		table.insert(arms, arm)
	end
	local t = 0
	RunService.RenderStepped:Connect(function(dt)
		t += dt
		local plot = myPlot()
		local pad = plot and plot:FindFirstChild("DepositPad")
		local visible = pad ~= nil and pad:IsA("BasePart")
		for i, arm in arms do
			if visible and pad and pad:IsA("BasePart") then
				local side = if i == 1 then -1 else 1
				local center = CFrame.new(pad.Position + Vector3.new(0, 6 + math.sin(t * 3) * 0.6, 0))
					* CFrame.Angles(0, t * 1.5, 0)
				arm.CFrame = center * CFrame.new(side * 0.8, 0, 0) * CFrame.Angles(0, 0, math.rad(side * -35))
				arm.Transparency = 0
			else
				arm.Transparency = 1
			end
		end
	end)
end

-- Makes meteor cracks pulse with light, and keeps cracks that haven't opened
-- yet hidden (the server reveals them as the meteor loses health).
local function pulseCracks()
	local baseColors: { [BasePart]: Color3 } = {}
	setmetatable(baseColors :: any, { __mode = "k" })
	local t = 0
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		t += dt
		elapsed += dt
		if elapsed < 0.07 then
			return
		end
		elapsed = 0
		local map = Workspace:FindFirstChild("Map")
		local folder = map and map:FindFirstChild("Meteors")
		if folder == nil then
			return
		end
		for _, meteor in folder:GetChildren() do
			local id = meteor:GetAttribute("MeteorId")
			local seed = if typeof(id) == "string" then #id + (tonumber(id:sub(2)) or 0) else 0
			local glow = 0.5 + 0.5 * math.sin(t * 3 + seed)
			for _, child in meteor:GetChildren() do
				if child.Name == "Vein" and child:IsA("BasePart") and child.Transparency < 1 then
					local base = baseColors[child]
					if base == nil then
						base = child.Color
						baseColors[child] = base
					end
					child.Color = base:Lerp(Color3.new(0, 0, 0), 0.4 * glow)
				end
			end
		end
	end)
end

function EffectsController.init()
	local folder = Instance.new("Folder")
	folder.Name = "LocalEffects"
	folder.Parent = Workspace
	effectsFolder = folder

	spinBeaconRings()
	markMyPad()
	pulseCracks()

	local remotes = Remotes.get()
	remotes.MeteorLanded.OnClientEvent:Connect(function(position: unknown, size: unknown, kind: unknown)
		if typeof(position) == "Vector3" and typeof(size) == "number" then
			onMeteorLanded(position, size, if typeof(kind) == "string" then kind else "Normal")
		end
	end)
	remotes.MeteorHit.OnClientEvent:Connect(
		function(meteorId: unknown, minerUserId: unknown, amount: unknown, broken: unknown, position: unknown)
			if
				typeof(meteorId) == "string"
				and typeof(minerUserId) == "number"
				and typeof(amount) == "number"
				and typeof(broken) == "boolean"
				and typeof(position) == "Vector3"
			then
				onMeteorHit(meteorId, minerUserId, amount, broken, position)
			end
		end
	)

	for _, other in Players:GetPlayers() do
		watchPlayer(other)
	end
	Players.PlayerAdded:Connect(watchPlayer)

	watchEconomy()
end

return EffectsController
