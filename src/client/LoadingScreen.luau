--!strict
--[[
	LoadingScreen: covers the empty sky while the server builds the world.

	The server only spawns players once the world is ready (see
	src/server/init.server.luau), so the screen goes away with the character.
]]

local Players = game:GetService("Players")

local Ui = require(script.Parent.Ui)

local LoadingScreen = {}

function LoadingScreen.show()
	local player = Players.LocalPlayer
	if player.Character then
		return
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "LoadingScreen"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 100
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Ui.Colors.Card
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Font = Ui.Font
	label.TextSize = 36
	label.Text = "Building the world..."
	Ui.outline(label, 3)
	label.Parent = gui
	gui.Parent = player:WaitForChild("PlayerGui")

	task.spawn(function()
		if player.Character == nil then
			player.CharacterAdded:Wait()
		end
		gui:Destroy()
	end)
end

return LoadingScreen
