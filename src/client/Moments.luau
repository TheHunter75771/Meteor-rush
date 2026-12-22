--!strict
--[[
	Moments: the short cards that celebrate something, such as a finished quest or
	a new find for the book.

	They share one spot at the top of the screen with the messages (TopSpot):
	- Moments.queue(show): runs `show` when it is its turn. It may wait; the next
	  one starts when it returns. Build the card in TopSpot.getHolder().
	- Moments.reward(kicker, title, reward): the card for a finished quest, with
	  confetti and a fanfare.
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Look = require(script.Parent.Look)
local TopSpot = require(script.Parent.TopSpot)
local Ui = require(script.Parent.Ui)
local UiSound = require(script.Parent.UiSound)

local Moments = {}

local WIDTH, HEIGHT = 380, 88
local CONFETTI_COLORS = {
	Ui.Colors.Gold,
	Ui.Colors.Good,
	Ui.Colors.Info,
	Color3.fromRGB(190, 120, 255),
	Color3.fromRGB(255, 120, 150),
}

Moments.queue = TopSpot.card

-- Little paper squares that burst out from behind a card and fall.
local function confetti(center: UDim2, parent: Instance)
	for i = 1, Config.Moments.Confetti do
		local piece = Instance.new("Frame")
		piece.Name = "Confetti"
		piece.AnchorPoint = Vector2.new(0.5, 0.5)
		piece.Position = center
		piece.Size = UDim2.fromOffset(8 + math.random() * 6, 6 + math.random() * 5)
		piece.Rotation = math.random(0, 360)
		piece.BackgroundColor3 = CONFETTI_COLORS[(i - 1) % #CONFETTI_COLORS + 1]
		piece.BorderSizePixel = 0
		piece.ZIndex = 0
		piece.Parent = parent
		local angle = math.random() * math.pi * 2
		local out = center
			+ UDim2.fromOffset(
				math.cos(angle) * WIDTH * (0.45 + math.random() * 0.35),
				math.sin(angle) * HEIGHT * (0.6 + math.random() * 0.6)
			)
		TweenService:Create(piece, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = out,
		}):Play()
		task.delay(0.45, function()
			TweenService:Create(piece, TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Position = out + UDim2.fromOffset(0, 130),
				Rotation = piece.Rotation + math.random(-200, 200),
				BackgroundTransparency = 1,
			}):Play()
		end)
		Debris:AddItem(piece, 1.6)
	end
end

local function showReward(kicker: string, title: string, reward: string)
	local holder = TopSpot.getHolder()
	local card = Instance.new("Frame")
	card.Name = "QuestDone"
	card.AnchorPoint = Vector2.new(0.5, 0)
	card.Position = UDim2.fromScale(0.5, 0)
	card.Size = UDim2.fromOffset(WIDTH, HEIGHT)
	card.BackgroundColor3 = Ui.Colors.Panel
	card.Parent = holder
	Ui.chunky(card, 20, 4)
	Look.disc(card, Look.icon("Gift"), 70, Vector2.new(9, 9))
	for i, line in
		{
			{ Name = "Kicker", Text = kicker, Height = 19, Color = Ui.Colors.Good },
			{ Name = "Title", Text = title, Height = 27, Color = Ui.Colors.Text },
			{ Name = "Reward", Text = reward, Height = 21, Color = Ui.Colors.Gold },
		}
	do
		Ui.label({
			Name = line.Name,
			Text = line.Text,
			Size = UDim2.new(1, -100, 0, line.Height),
			Position = UDim2.fromOffset(88, ({ 7, 28, 59 })[i]),
			Color = line.Color,
			Parent = card,
		})
	end

	local pop = Instance.new("UIScale")
	pop.Scale = 0.5
	pop.Parent = card
	TweenService:Create(pop, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	confetti(UDim2.new(0.5, 0, 0, HEIGHT / 2), holder)
	UiSound.play("Win")
	task.wait(Config.Moments.RewardTime)
	TweenService:Create(pop, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Scale = 0 }):Play()
	task.wait(0.22)
	card:Destroy()
end

function Moments.reward(kicker: string, title: string, reward: string)
	Moments.queue(function()
		showReward(kicker, title, reward)
	end)
end

return Moments
