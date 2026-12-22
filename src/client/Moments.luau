--!strict
--[[
	Moments: the short cards that celebrate something, such as a finished quest or
	a new find for the book.

	They share one spot on the screen, so they wait for each other:
	- Moments.queue(show): runs `show` when it is its turn. It may wait; the next
	  one starts when it returns.
	- Moments.reward(kicker, title, reward): the card for a finished quest, with
	  confetti and a fanfare.
	- Moments.sound(name): "Win" or "Find", our own sounds in World.ogg. Until the
	  newest file is uploaded, a few rising ticks stand in.
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Look = require(script.Parent.Look)
local Ui = require(script.Parent.Ui)
local WorldSound = require(script.Parent.WorldSound)

local Moments = {}

local WIDTH, HEIGHT = 440, 118
local CONFETTI_COLORS = {
	Ui.Colors.Gold,
	Ui.Colors.Good,
	Ui.Colors.Info,
	Color3.fromRGB(190, 120, 255),
	Color3.fromRGB(255, 120, 150),
}

local waiting: { () -> () } = {}
local busy = false

function Moments.queue(show: () -> ())
	table.insert(waiting, show)
	if busy then
		return
	end
	busy = true
	task.spawn(function()
		while #waiting > 0 do
			local nextShow = table.remove(waiting, 1) :: () -> ()
			-- One card that fails must not hold up all the ones after it.
			local ok, problem = pcall(nextShow)
			if not ok then
				warn(`[Moments] {problem}`)
			end
		end
		busy = false
	end)
end

local sounds: { [string]: Sound } = {}

function Moments.sound(name: "Win" | "Find")
	local volume = Config.Moments.Volume
	if WorldSound.has(name) then
		local sound = sounds[name] or WorldSound.create(SoundService, 10, 100)
		sounds[name] = sound
		WorldSound.play(sound, name, volume, 1)
		return
	end
	for i, speed in { 1.2, 1.5, 1.8, 2.4 } do
		task.delay((i - 1) * 0.1, function()
			local tick = Instance.new("Sound")
			tick.SoundId = Config.Sounds.Click
			tick.Volume = volume
			tick.PlaybackSpeed = speed
			tick.Parent = SoundService
			tick:Play()
			Debris:AddItem(tick, 2)
		end)
	end
end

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
	local place = UDim2.fromScale(0.5, 0.34) -- the same spot as a new find for the book
	local screen = Ui.getMessageScreen()
	local card = Instance.new("Frame")
	card.Name = "QuestDone"
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = place
	card.Size = UDim2.fromOffset(WIDTH, HEIGHT)
	card.BackgroundColor3 = Ui.Colors.Panel
	card.Parent = screen
	Ui.chunky(card, 20, 4)
	Ui.topper(card, 150)
	Look.disc(card, Look.icon("Gift"), 84, Vector2.new(17, 17))
	for i, line in
		{
			{ Name = "Kicker", Text = kicker, Height = 24, Color = Ui.Colors.Good },
			{ Name = "Title", Text = title, Height = 34, Color = Ui.Colors.Text },
			{ Name = "Reward", Text = reward, Height = 24, Color = Ui.Colors.Gold },
		}
	do
		Ui.label({
			Name = line.Name,
			Text = line.Text,
			Size = UDim2.new(1, -134, 0, line.Height),
			Position = UDim2.fromOffset(116, ({ 14, 41, 80 })[i]),
			Color = line.Color,
			Parent = card,
		})
	end

	local pop = Instance.new("UIScale")
	pop.Scale = 0.5
	pop.Parent = card
	TweenService:Create(pop, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	confetti(place, screen)
	Moments.sound("Win")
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
