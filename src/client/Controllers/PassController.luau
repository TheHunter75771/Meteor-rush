--!strict
--[[
	PassController: the game pass shop screen.

	Nothing is for sale yet. It lists the passes from Config.GamePasses as
	"Opening soon", and never asks Roblox to charge anyone.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Ui = require(script.Parent.Parent.Ui)

local PassController = {}

local panel: Frame? = nil

function PassController.open()
	if panel then
		panel.Visible = true
	end
end

function PassController.close()
	if panel then
		panel.Visible = false
	end
end

function PassController.init()
	local rowHeight, gap = 84, 10
	local frame = Instance.new("Frame")
	frame.Name = "PassPanel"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromOffset(520, 78 + #Config.GamePasses * (rowHeight + gap) + 8)
	frame.BackgroundColor3 = Ui.Colors.Panel
	frame.Visible = false
	frame.ZIndex = 10
	frame.Parent = Ui.getScreen()
	Ui.corner(frame, 18)
	Ui.stroke(frame, Ui.Colors.Accent, 3)
	panel = frame

	Ui.label({
		Name = "Title",
		Text = "Game Passes",
		Size = UDim2.new(1, -120, 0, 44),
		Position = UDim2.fromOffset(20, 12),
		Color = Ui.Colors.Accent,
		Parent = frame,
	}).TextXAlignment =
		Enum.TextXAlignment.Left
	Ui.button({
		Name = "Close",
		Text = "X",
		Size = UDim2.fromOffset(52, 52),
		Position = UDim2.new(1, -12, 0, 10),
		AnchorPoint = Vector2.new(1, 0),
		Color = Ui.Colors.Bad,
		Parent = frame,
	}).Activated
		:Connect(PassController.close)

	for i, pass in Config.GamePasses do
		local row = Instance.new("Frame")
		row.Name = pass.DisplayName
		row.Position = UDim2.fromOffset(16, 72 + (i - 1) * (rowHeight + gap))
		row.Size = UDim2.new(1, -32, 0, rowHeight)
		row.BackgroundColor3 = Ui.Colors.PanelLight
		row.Parent = frame
		Ui.corner(row)
		local swatch = Instance.new("Frame")
		swatch.Size = UDim2.fromOffset(48, 48)
		swatch.Position = UDim2.new(0, 14, 0.5, 0)
		swatch.AnchorPoint = Vector2.new(0, 0.5)
		swatch.BackgroundColor3 = pass.Color
		swatch.Parent = row
		Ui.corner(swatch, 24)
		Ui.label({
			Name = "Name",
			Text = pass.DisplayName,
			Size = UDim2.new(0.6, -76, 0, 32),
			Position = UDim2.fromOffset(76, 12),
			Parent = row,
		}).TextXAlignment =
			Enum.TextXAlignment.Left
		Ui.label({
			Name = "Description",
			Text = pass.Description,
			Size = UDim2.new(0.66, -76, 0, 22),
			Position = UDim2.fromOffset(76, 48),
			Color = Ui.Colors.Muted,
			Parent = row,
		}).TextXAlignment =
			Enum.TextXAlignment.Left
		Ui.label({
			Name = "Soon",
			Text = "Opening soon",
			Size = UDim2.new(0.3, 0, 0, 28),
			Position = UDim2.new(1, -14, 0.5, 0),
			AnchorPoint = Vector2.new(1, 0.5),
			Color = pass.Color,
			Parent = row,
		})
	end
end

return PassController
