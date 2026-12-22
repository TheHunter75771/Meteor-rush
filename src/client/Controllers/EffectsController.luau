--!strict
--[[
	EffectsController: visual and sound polish. Nothing here changes game
	state; it only reacts to what the server already decided.

	- Meteor lands: a wall of dust, flying rocks, camera shake, boom.
	- Meteor hit: sparks, white flash, small "punch", thud. The thud gets higher
	  as the meteor gets closer to breaking. Your own hits also show "+N ore" and
	  ore chunks flying into you. A lucky hit flashes gold and rings a bell.
	- Meteor breaks: big burst.
	- Pickaxe swing: see SwingController (hit effects wait for it to land).
	- Refinery: "+Coins" pop-ups over your coin vault, deposit sound.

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
local Planet = require(ReplicatedStorage.Shared.Planet)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Ui = require(script.Parent.Parent.Ui)
local UiSound = require(script.Parent.Parent.UiSound)
local Chips = require(script.Parent.Parent.Chips)
local GiantEffects = require(script.Parent.Parent.GiantEffects)
local SwingController = require(script.Parent.SwingController)
local MeteorDamage = require(script.Parent.Parent.MeteorDamage)
local WorldSound = require(script.Parent.Parent.WorldSound)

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
	sound:Play()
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

-- For other controllers, such as the rocket launch.
function EffectsController.shake(strength: number, duration: number)
	shakeCamera(strength, duration)
end

-- Meteor landing ---------------------------------------------------------------

-- Glow color of the impact for each kind of meteor.
local IMPACT_COLORS: { [string]: Color3 } = {
	Normal = Color3.fromRGB(255, 150, 60),
	Shower = Color3.fromRGB(80, 170, 255),
	Golden = Color3.fromRGB(255, 210, 60),
	Giant = Color3.fromRGB(255, 90, 50),
	Moonlit = Color3.fromRGB(205, 220, 255),
	Frozen = Color3.fromRGB(120, 226, 255),
	Prism = Color3.fromRGB(255, 150, 240),
}
for _, ore in Config.Planet.Ores do
	IMPACT_COLORS[ore.Id] = ore.Color
end

-- `position` is the point on the ground where the meteor hit.
local function onMeteorLanded(position: Vector3, size: number, kind: string)
	local camera = Workspace.CurrentCamera
	if camera and not Planet.sameWorld(camera.CFrame.Position, position) then
		return
	end
	local ground = position + Vector3.new(0, 0.3, 0)
	local glow = IMPACT_COLORS[kind] or IMPACT_COLORS.Normal

	-- A wall of dust that rolls out over the ground.
	local ring = Instance.new("Part")
	ring.Name = "ImpactDust"
	ring.Transparency = 1
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.Size = Vector3.new(size * 1.6, 1, size * 1.6)
	ring.CFrame = CFrame.new(ground + Vector3.yAxis)
	local dust = Instance.new("ParticleEmitter")
	dust.Texture = DUST_TEXTURE
	dust.Shape = Enum.ParticleEmitterShape.Cylinder
	dust.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	dust.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	dust.Color = ColorSequence.new(Color3.fromRGB(150, 128, 108), Color3.fromRGB(112, 102, 94))
	dust.LightInfluence = 1
	dust.Size = NumberSequence.new(size * 0.35, size * 1.1)
	dust.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(0.4, 0.65),
		NumberSequenceKeypoint.new(1, 1),
	})
	dust.Lifetime = NumberRange.new(1.2, 2.6)
	dust.Speed = NumberRange.new(size * 2, size * 4)
	dust.Drag = 2.4
	dust.Rotation = NumberRange.new(0, 360)
	dust.RotSpeed = NumberRange.new(-25, 25)
	dust.Rate = 0
	dust.Parent = ring
	ring.Parent = effectsFolder
	dust:Emit(30)
	Debris:AddItem(ring, 3)

	-- Rocks thrown out of the impact.
	for _ = 1, Config.Effects.DebrisPerImpact do
		local turned = CFrame.Angles(math.random() * 6.28, math.random() * 6.28, math.random() * 6.28)
		local rock = Chips.make(
			effectsFolder,
			0.4 + math.random() ^ 2 * 1.8,
			Color3.fromRGB(70, 56, 50):Lerp(Color3.fromRGB(34, 29, 28), math.random()),
			Enum.Material.Basalt,
			CFrame.new(ground + Vector3.new(0, size * 0.5, 0)) * turned
		)
		local angle = math.random() * math.pi * 2
		local out = 18 + math.random() * 20
		rock.AssemblyLinearVelocity = Vector3.new(math.cos(angle) * out, 30 + math.random() * 30, math.sin(angle) * out)
		rock.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 22
		Debris:AddItem(rock, 3.5)
	end

	burst(ground + Vector3.new(0, 2, 0), DUST_TEXTURE, Color3.fromRGB(140, 110, 100), 20, 25, size * 0.8)
	burst(ground + Vector3.new(0, 2, 0), SPARK_TEXTURE, glow, if kind == "Golden" then 45 else 25, 40, 1.2)
	playAt(Config.Sounds.MeteorImpact, ground, if kind == "Giant" then 0.45 elseif kind == "Golden" then 0.85 else 1.2)

	if kind == "Giant" then
		GiantEffects.landed(ground, effectsFolder)
	end

	local root = getRoot(player.Character)
	if root then
		local distance = (root.Position - ground).Magnitude
		local bigger = if kind == "Giant" then Config.Giant.ShakeScale else 1
		local range = Config.Effects.CameraShakeRange * bigger
		if distance < range then
			shakeCamera(Config.Effects.CameraShakeStrength * math.min(bigger, 2) * (1 - distance / range))
		end
	end
