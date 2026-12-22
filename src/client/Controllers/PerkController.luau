--!strict
--[[
	PerkController: what some game passes, products and friends add to the screen.

	- Auto Mine: an AUTO switch above the MINE button, or in the corner on computers.
	- Pocket Beacon: a BEAM button above the SPRINT button. It counts down until it
	  can be used again. Computers can also press B.
	- 2x Coins: a timer on the right while the boost runs.
	- Friends on the server: a line under it with the extra Coins they give.
	- Community boost: a line under that, once likes and so on have earned one.
	The server checks the pass and the wait (PassService); these only ask.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Community = require(ReplicatedStorage.Shared.Community)
local Friends = require(ReplicatedStorage.Shared.Friends)
local Passes = require(ReplicatedStorage.Shared.Passes)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Look = require(script.Parent.Parent.Look)
local TopBar = require(script.Parent.Parent.TopBar)
local Ui = require(script.Parent.Parent.Ui)
local MiningController = require(script.Parent.MiningController)

local player = Players.LocalPlayer

local PerkController = {}

local OFF_COLOR = Color3.fromRGB(90, 84, 120)
local AUTO_COLOR = Color3.fromRGB(80, 210, 120)
local BEAM_COLOR = Color3.fromRGB(40, 170, 150)
local FRIEND_COLOR = Color3.fromRGB(120, 210, 255)
local COMMUNITY_COLOR = Color3.fromRGB(255, 205, 60)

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
		AnchorPoint = Vector2.new(1, 1),
		Color = OFF_COLOR,
		Parent = Ui.getScreen(),
	})
	button.Activated:Connect(function()
		autoOn = not autoOn
		button.Text = if autoOn then "AUTO ON" else "AUTO OFF"
		button.BackgroundColor3 = if autoOn then AUTO_COLOR else OFF_COLOR
	end)
	Ui.onTouch(function(touching)
		button.Position = if touching then UDim2.new(1, -40, 1, -308) else UDim2.new(1, -24, 1, -36)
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
		AnchorPoint = Vector2.new(1, 1),
		Color = BEAM_COLOR,
		Parent = Ui.getScreen(),
	})
	Ui.corner(button, 36)
	button.Activated:Connect(beam)
	Ui.onTouch(function(touching)
		button.Position = if touching then UDim2.new(1, -146, 1, -258) else UDim2.new(1, -112, 1, -24)
	end)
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

-- The Coin boosts, on dark pills under the player list so they read on any sky.
local function boostLabel(name: string, order: number, color: Color3): (Frame, TextLabel)
	local pill = Look.box(name, UDim2.fromOffset(250, 34), UDim2.new(), Ui.Colors.Well, TopBar.getColumn())
	pill.LayoutOrder = order
	Ui.chunky(pill, 17, 2)
	return pill,
		Ui.label({
			Name = "Value",
			Text = "",
			Size = UDim2.new(1, -24, 0, 22),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Color = color,
			Parent = pill,
		})
end

local function buildBoosts()
	local timer, timerText = boostLabel("BoostTimer", 10, AUTO_COLOR)
	local friends, friendsText = boostLabel("FriendBoost", 11, FRIEND_COLOR)
	local community, communityText = boostLabel("CommunityBoost", 12, COMMUNITY_COLOR)
	local function update()
		local left = player:GetAttribute("BoostLeft")
		local seconds = if typeof(left) == "number" then left else 0
		timer.Visible = seconds > 0
		timerText.Text = string.format("2x Coins %d:%02d", seconds // 60, seconds % 60)

		local percent = Friends.percent(player)
		friends.Visible = percent > 0
		friendsText.Text = `Friends +{percent}% Coins`

		local boost = Community.multiplier()
		community.Visible = boost > 1
		communityText.Text = `Community {Community.format(boost)} Coins`
	end
	player:GetAttributeChangedSignal("BoostLeft"):Connect(update)
	player:GetAttributeChangedSignal(Friends.Attribute):Connect(update)
	Community.changed(update)
	update()
end

function PerkController.init()
	buildBoosts()
	buildAuto()
	buildBeam()
end

return PerkController
