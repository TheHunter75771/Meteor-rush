--!strict
--[[
	BloomController: how the canyon's bloom crystals look on this device. They
	push out of the ground when they appear, sparkle while they stand, and burst
	when someone gathers them. A shaft of light and floating sparks rise from the
	middle of the patch. BloomService (server) owns the crystals.
]]

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local NatureController = require(script.Parent.NatureController)

local BloomController = {}

local TAG = "BloomCrystal"
local GROW_TIME = 1.1
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local COLORS = ColorSequence.new(Color3.fromRGB(214, 170, 255), Color3.fromRGB(130, 200, 255))

local function sparkles(): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = SPARKLE
	emitter.Color = COLORS
	emitter.LightEmission = 1
	emitter.Size = NumberSequence.new(0.45, 0)
	emitter.SpreadAngle = Vector2.new(180, 180)
	return emitter
end

local function burst(at: Vector3, count: number)
	local attachment = Instance.new("Attachment")
	attachment.WorldPosition = at
	attachment.Parent = Workspace.Terrain
	local emitter = sparkles()
	emitter.Rate = 0
	emitter.Speed = NumberRange.new(6, 16)
	emitter.Lifetime = NumberRange.new(0.4, 1)
	emitter.Acceleration = Vector3.new(0, -14, 0)
	emitter.Parent = attachment
	emitter:Emit(count)
	local sound = Instance.new("Sound")
	sound.SoundId = Config.Sounds.MineHit
	sound.Volume = 0.6
	sound.PlaybackSpeed = 1.9
	sound.RollOffMaxDistance = 120
	sound.Parent = attachment
	sound:Play()
	Debris:AddItem(attachment, 3)
end

local function added(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local core = model:WaitForChild("Core", 10)
	if core == nil or not core:IsA("BasePart") then
		return
	end
	burst(model:GetPivot().Position, 14)
	local twinkle = sparkles()
	twinkle.Rate = 3
	twinkle.Speed = NumberRange.new(0.5, 2)
	twinkle.Lifetime = NumberRange.new(1, 2)
	twinkle.Parent = core

	-- Grows a little too far and settles back.
	local size = Instance.new("NumberValue")
	size.Value = 0.06
	model:ScaleTo(size.Value)
	size.Changed:Connect(function(value)
		if model:IsDescendantOf(Workspace) then
			model:ScaleTo(math.max(0.06, value))
		end
	end)
	local tween = TweenService:Create(size, TweenInfo.new(GROW_TIME, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Value = 1,
	})
	tween.Completed:Once(function()
		size:Destroy()
	end)
	tween:Play()
end

-- The shaft of light shows the way from far off; the sparks fill the air close by.
local function addHeart(heart: Instance)
	if not heart:IsA("BasePart") then
		return
	end
	for _, shaft in { { Width = 5, Glow = 0.08 }, { Width = 2.4, Glow = 0.14 }, { Width = 0.8, Glow = 0.4 } } do
		local foot, top = Instance.new("Attachment"), Instance.new("Attachment")
		foot.Position = Vector3.new(0, 7, 0) -- out of the great cluster's tip
		top.Position = Vector3.new(0, 150, 0)
		foot.Parent = heart
		top.Parent = heart
		local beam = Instance.new("Beam")
		beam.Attachment0 = foot
		beam.Attachment1 = top
		beam.Width0 = shaft.Width
		beam.Width1 = shaft.Width * 0.5
		beam.Segments = 1
		beam.FaceCamera = true
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.Color = COLORS
		beam.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.07, 1 - shaft.Glow),
			NumberSequenceKeypoint.new(1, 1),
		})
		beam.Parent = heart
	end
	local quality = NatureController.quality()
	local motes = sparkles()
	motes.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.3, 0.5),
		NumberSequenceKeypoint.new(1, 0),
	})
	motes.Rate = 26 * quality
	motes.Lifetime = NumberRange.new(4, 9)
	motes.Speed = NumberRange.new(0.4, 1.6)
	motes.Acceleration = Vector3.new(0, 0.35, 0)
	motes.Parent = heart
end

function BloomController.init()
	CollectionService:GetInstanceAddedSignal("BloomHeart"):Connect(addHeart)
	CollectionService:GetInstanceAddedSignal(TAG):Connect(added)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(model)
		if model:IsA("Model") then
			burst(model:GetPivot().Position + Vector3.new(0, 2, 0), 34)
		end
	end)
	for _, heart in CollectionService:GetTagged("BloomHeart") do
		addHeart(heart)
	end
	for _, model in CollectionService:GetTagged(TAG) do
		task.spawn(added, model)
	end
end

return BloomController
