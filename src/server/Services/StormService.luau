--!strict
--[[
	StormService: what the weather does to the land. The numbers are in Config.Weather.

	- Heavy rain, flood water and lightning turn meteors that are still hot into
	  obsidian (see MeteorService.harden).
	- Lightning strikes trees, lamps and meteors near players. It never lands close
	  to anyone, and it does no damage. A struck tree burns for a moment and stays
	  black for a while; the ground is scorched.
	- The village boards itself up when a storm is on its way (Shared.VillageStorm).

	SkyService runs the weather itself. Nothing here touches player data.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Flood = require(ReplicatedStorage.Shared.Flood)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local MapService = require(script.Parent.MapService)
local MeteorService = require(script.Parent.MeteorService)
local NatureKit = require(script.Parent.Parent.World.NatureKit)

local StormService = {}

local settings = Config.Weather
local strikes = settings.Strikes
local random = Random.new()
local folder: Folder

local function amount(name: string): number
	local value = Workspace:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

-- Where every living player stands.
local function playerSpots(): { Vector3 }
	local spots = {}
	for _, player in Players:GetPlayers() do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			table.insert(spots, root.Position)
		end
	end
	return spots
end

-- Flat distance from a spot to the nearest player.
local function nearestPlayer(spot: Vector3, players: { Vector3 }): number
	local best = math.huge
	for _, player in players do
		best = math.min(best, ((player - spot) * Vector3.new(1, 0, 1)).Magnitude)
	end
	return best
end

-- Obsidian ------------------------------------------------------------------------------

-- Each meteor gets one chance. Weak, so the ones that are gone are forgotten.
local decided: { [MeteorService.Meteor]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function coolMeteors()
	local pouring = amount("RainAmount") >= settings.Obsidian.MinRain
	for _, meteor in MeteorService.hotMeteors() do
		local drowned = Flood.depth(meteor.Landing.Y) > meteor.Radius * 0.6
		if (pouring or drowned) and not decided[meteor] then
			decided[meteor] = true
			if random:NextNumber() < settings.Obsidian.RainChance then
				task.delay(random:NextNumber(2, 14), function()
					-- It may have been mined, or be somebody's last one, by now.
					if MeteorService.get(meteor.Id) and meteor.Health == meteor.MaxHealth then
						MeteorService.harden(meteor)
					end
				end)
			end
		end
	end
end

-- Lightning -------------------------------------------------------------------------------

-- A flame that dies down by itself.
local function burn(parent: BasePart, size: number, seconds: number)
	local fire = Instance.new("Fire")
	fire.Size = size
	fire.Heat = 10
	fire.Color = Color3.fromRGB(236, 139, 70)
	fire.SecondaryColor = Color3.fromRGB(120, 60, 40)
	fire.Parent = parent
	TweenService:Create(fire, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = 2 })
		:Play()
	task.delay(seconds, function()
		fire.Enabled = false
		task.wait(3)
		fire:Destroy()
	end)
end

local function scorch(ground: Vector3, size: number): BasePart
	local _, normal = MapService.groundAt(ground.X, ground.Z)
	local up = normal or Vector3.yAxis
	local side = up:Cross(Vector3.zAxis).Unit
	local at = CFrame.fromMatrix(ground + up * 0.04, side, up) * CFrame.Angles(0, random:NextNumber(0, 6.28), 0)
	local color, material = Color3.fromRGB(24, 20, 18), Enum.Material.Basalt
	-- The ragged outline of a puddle, in soot. Without the meshes: a plain round patch.
	local scale = Vector3.new(size / 7, 1, size / 7)
	local placed = NatureKit.place(folder, "Puddle" .. random:NextInteger(1, 3), at, scale, color, material)
	local patch: BasePart
	if placed then
		patch = placed
	else
		local round = Instance.new("Part")
		round.Shape = Enum.PartType.Cylinder
		round.Size = Vector3.new(0.12, size, size)
		round.CFrame = CFrame.fromMatrix(ground + up * 0.04, up, side)
		round.Color = color
		round.Material = material
		patch = round
	end
	patch.Name = "Scorch"
	patch.Transparency = 0.25
	patch.Anchored = true
	patch.CanCollide = false
	patch.CanQuery = false
	patch.CanTouch = false
	patch.CastShadow = false
	patch.Parent = folder
	task.delay(strikes.ScorchTime, function()
		TweenService:Create(patch, TweenInfo.new(6), { Transparency = 1 }):Play()
		task.wait(6)
		patch:Destroy()
	end)
	return patch
end

local function charTree(tree: Instance, trunk: BasePart)
	tree:SetAttribute("Struck", true)
	burn(trunk, 9, strikes.BurnTime)
	local before: { [BasePart]: Color3 } = {}
	for _, part in tree:GetDescendants() do
		if part:IsA("BasePart") then
			before[part] = part.Color
			local black = part.Color:Lerp(Color3.fromRGB(22, 18, 16), 0.8)
			TweenService:Create(part, TweenInfo.new(4), { Color = black }):Play()
		end
	end
	-- New leaves grow back in the end.
	task.delay(strikes.CharTime, function()
		for part, color in before do
			if part.Parent then
				TweenService:Create(part, TweenInfo.new(8), { Color = color }):Play()
			end
		end
		tree:SetAttribute("Struck", nil)
	end)
end

type Target = { Spot: Vector3, Top: Vector3, Hit: () -> () }

local function meteorTarget(players: { Vector3 }): Target?
	for _, meteor in MeteorService.hotMeteors() do
		local spot = meteor.Landing
		local away = nearestPlayer(spot, players)
		if away > strikes.SafeDistance and away < strikes.Range then
			return {
				Spot = spot,
				Top = spot + Vector3.yAxis * meteor.Radius,
				Hit = function()
					MeteorService.harden(meteor)
				end,
			}
		end
	end
	return nil
end

-- Lightning looks for tall things: mostly trees, now and then a lamp post.
local function tallTarget(players: { Vector3 }): Target?
	local tag = if random:NextNumber() < 0.85 then "SwayTree" else "NightLamp"
	local tall = CollectionService:GetTagged(tag)
	for _ = 1, 40 do
		if #tall == 0 then
			return nil
		end
		local item = tall[random:NextInteger(1, #tall)]
		local part = if item:IsA("BasePart") then item else item:FindFirstChild("Trunk")
		if part == nil or not part:IsA("BasePart") or item:GetAttribute("Struck") then
			continue
		end
		local away = nearestPlayer(part.Position, players)
		if away <= strikes.SafeDistance or away >= strikes.Range then
			continue
		end
		local height = if item:IsA("Model") then item:GetExtentsSize().Y else part.Size.Y
		return {
			Spot = part.Position,
			Top = part.Position + Vector3.yAxis * height * 0.45,
			Hit = function()
				if tag == "SwayTree" then
					charTree(item, part)
				end
			end,
		}
	end
	return nil
end

local function strike()
	local players = playerSpots()
	if #players == 0 then
		return
	end
	local target = if random:NextNumber() < strikes.MeteorChance then meteorTarget(players) else nil
	target = target or tallTarget(players)
	if target == nil then
		return
	end
	Remotes.get().LightningStrike:FireAllClients(target.Top, random:NextInteger(1, 100000))
	target.Hit()
	local ground = MapService.groundAt(target.Spot.X, target.Spot.Z)
	if Flood.depth(ground.Y) <= 0 then
		local patch = scorch(ground, random:NextNumber(7, 11))
		burn(patch, 5, strikes.BurnTime * 0.5)
	end
end

-- The village --------------------------------------------------------------------------------

local function setVillage(state: string)
	Workspace:SetAttribute("VillageStormAt", Workspace:GetServerTimeNow())
	Workspace:SetAttribute("VillageStorm", state)
end

local function updateVillage(storm: boolean)
	local state = Workspace:GetAttribute("VillageStorm")
	local began = Workspace:GetAttribute("VillageStormAt")
	local passed = Workspace:GetServerTimeNow() - (if typeof(began) == "number" then began else 0)
	-- Water at the doorstep counts as well, even without thunder.
	local danger = storm or Flood.level() > -0.3
	if state == "Calm" and danger then
		setVillage("Boarding")
		Remotes.get().Notify:FireAllClients("A storm is coming! The village is boarding up.", "info")
	elseif state == "Boarding" and passed > settings.VillagePrepTime then
		setVillage("Boarded")
	elseif state == "Boarded" and not danger and amount("RainAmount") < 0.3 then
		setVillage("Clearing")
	elseif state == "Clearing" and passed > settings.VillagePrepTime then
		setVillage("Calm")
	end
end

function StormService.init()
	if Config.Map.World ~= "Earth" then
		return
	end
	folder = Instance.new("Folder")
	folder.Name = "StormMarks"
	folder.Parent = Workspace
	Workspace:SetAttribute("VillageStormAt", 0)
	Workspace:SetAttribute("VillageStorm", "Calm")

	task.spawn(function()
		local nextStrike = 8
		while true do
			local dt = task.wait(1)
			local storm = Workspace:GetAttribute("Storm") == true
			coolMeteors()
			updateVillage(storm)
			if storm and strikes.Every > 0 and amount("RainAmount") > 0.8 then
				nextStrike -= dt
				if nextStrike <= 0 then
					nextStrike = strikes.Every * random:NextNumber(0.5, 1.6)
					strike()
				end
			end
		end
	end)
end

return StormService
