--!strict
--[[
	WarpController: the WARP button of the Teleport game pass, beside BEAM and SPRINT,
	and the small menu it opens. Computers can also press G.

	The button counts down until it can be used again, and hides away from Earth. The
	server checks the pass and the wait (WarpService); this only asks.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Passes = require(ReplicatedStorage.Shared.Passes)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Look = require(script.Parent.Parent.Look)
local ThumbButtons = require(script.Parent.Parent.ThumbButtons)
local Ui = require(script.Parent.Parent.Ui)
local UiSound = require(script.Parent.Parent.UiSound)

local player = Players.LocalPlayer

local WarpController = {}

local WARP_COLOR = Color3.fromRGB(140, 90, 230)
local WAIT_COLOR = Color3.fromRGB(92, 100, 116)
local WIDTH, TOP, ROW, GAP = 320, 72, 60, 10
local PICTURES: { [string]: string } = { Refinery = "Warehouse", Village = "Friends", LaunchSite = "Rocket" }

local function canWarp(): boolean
	local world = player:GetAttribute("World")
	return Passes.has(player, "Teleport")
		and (world == nil or world == "Earth")
		and player:GetAttribute("InLaunch") ~= true
end

-- Whole seconds until it works again, 0 = ready.
local function waitLeft(): number
	local readyAt = player:GetAttribute("TeleportReadyAt")
	if typeof(readyAt) ~= "number" then
		return 0
	end
	return math.max(0, math.ceil(readyAt - Workspace:GetServerTimeNow()))
end

function WarpController.init()
	local places = Config.TeleportPlaces

	local panel = Instance.new("Frame")
	panel.Name = "WarpPanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(WIDTH, TOP + #places * (ROW + GAP) + 8)
	panel.BackgroundColor3 = Ui.Colors.Card
	panel.Active = true -- taps on the panel must not swing the pickaxe
	panel.Visible = false
	panel.ZIndex = 10
	panel.Parent = Ui.getScreen()
	Ui.chunky(panel, 24, 5)
	Ui.fit(panel)
	Look.header(panel, "Warp to...", WARP_COLOR, function(props)
		return Ui.picture("Warp", props, Ui.meteorIcon)
	end)
	Ui.button({
		Name = "Close",
		Text = "X",
		Size = UDim2.fromOffset(50, 50),
		Position = UDim2.new(1, -12, 0, 10),
		AnchorPoint = Vector2.new(1, 0),
		Color = Ui.Colors.Bad,
		Parent = panel,
	}).Activated
		:Connect(function()
			Ui.setOpen(panel, false)
		end)

	local rows: { { Button: TextButton, Color: Color3 } } = {}
	for i, place in places do
		local row = Look.iconButton({
			Name = place.Key,
			Text = place.DisplayName,
			Icon = function(props)
				return Ui.picture(PICTURES[place.Key] or "Warp", props, Ui.meteorIcon)
			end,
			IconSize = 38,
			IconAt = 34,
			TextHeight = 32,
			Size = UDim2.fromOffset(WIDTH - 40, ROW),
			Position = UDim2.fromOffset(20, TOP + (i - 1) * (ROW + GAP)),
			Color = place.Color,
			Parent = panel,
		})
		row.Activated:Connect(function()
			if canWarp() and waitLeft() == 0 then
				Remotes.get().Teleport:FireServer(place.Key)
				Ui.setOpen(panel, false)
			else
				UiSound.play("Bad")
			end
		end)
		table.insert(rows, { Button = row, Color = place.Color })
	end

	local button = Ui.button({
		Name = "WarpButton",
		Round = Ui.isPhone(),
		Text = "WARP",
		Size = UDim2.fromOffset(72, 72),
		AnchorPoint = Vector2.new(1, 1),
		Color = WARP_COLOR,
		Parent = Ui.getPlayScreen(),
	})
	Ui.onTouch(function(touching)
		-- On computers it is left of BEAM, above the Coin boosts in the corner.
		if touching then
			ThumbButtons.put(button, "Warp")
		else
			ThumbButtons.release(button)
			button.AnchorPoint = Vector2.new(1, 1)
			button.Position = UDim2.new(1, -200, 1, -138)
		end
		-- On a phone, messages under the giant meteor bar would cover the menu's title.
		panel.Position = UDim2.new(0.5, 0, 0.5, if touching then 36 else 0)
	end)

	local function refresh()
		local can = canWarp()
		button.Visible = can
		if not can then
			Ui.setOpen(panel, false)
		end
		local left = waitLeft()
		button.Text = if left > 0 then `{left}s` else "WARP"
		button.BackgroundColor3 = if left > 0 then WAIT_COLOR else WARP_COLOR
		for _, row in rows do
			row.Button.BackgroundColor3 = if left > 0 then WAIT_COLOR else row.Color
		end
	end
	local function toggle()
		if Ui.isOpen(panel) then
			Ui.setOpen(panel, false)
		elseif not canWarp() then
			return
		elseif waitLeft() > 0 then
			UiSound.play("Bad")
		else
			Ui.setOpen(panel, true)
		end
	end
	button.Activated:Connect(toggle)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.G and not Ui.isFocused() then
			toggle()
		end
	end)

	for _, name in { Passes.attribute("Teleport"), "World", "InLaunch", "TeleportReadyAt" } do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end
	refresh()
	task.spawn(function()
		while true do
			task.wait(0.25)
			refresh()
		end
	end)
end

return WarpController