end

-- Meteor hits ------------------------------------------------------------------

-- Fades out a floating number together with its outline.
local function fadeOut(label: TextLabel, seconds: number)
	local info = TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	TweenService:Create(label, info, { TextTransparency = 1 }):Play()
	local outline = label:FindFirstChild("TextOutline")
	if outline then
		TweenService:Create(outline, info, { Transparency = 1 }):Play()
	end
end

local function showOrePopup(meteor: BasePart, amount: number, lucky: boolean)
	local seconds = if lucky then 1.2 else 0.8
	local gui = Instance.new("BillboardGui")
	local size = if lucky then Vector2.new(250, 56) else Vector2.new(150, 46)
	gui.Size = UDim2.fromOffset(size.X * Ui.getScale(), size.Y * Ui.getScale())
	-- To one side and low, clear of the health bar and the messages at the top.
	local side = if math.random() < 0.5 then -1 else 1
	gui.StudsOffset = Vector3.new(side * (meteor.Size.X / 2 + 1.5), math.random(), 0)
	gui.AlwaysOnTop = true
	gui.Adornee = meteor
	gui.Parent = player:WaitForChild("PlayerGui")
	local label = Ui.label({
		Name = "Amount",
		Text = if lucky then `LUCKY! +{amount} ore` else `+{amount} ore`,
		Size = UDim2.fromScale(1, 1),
		Color = if lucky then Ui.Colors.Gold else Color3.fromRGB(220, 170, 255),
		Parent = gui,
	})
	TweenService:Create(gui, TweenInfo.new(seconds), { StudsOffset = gui.StudsOffset + Vector3.new(0, 2.5, 0) }):Play()
	fadeOut(label, seconds)
	Debris:AddItem(gui, seconds + 0.05)
end

local function flyChunksToPlayer(from: Vector3, color: Color3)
	local root = getRoot(player.Character)
	if root == nil then
		return
	end
	for i = 1, Config.Effects.ChunksPerHit do
		local chunk = Instance.new("Part")
		chunk.Size = Vector3.new(0.5, 0.5, 0.5)
		chunk.Shape = Enum.PartType.Ball
		chunk.Material = Enum.Material.Neon
		chunk.Color = color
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

