--!strict
--[[
	PerkController: what some game passes, products and friends add to the screen.

	- Auto Mine: an AUTO switch above the MINE button, or in the corner on computers.
	- Pocket Beacon: a BEAM button above the SPRINT button. It counts down until it
	  can be used again. Computers can also press B.
	- 2x Coins: a timer on the right while the boost runs.
	- Friends on the server: a line under it with the extra Coins they give.
	- Community boost: a line under that, once likes and so on have earned one.
	  On a phone these three are one small plate with the total. A tap shows them all.
	The server checks the pass and the wait (PassService); these only ask.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Community = require(ReplicatedStorage.Shared.Community)
local Config = require(ReplicatedStorage.Shared.Config)
local Friends = require(ReplicatedStorage.Shared.Friends)
local Passes = require(ReplicatedStorage.Shared.Passes)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Look = require(script.Parent.Parent.Look)
local ThumbButtons = require(script.Parent.Parent.ThumbButtons)
local Ui = require(script.Parent.Parent.Ui)
local UiSound = require(script.Parent.Parent.UiSound)
local MiningController = require(script.Parent.MiningController)

local player = Players.LocalPlayer

local PerkController = {}

local OFF_COLOR = Color3.fromRGB(92, 100, 116)
local AUTO_COLOR = Color3.fromRGB(70, 196, 110)
local BEAM_COLOR = Color3.fromRGB(40, 170, 150)
local FRIEND_COLOR = Color3.fromRGB(120, 210, 255)
local COMMUNITY_COLOR = Color3.fromRGB(255, 205, 60)

local BOOST_WIDTH = 236
local BOOSTS_SHOWN = 6 -- seconds the separate lines stay on a phone after a tap
local BOOST = Config.ProductRules.BoostMultiplier
local TOTAL_WIDTH = 170
local TOTAL_COLOR = Color3.fromRGB(255, 220, 120)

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
		Round = Ui.isPhone(),
		Text = "AUTO OFF",
		Size = if Ui.isPhone() then UDim2.fromOffset(68, 68) else UDim2.fromOffset(76, 48),
		AnchorPoint = Vector2.new(1, 1),
		Color = OFF_COLOR,
		Parent = Ui.getPlayScreen(),
	})
	button.Activated:Connect(function()
		autoOn = not autoOn
		UiSound.play(if autoOn then "SwitchOn" else "SwitchOff")
		button.Text = if autoOn then "AUTO ON" else "AUTO OFF"
		button.BackgroundColor3 = if autoOn then AUTO_COLOR else OFF_COLOR
	end)
	Ui.onTouch(function(touching)
		if touching then
			ThumbButtons.put(button, "Auto")
		else
			ThumbButtons.release(button)
			button.AnchorPoint = Vector2.new(1, 1)
			button.Position = UDim2.new(1, -24, 1, -150)
		end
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
	if not Passes.has(player, "PocketBeacon") then
		return
	elseif beamWait() > 0 then
		UiSound.play("Bad")
	else
		Remotes.get().BeamHome:FireServer()
	end
end

local function buildBeam()
	local button = Ui.button({
		Name = "BeamButton",
		Round = Ui.isPhone(),
		Text = "BEAM",
		Size = UDim2.fromOffset(72, 72),
		AnchorPoint = Vector2.new(1, 1),
		Color = BEAM_COLOR,
		Parent = Ui.getPlayScreen(),
	})
	button.Activated:Connect(beam)
	Ui.onTouch(function(touching)
		if touching then
			ThumbButtons.put(button, "Beam")
		else
			ThumbButtons.release(button)
			button.AnchorPoint = Vector2.new(1, 1)
			button.Position = UDim2.new(1, -112, 1, -138)
		end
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

-- The Coin boosts, on small steel plates in the bottom right corner. On phones they
-- stand left of the jump button and under SPRINT.
local function boostStack(): Frame
	local stack = Look.box("Boosts", UDim2.fromOffset(BOOST_WIDTH, 120), UDim2.new(), nil, Ui.getPlayScreen())
	stack.AnchorPoint = Vector2.new(1, 1)
	local layout = Instance.new("UIListLayout")
	layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.Padding = UDim.new(0, 5)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = stack
	Ui.onTouch(function(touching)
		stack.Position = if touching
			then UDim2.new(1, if Ui.isPhone() then -250 else -160, 1, -8)
			else UDim2.new(1, -12, 1, -14)
	end)
	return stack
end

local function boostLabel(
	stack: Frame,
	name: string,
	order: number,
	color: Color3,
	icon: (Ui.IconProps) -> any
): (Frame, TextLabel)
	local pill = Look.box(name, UDim2.fromOffset(BOOST_WIDTH, 34), UDim2.new(), Ui.Colors.Panel, stack)
	pill.LayoutOrder = order
	Ui.chunky(pill, 11, 2)
	local lamp = Look.box("Lamp", UDim2.fromOffset(30, 26), UDim2.fromOffset(4, 4), Ui.Colors.Well, pill)
	Ui.well(lamp, 4)
	icon({
		Size = 20,
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = lamp,
	})
	return pill,
		Ui.label({
			Name = "Value",
			Text = "",
			Size = UDim2.new(1, -46, 0, 21),
			Position = UDim2.new(0, 38, 0.5, 0),
			AnchorPoint = Vector2.new(0, 0.5),
			Color = color,
			Parent = pill,
		})
end

local function buildBoosts()
	local stack = boostStack()
	local timer, timerText = boostLabel(stack, "BoostTimer", 10, AUTO_COLOR, Ui.coin)
	local friends, friendsText = boostLabel(stack, "FriendBoost", 11, FRIEND_COLOR, Ui.friendsIcon)
	local community, communityText = boostLabel(stack, "CommunityBoost", 12, COMMUNITY_COLOR, Ui.heartIcon)
	-- Phones only.
	local total: Frame? = nil
	local totalText: TextLabel? = nil
	local opened = 0 -- when the total was tapped; 0 = the lines are hidden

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

		if total and totalText then
			local all = Friends.multiplier(player) * boost * (if seconds > 0 then BOOST else 1)
			total.Visible = all > 1
			totalText.Text = string.format("%.2fx Coins", all)
				.. (if seconds > 0 then string.format(" %d:%02d", seconds // 60, seconds % 60) else "")
			if opened == 0 then
				timer.Visible, friends.Visible, community.Visible = false, false, false
			end
		end
	end
	if Ui.isPhone() then
		local plate, words = boostLabel(stack, "TotalBoost", 13, TOTAL_COLOR, Ui.coin)
		plate.Size = UDim2.fromOffset(TOTAL_WIDTH, 34)
		-- An invisible button over the plate, a bit taller than it so a thumb can hit it.
		local press = Instance.new("TextButton")
		press.Name = "Press"
		press.Text = ""
		press.BackgroundTransparency = 1
		press.Size = UDim2.new(1, 0, 1, 14)
		press.Position = UDim2.fromScale(0, 0.5)
		press.AnchorPoint = Vector2.new(0, 0.5)
		press.ZIndex = 5
		press.Parent = plate
		press.Activated:Connect(function()
			opened = if opened == 0 then os.clock() else 0
			local now = opened
			UiSound.play("Press")
			update()
			task.delay(BOOSTS_SHOWN, function()
				if opened == now then
					opened = 0
					update()
				end
			end)
		end)
		total, totalText = plate, words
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
