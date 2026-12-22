--!strict
--[[
	ShopStage: brings the item you are looking at to life.

	The real one on the wall is hidden (only on your screen) and a copy steps
	forward, turns gently and catches the light. Other players still see the
	normal shop.
]]

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local ShopStage = {}

local BOUNCE_TIME = 0.45

local copy: Model? = nil
local middle, outward = Vector3.zero, Vector3.zero
local size = 1 -- the copy's own scale: bags on the shelf are bigger than the ones players wear
local stands = false -- a bag turns on its stand, a pickaxe steps off the wall and floats
local rest = CFrame.new() -- the copy's pivot, measured from its middle
local shownAt, bouncedAt = 0, -math.huge
local sparks: ParticleEmitter? = nil
local prop: Part? = nil
local undo: { () -> () } = {}
local connection: RBXScriptConnection? = nil

-- The marker and the model for an item in this shop. The model can be missing
-- for a moment while its mesh loads.
function ShopStage.find(shop: Instance, key: string): (BasePart?, Model?)
	local spot: BasePart? = nil
	local model: Model? = nil
	for _, child in shop:GetChildren() do
		if child:GetAttribute("ShopItem") == key then
			if child:IsA("Model") then
				model = child
			elseif child:IsA("BasePart") then
				spot = child
			end
		end
	end
	return spot, model
end

local function hide(model: Model)
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			item.LocalTransparencyModifier = 1
			table.insert(undo, function()
				item.LocalTransparencyModifier = 0
			end)
		elseif item:IsA("ParticleEmitter") or item:IsA("Light") then
			local was = item.Enabled
			item.Enabled = false
			table.insert(undo, function()
				item.Enabled = was
			end)
		end
	end
end

local function step()
	local model = copy
	if model == nil then
		return
	end
	local view = Config.ShopView
	local now = os.clock()
	local age = now - shownAt
	local forward = if stands then 0 else view.StepForward * (1 - math.exp(-age * 5))
	local float = if stands then 0 else 0.08 * math.sin(age * 2)
	local yaw = math.rad(view.TurnDegrees) * math.sin(age * 2 * math.pi / view.TurnTime)
	local bounce = (now - bouncedAt) / BOUNCE_TIME
	model:ScaleTo(size * (if bounce < 1 then 1 + 0.18 * math.sin(bounce * math.pi) else 1))
	model:PivotTo(CFrame.new(middle + outward * forward + Vector3.new(0, float, 0)) * CFrame.Angles(0, yaw, 0) * rest)
end

function ShopStage.clear()
	if connection then
		connection:Disconnect()
		connection = nil
	end
	if copy then
		copy:Destroy()
		copy = nil
	end
	if prop then
		prop:Destroy()
		prop = nil
		sparks = nil
	end
	for _, put in undo do
		put()
	end
	table.clear(undo)
end

function ShopStage.show(model: Model, toward: Vector3, color: Color3, onStand: boolean)
	ShopStage.clear()
	middle = model:GetBoundingBox().Position
	local bag = if onStand then model:FindFirstChild("Mesh", true) else nil
	if bag and bag:IsA("BasePart") then
		middle = bag.Position -- turns round its own middle, not round the hidden stand's
	end
	outward = toward
	shownAt = os.clock()
	bouncedAt = -math.huge

	local clone = model:Clone()
	for _, item in clone:GetDescendants() do
		if item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanTouch = false
			item.CanQuery = false
		elseif item:IsA("JointInstance") or item:IsA("WeldConstraint") then
			item:Destroy() -- every part is anchored and moved together instead
		end
	end
	clone:SetAttribute("ShopItem", nil)
	hide(model)
	size = clone:GetScale()
	stands = onStand
	rest = CFrame.new(middle):ToObjectSpace(clone:GetPivot())
	clone.Name = "ShopStageItem"
	clone.Parent = Workspace
	copy = clone

	-- A soft light in front, and sparks for when you buy it.
	local holder = Instance.new("Part")
	holder.Name = "ShopStageLight"
	holder.Size = Vector3.one
	holder.Transparency = 1
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanTouch = false
	holder.CanQuery = false
	holder.CFrame = CFrame.new(middle + outward * 3 + Vector3.new(0, 1.5, 0))
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 246, 226)
	-- The shop is dark inside at night, so the item needs less light by day.
	light.Brightness = if Lighting.ClockTime > 6 and Lighting.ClockTime < 18 then 1.2 else 2
	light.Range = 11
	light.Parent = holder
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	emitter.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.4), Color3.fromRGB(255, 215, 90))
	emitter.LightEmission = 0.8
	emitter.Size = NumberSequence.new(0.5, 0)
	emitter.Lifetime = NumberRange.new(0.5, 1)
	emitter.Speed = NumberRange.new(5, 11)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Drag = 3
	emitter.Enabled = false
	emitter.Parent = holder
	holder.Parent = Workspace
	prop = holder
	sparks = emitter

	connection = RunService.RenderStepped:Connect(step)
	step()
end

-- A happy jump, for when you buy or equip it.
function ShopStage.celebrate(bought: boolean)
	bouncedAt = os.clock()
	if bought and sparks then
		sparks:Emit(45)
	end
end

return ShopStage