-- Rock shards that spray out of the hit spot and bounce off the ground.
local function sprayShards(point: Vector3, normal: Vector3, color: Color3)
	for _ = 1, Config.Effects.ShardsPerHit do
		local shard = Chips.make(
			effectsFolder,
			0.2 + math.random() ^ 2 * 0.6,
			color:Lerp(Color3.fromRGB(255, 140, 60), math.random() * 0.3),
			Enum.Material.Basalt,
			CFrame.new(point + normal * 0.3)
				* CFrame.Angles(math.random() * 6.28, math.random() * 6.28, math.random() * 6.28)
		)
		local spread = Vector3.new(math.random() - 0.5, math.random() - 0.3, math.random() - 0.5) * 18
		shard.AssemblyLinearVelocity = normal * (14 + math.random() * 12) + spread + Vector3.new(0, 10, 0)
		shard.AssemblyAngularVelocity = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 30
		Debris:AddItem(shard, 1.6)
	end
end

local function kickCamera(strength: number)
	if strength > 0 then
		shakeCamera(strength, 0.12)
	end
end

-- The bell of your own lucky hits. Before the newest World.ogg is uploaded, a tick stands in.
local luckyBell: Sound? = nil
local function ringLucky()
	local volume = Config.Effects.LuckyVolume
	if WorldSound.has("Lucky") then
		local bell = luckyBell or WorldSound.create(SoundService, 10, 100)
		luckyBell = bell
		WorldSound.play(bell, "Lucky", volume, 1)
	else
		playUi(Config.Sounds.Click, 2)
	end
end

-- How much higher this hit sounds: 0 on a fresh meteor, up to HitPitchRise at the end.
local function pitchRise(meteor: BasePart?): number
	local health = meteor and meteor:GetAttribute("Health")
	local most = meteor and meteor:GetAttribute("MaxHealth")
	if typeof(health) ~= "number" or typeof(most) ~= "number" or most <= 0 then
		return 0
	end
	return Config.Effects.HitPitchRise * (1 - math.clamp(health / most, 0, 1))
end

-- The real size of each meteor that is being squashed right now. Hits overlap when
-- several people mine one, so the current size can't be trusted.
local squashed: { [BasePart]: Vector3 } = {}

-- A quick squash that springs back.
local function punch(meteor: BasePart)
	local size = squashed[meteor] or meteor.Size
	squashed[meteor] = size
	meteor.Size = size * 0.93
	local tween = TweenService:Create(meteor, TweenInfo.new(0.18, Enum.EasingStyle.Back), { Size = size })
	tween.Completed:Once(function(state)
		-- A newer hit cancels this tween and still needs the size.
		if state ~= Enum.PlaybackState.Cancelled then
			squashed[meteor] = nil
		end
	end)
	tween:Play()
end

local function isInView(position: Vector3): boolean
	local camera = Workspace.CurrentCamera
	return camera ~= nil and (position - camera.CFrame.Position).Magnitude < Config.Effects.ViewDistance
end

