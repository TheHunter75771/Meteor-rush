--!strict
--[[
	DroneService: the mining drones players buy once their rebirths unlock them.

	Each drone flies to a landed meteor near its owner's base, drills it for a while,
	brings the ore to the hopper, drops it in and flies home to its landing pad. One
	drone at a time uses the hopper. It pays when the ore is in: Config.Drones.Share of what
	the refinery earns at full speed, for all the time since it last paid. So a
	drone earns the same however far it flew, or if there was no meteor at all.

	Drones never take Health from a meteor, because full servers already run short
	of them. They pay Coins and not ore, because the refinery is usually busy.

	Saved are how many a player bought (data.DronesOwned) and their upgrades
	(data.DroneLevels). Both stay through rebirths.

	- Drones are bought by standing on the button beside your own plot. It is
	  there when data.Rebirths allows one more drone (Drones.buyPrice). One step buys one.
	- UpgradeDrones (RemoteFunction): the client asks for the next level of an upgrade
	  and says which level it thinks the player has, so a double tap can't buy two. The
	  server checks they stand at their own Drone Bay, have a drone and can pay.
	- Better drills raise the share, scanners bring a star haul that pays more every so many trips,
	  and batteries add to offline earnings (see OfflineService).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local DroneShape = require(ReplicatedStorage.Shared.DroneShape)
local Drones = require(ReplicatedStorage.Shared.Drones)
local Film = require(ReplicatedStorage.Shared.Film)
local Layout = require(ReplicatedStorage.Shared.RefineryLayout)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local MapService = require(script.Parent.MapService)
local MeteorService = require(script.Parent.MeteorService)
local PlotService = require(script.Parent.PlotService)
local QuestService = require(script.Parent.QuestService)
local RefineryService = require(script.Parent.RefineryService)
local StationService = require(script.Parent.StationService)
local StepOn = require(script.Parent.StepOn)
local DroneBay = require(script.Parent.Parent.World.DroneBay)
local DroneKit = require(script.Parent.Parent.World.DroneKit)

local DroneService = {}

local STATION = "DroneBay"
local TESTING = Config.Drones.StudioFree and RunService:IsStudio()
local STEP_TIME = 0.25 -- seconds between checks
local BUY_TIME = 0.12 -- seconds between looks at who stands on a button

-- Where one drone goes at its own plot.
type Route = {
	Dock: CFrame,
	Door: Vector3, -- behind the back gate, in its own lane
	Hopper: Vector3, -- above the hopper's edge
	OreEnd: Vector3, -- where the ore ends up, in the hopper
	Corner: Vector3,
}

type Drone = {
	Marker: Configuration, -- what the players' devices read
	Dock: Vector3,
	Ahead: Vector3, -- what it looks at while it lands and rests
	Route: Route,
	Trip: Drones.Trip,
	MeteorId: string?,
	StarHaul: boolean, -- it is carrying one home
	LeftAt: number, -- when it last left the dock
	PaidAt: number, -- when it last paid
}

local fleets: { [Player]: { Drone } } = {}
local sinceStar: { [Player]: number } = {} -- trips by all of a player's drones since the last star haul
local remainder: { [Player]: number } = {} -- fractions of a Coin not paid out yet
local testLevels: { [Player]: Drones.Levels } = {} -- free upgrades in Studio; never saved
local testOwned: { [Player]: number } = {} -- free drones in Studio; never saved
local unlocked: { [Player]: number } = {} -- drones their rebirths allowed when last checked
local standing: { [Player]: number } = {} -- the drone whose button they are on, so one step buys one
local folder: Folder
local random = Random.new()

-- True while Config.Drones.StudioCount sets how many drones everyone has.
local function isLent(): boolean
	return RunService:IsStudio() and Config.Drones.StudioCount > 0
end

local function droneCount(player: Player, data: DataService.PlayerData): number
	if isLent() then
		return math.min(Config.Drones.StudioCount, Config.Drones.MaxCount)
	end
	return testOwned[player] or data.DronesOwned
end

-- What the player pays for the next drone, or nil when none is for sale to them.
local function nextPrice(player: Player, data: DataService.PlayerData): number?
	if isLent() then
		return nil
	end
	local price = Drones.buyPrice(droneCount(player, data), data.Rebirths)
	return if price and TESTING then 0 else price
end

local function levelsOf(player: Player, data: DataService.PlayerData): Drones.Levels
	return testLevels[player] or data.DroneLevels
end

-- What the owner's upgrades and skin look like, for everyone's device.
local function dress(marker: Configuration, data: DataService.PlayerData, levels: Drones.Levels)
	for _, id in Drones.UpgradeIds do
		marker:SetAttribute(id, Drones.levelOf(levels, id))
	end
	marker:SetAttribute("Skin", data.Cosmetics.Worn.Drone)
end

-- A drone rests standing on its own landing pad, with its nose away from the warehouse.
local function routeOf(plot: Model, index: number): Route?
	local floor = plot:FindFirstChild("Floor")
	if floor == nil or not floor:IsA("BasePart") then
		return nil
	end
	local height = Layout.DronePadTop - DroneShape.Feet * Config.Drones.Size
	local base, most = Layout.base(floor), Config.Drones.MaxCount
	return {
		Dock = base * Layout.dronePad(index, most) * CFrame.new(0, height, 0),
		Door = base * Layout.droneDoor(index, most),
		Hopper = base * Layout.DroneDrop,
		OreEnd = base * Layout.DroneOreEnd,
		Corner = base * Layout.DroneCorner,
	}
end

local function startTrip(drone: Drone, phase: Drones.Phase, from: Vector3, to: Vector3, duration: number, via: Vector3?)
	local now = Workspace:GetServerTimeNow()
	drone.Trip = { Phase = phase, From = from, To = to, StartedAt = now, Duration = duration, Via = via }
	local marker = drone.Marker
	marker:SetAttribute("Phase", phase)
	marker:SetAttribute("Via", via)
	marker:SetAttribute("From", from)
	marker:SetAttribute("To", to)
	marker:SetAttribute("StartedAt", now)
	marker:SetAttribute("Duration", duration)
end

local function addDrone(player: Player, data: DataService.PlayerData, index: number, route: Route): Drone
	local frame = route.Dock
	local dock = frame.Position
	local marker = Instance.new("Configuration")
	marker.Name = `{player.UserId}_{index}`
	marker:SetAttribute("Owner", player.UserId)
	marker:SetAttribute("Index", index)
	marker:SetAttribute("Aim", dock + frame.LookVector * 20)
	dress(marker, data, levelsOf(player, data))
	local now = os.clock()
	local drone: Drone = {
		Marker = marker,
		Dock = dock,
		Ahead = dock + frame.LookVector * 20,
		Route = route,
		Trip = { Phase = "Dock", From = dock, To = dock, StartedAt = 0, Duration = 0 },
		MeteorId = nil,
		StarHaul = false,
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

-- Off to the back door with ore, or straight to its landing pad with nothing.
local function flyHome(drone: Drone, from: Vector3, hasOre: boolean, starHaul: boolean)
	drone.MeteorId = nil
	drone.StarHaul = starHaul
	drone.Marker:SetAttribute("StarHaul", starHaul)
	if hasOre then
		local door = drone.Route.Door
		drone.Marker:SetAttribute("Aim", drone.Route.OreEnd)
		startTrip(drone, "Back", from, door, Drones.flightTime(from, door))
	else
		drone.Marker:SetAttribute("Aim", drone.Ahead)
		startTrip(drone, "Return", from, drone.Dock, Drones.flightTime(from, drone.Dock))
	end
end

local function isHopperFree(fleet: { Drone }): boolean
	for _, other in fleet do
		local phase = other.Trip.Phase
		if phase == "In" or phase == "Drop" or phase == "Leave" then
			return false
		end
	end
	return true
end

-- Adds the Coins a drone has earned since it last paid.
local function pay(player: Player, data: DataService.PlayerData, drone: Drone)
	local now = os.clock()
	local seconds = now - drone.PaidAt
	drone.PaidAt = now
	if Film.isOn() then
		return -- the trailer mode lends you drones; they don't pay
	end
	local boost = if data.BoostLeft > 0 then Config.ProductRules.BoostMultiplier else 1
	local haul = if drone.StarHaul then Config.Drones.StarHaul else 1
	drone.StarHaul = false
	local share = Drones.share(levelsOf(player, data))
	local owed = RefineryService.coinsPerSecond(player, data) * share * seconds * haul * boost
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
				flyHome(drone, here, false, false)
			end
		elseif over and trip.Phase == "Out" then
			startTrip(drone, "Drill", trip.To, trip.To, Config.Drones.DrillTime)
		elseif over then
			-- It finished drilling. Every so many trips, that is a star haul.
			local every = Drones.starEvery(levelsOf(player, data))
			local trips = (sinceStar[player] or 0) + 1
			local star = every ~= nil and trips >= every
			sinceStar[player] = if star then 0 else trips
			flyHome(drone, trip.To, true, star)
		end
		return false
	end

	if not over then
		return false
	end
	local route = drone.Route
	local indoors = (route.Door - route.Hopper).Magnitude / Config.Drones.HopperSpeed
	if trip.Phase == "Back" then
		if isHopperFree(fleet) then
			startTrip(drone, "In", route.Door, route.Hopper, indoors)
		end
		return false
	elseif trip.Phase == "In" then
		startTrip(drone, "Drop", route.Hopper, route.Hopper, Config.Drones.DropTime)
		return false
	elseif trip.Phase == "Drop" then
		pay(player, data, drone)
		startTrip(drone, "Leave", route.Hopper, route.Door, indoors)
		return true
	elseif trip.Phase == "Leave" then
		drone.Marker:SetAttribute("Aim", drone.Ahead)
		startTrip(drone, "Home", route.Door, drone.Dock, Config.Drones.HomeTime, route.Corner)
		return false
	elseif trip.Phase == "Home" then
		startTrip(drone, "Dock", drone.Dock, drone.Dock, Config.Drones.DockTime)
		return false
	elseif trip.Phase == "Return" then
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

local function showBay(player: Player, data: DataService.PlayerData, fresh: boolean?)
	local plot = PlotService.getPlot(player)
	if plot then
		DroneBay.show(plot, droneCount(player, data), levelsOf(player, data), nextPrice(player, data), fresh)
	end
end

local function stepPlayer(player: Player, data: DataService.PlayerData, plot: Model)
	local fleet = fleets[player]
	local isNew = fleet == nil -- the plot has only just become theirs
	if fleet == nil then
		fleet = {}
		fleets[player] = fleet
	end
	local wanted = droneCount(player, data)
	if isNew or #fleet ~= wanted then
		showBay(player, data) -- the landing pads come before the drones
	end
	for index = #fleet + 1, wanted do
		local route = routeOf(plot, index)
		if route then
			table.insert(fleet, addDrone(player, data, index, route))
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

-- Sells the next drone to a player who stands on its button.
local function buyDrone(player: Player, data: DataService.PlayerData, price: number): (boolean, string)
	if data.Coins < price then
		return false, `You need {price - data.Coins} more Coins.`
	end
	local count = droneCount(player, data) + 1
	if TESTING then
		testOwned[player] = count
	else
		data.Coins -= price
		data.DronesOwned = count
	end
	showBay(player, data, true)
	DataService.sync(player)
	return true,
		if count == 1
			then "Your first mining drone! Upgrade it at the board behind its landing pad."
			else `New mining drone! You now have {count}.`
end

local function checkButton(player: Player, data: DataService.PlayerData, plot: Model)
	local button = DroneBay.button(plot)
	local price = nextPrice(player, data)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if
		button == nil
		or price == nil
		or root == nil
		or not root:IsA("BasePart")
		or humanoid == nil
		or humanoid.Health <= 0
		or not StepOn.isOn(button, root.Position)
	then
		standing[player] = nil
		return
	end
	local index = droneCount(player, data) + 1
	if standing[player] ~= index then
		standing[player] = index
		local ok, message = buyDrone(player, data, price)
		Remotes.get().Notify:FireClient(player, message, if ok then "good" else "bad", if ok then "Buy" else nil)
	end
end

-- Tells a player when a rebirth has just put a drone up for sale, but not when they join.
local function announce(player: Player, data: DataService.PlayerData)
	local allowed = Drones.allowed(data.Rebirths)
	local before = unlocked[player]
	unlocked[player] = allowed
	if before and allowed > before and nextPrice(player, data) then
		Remotes.get().Notify
			:FireClient(player, "A mining drone is for sale beside your plot, by the back gate!", "good", "Info")
	end
end

local function onUpgrade(player: Player, id: unknown, level: unknown): (boolean, string)
	local data = DataService.getData(player)
	if data == nil then
		return false, "Your data is still loading."
	end
	if typeof(id) ~= "string" or Config.Drones.Upgrades[id] == nil then
		return false, "That upgrade does not exist."
	end
	local levels = levelsOf(player, data)
	local now = Drones.levelOf(levels, id)
	if level ~= now then
		return false, "That didn't go through. Please try again."
	end
	if not StationService.isNear(player, STATION) then
		return false, "Walk up to the Drone Bay on your plot first."
	end
	if droneCount(player, data) == 0 then
		return false, `{Drones.howToStart(data.Rebirths)}.`
	end
	local price = Drones.price(levels, id, data.Rebirths)
	if price == nil then
		return false, "That is as good as it gets!"
	end
	if TESTING then
		local copy = table.clone(levels)
		copy[id] = now + 1
		testLevels[player] = copy
	else
		if data.Coins < price then
			return false, `You need {price - data.Coins} more Coins.`
		end
		data.Coins -= price
		data.DroneLevels[id] = now + 1
	end
	DataService.sync(player)
	return true, `{Config.Drones.Upgrades[id].DisplayName} level {now + 1}!`
end

function DroneService.init()
	for _, plot in MapService.getPlots() do
		local bay = plot:FindFirstChild("DroneBay")
		local pad = bay and bay:FindFirstChild("PromptSpot")
		if pad and pad:IsA("BasePart") then
			StationService.register(STATION, pad, function(player)
				return PlotService.getOwner(plot) == player
			end)
		end
		DroneBay.show(plot, 0, {})
		plot:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
			if plot:GetAttribute("OwnerUserId") == 0 then
				DroneBay.show(plot, 0, {})
			end
		end)
	end
	Remotes.get().UpgradeDrones.OnServerInvoke = onUpgrade
	DataService.onSync(function(player, data)
		local levels = levelsOf(player, data)
		for _, id in Drones.UpgradeIds do
			player:SetAttribute("Drone" .. id, Drones.levelOf(levels, id))
		end
		player:SetAttribute("Drones", droneCount(player, data))
		for _, drone in fleets[player] or {} do
			dress(drone.Marker, data, levels)
		end
		showBay(player, data)
		announce(player, data)
	end)

	DroneKit.share() -- before the folder below: devices build drones as soon as it exists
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
			sinceStar[player] = nil
			testLevels[player] = nil
			testOwned[player] = nil
			unlocked[player] = nil
			standing[player] = nil
		end)
	end)

	local waited, buyWaited = 0, 0
	RunService.Heartbeat:Connect(function(dt)
		buyWaited += dt
		if buyWaited >= BUY_TIME and not Film.isOn() then
			buyWaited = 0
			for _, player in Players:GetPlayers() do
				local data = DataService.getData(player)
				local plot = PlotService.getPlot(player)
				if data and plot then
					checkButton(player, data, plot)
				end
			end
		end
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
