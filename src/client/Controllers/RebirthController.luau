--!strict
--[[
	RebirthController: the rebirth gate in the hidden cave, and its window.

	The gate is asleep until this player has found it (Elder Maren's last quests). It
	wakes up with a short film when they walk up to it, and a rebirth is one too
	(GateFilm).

	Shows what a rebirth gives, what it takes away and what stays. It takes two
	taps, because it can't be undone. The server (RebirthService) checks the
	price and the place, and does the trade.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Drones = require(ReplicatedStorage.Shared.Drones)
local Rebirths = require(ReplicatedStorage.Shared.Rebirths)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local HudController = require(script.Parent.HudController)
local QuestController = require(script.Parent.QuestController)
local GateFilm = require(script.Parent.Parent.GateFilm)
local Look = require(script.Parent.Parent.Look)
local PromptLock = require(script.Parent.Parent.PromptLock)
local Ui = require(script.Parent.Parent.Ui)
local UiSound = require(script.Parent.Parent.UiSound)

local player = Players.LocalPlayer

local RebirthController = {}

local TAG = "RebirthPrompt"
local GATE_TAG = "RebirthGate"
local GLOW = Color3.fromRGB(176, 96, 255)
local ASLEEP = Color3.fromRGB(58, 46, 78)
local LIT = Color3.fromRGB(255, 214, 90)
local UNLIT = Color3.fromRGB(44, 40, 58)
local PURPLE = Color3.fromRGB(124, 70, 196)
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
local filming = false
-- The gate just woke up, but the player hasn't walked up to it yet. In Studio it is
-- always awake, so there the film plays on the first visit.
local wakeDue = FREE
local wasAsleep = false

local repaint: () -> () -- draws the gate again after a film

local function coins(): number
	local value = player:GetAttribute("Coins")
	return if typeof(value) == "number" then value else 0
end

local function isAwake(): boolean
	return not wakeDue and (FREE or QuestController.isGateOpen())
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
		button.BackgroundColor3 = Ui.Colors.Off
	elseif busy then
		button.Text = "..."
		button.BackgroundColor3 = Ui.Colors.Off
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

-- Asks the server for the rebirth. Also gives the words that celebrate it.
local function trade(): (boolean, string, string)
	local worked, ok, message = pcall(function()
		return Remotes.get().Rebirth:InvokeServer(Rebirths.of(player))
	end)
	if not (worked and ok == true) then
		HudController.notify(if worked then tostring(message) else "That didn't go through. Please try again.", "bad")
		return false, "", ""
	end
	local count = Rebirths.of(player)
	local below = if count == Config.Rocket.RebirthsNeeded
		then "You can build the rocket now!"
		else `x{Rebirths.coins(count)} Coins and x{Rebirths.speed(count)} speed, for good`
	return true, `Rebirth {count}!`, below
end

local function press()
	local cost = Rebirths.cost(Rebirths.of(player))
	if busy then
		return
	elseif cost == nil or not canPay(cost) then
		UiSound.play("Bad")
		return
	end
	local now = os.clock()
	if now >= sureUntil then
		sureUntil = now + SURE_FOR
		refresh()
		task.delay(SURE_FOR + 0.05, refresh)
		return
	end
	local model = gate and gate:FindFirstAncestorOfClass("Model")
	busy = true
	filming = true
	RebirthController.close() -- the film needs the screen
	if model == nil or not GateFilm.rebirth(model, trade) then
		if trade() then
			UiSound.play("Rebirth") -- the film has its own
		end
	end
	busy = false
	filming = false
	repaint()
end

-- A box with a heading, and a picture and some text per entry.
local function box(parent: Instance, x: number, heading: string, color: Color3, lines: { { string } }): { TextLabel }
	local frame = Instance.new("Frame")
	frame.Name = heading
	frame.Position = UDim2.fromOffset(x, 74)
	frame.Size = UDim2.fromOffset(316, 226)
	frame.BackgroundColor3 = Ui.Colors.Panel
	frame.Parent = parent
	Ui.chunky(frame, 16, 3)
	local band = Look.box("Band", UDim2.new(1, -14, 0, 36), UDim2.fromOffset(7, 7), color, frame)
	Ui.chunky(band, 12, 2)
	Ui.label({
		Name = "Heading",
		Text = heading,
		Size = UDim2.new(1, -24, 0, 26),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = band,
	})
	local labels: { TextLabel } = {}
	for i, line in lines do
		local y = 49 + (i - 1) * 34
		Look.disc(frame, Look.icon(line[1]), 30, Vector2.new(10, y))
		local label = Look.leftLabel(frame, "Line" .. i, Vector2.new(262, 25), Vector2.new(48, y + 2))
		label.Text = line[2]
		table.insert(labels, label)
	end
	return labels
end

local function build(): Window
	local frame = Instance.new("Frame")
	frame.Name = "RebirthPanel"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromOffset(676, 464)
	frame.BackgroundColor3 = Ui.Colors.Card
	frame.Active = true
	frame.Visible = false
	frame.ZIndex = 10
	frame.Parent = Ui.getScreen()
	Ui.chunky(frame, 24, 5)
	Ui.fit(frame)

	local _, title = Look.header(frame, "Rebirth", PURPLE, Look.icon("Rebirth"))
	title.Size = UDim2.new(1, -76, 0, title.Size.Y.Offset) -- "All 10 rebirths done!" is long
	Look.close(frame, RebirthController.close)

	local gains = box(frame, 16, "You get, for good", Ui.Colors.Good, {
		{ "Coin", "" },
		{ "PickSteel", "" },
		{ "Gear", "" },
		{ "Gift", "" },
		{ "Drone", "" },
	})
	local losses = box(frame, 344, "You lose", Ui.Colors.Bad, {
		{ "Coin", "All your Coins" },
		{ "Bag2", "Pickaxes and backpack" },
		{ "Gear", "Machines and beacons" },
		{ "Warehouse", "The warehouse" },
	})
	Ui.label({
		Name = "Keeps",
		Text = "You keep quests, titles, rocket, book and passes. Coins you bought are lost too.",
		Size = UDim2.new(1, -40, 0, 26),
		Position = UDim2.fromOffset(20, 308),
		Color = Ui.Colors.Soft,
		Parent = frame,
	})
	local rocket = Ui.label({
		Name = "Rocket",
		Text = "",
		Size = UDim2.new(1, -40, 0, 28),
		Position = UDim2.fromOffset(20, 336),
		Color = Ui.Colors.Gold,
		Parent = frame,
	})
	local button = Ui.button({
		Name = "Rebirth",
		Text = "Rebirth",
		Size = UDim2.fromOffset(460, 72),
		Position = UDim2.new(0.5, 0, 0, 374),
		AnchorPoint = Vector2.new(0.5, 0),
		Color = Ui.Colors.Good,
		Parent = frame,
	})
	button.Activated:Connect(press)
	return { frame = frame, title = title, gains = gains, losses = losses, rocket = rocket, button = button }
end

-- Everyone shares the gate, but it looks the way it is for this player: asleep until
-- they have found it, then with a light for each of their rebirths.
local function paintGate(model: Instance)
	local awake = isAwake()
	local count = Rebirths.of(player)
	local cost = Rebirths.cost(count)
	for _, thing in model:GetDescendants() do
		if thing:IsA("ProximityPrompt") or thing:IsA("PointLight") or thing:IsA("ParticleEmitter") then
			thing.Enabled = awake
		elseif thing:IsA("TextLabel") then
			if thing.Name == "Count" then
				thing.Text = if not awake
					then "The ring is asleep"
					elseif count == 0 then "Start over with better buffs"
					else `{count} of {Config.Rebirth.Max} done: x{Rebirths.coins(count)} Coins`
			elseif thing.Name == "Price" then
				thing.Text = if not awake
					then "Elder Maren knows its story"
					elseif cost then `{Ui.formatNumber(cost)} COINS`
					else "ALL DONE"
			end
		elseif thing:IsA("BasePart") then
			local number = thing:GetAttribute("Number")
			if thing.Name == "Portal" then
				thing.Transparency = if awake then 0.55 else 1
			elseif thing.Name == "PadEdge" or thing.Name == "RingGlow" then
				thing.Color = if awake then GLOW else ASLEEP
				thing.Material = if awake then Enum.Material.Neon else Enum.Material.SmoothPlastic
			elseif typeof(number) == "number" then
				local lit = awake and number <= count
				thing.Color = if lit then LIT else UNLIT
				thing.Material = if lit then Enum.Material.Neon else Enum.Material.SmoothPlastic
			end
		end
	end
end

local painted = "" -- how the gate looked last, so it is only painted again when that changes
local function paintGates()
	local look = `{isAwake()} {Rebirths.of(player)}`
	if look == painted then
		return
	end
	painted = look
	for _, model in CollectionService:GetTagged(GATE_TAG) do
		paintGate(model)
	end
end

function repaint()
	painted = ""
	paintGates()
end

-- The first time a player walks up to the ring after it woke, it wakes before their eyes.
local function wakeNearby()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not wakeDue or filming or root == nil or not root:IsA("BasePart") then
		return
	end
	for _, model in CollectionService:GetTagged(GATE_TAG) do
		local portal = model:FindFirstChild("Portal")
		if
			model:IsA("Model")
			and portal
			and portal:IsA("BasePart")
			and (portal.Position - root.Position).Magnitude < Config.Cutscenes.WakeDistance
			and not Ui.isFocused()
		then
			filming = true
			GateFilm.wake(model)
			filming, wakeDue = false, false
			repaint()
			return
		end
	end
end

-- Says once per rebirth that there are enough Coins for the next one, and where to go.
local toldFor = -1
local function tellWhenReady()
	local count = Rebirths.of(player)
	local cost = Rebirths.cost(count)
	if FREE or player:GetAttribute("Quests") == nil or cost == nil or toldFor == count or coins() < cost then
		return
	end
	toldFor = count
	HudController.notify(
		if isAwake()
			then "You can pay for a rebirth! The ring is behind the waterfall."
			else "You can pay for a rebirth! Elder Maren knows where to find one.",
		"good",
		"Info"
	)
end

local function walkedAway(part: BasePart): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root == nil or not root:IsA("BasePart") or (root.Position - part.Position).Magnitude > Config.Stations.Range
end

function RebirthController.init()
	window = build()
	-- The gate comes and goes with the part of the map around the player.
	CollectionService:GetInstanceAddedSignal(GATE_TAG):Connect(paintGate)
	QuestController.onChanged(function()
		if player:GetAttribute("Quests") ~= nil and not FREE then
			local found = QuestController.isGateOpen()
			if found and wasAsleep and Rebirths.of(player) == 0 then
				wakeDue = true
			end
			wasAsleep = not found
		end
		paintGates()
		task.defer(tellWhenReady)
	end)
	paintGates()

	ProximityPromptService.PromptTriggered:Connect(function(prompt, who)
		local part = prompt.Parent
		if who == player and prompt.Name == TAG and part and part:IsA("BasePart") then
			open(part)
		end
	end)
	for _, name in { "Coins", "Rebirths" } do
		player:GetAttributeChangedSignal(name):Connect(function()
			refresh()
			paintGates()
			task.defer(tellWhenReady) -- the rest of the save arrives with it
		end)
	end
	task.spawn(function()
		while true do
			task.wait(0.25)
			local part = gate
			if part and walkedAway(part) then
				RebirthController.close()
			end
			wakeNearby()
		end
	end)
end

return RebirthController
