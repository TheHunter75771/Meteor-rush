--!strict
-- Client entry point. Builds the HUD and input handling.

local Controllers = script.Controllers

require(script.WorldSound).init() -- the main menu already has buttons

require(Controllers.SettingsController).init() -- before the save, so the menu can open it

-- The main menu shows the living world, so the scenery starts first. None of it
-- needs a save. Everything after the menu does.
local MainMenu = require(script.MainMenu)
MainMenu.waitForWorld()
require(Controllers.SkyController).init()
require(Controllers.MeteorFallController).init()
require(Controllers.WeatherController).init()
require(Controllers.NatureController).init()
require(Controllers.TreeFadeController).init()
require(Controllers.WaterController).init()
require(Controllers.VillageController).init()
MainMenu.run() -- waits until the player has picked a save and stands in the world

require(Controllers.HudController).init()
require(script.PromptButton).init()
require(Controllers.PlayerListController).init()
require(Controllers.KeyHintsController).init()
require(Controllers.BeaconController).init()
require(Controllers.SwingController).init()
require(Controllers.BodyController).init()
require(Controllers.MiningController).init()
require(Controllers.SprintController).init()
require(Controllers.ShopController).init()
require(Controllers.UpgradeController).init()
require(Controllers.PassController).init()
require(Controllers.CosmeticsController).init()
require(Controllers.StarterController).init()
require(Controllers.SkinController).init()
require(Controllers.PerkController).init()
require(Controllers.WarpController).init()
require(Controllers.StationController).init()
require(Controllers.QuestController).init()
require(Controllers.TalkController).init()
require(Controllers.FirstStepsController).init()
require(Controllers.BookController).init()
require(Controllers.EffectsController).init()
require(Controllers.BeltController).init()
require(Controllers.TycoonController).init()
require(Controllers.WayController).init()
require(Controllers.DroneController).init()
require(Controllers.DroneBayController).init()
require(Controllers.RebirthController).init()
require(Controllers.OfflineController).init()
require(Controllers.StreakController).init()
require(Controllers.PlaytimeController).init()
require(Controllers.RocketController).init()
require(Controllers.LaunchController).init()
require(Controllers.ShowerController).init()
require(Controllers.GiantController).init()
require(Controllers.WorldEventController).init()
require(Controllers.AuroraController).init()
require(Controllers.SkyLanternController).init()
require(Controllers.BloomController).init()
require(Controllers.MerchantController).init()
require(Controllers.PrismController).init()
require(Controllers.PlanetController).init()
require(Controllers.TempleController).init()
require(Controllers.StormController).init()
require(Controllers.SnowController).init()
require(Controllers.VillageStormController).init()
require(Controllers.FootstepController).init()
require(Controllers.FloodController).init()
require(Controllers.AtmosphereController).init()
require(Controllers.WildlifeController).init()
require(Controllers.GroundCoverController).init()
require(Controllers.SkyLifeController).init()
require(Controllers.TrailerController).init() -- does nothing outside Studio

MainMenu.finish()
