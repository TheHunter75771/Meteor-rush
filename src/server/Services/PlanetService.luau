--!strict
--[[
	PlanetService: the first planet, Vesper.

	- Builds it in the background once the server runs (World/PlanetTerrain and
	  World/PlanetBuilder). In the live game only when launches are open.
	- arrive(player) lands a player there; LaunchService calls it after a launch.
	  The lander at the landing site brings them back to the launch pad on Earth.
	- Drops meteors with the planet's ores while anyone is there. MeteorService and
	  MiningService handle them like all others, and check the pickaxe.
	- Keeps everyone in the world they belong to.

	The player attribute World says where someone is: "Vesper", or "Earth" (also
	when it is not set). It isn't saved: everybody joins on Earth.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Launch = require(ReplicatedStorage.Shared.Launch)
local Planet = require(ReplicatedStorage.Shared.Planet)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local MeteorService = require(script.Parent.MeteorService)
local PlotService = require(script.Parent.PlotService)
local RefineryService = require(script.Parent.RefineryService)
local TempleService = require(script.Parent.TempleService)
local World = script.Parent.Parent.World
local PlanetBuilder = require(World.PlanetBuilder)
local PlanetShape = require(World.PlanetShape)
local PlanetTerrain = require(World.PlanetTerrain)
local WorldParts = require(World.WorldParts)

local PlanetService = {}

local settings = Config.Planet
local random = Random.new()

local GRACE = 4 -- seconds after a trip before a player's place is checked
local DOOR_RANGE = 16 -- studs from the lander's door
local STREAM_TIME = 6 -- most seconds to wait for the ground to load on a player's device

local built: PlanetBuilder.Built? = nil
local movedAt: { [Player]: number } = {}

local function isThere(player: Player): boolean
	return player:GetAttribute("World") == settings.Name
end

-- The character and its root, if the player is alive.
local function living(player: Player): (Model?, BasePart?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if character and humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return character, root
	end
	return nil, nil
end

-- A place on the platform next to the lander's ramp, looking out over the planet.
local function landingSpot(site: CFrame): CFrame
	local side = if random:NextNumber() < 0.5 then -1 else 1
	return site * CFrame.new(side * random:NextNumber(4, 9), 3.2, random:NextNumber(-13, -11))
end

local function travel(player: Player, character: Model, root: BasePart, world: string, place: CFrame)
	movedAt[player] = os.clock()
	player:SetAttribute("World", world)
	root.AssemblyLinearVelocity = Vector3.zero
	character:PivotTo(place)
	-- If the map loads in pieces, the ground there may not be on their device yet.
	task.spawn(function()
		pcall(function()
			player:RequestStreamAroundAsync(place.Position, STREAM_TIME)
		end)
	end)
end

local function greet(player: Player)
	local data = DataService.getData(player)
	if data and not data.Planet.Visited then
		data.Planet.Visited = true
		Remotes.get().Notify:FireClient(player, `Your first steps on {settings.Name}!`, "good")
	end
end

-- Moves a player with a living character to `place`, or says no if that can't be done.
local function bring(player: Player, place: (site: CFrame) -> CFrame): boolean
	local planet = built
	local character, root = living(player)
	if planet == nil or character == nil or root == nil then
		return false
	end
	travel(player, character, root, settings.Name, place(planet.Site))
	PlotService.setSpawn(player, planet.Site * CFrame.new(5, 3.2, -12)) -- also after dying there
	return true
end

-- Lands a player with a living character on the planet. False if that can't be done.
function PlanetService.arrive(player: Player): boolean
	if not bring(player, landingSpot) then
		return false
	end
	greet(player)
	return true
end

-- For the launch film, in two steps. First the player waits under the platform, so
-- the ground there loads while the film shows space. The caller keeps them in place.
function PlanetService.approach(player: Player): boolean
	return bring(player, function(site)
		return site * CFrame.new(0, -14, 0)
	end)
end

-- Then they stand where the film ends, in front of the lander's ramp.
function PlanetService.stepOut(player: Player): boolean
	local done = bring(player, function(site)
		return site * Launch.Stand * CFrame.new(0, 3.2, 0)
	end)
	if done then
		greet(player)
	end
	return done
end

-- In front of the launch pad on Earth.
local function homeSpot(): CFrame?
	local map = Workspace:FindFirstChild("Map")
	local site = map and map:FindFirstChild("LaunchSite")
	local pad = site and site:GetAttribute("PadAt")
	return if typeof(pad) == "CFrame" then pad * CFrame.new(random:NextNumber(-6, 6), 3.2, -33) else nil
end

local function goHome(player: Player)
	local character, root = living(player)
	PlotService.setSpawn(player, nil)
	if character == nil or root == nil then
		player:SetAttribute("World", "Earth")
		return
	end
	local place = homeSpot()
	if place == nil then
		-- No launch site in this world: their own plot will do.
		local plot = PlotService.getPlot(player)
		local spawn = plot and plot:FindFirstChild("Spawn")
		place = if spawn and spawn:IsA("BasePart") then spawn.CFrame else CFrame.new(0, 10, 0)
	end
	travel(player, character, root, "Earth", place :: CFrame)
end

-- Meteors ---------------------------------------------------------------------------

local overlap = OverlapParams.new()
overlap.FilterType = Enum.RaycastFilterType.Include

-- Free, fairly level ground for a rock of this radius, a short walk from someone
-- who is there.
local function findSpot(radius: number, near: Vector3): Vector3?
	for _ = 1, 80 do
		local angle = random:NextNumber(0, math.pi * 2)
		local away = random:NextNumber(settings.NearMin, settings.NearMax)
		local x = near.X + math.cos(angle) * away
		local z = near.Z + math.sin(angle) * away
		local fromMiddle = Vector3.new(x - settings.Center.X, 0, z - settings.Center.Z)
		if
			fromMiddle.Magnitude > settings.Radius - radius * 2 - 10
			or PlanetShape.flatDistance(fromMiddle.X, fromMiddle.Z) < radius * 2 + 12
			or PlanetShape.riverDistance(fromMiddle.X, fromMiddle.Z) < radius * 2 + 12
			or not MeteorService.isFree(Vector3.new(x, 0, z), radius)
		then
			continue
		end
		local ground, normal = WorldParts.groundAt(x, z)
		if normal.Y < 0.82 then
			continue
		end
		local clear = true
		for _, part in Workspace:GetPartBoundsInRadius(ground, radius * 1.8, overlap) do
			if part.CanCollide then
				clear = false
				break
			end
		end
		if clear then
			return ground
		end
	end
	return nil
end

local function visitors(): { Vector3 }
	local list: { Vector3 } = {}
	for _, player in Players:GetPlayers() do
		local _, root = living(player)
		if root and isThere(player) and Planet.isAt(root.Position) then
			table.insert(list, root.Position)
		end
	end
	return list
end

local function drop(places: { Vector3 }): boolean
	local near = places[random:NextInteger(1, #places)]
	return MeteorService.spawn("Planet", nil, nil, nil, {
		Ore = Planet.pick(random:NextNumber()),
		FindSpot = function(radius)
			return findSpot(radius, near)
		end,
	}) ~= nil
end

local nextWave = 0
local wasEmpty = true

local function dropMeteors()
	local places = visitors()
	if #places == 0 then
		wasEmpty = true
		return
	end
	local now = os.clock()
	local wanted = 0
	if wasEmpty then
		-- The first one to arrive finds a few right away.
		wasEmpty = false
		wanted = settings.ArriveMeteors - MeteorService.countOnPlanet()
		nextWave = now + settings.SpawnInterval
	elseif now >= nextWave then
		wanted = settings.PerWave + #places // settings.ExtraPerPlayers
		nextWave = now + settings.SpawnInterval
	end
	for _ = 1, math.min(wanted, settings.MaxActive - MeteorService.countOnPlanet()) do
		drop(places)
	end
end

-- Everyone where they belong -----------------------------------------------------------

local function checkPlaces()
	local planet = built
	if planet == nil then
		return
	end
	for _, player in Players:GetPlayers() do
		local character, root = living(player)
		if
			character == nil
			or root == nil
			or player:GetAttribute("InLaunch") == true
			or os.clock() - (movedAt[player] or 0) < GRACE
		then
			continue
		end
		local at = root.Position
		if isThere(player) then
			-- Fell through ground that wasn't loaded yet, or left some other way.
			if not Planet.isAt(at) or at.Y < settings.Ground - 60 then
				travel(player, character, root, settings.Name, landingSpot(planet.Site))
			end
		elseif Planet.isAt(at) then
			goHome(player) -- nobody gets here without a rocket
		end
	end
end

local function connectDoor(door: Part)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "FlyHome"
	prompt.ObjectText = "Lander"
	prompt.ActionText = "Fly home"
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.HoldDuration = 0.6
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = door
	prompt.Triggered:Connect(function(player)
		local _, root = living(player)
		if root and isThere(player) and (root.Position - door.Position).Magnitude < DOOR_RANGE then
			goHome(player)
		end
	end)
end

function PlanetService.init()
	local testing = RunService:IsStudio()
	if Config.Map.World ~= "Earth" or not (Config.Rocket.Launch.Open or testing) then
		return
	end
	local map = Workspace:FindFirstChild("Map")
	assert(map, "The map has to be built before the planet")

	Players.PlayerRemoving:Connect(function(player)
		movedAt[player] = nil
	end)
	if testing then
		Remotes.get().PlanetHop.OnServerEvent:Connect(function(player: Player)
			if player:GetAttribute("InLaunch") == true then
				return
			elseif isThere(player) then
				goHome(player)
			elseif not PlanetService.arrive(player) then
				Remotes.get().Notify
					:FireClient(player, `{settings.Name} is still being built. Try again in a moment.`, "info")
			end
		end)
	end

	-- If this breaks, Earth goes on as usual and arrive() says no.
	task.spawn(function()
		PlanetTerrain.build()
		local planet = PlanetBuilder.build(map)
		table.insert(planet.Solids, TempleService.build(planet.Folder))
		overlap.FilterDescendantsInstances = planet.Solids
		for _, pad in planet.Pads do
			RefineryService.addOpenPad(pad)
		end
		connectDoor(planet.Door)
		built = planet
		while true do
			task.wait(1)
			checkPlaces()
			dropMeteors()
		end
	end)
end

return PlanetService
