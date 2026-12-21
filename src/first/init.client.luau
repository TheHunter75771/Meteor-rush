--!strict
-- Runs before the rest of the game has arrived: swaps Roblox's loading screen for ours.

local ReplicatedFirst = game:GetService("ReplicatedFirst")

local LoadingScreen = require(script.LoadingScreen)

LoadingScreen.show()
LoadingScreen.setStage("Downloading the game", 0.4)
ReplicatedFirst:RemoveDefaultLoadingScreen()
