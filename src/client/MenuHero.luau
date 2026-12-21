--!strict
--[[
	MenuHero: your own avatar, standing in the village behind the main menu with
	the pickaxe and the backpack of the save that Play continues.

	Only you see it. If Roblox can't give us the avatar, the menu does without.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Gear = require(script.Parent.Gear)

local MenuHero = {}

-- Roblox's own animations, which every game may use.
local IDLE = "rbxassetid://507766388"
local WAVE = "rbxassetid://507770239"
local STAND_DEPTH = 0.9 -- how thick the shop's backpack stand is, in studs
local TRIES = 40 -- half seconds to wait for the shops to have the gear ready

local hero: Model? = nil
local gone = false
local ground: number? = nil
local wearing = ""
local worn: { Instance } = {}

local function attach(a: BasePart, b: BasePart, offset: CFrame)
	local weld = Instance.new("Weld")
	weld.Part0 = a
	weld.Part1 = b
	weld.C0 = offset
	weld.Parent = b
end

local function wear(model: Model, pickaxe: Model, backpack: Model)
	local hand = model:FindFirstChild("RightHand") or model:FindFirstChild("Right Arm")
	local handle = pickaxe.PrimaryPart
	if hand and hand:IsA("BasePart") and handle then
		-- The same grip as in the game (see PickaxeService).
		local grip = CFrame.new(0, -0.3, -0.9 * Config.PickaxeScale) * CFrame.Angles(math.rad(-90), 0, 0)
		handle.Anchored = false
		handle.CFrame = hand.CFrame * grip
		attach(hand, handle, grip)
		pickaxe.Parent = model
		table.insert(worn, pickaxe)
	end
	local torso = model:FindFirstChild("UpperTorso") or model:FindFirstChild("Torso")
	local stand = backpack:FindFirstChild("UpperTorso")
	if torso and torso:IsA("BasePart") and stand and stand:IsA("BasePart") then
		-- The bag hangs on its stand. Put the stand inside the body, hidden.
		local back = CFrame.new(0, 0, (torso.Size.Z - STAND_DEPTH) / 2)
		stand.Name = "Stand"
		stand.Transparency = 1
		stand.Anchored = false
		stand.CFrame = torso.CFrame * back
		attach(torso, stand, back)
		backpack.Parent = model
		table.insert(worn, backpack)
	end
end

local function playAnimation(animator: Animator, id: string, priority: Enum.AnimationPriority, looped: boolean)
	local animation = Instance.new("Animation")
	animation.AnimationId = id
	local track = animator:LoadAnimation(animation)
	track.Priority = priority
	track.Looped = looped
	track:Play(0.3)
end

-- How high the square is where the avatar stands. 0 until that part of the map is here.
function MenuHero.ground(): number
	if ground == nil then
		local at = Config.Menu.Hero
		local hit = Workspace:Raycast(Vector3.new(at.X, 12, at.Z), Vector3.new(0, -40, 0))
		ground = if hit then hit.Position.Y else nil
	end
	return ground or 0
end

-- Waits for the avatar, so call it in its own thread.
function MenuHero.show()
	local ok, made = pcall(function()
		return Players:CreateHumanoidModelFromUserIdAsync(math.max(1, Players.LocalPlayer.UserId))
	end)
	if not ok or gone then
		if ok then
			made:Destroy()
		end
		return
	end
	local model = made :: Model
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	if humanoid == nil or root == nil or not root:IsA("BasePart") then
		model:Destroy()
		return
	end
	for _ = 1, TRIES do -- the square may still be on its way
		MenuHero.ground()
		if ground or gone then
			break
		end
		task.wait(0.5)
	end
	if gone then
		model:Destroy()
		return
	end
	model.Name = "MenuHero"
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			item.CanCollide = false
			item.CanTouch = false
			item.CanQuery = false
		end
	end
	root.Anchored = true
	local feet = Config.Menu.Hero + Vector3.new(0, MenuHero.ground(), 0)
	local facing = Config.Menu.Camera
	local height = humanoid.HipHeight + root.Size.Y / 2
	if humanoid.RigType == Enum.HumanoidRigType.R6 then
		height += 2 -- old bodies count their legs separately
	end
	local at = feet + Vector3.new(0, height, 0)
	model:PivotTo(CFrame.lookAt(at, Vector3.new(facing.X, at.Y, facing.Z)))

	local light = Instance.new("PointLight") -- a soft one in front, for when it is night
	light.Color = Color3.fromRGB(255, 232, 200)
	light.Brightness = 0.7
	light.Range = 12
	local holder = Instance.new("Attachment")
	holder.Position = Vector3.new(0, 1.5, -4)
	holder.Parent = root
	light.Parent = holder

	hero = model
	model.Parent = Workspace
	if humanoid.RigType == Enum.HumanoidRigType.R15 then
		local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator")
		animator.Parent = humanoid
		playAnimation(animator, IDLE, Enum.AnimationPriority.Idle, true)
		playAnimation(animator, WAVE, Enum.AnimationPriority.Action, false)
	end
end

-- Changes what the avatar holds and wears. Waits until both are ready.
function MenuHero.equip(pickaxeId: string, backpackLevel: number)
	local key = pickaxeId .. backpackLevel
	if key == wearing then
		return
	end
	wearing = key
	for _ = 1, TRIES do
		if gone or wearing ~= key then
			return
		end
		local model = hero
		local pickaxe = if model then Gear.pickaxe(pickaxeId) else nil
		local backpack = if model then Gear.backpack(backpackLevel) else nil
		if model and pickaxe and backpack then
			for _, item in worn do
				item:Destroy()
			end
			table.clear(worn)
			wear(model, pickaxe, backpack)
			return
		end
		if pickaxe then
			pickaxe:Destroy()
		end
		if backpack then
			backpack:Destroy()
		end
		task.wait(0.5)
	end
end

function MenuHero.hide()
	gone = true
	if hero then
		hero:Destroy()
		hero = nil
	end
end

return MenuHero
