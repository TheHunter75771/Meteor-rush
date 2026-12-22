--!strict
--[[
	KeyHintsController: a small list in the bottom left corner with the keys to
	press, for players on a computer. Phones have buttons for these things instead.

	It goes away after the first rebirth: by then everyone knows.
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Look = require(script.Parent.Parent.Look)
local Ui = require(script.Parent.Parent.Ui)

local KeyHintsController = {}

local HINTS = {
	{ Key = "Hold click", Does = "Mine" },
	{ Key = "Shift", Does = "Run" },
	{ Key = "Tab", Does = "Players" },
}
local ROW, GAP, KEY_WIDTH = 30, 6, 100

local player = Players.LocalPlayer

function KeyHintsController.init()
	local list = Instance.new("Frame")
	list.Name = "KeyHints"
	list.AnchorPoint = Vector2.new(0, 1)
	list.Position = UDim2.new(0, 12, 1, -14)
	list.Size = UDim2.fromOffset(KEY_WIDTH + 96, #HINTS * (ROW + GAP) - GAP)
	list.BackgroundTransparency = 1
	list.Parent = Ui.getScreen()
	for i, hint in HINTS do
		local y = (i - 1) * (ROW + GAP)
		local key = Look.box(`Key{i}`, UDim2.fromOffset(KEY_WIDTH, ROW), UDim2.fromOffset(0, y), Ui.Colors.Well, list)
		Ui.chunky(key, 9, 2)
		Ui.label({
			Name = "Key",
			Text = hint.Key,
			Size = UDim2.new(1, -10, 0, 20),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Parent = key,
		})
		Look.leftLabel(list, `Does{i}`, Vector2.new(86, 22), Vector2.new(KEY_WIDTH + 10, y + 4)).Text = hint.Does
	end

	local touching = false
	local function refresh()
		local rebirths = player:GetAttribute("Rebirths")
		local new = typeof(rebirths) ~= "number" or rebirths < 1
		list.Visible = new and not touching and UserInputService.KeyboardEnabled
	end
	Ui.onTouch(function(on)
		touching = on
		refresh()
	end)
	player:GetAttributeChangedSignal("Rebirths"):Connect(refresh)
	UserInputService:GetPropertyChangedSignal("KeyboardEnabled"):Connect(refresh)
end

return KeyHintsController
