--!strict
-- Server entry point. Starts every service in order.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Services = script.Services

-- Create the remotes before anything else so clients never wait on them.
Remotes.get()

require(Services.MeshAssets).loadKit() -- warehouse, village and nature pieces, needed to build the world
require(Services.MapService).init() -- builds the world first
require(Services.SkyService).init() -- day and night, weather
require(Services.MeshAssets).init() -- starts loading 3D meshes in the background
require(Services.DataService).init()
require(Services.PlotService).init()
require(Services.RefineryService).init()
require(Services.MeteorService).init()
require(Services.ShowerService).init()
require(Services.MiningService).init()
require(Services.ShopService).init()
require(Services.PickaxeService).init()
require(Services.UpgradeService).init()
require(Services.VillageService).init()
require(Services.LeaderboardService).init()

print("[Meteor Rush] Server ready")
