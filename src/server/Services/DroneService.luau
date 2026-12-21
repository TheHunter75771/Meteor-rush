--!strict
--[[
	DroneService: the mining drones players get from rebirths.

	Each drone flies to a landed meteor near its owner's base, drills it for a
	while and flies home. It pays when it gets back: Config.Drones.Share of what
	the refinery earns at full speed, for all the time since it last paid. So a
	drone earns the same however far it flew, or if there was no meteor at all.

	Drones never take Health from a meteor, because full servers already run short
	of them. They pay Coins and not ore, because the refinery is usually busy.

	How many drones a player has follows from data.Rebirths, so nothing about them
	is saved. There are no remotes: players can't ask for anything here.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Drones = require(ReplicatedStorage.Shared.Drones)
local Layout = require(ReplicatedStorage.Shared.RefineryLayout)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local MeteorService = require(script.Parent.MeteorService)
local PlotService = require(script.Parent.PlotService)
local QuestService = require(script.Parent.QuestService)
local RefineryService = require(script.Parent.RefineryService)

local DroneService = {}

local STEP_TIME = 0.25 -- seconds between checks

type Drone = {
	Marker: Configuration, -- what the players' devices read
	Dock: Vector3,
	Trip: Drones.Trip,
	MeteorId: string?,
	LeftAt: number, -- when it last left the dock
	PaidAt: number, -- when it last paid
}

local fleets: { [Player]: { Drone } } = {}
local remainder: { [Player]: number } = {} -- fractions of a Coin not paid out yet
local folder: Folder
local random = Random.new()

local function droneCount(data: DataService.PlayerData): number
	if RunService:IsStudio() and Config.Drones.StudioCount > 0 then
		return math.min(Config.Drones.StudioCount, Config.Drones.MaxCount)
	end
	-- Read this way because saves have no Rebirths number until rebirths are in the game.
	local rebirths = (data :: any).Rebirths
	return Drones.count(if typeof(rebirths) == "number" then rebirths else 0)
end

-- Drones wait in a row above the back door, where their owner spawns.
local function dockPosition(plot: Model, index: number): Vector3?
	local floor = plot:FindFirstChild("Floor")
	if floor == nil or not floor:IsA("BasePart") then
		return nil
	end
	local dock = Config.Drones.Dock
	local across = (index - (Config.Drones.MaxCount + 1) / 2) * dock.Spacing
	return (Layout.base(floor) * CFrame.new(across, dock.Height, Layout.BackZ + dock.Out)).Position
end

local function startTrip(drone: Drone, phase: Drones.Phase, from: Vector3, to: Vector3, duration: number)
	local now = Workspace:GetServerTimeNow()
	drone.Trip = { Phase = phase, From = from, To = to, StartedAt = now, Duration = duration }
	local marker = drone.Marker
	marker:SetAttribute("Phase", phase)
	marker:SetAttribute("From", from)
	marker:SetAttribute("To", to)
	marker:SetAttribute("StartedAt", now)
	marker:SetAttribute("Duration", duration)
end

local function addDrone(player: Player, index: number, dock: Vector3): Drone
	local marker = Instance.new("Configuration")
	marker.Name = `{player.UserId}_{index}`
	marker:SetAttribute("Owner", player.UserId)
	marker:SetAttribute("Index", index)
	local now = os.clock()
	local drone: Drone = {
		Marker = marker,
		Dock = dock,
		Trip = { Phase = "Dock", From = dock, To = dock, StartedAt = 0, Duration = 0 },
		MeteorId = nil,
		LeftAt = now,
		PaidAt = now,
	}
	-- They leave one after the other, not all at once.
	startTrip(drone, "Dock", dock, dock, Config.Drones.DockTime * index)
	marker.Parent = folder
	return drone
end

-- One of the few closest meteors that this player's other drones aren't on.
local function pickMeteor(fleet: { Drone }, drone: Drone, from: Vector3): MeteorService.Meteor?
	local taken: { [string]: boolean } = {}
	for _, other in fleet do
		if other ~= drone and other.MeteorId then
			taken[other.MeteorId] = true
		end
	end
	local free: { MeteorService.Meteor } = {}
	for _, meteor in MeteorService.forDrones() do
		if not taken[meteor.Id] then
			table.insert(free, meteor)
		end
	end
	if #free == 0 then
		return nil
	end
	table.sort(free, function(a: MeteorService.Meteor, b: MeteorService.Meteor)
		return (a.Landing - from).Magnitude < (b.Landing - from).Magnitude
	end)
	return free[random:NextInteger(1, math.min(#free, Config.Drones.PickFrom))]
end

local function flyToMeteor(drone: Drone, meteor: MeteorService.Meteor, from: Vector3)
	-- Beside the meteor and a little above it, on a random side so that drones of
	-- different players don't sit inside each other.
	local angle = random:NextNumber(0, math.pi * 2)
	local side = Vector3.new(math.cos(angle), 0, math.sin(angle)) * (meteor.Radius + Config.Drones.HoverSide)
	local to = meteor.Landing + side + Vector3.new(0, meteor.Radius + Config.Drones.HoverHeight, 0)
	drone.MeteorId = meteor.Id
	drone.Marker:SetAttribute("Aim", meteor.Landing)
	startTrip(drone, "Out", from, to, Drones.flightTime(from, to))
end

local function flyHome(drone: Drone, from: Vector3)
	drone.MeteorId = nil
	startTrip(drone, "Back", from, drone.Dock, Drones.flightTime(from, drone.Dock))
end

-- Adds the Coins a drone has earned since it last paid.
local function pay(player: Player, data: DataService.PlayerData, drone: Drone)
	local now = os.clock()
	local seconds = now - drone.PaidAt
	drone.PaidAt = now
	local boost = if data.BoostLeft > 0 then Config.ProductRules.BoostMultiplier else 1
	local owed = RefineryService.coinsPerSecond(player, data) * Config.Drones.Share * seconds * boost
		+ (remainder[player] or 0)
	local coins = math.floor(owed + 1e-6)
	remainder[player] = math.max(0, owed - coins)
	if coins > 0 then
		data.Coins += coins
		data.Stats.CoinsEarned += coins
		QuestService.count(data, "Earn", coins)
	end
end

local function stepDrone(player: Player, data: DataService.PlayerData, fleet: { Drone }, drone: Drone): boolean
	local now = Workspace:GetServerTimeNow()
	local trip = drone.Trip
	local over = now >= trip.StartedAt + trip.Duration

	if trip.Phase == "Out" or trip.Phase == "Drill" then
		local gone = drone.MeteorId == nil or MeteorService.get(drone.MeteorId) == nil
		if gone then
			-- Somebody broke it, or it faded. Try another, unless it has been out for long.
			local here = Drones.position(trip, now)
			local another = if os.clock() - drone.LeftAt < Config.Drones.MaxTripTime
				then pickMeteor(fleet, drone, here)
				else nil
			if another then
				flyToMeteor(drone, another, here)
			else
				flyHome(drone, here)
			end
		elseif over and trip.Phase == "Out" then
			startTrip(drone, "Drill", trip.To, trip.To, Config.Drones.DrillTime)
		elseif over then
			flyHome(drone, trip.To)
		end
		return false
	end

	if not over then
		return false
	end
	if trip.Phase == "Back" then
		pay(player, data, drone)
		startTrip(drone, "Dock", drone.Dock, drone.Dock, Config.Drones.DockTime)
		return true
	end
	-- Rested at the dock: off to the next meteor.
	local meteor = pickMeteor(fleet, drone, drone.Dock)
	if meteor then
		drone.LeftAt = os.clock()
		flyToMeteor(drone, meteor, drone.Dock)
		return false
	end
	-- Nothing to mine. It still earns while it waits.
	pay(player, data, drone)
	startTrip(drone, "Dock", drone.Dock, drone.Dock, Config.Drones.WaitTime)
	return true
end

local function stepPlayer(player: Player, data: DataService.PlayerData, plot: Model)
	local fleet = fleets[player]
	local isNew = fleet == nil
	if fleet == nil then
		fleet = {}
		fleets[player] = fleet
	end
	local wanted = droneCount(data)
	if #fleet < wanted then
		for index = #fleet + 1, wanted do
			local dock = dockPosition(plot, index)
			if dock then
				table.insert(fleet, addDrone(player, index, dock))
			end
		end
		-- Only when they were just earned, not every time a player joins.
		if not isNew then
			local text = if #fleet == 1
				then "Your first mining drone! It mines meteors and earns Coins by itself."
				else `New mining drone! You now have {#fleet}.`
			Remotes.get().Notify:FireClient(player, text, "good")
		end
	end
	while #fleet > wanted do
		(table.remove(fleet) :: Drone).Marker:Destroy()
	end

	local paid = false
	for _, drone in fleet do
		paid = stepDrone(player, data, fleet, drone) or paid
	end
	if paid then
		DataService.sync(player)
	end
end

function DroneService.init()
	folder = Instance.new("Folder")
	folder.Name = Drones.FOLDER
	folder.Parent = Workspace

	-- A drone that is still out pays for its time before the save closes.
	DataService.onLeaving(function(player, data)
		for _, drone in fleets[player] or {} do
			pay(player, data, drone)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		-- Deferred, so the last payment above has always been made first.
		task.defer(function()
			for _, drone in fleets[player] or {} do
				drone.Marker:Destroy()
			end
			fleets[player] = nil
			remainder[player] = nil
		end)
	end)

	local waited = 0
	RunService.Heartbeat:Connect(function(dt)
		waited += dt
		if waited < STEP_TIME then
			return
		end
		waited = 0
		for _, player in Players:GetPlayers() do
			local data = DataService.getData(player)
			local plot = PlotService.getPlot(player)
			if data and plot then
				stepPlayer(player, data, plot)
			end
		end
	end)
end

return DroneService
