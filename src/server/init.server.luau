--!strict
-- Server entry point. Starts every service in order.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Services = script.Services

-- Nobody spawns until the world is built, or they would fall through an empty sky:
-- loading the meshes below can take several seconds. It stays off after that too:
-- SpawnService spawns players once they press Play in the main menu.
Players.CharacterAutoLoads = false

-- Create the remotes before anything else so clients never wait on them.
Remotes.get()

local function startServices(): any
	require(Services.MeshAssets).startKit() -- warehouse, village and nature pieces, needed to build the world
	require(Services.MapService).init() -- builds the world first
	require(Services.SkyService).init() -- day and night, weather
	require(Services.MeshAssets).init() -- starts loading 3D meshes in the background
	require(Services.SettingsService).init()
	require(Services.DataService).init()
	require(Services.PlotService).init()
	require(Services.RefineryService).init()
	require(Services.MeteorService).init()
	require(Services.ShowerService).init()
	require(Services.GiantService).init()
	require(Services.StormService).init()
	require(Services.WorldEventService).init()
	require(Services.MiningService).init()
	require(Services.ShopService).init()
	require(Services.PickaxeService).init()
	require(Services.CosmeticService).init()
	require(Services.UpgradeService).init()
	require(Services.TycoonService).init()
	require(Services.RebirthService).init()
	require(Services.VillageService).init()
	require(Services.QuestService).init()
	require(Services.FirstStepsService).init()
	require(Services.BookService).init()
	require(Services.RocketService).init()
	require(Services.LaunchService).init()
	require(Services.PlanetService).init() -- builds the planet in the background
	require(Services.PassService).init()
	require(Services.WarpService).init()
	require(Services.FriendService).init()
	require(Services.CommunityService).init()
	require(Services.DroneService).init()
	require(Services.OfflineService).init()
	require(Services.StreakService).init()
	require(Services.CodeService).init()
	require(Services.LeaderboardService).init()
	require(Services.SpawnService).init()
	require(Services.TrailerService).init() -- does nothing outside Studio
	require(Services.SlotService).init() -- last: from here on players can start playing
	return nil
end

local started = os.clock()
local ok, problem = xpcall(startServices, debug.traceback)

if not ok then
	-- Players still spawn, and the error shows in red below.
	Players.CharacterAutoLoads = true
	for _, player in Players:GetPlayers() do
		task.spawn(player.LoadCharacterAsync, player)
	end
	error(`[Meteor Rush] The server did not start properly: {problem}`)
end
print(string.format("[Meteor Rush] Server ready in %.1f seconds", os.clock() - started))
