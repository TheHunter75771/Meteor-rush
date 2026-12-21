--!strict
--[[
	PerkController: what some game passes and products add to the screen.

	- Auto Mine: an AUTO switch above the MINE button.
	- Pocket Beacon: a BEAM button above the SPRINT button. It counts down until it
	  can be used again. Computers can also press B.
	- 2x Coins: a timer on the right while the boost runs.
	The server checks the pass and the wait (PassService); these only ask.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Passes = require(ReplicatedStorage.Shared.Passes)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Ui = require(script.Parent.Parent.Ui)
local MiningController = require(script.Parent.MiningController)

local player = Players.LocalPlayer

local PerkController = {}

local OFF_COLOR = Color3.fromRGB(90, 84, 120)
local AUTO_COLOR = Color3.fromRGB(80, 210, 120)
local BEAM_COLOR = Color3.fromRGB(40, 170, 150)

local autoOn = false

local function showWhileOwned(button: GuiObject, key: string)
	local function update()
		button.Visible = Passes.has(player, key)
	end
	player:GetAttributeChangedSignal(Passes.attribute(key)):Connect(update)
	update()
end

local function buildAuto()
	local button = Ui.button({
		Name = "AutoButton",
		Text = "AUTO OFF",
		Size = UDim2.fromOffset(76, 48),
		Position = UDim2.new(1, -40, 1, -308),
		AnchorPoint = Vector2.new(1, 1),
		Color = OFF_COLOR,
		Parent = Ui.getScreen(),
	})
	button.Activated:Connect(function()
		autoOn = not autoOn
		button.Text = if autoOn then "AUTO ON" else "AUTO OFF"
		button.BackgroundColor3 = if autoOn then AUTO_COLOR else OFF_COLOR
	end)
	showWhileOwned(button, "AutoMine")

	task.spawn(function()
		while true do
			task.wait(0.1)
			if autoOn and Passes.has(player, "AutoMine") then
				MiningController.autoMine()
			end
		end
	end)
end

-- Whole seconds until the beam works again, 0 = ready.
local function beamWait(): number
	local readyAt = player:GetAttribute("BeamReadyAt")
	if typeof(readyAt) ~= "number" then
		return 0
	end
	return math.max(0, math.ceil(readyAt - Workspace:GetServerTimeNow()))
end

local function beam()
	if Passes.has(player, "PocketBeacon") and beamWait() == 0 then
		Remotes.get().BeamHome:FireServer()
	end
end

local function buildBeam()
	local button = Ui.button({
		Name = "BeamButton",
		Text = "BEAM",
		Size = UDim2.fromOffset(72, 72),
		Position = UDim2.new(1, -146, 1, -258),
		AnchorPoint = Vector2.new(1, 1),
		Color = BEAM_COLOR,
		Parent = Ui.getScreen(),
	})
	Ui.corner(button, 36)
	button.Activated:Connect(beam)
	showWhileOwned(button, "PocketBeacon")
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.B then
			beam()
		end
	end)

	task.spawn(function()
		while true do
			task.wait(0.25)
			local left = beamWait()
			button.Text = if left > 0 then `{left}s` else "BEAM"
			button.BackgroundColor3 = if left > 0 then OFF_COLOR else BEAM_COLOR
		end
	end)
end

local function buildBoostTimer()
	local label = Ui.label({
		Name = "BoostTimer",
		Text = "",
		Size = UDim2.fromOffset(190, 32),
		Position = UDim2.new(1, -16, 0, 84),
		AnchorPoint = Vector2.new(1, 0),
		Color = AUTO_COLOR,
		Parent = Ui.getScreen(),
	})
	label.TextXAlignment = Enum.TextXAlignment.Right
	Ui.outline(label)
	local function update()
		local left = player:GetAttribute("BoostLeft")
		local seconds = if typeof(left) == "number" then left else 0
		label.Visible = seconds > 0
		label.Text = string.format("2x Coins %d:%02d", seconds // 60, seconds % 60)
	end
	player:GetAttributeChangedSignal("BoostLeft"):Connect(update)
	update()
end

function PerkController.init()
	buildBoostTimer()
	buildAuto()
	buildBeam()
end

return PerkController
