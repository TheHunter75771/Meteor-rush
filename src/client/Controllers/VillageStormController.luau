--!strict
--[[
	VillageStormController: the village boards itself up before a storm.

	Boards go over the windows (tag "NightWindow", inside the village) and sandbags
	along the shop counters and doors (tag "Sandbags"), one after another, and they
	come down again afterwards. When each one goes up is worked out from the clock
	(Shared.VillageStorm), so everybody sees the same thing.

	All of it is only for show: you walk straight through the sandbags and the
	shops stay open.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local VillageStorm = require(ReplicatedStorage.Shared.VillageStorm)
local NatureMeshes = require(script.Parent.Parent.NatureMeshes)

local VillageStormController = {}

local WOODS = {
	Color3.fromRGB(132, 100, 68),
	Color3.fromRGB(112, 84, 58),
	Color3.fromRGB(148, 116, 80),
}
local SACKS = {
	Color3.fromRGB(176, 154, 114),
	Color3.fromRGB(162, 140, 102),
	Color3.fromRGB(186, 166, 128),
}
local BAG_LENGTH = 2.2
local BAG_HEIGHT = 0.68

local folder: Folder
local hammer: Part
local knock: Sound
local built: { [BasePart]: Model } = {}

local function plain(parent: Instance, name: string, size: Vector3, cframe: CFrame): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Parent = parent
	return p
end

-- Rough boards nailed across the window, no two windows the same.
local function boardUp(parent: Instance, window: BasePart, random: Random)
	local width, height = window.Size.X, window.Size.Y
	local count = math.clamp(math.round(height / 1.25), 2, 4)
	for i = 1, count + 1 do
		local cross = i > count -- the last one goes over the others at a slant
		local length = width + random:NextNumber(0.9, 1.7)
		local up = if cross then 0 else ((i - 0.5) / count - 0.5) * height + random:NextNumber(-0.12, 0.12)
		local tilt = if cross
			then math.atan2(height, width) * (if random:NextNumber() < 0.5 then 1 else -1) * 0.8
			else math.rad(random:NextNumber(-6, 6))
		local at = window.CFrame
			* CFrame.new(random:NextNumber(-0.2, 0.2), up, if cross then -1.14 else -0.98)
			* CFrame.Angles(0, 0, tilt)
		local color = WOODS[random:NextInteger(1, #WOODS)]
		local piece = "Board" .. random:NextInteger(1, 2)
		local board = NatureMeshes.place(parent, piece, at, 1, color, Enum.Material.Wood)
		if board then
			-- The mesh is 6 studs long. Turned or not, its long side stays its X.
			board.Size *= Vector3.new(length / 6, 1, 1)
		else
			board = plain(parent, piece, Vector3.new(length, 0.8, 0.18), at)
			board.Color = color
			board.Material = Enum.Material.WoodPlanks
		end
	end
end

-- A low wall of sandbags along the front (-Z) of a counter or doorstep.
local function pileUp(parent: Instance, front: BasePart, random: Random)
	local rows = if front.Size.Y > 2 then 3 else 2
	local edge = front.CFrame * CFrame.new(0, 0, -front.Size.Z / 2 - 0.85)
	-- What it stands on: a shop floor, the street or the grass.
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { folder, front }
	params.RespectCanCollide = true
	local hit = Workspace:Raycast(edge.Position + Vector3.yAxis * front.Size.Y / 2, Vector3.new(0, -8, 0), params)
	local floor = if hit then hit.Position.Y else front.Position.Y - front.Size.Y / 2
	local base = edge + Vector3.yAxis * (floor - edge.Position.Y)
	local count = math.max(2, math.floor(front.Size.X / BAG_LENGTH))
	for row = 0, rows - 1 do
		-- Each row is one bag shorter, lying over the gaps of the one below.
		for i = 1, count - row do
			local along = (i - (count - row + 1) / 2) * BAG_LENGTH
			local at = base
				* CFrame.new(along, row * BAG_HEIGHT, random:NextNumber(-0.14, 0.14) + row * 0.12)
				* CFrame.Angles(0, math.rad(random:NextNumber(-8, 8)), math.rad(random:NextNumber(-3, 3)))
			local color = SACKS[random:NextInteger(1, #SACKS)]
			local piece = "Sandbag" .. random:NextInteger(1, 2)
			if NatureMeshes.place(parent, piece, at, 1, color, Enum.Material.Fabric) == nil then
				local bag = plain(parent, piece, Vector3.new(2.35, 0.85, 1.3), at * CFrame.new(0, 0.4, 0))
				bag.Color = color
				bag.Material = Enum.Material.Fabric
				local round = Instance.new("SpecialMesh")
				round.MeshType = Enum.MeshType.Sphere
				round.Parent = bag
			end
		end
	end
end

local function putUp(spot: BasePart, isWindow: boolean, quietly: boolean)
	local at = spot.Position
	local random = Random.new(math.floor(at.X * 13 + at.Y * 7 + at.Z * 31))
	local model = Instance.new("Model")
	model.Name = if isWindow then "BoardedWindow" else "SandbagWall"
	if isWindow then
		boardUp(model, spot, random)
	else
		pileUp(model, spot, random)
	end
	model.Parent = folder
	built[spot] = model
	if quietly then
		return
	end
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") then
			-- Boards are pushed against the wall, bags dropped into place.
			local home = p.CFrame
			p.CFrame = if isWindow then home + spot.CFrame.LookVector * 1.5 else home + Vector3.yAxis * 2.5
			TweenService
				:Create(p, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = home })
				:Play()
		end
	end
	hammer.Position = at
	knock.PlaybackSpeed = if isWindow then 1.5 + math.random() * 0.3 else 0.7
	knock:Play()
end

local function inVillage(p: BasePart): boolean
	return (p.Position * Vector3.new(1, 0, 1)).Magnitude < Config.Map.VillageRadius
end

local function update(quietly: boolean)
	for spot, model in built do
		if spot.Parent == nil or not VillageStorm.isBoarded(spot.Position) then
			model:Destroy()
			built[spot] = nil
		end
	end
	if VillageStorm.state() == "Calm" then
		return
	end
	for _, tag in { "NightWindow", "Sandbags" } do
		for _, spot in CollectionService:GetTagged(tag) do
			if
				spot:IsA("BasePart")
				and built[spot] == nil
				and inVillage(spot)
				and VillageStorm.isBoarded(spot.Position)
			then
				putUp(spot, tag == "NightWindow", quietly)
			end
		end
	end
end

function VillageStormController.init()
	if Config.Map.World ~= "Earth" then
		return
	end
	folder = Instance.new("Folder")
	folder.Name = "VillageStorm"
	folder.Parent = Workspace
	hammer = plain(folder, "Hammer", Vector3.one, CFrame.identity)
	hammer.Transparency = 1
	knock = Instance.new("Sound")
	knock.SoundId = Config.Sounds.BuildClank
	knock.Volume = 0.35
	knock.RollOffMinDistance = 12
	knock.RollOffMaxDistance = 130
	knock.Parent = hammer

	task.spawn(function()
		-- Whoever joins in the middle of it finds the work already done.
		update(true)
		while true do
			task.wait(if VillageStorm.state() == "Calm" and next(built) == nil then 1 else 0.25)
			update(false)
		end
	end)
end

return VillageStormController
