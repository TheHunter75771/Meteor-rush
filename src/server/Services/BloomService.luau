--!strict
--[[
	BloomService: crystals that grow in the canyon for a few minutes.

	WorldEventService starts and stops it. A patch of open canyon is chosen (World/BloomPatch
	dresses it up), and crystals stand around it. Hold the button on one to gather it: it pays Coins,
	worth some seconds of your own refinery, and another grows somewhere else in
	the patch. Every player can gather Config.WorldEvents.Bloom.MaxEach of them, so
	a fast player can't take them all.

	The server places the crystals and checks the distance and the count. How they
	grow and burst is drawn by BloomController.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local MapService = require(script.Parent.MapService)
local RefineryService = require(script.Parent.RefineryService)
local BloomPatch = require(script.Parent.Parent.World.BloomPatch)
local EarthDecor = require(script.Parent.Parent.World.EarthDecor)
local EarthShape = require(script.Parent.Parent.World.EarthShape)

local BloomService = {}

local settings = Config.WorldEvents.Bloom
local CANYON = 225 -- degrees (see World/EarthShape)
local SPACING = 15 -- studs between crystals, at least
local ROOM = 4 -- studs of free ground around one
local random = Random.new()

type Crystal = { Model: Model, Ground: Vector3 }

local folder: Folder? = nil
local middle = Vector3.zero
local crystals: { Crystal } = {}
local gathered: { [number]: number } = {} -- by user id, so joining again doesn't reset it
local growAt: { number } = {} -- os.clock() at which the next crystals are due

-- Flat ground nothing stands on, and where no crater was dug.
local function isGood(x: number, z: number, room: number): boolean
	return EarthShape.regionAt(x, z) == "Canyon"
		and not MapService.isBlocked(Vector3.new(x, 0, z), room)
		and math.abs(MapService.groundAt(x, z).Y - EarthShape.heightAt(x, z)) < 2
end

local function findMiddle(): Vector3?
	for _ = 1, 400 do
		local angle = math.rad(CANYON + random:NextNumber(-38, 38))
		local distance = random:NextNumber(settings.Near, settings.Far)
		local x, z = math.cos(angle) * distance, math.sin(angle) * distance
		if isGood(x, z, 10) then
			local ground = MapService.groundAt(x, z)
			return ground
		end
	end
	return nil
end

local function findSpot(): Vector3?
	for _ = 1, 120 do
		local angle = random:NextNumber(0, math.pi * 2)
		local away = math.sqrt(random:NextNumber()) * settings.Reach
		local x, z = middle.X + math.cos(angle) * away, middle.Z + math.sin(angle) * away
		local apart = true
		for _, crystal in crystals do
			if ((crystal.Ground - Vector3.new(x, 0, z)) * Vector3.new(1, 0, 1)).Magnitude < SPACING then
				apart = false
				break
			end
		end
		if apart and away > 12 and isGood(x, z, ROOM) then
			local ground = MapService.groundAt(x, z)
			return ground
		end
	end
	return nil
end

local function remove(crystal: Crystal)
	local index = table.find(crystals, crystal)
	if index then
		table.remove(crystals, index)
	end
	crystal.Model:Destroy()
end

local function gather(player: Player, crystal: Crystal)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local data = DataService.getData(player)
	if data == nil or root == nil or not root:IsA("BasePart") or table.find(crystals, crystal) == nil then
		return
	end
	if (root.Position - crystal.Ground).Magnitude > settings.Range + 8 then
		return
	end
	local count = gathered[player.UserId] or 0
	if count >= settings.MaxEach then
		Remotes.get().Notify:FireClient(player, "Your pockets are full of crystals. Leave some for the others!", "info")
		return
	end
	count += 1
	gathered[player.UserId] = count
	crystal.Model:SetAttribute("Gathered", true)
	remove(crystal)
	table.insert(growAt, os.clock() + settings.RegrowTime)

	local coins = math.max(settings.MinCoins, RefineryService.incomeCoins(player, data, settings.Minutes))
	data.Coins += coins
	data.Stats.CoinsEarned += coins
	DataService.sync(player)
	Remotes.get().Notify:FireClient(player, `Crystal {count} of {settings.MaxEach}: +{coins} Coins`, "good", "None") -- the crystal rings
end

local function grow()
	local ground = findSpot()
	local parent = folder
	if ground == nil or parent == nil then
		return
	end
	local model = Instance.new("Model")
	model.Name = "BloomCrystal"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- it grows as one piece on the client
	EarthDecor.crystals(model, random, ground - Vector3.new(0, 0.3, 0), random:NextNumber(0.9, 1.25), true)

	local core = Instance.new("Part")
	core.Name = "Core"
	core.Anchored = true
	core.CanCollide = false
	core.CanQuery = false
	core.CanTouch = false
	core.Transparency = 1
	core.Size = Vector3.one
	core.CFrame = CFrame.new(ground + Vector3.new(0, 3, 0))
	core.Parent = model
	model.WorldPivot = CFrame.new(ground)

	local crystal: Crystal = { Model = model, Ground = ground }
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "BloomPrompt"
	prompt.ObjectText = "Bloom crystal"
	prompt.ActionText = "Gather"
	prompt.HoldDuration = settings.HoldTime
	prompt.MaxActivationDistance = settings.Range
	prompt.RequiresLineOfSight = false
	prompt.Parent = core
	prompt.Triggered:Connect(function(player)
		gather(player, crystal)
	end)
	table.insert(crystals, crystal)
	CollectionService:AddTag(model, "BloomCrystal")
	model.Parent = parent
end

-- Grows the first crystals. Returns the middle of the patch.
function BloomService.start(): Vector3?
	local spot = findMiddle()
	assert(spot, "no open ground in the canyon")
	middle = spot
	gathered = {}
	growAt = {}
	local new = Instance.new("Folder")
	new.Name = "CrystalBloom"
	BloomPatch.build(new, middle, settings.Reach, function(x, z)
		local ground = MapService.groundAt(x, z)
		return ground
	end, isGood)
	new.Parent = Workspace
	folder = new
	for i = 1, settings.Crystals do
		-- One after another, so they pop up all around you.
		table.insert(growAt, os.clock() + 1 + i * 0.4)
	end
	return middle
end

function BloomService.step(): boolean
	for i = #growAt, 1, -1 do
		if os.clock() >= growAt[i] then
			table.remove(growAt, i)
			grow()
		end
	end
	-- A meteor may have dug its crater right under one.
	for _, crystal in table.clone(crystals) do
		if MapService.groundAt(crystal.Ground.X, crystal.Ground.Z).Y < crystal.Ground.Y - 1.5 then
			remove(crystal)
			table.insert(growAt, os.clock() + settings.RegrowTime)
		end
	end
	return true
end

function BloomService.stop()
	for _, crystal in table.clone(crystals) do
		remove(crystal)
	end
	growAt = {}
	gathered = {}
	if folder then
		folder:Destroy()
		folder = nil
	end
end

return BloomService
