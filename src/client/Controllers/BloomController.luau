--!strict
--[[
	BloomController: how the canyon's bloom crystals look on this device. They
	push out of the ground when they appear, sparkle while they stand, and burst
	when someone gathers them. BloomService (server) owns the crystals.
]]

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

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

function BloomController.init()
	CollectionService:GetInstanceAddedSignal(TAG):Connect(added)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(model)
		if model:IsA("Model") then
			burst(model:GetPivot().Position + Vector3.new(0, 2, 0), 34)
		end
	end)
	for _, model in CollectionService:GetTagged(TAG) do
		task.spawn(added, model)
	end
end

return BloomController
