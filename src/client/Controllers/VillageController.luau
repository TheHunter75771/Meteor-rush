--!strict
--[[
	VillageController: makes the village move.

	Villagers stroll around the square, shopkeepers stand behind their counters
	and wave when you come close, and the windmill turns. All of it is drawn on
	this device only and pauses when the camera is far away.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Villager = require(script.Parent.Parent.Villager)

local player = Players.LocalPlayer

local VillageController = {}

type Walker = {
	villager: Villager.Villager,
	radius: number, -- walks a circle this far from the middle of the square
	height: number,
	angle: number,
	direction: number, -- 1 or -1
	pauseUntil: number,
	nextPause: number,
	stride: number,
}

type Keeper = { villager: Villager.Villager, spot: CFrame, wave: number }

local SHIRTS = {
	Color3.fromRGB(178, 76, 70),
	Color3.fromRGB(76, 122, 170),
	Color3.fromRGB(92, 142, 88),
	Color3.fromRGB(206, 160, 76),
	Color3.fromRGB(140, 100, 164),
}
local TROUSERS = { Color3.fromRGB(84, 66, 52), Color3.fromRGB(70, 74, 92), Color3.fromRGB(104, 96, 84) }
local SKINS = {
	Color3.fromRGB(244, 208, 174),
	Color3.fromRGB(214, 164, 122),
	Color3.fromRGB(160, 110, 76),
	Color3.fromRGB(104, 70, 50),
}
local HAIR = {
	Color3.fromRGB(50, 36, 28),
	Color3.fromRGB(120, 76, 42),
	Color3.fromRGB(206, 164, 90),
	Color3.fromRGB(170, 170, 172),
}

-- Two clear rings in the square: outside the market stalls, and between the
-- benches and the monument.
local RINGS = { { radius = 52.5, height = 0.5 }, { radius = 25, height = 0.62 } }

local walkers: { Walker } = {}
local keepers: { [BasePart]: Keeper } = {}

local function makeWalkers(folder: Instance, random: Random)
	for i = 1, Config.Village.VillagerCount do
		local ring = RINGS[if i % 3 == 0 then 2 else 1]
		table.insert(walkers, {
			villager = Villager.new({
				Shirt = SHIRTS[random:NextInteger(1, #SHIRTS)],
				Trousers = TROUSERS[random:NextInteger(1, #TROUSERS)],
				Skin = SKINS[random:NextInteger(1, #SKINS)],
				Hair = HAIR[random:NextInteger(1, #HAIR)],
				Hat = i % 3 == 1,
				Apron = false,
			}, folder),
			radius = ring.radius + random:NextNumber(-1, 1),
			height = ring.height,
			angle = random:NextNumber(0, math.pi * 2),
			direction = if i % 2 == 0 then 1 else -1,
			pauseUntil = 0,
			nextPause = os.clock() + random:NextNumber(4, 16),
			stride = 0,
		})
	end
end

local function stepWalker(walker: Walker, dt: number, now: number, random: Random)
	local swing = 0
	if now >= walker.nextPause then
		-- Stop for a chat with nobody in particular, then sometimes turn back.
		walker.pauseUntil = now + random:NextNumber(2, 6)
		walker.nextPause = walker.pauseUntil + random:NextNumber(8, 24)
		if random:NextNumber() < 0.4 then
			walker.direction = -walker.direction
		end
	end
	if now >= walker.pauseUntil then
		walker.angle += walker.direction * Config.Village.VillagerSpeed / walker.radius * dt
		walker.stride += Config.Village.VillagerSpeed * dt * 1.5
		swing = math.sin(walker.stride) * 0.6
	end
	local at =
		Vector3.new(math.cos(walker.angle) * walker.radius, walker.height, math.sin(walker.angle) * walker.radius)
	local ahead = Vector3.new(-math.sin(walker.angle), 0, math.cos(walker.angle)) * walker.direction
	Villager.pose(walker.villager, CFrame.lookAt(at, at + ahead), swing, 0, now + walker.radius)
end

local function addKeeper(spot: Instance, folder: Instance, random: Random)
	if not spot:IsA("BasePart") or keepers[spot] then
		return
	end
	local color = spot:GetAttribute("Color")
	keepers[spot] = {
		villager = Villager.new({
			Shirt = if typeof(color) == "Color3" then color else SHIRTS[1],
			Trousers = TROUSERS[1],
			Skin = SKINS[random:NextInteger(1, #SKINS)],
			Hair = HAIR[random:NextInteger(1, #HAIR)],
			Hat = false,
			Apron = true,
		}, folder),
		spot = spot.CFrame,
		wave = 0,
	}
end

local function removeKeeper(spot: Instance)
	local keeper = keepers[spot :: BasePart]
	if keeper then
		keeper.villager.model:Destroy()
		keepers[spot :: BasePart] = nil
	end
end

function VillageController.init()
	local folder = Instance.new("Folder")
	folder.Name = "Villagers"
	folder.Parent = Workspace
	local random = Random.new()
	makeWalkers(folder, random)

	for _, spot in CollectionService:GetTagged("KeeperSpot") do
		addKeeper(spot, folder, random)
	end
	CollectionService:GetInstanceAddedSignal("KeeperSpot"):Connect(function(spot)
		addKeeper(spot, folder, random)
	end)
	CollectionService:GetInstanceRemovedSignal("KeeperSpot"):Connect(removeKeeper)

	local posed = false
	RunService.Heartbeat:Connect(function(dt)
		local camera = Workspace.CurrentCamera
		if camera == nil then
			return
		end
		-- The village is in the middle of the world. Pose everyone once even if
		-- the camera starts far away, so nobody is left in a heap at the origin.
		if posed and camera.CFrame.Position.Magnitude > Config.Village.VillagerRange then
			return
		end
		posed = true
		local now = os.clock()
		for _, walker in walkers do
			stepWalker(walker, dt, now, random)
		end

		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local position = if root and root:IsA("BasePart") then root.Position else Vector3.yAxis * 1000
		for _, keeper in keepers do
			local near = (position - keeper.spot.Position).Magnitude < 28
			local goal = if near then 1 else 0
			keeper.wave += math.clamp(goal - keeper.wave, -dt * 3, dt * 3)
			Villager.pose(keeper.villager, keeper.spot, 0, keeper.wave, now)
		end

		for _, blades in CollectionService:GetTagged("WindmillBlades") do
			local hub = blades:GetAttribute("Hub")
			if blades:IsA("Model") and typeof(hub) == "CFrame" then
				blades:PivotTo(hub * CFrame.Angles(0, 0, math.rad(now * Config.Village.WindmillSpeed % 360)))
			end
		end
	end)
end

return VillageController
