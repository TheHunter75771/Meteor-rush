--!strict
--[[
	PickaxeService: puts the equipped pickaxe in the character's right hand.

	The pickaxe is a small model made of parts (no free models), colored from
	Config.Pickaxes. It is welded to the hand, so it never shows up in the
	backpack hotbar and can't be dropped. It is rebuilt when the player
	respawns or equips a different pickaxe.

	The swing itself is played by every client (EffectsController) when the
	character's "Swings" attribute goes up (MiningService bumps it on a hit).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Pickaxes = require(ReplicatedStorage.Shared.Pickaxes)
local Config = require(ReplicatedStorage.Shared.Config)

local PickaxeService = {}

local MODEL_NAME = "PickaxeModel"

local function makePart(name: string, size: Vector3, color: Color3, material: Enum.Material, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.Anchored = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function weld(a: BasePart, b: BasePart, c0: CFrame): Weld
	local w = Instance.new("Weld")
	w.Part0 = a
	w.Part1 = b
	w.C0 = c0
	w.Parent = b
	return w
end

local function buildPickaxe(pickaxe: Config.PickaxeConfig): Model
	local model = Instance.new("Model")
	model.Name = MODEL_NAME
	model:SetAttribute("PickaxeId", pickaxe.Id)

	local handle =
		makePart("Handle", Vector3.new(0.3, 3.2, 0.3), Color3.fromRGB(110, 75, 45), Enum.Material.Wood, model)
	model.PrimaryPart = handle

	-- Head: a bar across the top with two pointed tips.
	-- The head runs along the handle's Z axis, which points up when held.
	local head = makePart("Head", Vector3.new(0.45, 0.45, 2.4), pickaxe.Color, Enum.Material.Metal, model)
	weld(handle, head, CFrame.new(0, 1.5, 0))
	for _, side in { -1, 1 } do
		local tip = makePart("Tip", Vector3.new(0.35, 0.35, 0.6), pickaxe.Color, Enum.Material.Metal, model)
		weld(head, tip, CFrame.new(0, -0.15, side * 1.4) * CFrame.Angles(math.rad(side * 25), 0, 0))
	end

	-- Better pickaxes glow.
	if pickaxe.Order >= 3 then
		head.Material = Enum.Material.Neon
		local light = Instance.new("PointLight")
		light.Color = pickaxe.Color
		light.Range = 6
		light.Brightness = 1.5
		light.Parent = head
	end

	return model
end

local function getHand(character: Model): BasePart?
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if hand and hand:IsA("BasePart") then
		return hand
	end
	return nil
end

local function equipVisual(player: Player)
	local character = player.Character
	if character == nil then
		return
	end
	local hand = getHand(character)
	local equipped = player:GetAttribute("EquippedPickaxe")
	local pickaxe = if typeof(equipped) == "string" then Pickaxes.get(equipped) else nil
	if hand == nil or pickaxe == nil then
		return
	end

	local old = character:FindFirstChild(MODEL_NAME)
	if old then
		if old:GetAttribute("PickaxeId") == pickaxe.Id then
			return
		end
		old:Destroy()
	end

	local model = buildPickaxe(pickaxe)
	local handle = model.PrimaryPart :: BasePart
	-- Held upright in the fist, head forward. The weld is named "Grip" so
	-- clients can find it to play the swing.
	local grip = weld(hand, handle, CFrame.new(0, -0.3, -0.9) * CFrame.Angles(math.rad(-90), 0, 0))
	grip.Name = "Grip"
	model.Parent = character
end

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(function(character)
		-- Wait for the body parts to exist before attaching.
		character:WaitForChild("Humanoid")
		local hand = character:WaitForChild("RightHand", 5) or character:FindFirstChild("Right Arm")
		if hand then
			equipVisual(player)
		end
	end)
	player:GetAttributeChangedSignal("EquippedPickaxe"):Connect(function()
		equipVisual(player)
	end)
	if player.Character then
		equipVisual(player)
	end
end

function PickaxeService.init()
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
end

return PickaxeService
