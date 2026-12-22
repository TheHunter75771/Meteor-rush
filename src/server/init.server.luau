--!strict
-- Server entry point. Starts every service in order.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Services = script.Services

-- Nobody spawns until the world is built, or they would fall through an empty sky:
-- loading the meshes below can take several seconds. It stays off after that too:
-- SpawnService spawns players once they press Play in the main menu.
Players.CharacterAutoLoads = false

-- Create the remotes before anything else so clients never wait on them.
Remotes.get()

-- Wally's packages come in two parts: a small link, and the package itself in _Index.
-- A download that was cut off leaves only the link, and then no save can open.
local function checkPackages()
	local packages = ServerScriptService:FindFirstChild("ServerPackages")
	if packages == nil or packages:FindFirstChild("_Index") == nil then
		error(
			"The ServerPackages folder is not complete, so saves can't open. "
				.. "Close the start.cmd window, run start.cmd again, connect Rojo and press Play.",
			0
		)
	end
end

local function startServices(): any
	checkPackages()
	require(Services.OnboardingService).init() -- before the world, to count players who leave while it loads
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
	require(Services.PlaytimeService).init()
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
	-- The loading page tells players (see MainMenu). What went wrong is only shown in Studio.
	local firstLine = tostring(problem):match("^[^\n]+") or ""
	Workspace:SetAttribute(
		"StartProblem",
		if RunService:IsStudio() then `{firstLine} (Details are in the Output.)` else ""
	)
	error(`[Meteor Rush] The server did not start properly: {problem}`)
end
Workspace:SetAttribute("ServerReady", true)
print(string.format("[Meteor Rush] Server ready in %.1f seconds", os.clock() - started))
