--!strict
--[[
	RebirthController: the window at the rebirth gate.

	Shows what a rebirth gives, what it takes away and what stays. It takes two
	taps, because it can't be undone. The server (RebirthService) checks the
	price and the place, and does the trade.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Drones = require(ReplicatedStorage.Shared.Drones)
local Rebirths = require(ReplicatedStorage.Shared.Rebirths)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local HudController = require(script.Parent.HudController)
local PromptLock = require(script.Parent.Parent.PromptLock)
local Ui = require(script.Parent.Parent.Ui)

local player = Players.LocalPlayer

local RebirthController = {}

local TAG = "RebirthPrompt"
local PURPLE = Color3.fromRGB(150, 84, 235)
local GRAY = Color3.fromRGB(120, 122, 168)
local SURE_FOR = 4 -- seconds the "are you sure" tap waits
local FREE = Config.Rebirth.StudioTest and RunService:IsStudio()

type Window = {
	frame: Frame,
	title: TextLabel,
	gains: { TextLabel },
	losses: { TextLabel },
	rocket: TextLabel,
	button: TextButton,
}

local window: Window? = nil
local gate: BasePart? = nil -- the gate whose window is open
local sureUntil = 0
local busy = false

local function coins(): number
	local value = player:GetAttribute("Coins")
	return if typeof(value) == "number" then value else 0
end

local function canPay(cost: number): boolean
	return FREE or coins() >= cost
end

local function refresh()
	local view = window
	if view == nil or not view.frame.Visible then
		return
	end
	local count = Rebirths.of(player)
	local cost = Rebirths.cost(count)
	local rules = Config.Rebirth
	local after = if cost then count + 1 else count
	view.title.Text = if cost then `Rebirth {after}` else `All {count} rebirths done!`

	-- "x1.5 to x2 Coins", or only what you have once there are no more.
	local function change(now: string, next: string, what: string): string
		return if cost and now ~= next then `{now} to {next} {what}` else `{now} {what}`
	end
	local speedNow, speedNext = Rebirths.speed(count), Rebirths.speed(after)
	view.gains[1].Text = change(`x{Rebirths.coins(count)}`, `x{Rebirths.coins(after)}`, "Coins")
	view.gains[2].Text = change(`x{speedNow}`, `x{speedNext}`, "mining speed")
	view.gains[3].Text = change(`x{speedNow}`, `x{speedNext}`, "refinery speed")
	view.gains[4].Text = change(`{Rebirths.discount(count)}%`, `{Rebirths.discount(after)}%`, "off prices")
	local dronesNow, dronesNext = Drones.allowed(count), Drones.allowed(after)
	view.gains[5].Text = if dronesNext == 0
		then `Mining drones from rebirth {Config.Drones.FirstRebirth}`
		elseif dronesNext > dronesNow then `Mining drone {dronesNext} goes on sale`
		else `Up to {dronesNow} mining drones`

	view.losses[1].Text = `All your Coins ({Ui.formatNumber(coins())})`

	local needed = Config.Rocket.RebirthsNeeded
	view.rocket.Text = if count >= needed
		then "You can build the rocket!"
		else `Rebirths to start the rocket: {count} of {needed}`

	local button = view.button
	if cost == nil then
		button.Text = `Maximum reached ({rules.Max})`
		button.BackgroundColor3 = GRAY
	elseif busy then
		button.Text = "..."
		button.BackgroundColor3 = GRAY
	elseif not canPay(cost) then
		button.Text = `Need {Ui.formatNumber(cost - coins())} more Coins`
		button.BackgroundColor3 = Ui.Colors.Bad
	elseif os.clock() < sureUntil then
		button.Text = "Sure? Tap again to start over"
		button.BackgroundColor3 = Ui.Colors.Accent
	else
		button.Text = if FREE then "Rebirth (free in Studio)" else `Rebirth for {Ui.formatNumber(cost)} Coins`
		button.BackgroundColor3 = Ui.Colors.Good
	end
end

function RebirthController.close()
	gate = nil
	sureUntil = 0
	if window then
		Ui.setOpen(window.frame, false)
	end
	PromptLock.set("Rebirth", false)
end

local function open(part: BasePart)
	local view = window
	if view == nil then
		return
	end
	gate = part
	sureUntil = 0
	Ui.setOpen(view.frame, true)
	PromptLock.set("Rebirth", true)
	refresh()
end

-- A flash of light with the new number in it.
local function celebrate(count: number)
	local flash = Instance.new("Frame")
	flash.Name = "RebirthFlash"
	flash.Size = UDim2.fromScale(2, 2) -- the screen is scaled, so cover more than all of it
	flash.Position = UDim2.fromScale(0.5, 0.5)
	flash.AnchorPoint = Vector2.new(0.5, 0.5)
	flash.BackgroundColor3 = Color3.fromRGB(236, 220, 255)
	flash.Parent = Ui.getMessageScreen()
	local words = Ui.label({
		Name = "Words",
		Text = `Rebirth {count}!`,
		Size = UDim2.fromOffset(620, 120),
		Position = UDim2.fromScale(0.5, 0.4),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Color = Ui.Colors.Gold,
		Parent = Ui.getMessageScreen(),
	})
	Ui.outline(words, 5)
	TweenService:Create(flash, TweenInfo.new(1.2), { BackgroundTransparency = 1 }):Play()
	task.delay(2.2, function()
		flash:Destroy()
		words:Destroy()
	end)
end

local function press()
	local cost = Rebirths.cost(Rebirths.of(player))
	if busy or cost == nil or not canPay(cost) then
		return
	end
	local now = os.clock()
	if now >= sureUntil then
		sureUntil = now + SURE_FOR
		refresh()
		task.delay(SURE_FOR + 0.05, refresh)
		return
	end
	sureUntil = 0
	busy = true
	refresh()
	local worked, ok, message = pcall(function()
		return Remotes.get().Rebirth:InvokeServer(Rebirths.of(player))
	end)
	busy = false
	if worked and ok == true then
		RebirthController.close()
		celebrate(Rebirths.of(player))
	else
		HudController.notify(if worked then tostring(message) else "That didn't go through. Please try again.", "bad")
		refresh()
	end
end

-- A box with a heading and one line of text per entry.
local function box(parent: Instance, x: number, heading: string, color: Color3, lines: { string }): { TextLabel }
	local frame = Instance.new("Frame")
	frame.Name = heading
	frame.Position = UDim2.fromOffset(x, 82)
	frame.Size = UDim2.fromOffset(312, 206)
	frame.BackgroundColor3 = Ui.Colors.Well
	frame.Parent = parent
	Ui.corner(frame, 16)
	Ui.stroke(frame, Ui.Colors.Outline, 3)
	Ui.label({
		Name = "Heading",
		Text = heading,
		Size = UDim2.new(1, -24, 0, 32),
		Position = UDim2.fromOffset(12, 10),
		Color = color,
		Parent = frame,
	})
	local labels: { TextLabel } = {}
	for i, text in lines do
		table.insert(
			labels,
			Ui.label({
				Name = "Line" .. i,
				Text = text,
				Size = UDim2.new(1, -28, 0, 28),
				Position = UDim2.fromOffset(14, 46 + (i - 1) * 31),
				Parent = frame,
			})
		)
	end
	return labels
end

local function build(): Window
	local frame = Instance.new("Frame")
	frame.Name = "RebirthPanel"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromOffset(676, 462)
	frame.BackgroundColor3 = Ui.Colors.Card
	frame.Active = true
	frame.Visible = false
	frame.ZIndex = 10
	frame.Parent = Ui.getScreen()
	Ui.chunky(frame, 24, 5)
	Ui.fit(frame)

	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, -92, 0, 58)
	header.Position = UDim2.fromOffset(10, 10)
	header.BackgroundColor3 = PURPLE
	header.Parent = frame
	Ui.chunky(header, 18, 3)
	local title = Ui.label({
		Name = "Title",
		Text = "Rebirth",
		Size = UDim2.new(1, -28, 0, 38),
		Position = UDim2.fromOffset(14, 10),
		Parent = header,
	})
	Ui.button({
		Name = "Close",
		Text = "X",
		Size = UDim2.fromOffset(60, 58),
		Position = UDim2.new(1, -12, 0, 10),
		AnchorPoint = Vector2.new(1, 0),
		Color = Ui.Colors.Bad,
		Parent = frame,
	}).Activated
		:Connect(RebirthController.close)

	local gains = box(frame, 16, "You get, for good", Ui.Colors.Good, { "", "", "", "", "" })
	local losses = box(frame, 348, "You lose", Color3.fromRGB(255, 128, 118), {
		"All your Coins",
		"Pickaxes and backpack",
		"Machines and beacons",
		"The warehouse",
	})
	Ui.label({
		Name = "Keeps",
		Text = "You keep quests, titles, rocket, book and passes. Coins you bought are lost too.",
		Size = UDim2.new(1, -40, 0, 26),
		Position = UDim2.fromOffset(20, 300),
		Color = Ui.Colors.Soft,
		Parent = frame,
	})
	local rocket = Ui.label({
		Name = "Rocket",
		Text = "",
		Size = UDim2.new(1, -40, 0, 28),
		Position = UDim2.fromOffset(20, 330),
		Color = Ui.Colors.Gold,
		Parent = frame,
	})
	local button = Ui.button({
		Name = "Rebirth",
		Text = "Rebirth",
		Size = UDim2.fromOffset(460, 76),
		Position = UDim2.new(0.5, 0, 0, 370),
		AnchorPoint = Vector2.new(0.5, 0),
		Color = Ui.Colors.Good,
		Parent = frame,
	})
	button.Activated:Connect(press)
	return { frame = frame, title = title, gains = gains, losses = losses, rocket = rocket, button = button }
end

-- Only the gate on your own plot works for you.
local function setUpPrompt(prompt: Instance)
	if not prompt:IsA("ProximityPrompt") then
		return
	end
	local plot = prompt:FindFirstAncestorOfClass("Model")
	prompt.Enabled = plot ~= nil and plot:GetAttribute("Index") == player:GetAttribute("PlotIndex")
end

local function setUpPrompts()
	for _, prompt in CollectionService:GetTagged(TAG) do
		setUpPrompt(prompt)
	end
end

local function walkedAway(part: BasePart): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root == nil or not root:IsA("BasePart") or (root.Position - part.Position).Magnitude > Config.Stations.Range
end

function RebirthController.init()
	window = build()
	CollectionService:GetInstanceAddedSignal(TAG):Connect(function(prompt)
		setUpPrompt(prompt)
	end)
	player:GetAttributeChangedSignal("PlotIndex"):Connect(setUpPrompts)
	setUpPrompts()

	ProximityPromptService.PromptTriggered:Connect(function(prompt, who)
		local part = prompt.Parent
		if who == player and prompt.Name == TAG and part and part:IsA("BasePart") then
			open(part)
		end
	end)
	for _, name in { "Coins", "Rebirths" } do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end
	task.spawn(function()
		while true do
			task.wait(0.25)
			local part = gate
			if part and walkedAway(part) then
				RebirthController.close()
			end
		end
	end)
end

return RebirthController