local function onMeteorHit(
	meteorId: string,
	minerUserId: number,
	amount: number,
	broken: boolean,
	position: Vector3,
	lucky: boolean
)
	local meteor = findMeteor(meteorId)
	local miner = Players:GetPlayerByUserId(minerUserId)
	local minerCharacter = miner and miner.Character
	local minerRoot = getRoot(minerCharacter)
	local radius = if meteor then meteor.Size.X / 2 else 3
	local isMe = minerUserId == player.UserId

	if broken and meteor and meteor:GetAttribute("Kind") == "Giant" then
		-- Seen and heard from far away, and felt close by.
		GiantEffects.layerBroke(position, radius, meteor:GetAttribute("Health") == 0, effectsFolder)
		local root = getRoot(player.Character)
		if root and (root.Position - position).Magnitude < Config.Effects.CameraShakeRange + radius then
			shakeCamera(Config.Effects.CameraShakeStrength)
		end
	end

	-- The server tells everyone about every hit. Someone mining across the map only
	-- needs the cracks, which have to be there when you arrive.
	if not isMe and not isInView(position) then
		if meteor and not broken then
			local from = if minerRoot then minerRoot.Position else position + Vector3.yAxis
			local point, normal = MeteorDamage.surfacePoint(meteor, from)
			MeteorDamage.onHit(meteor, point, normal, effectsFolder)
		elseif meteor and meteor:GetAttribute("Kind") == "Giant" then
			MeteorDamage.clear(meteor)
		end
		return
	end

	-- Wait for the pickaxe to come down so the hit lines up with the swing.
	task.wait(SwingController.impactDelay(minerUserId))

	-- Where the pickaxe actually strikes: from the pickaxe head (or the
	-- miner) straight at the meteor, onto the visible rock.
	local aimFrom: Vector3 = position + Vector3.yAxis
	local pickaxe = minerCharacter and minerCharacter:FindFirstChild("PickaxeModel")
	local head = pickaxe and pickaxe:FindFirstChild("PickHead")
	if head and head:IsA("BasePart") then
		aimFrom = head.Position
	elseif minerRoot then
		aimFrom = minerRoot.Position
	end
	-- Small jitter so repeated hits don't land on the exact same spot.
	aimFrom += Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * radius * 0.25
	local hitPoint: Vector3, normal: Vector3
	if meteor then
		hitPoint, normal = MeteorDamage.surfacePoint(meteor, aimFrom)
	else
		normal = if (aimFrom - position).Magnitude > 0.01 then (aimFrom - position).Unit else Vector3.yAxis
		hitPoint = position + normal * radius
	end
	local planetOre = if meteor then Planet.ore(meteor:GetAttribute("Ore")) else nil
	local oreColor = if planetOre then planetOre.Color else ORE_COLOR
	local rockColor = if meteor then meteor.Color else Color3.fromRGB(80, 60, 55)

	sprayShards(hitPoint, normal, rockColor)
	burst(hitPoint, SPARK_TEXTURE, Color3.fromRGB(255, 200, 120), 14, 30, 0.8, normal)
	burst(hitPoint, DUST_TEXTURE, Color3.fromRGB(150, 120, 110), 6, 8, 1.6, normal)
	burst(hitPoint, nil, oreColor, 6, 12, 0.6, normal)
	playAt(Config.Sounds.MineHit, hitPoint, 0.9, 0.85 + math.random() * 0.2 + pitchRise(meteor))
	if lucky then
		burst(hitPoint, SPARK_TEXTURE, Ui.Colors.Gold, 30, 42, 1.4, normal)
	end

	if meteor and not broken then
		MeteorDamage.onHit(meteor, hitPoint, normal, effectsFolder)
	end
	local isGiant = meteor ~= nil and meteor:GetAttribute("Kind") == "Giant"
	if meteor and not broken and not isGiant then
		-- Quick white flash and a little squash. Not on a giant: with several
		-- players hitting it, something that big would flicker all the time.
		local highlight = Instance.new("Highlight")
		highlight.FillColor = if lucky then Ui.Colors.Gold else Color3.new(1, 1, 1)
		highlight.FillTransparency = 0.5
		highlight.OutlineTransparency = 1
		highlight.Parent = meteor
		Debris:AddItem(highlight, 0.07)
		punch(meteor)
	end

	if broken then
		if meteor and isGiant then
			MeteorDamage.clear(meteor) -- the cracks went with the layer that broke off
		end
		for _ = 1, if isGiant then 8 else 3 do
			local dir = Vector3.new(math.random() - 0.5, math.random() * 0.8, math.random() - 0.5).Unit
			sprayShards(position + dir * radius * 0.5, dir, rockColor)
		end
		burst(position, SPARK_TEXTURE, Color3.fromRGB(255, 170, 60), 45, 50, 1.6)
		burst(position, nil, oreColor, 35, 32, 1)
		burst(position, DUST_TEXTURE, Color3.fromRGB(140, 110, 100), 18, 22, radius)
		playAt(Config.Sounds.MeteorBreak, position, 1, 1.3)
		if isMe then
			kickCamera(Config.Effects.HitShake * 3)
		end
	end

	if isMe and amount > 0 then
		if meteor then
			showOrePopup(meteor, amount, lucky)
		end
		flyChunksToPlayer(hitPoint, oreColor)
		kickCamera(Config.Effects.HitShake * (if lucky then 2.5 else 1))
		if lucky then
			ringLucky()
		end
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
	local vault = plot and plot:FindFirstChild("CoinVault")
	if vault == nil or not vault:IsA("BasePart") then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(180 * Ui.getScale(), 50 * Ui.getScale())
	-- 6 studs toward the camera, so the status screen above the vault can't hide it.
	gui.StudsOffset = Vector3.new(math.random(-2, 2), 6, 6)
	gui.MaxDistance = 120
	gui.Adornee = vault
	gui.Parent = player:WaitForChild("PlayerGui")
	local label = Ui.label({
		Name = "Coins",
		Text = `+{Ui.formatNumber(amount)} Coins`,
		Size = UDim2.fromScale(1, 1),
		Color = Ui.Colors.Accent,
		Parent = gui,
	})
	TweenService:Create(gui, TweenInfo.new(1), { StudsOffset = gui.StudsOffset + Vector3.new(0, 5, 0) }):Play()
	fadeOut(label, 1)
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
			UiSound.play("Deposit")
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
			local planet = map and map:FindFirstChild("Planet")
			local cargo = planet and planet:FindFirstChild("CargoPads")
			if cargo then
				for _, model in cargo:GetChildren() do
					consider(model:FindFirstChild("Pad"))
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
-- you always know which pad is yours. A new player's camera starts right on top
-- of it, looking out at the wilds, so it fades out near the camera.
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
		local camera = Workspace.CurrentCamera
		local fade = Config.Effects.PadArrowFade
		local transparency = 0
		if camera and pad and pad:IsA("BasePart") then
			local away = (camera.CFrame.Position - pad.Position - Vector3.new(0, 6, 0)).Magnitude
			transparency = 1 - math.clamp((away - fade.Min) / (fade.Max - fade.Min), 0, 1)
		end
		for i, arm in arms do
			if visible and pad and pad:IsA("BasePart") then
				local side = if i == 1 then -1 else 1
				local center = CFrame.new(pad.Position + Vector3.new(0, 6 + math.sin(t * 3) * 0.6, 0))
					* CFrame.Angles(0, t * 1.5, 0)
				arm.CFrame = center * CFrame.new(side * 0.8, 0, 0) * CFrame.Angles(0, 0, math.rad(side * -35))
				arm.Transparency = transparency
			else
				arm.Transparency = 1
			end
		end
	end)
end

-- Makes meteor cracks pulse with light, and keeps cracks that haven't opened
-- yet hidden (the server reveals them as the meteor loses health).
local OBSIDIAN_VEIN = Color3.fromRGB(150, 90, 235) -- same as in MeteorService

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
					local base = if meteor:GetAttribute("Obsidian") then OBSIDIAN_VEIN else baseColors[child]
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
		function(
			meteorId: unknown,
			minerUserId: unknown,
			amount: unknown,
			broken: unknown,
			position: unknown,
			lucky: unknown
		)
			if
				typeof(meteorId) == "string"
				and typeof(minerUserId) == "number"
				and typeof(amount) == "number"
				and typeof(broken) == "boolean"
				and typeof(position) == "Vector3"
			then
				onMeteorHit(meteorId, minerUserId, amount, broken, position, lucky == true)
			end
		end
	)

	watchEconomy()
end

return EffectsController
