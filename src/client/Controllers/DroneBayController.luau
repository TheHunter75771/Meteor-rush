--!strict
--[[
	DroneBayController: the window at the Drone Bay, where drones are upgraded.

	Your drone turns on the left, with its skin and upgrades on. On the right is one
	row per upgrade: what it does now, what the next level does, and a button that buys
	it. The server (DroneService) checks the price and the place.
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
local BuySound = require(script.Parent.Parent.BuySound)
local DroneModel = require(script.Parent.Parent.DroneModel)
local HudController = require(script.Parent.HudController)
local Look = require(script.Parent.Parent.Look)
local PromptLock = require(script.Parent.Parent.PromptLock)
local Ui = require(script.Parent.Parent.Ui)

local player = Players.LocalPlayer

local DroneBayController = {}

local TAG = "DroneBayPrompt"
local WIDTH, HEIGHT = 800, 446
local TOP = 72 -- where the picture and the rows start
local SIDE = 270 -- width of the picture
local TEAL = Color3.fromRGB(30, 130, 166)
local UNLIT = Color3.fromRGB(38, 44, 56)
local PICTURES: { [string]: string } = { Drill = "PickSteel", Scanner = "Scanner", Battery = "Battery" }
local FREE = Config.Drones.StudioFree and RunService:IsStudio()

-- The same colors as the lights on the bay's board.
local COLORS: { [string]: Color3 } = {
	Drill = Color3.fromRGB(255, 140, 60),
	Scanner = Color3.fromRGB(190, 120, 255),
	Battery = Color3.fromRGB(110, 235, 120),
}

type Row = {
	Name: TextLabel,
	Now: TextLabel,
	Pips: { Frame },
	Button: TextButton,
}

local frame: Frame? = nil
local bay: BasePart? = nil -- the bay whose window is open
local refresh: () -> () = function() end
local onOpen: () -> () = function() end

local function attribute(name: string): number
	local value = player:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

local function levelsNow(): Drones.Levels
	local levels: Drones.Levels = {}
	for _, id in Drones.UpgradeIds do
		levels[id] = attribute("Drone" .. id)
	end
	return levels
end

-- "7.5%", without a zero at the end.
local function percent(share: number): string
	return `{math.round(share * 1000) / 10}%`
end

-- What an upgrade gives at these levels.
local function effect(id: string, levels: Drones.Levels): string
	if id == "Drill" then
		return percent(Drones.share(levels))
	elseif id == "Scanner" then
		local every = Drones.starEvery(levels)
		return if every then `{every} trips` else "none"
	end
	return `{math.round(Drones.offlineMinutes(levels) * 60)} s`
end

local ABOUT: { [string]: string } = {
	Drill = "of refinery income per drone",
	Scanner = `for each star haul (x{Config.Drones.StarHaul} pay)`,
	Battery = "of income per hour away",
}

function DroneBayController.close()
	bay = nil
	if frame then
		Ui.setOpen(frame, false)
	end
	PromptLock.set("DroneBay", false)
end

local function open(part: BasePart)
	if frame then
		bay = part
		Ui.setOpen(frame, true)
		PromptLock.set("DroneBay", true)
		onOpen()
	end
end

local function build(): Frame
	local window = Instance.new("Frame")
	window.Name = "DronePanel"
	window.AnchorPoint = Vector2.new(0.5, 0.5)
	window.Position = UDim2.fromScale(0.5, 0.5)
	window.Size = UDim2.fromOffset(WIDTH, HEIGHT)
	window.BackgroundColor3 = Ui.Colors.Card
	window.Active = true
	window.Visible = false
	window.ZIndex = 10
	window.Parent = Ui.getScreen()
	Ui.chunky(window, 24, 5)
	Ui.fit(window)

	Look.header(window, "Drone Bay", TEAL, Look.icon("Drone"))
	Look.close(window, DroneBayController.close)

	-- Your drone.
	local stage = Look.scene(
		window,
		Vector2.new(SIDE, HEIGHT - TOP - 16),
		Vector2.new(16, TOP),
		{ Color = TEAL, Rays = true, Stars = 20 }
	).Frame
	local view = DroneModel.viewport(stage)
	view.Frame.Size = UDim2.new(1, 0, 1, -96)
	local count = Ui.label({
		Name = "Count",
		Text = "",
		Size = UDim2.new(1, -20, 0, 32),
		Position = UDim2.new(0, 10, 1, -92),
		Parent = stage,
	})
	local note = Ui.label({
		Name = "Note",
		Text = "",
		Size = UDim2.new(1, -20, 0, 20),
		Position = UDim2.new(0, 10, 1, -56),
		Color = Ui.Colors.Soft,
		Parent = stage,
	})
	Ui.label({
		Name = "Skins",
		Text = if Config.Cosmetics.DroneSkins then "Drone skins: Skin Stall, village market" else "",
		Size = UDim2.new(1, -20, 0, 20),
		Position = UDim2.new(0, 10, 1, -30),
		Color = Ui.Colors.Soft,
		Parent = stage,
	})

	-- One row per upgrade.
	local rows: { [string]: Row } = {}
	local busy = false
	local left = SIDE + 32
	local height = (HEIGHT - TOP - 16 - (#Drones.UpgradeIds - 1) * 10) / #Drones.UpgradeIds
	for i, id in Drones.UpgradeIds do
		local color = COLORS[id]
		local box = Instance.new("Frame")
		box.Name = id
		box.Position = UDim2.fromOffset(left, TOP + (i - 1) * (height + 10))
		box.Size = UDim2.fromOffset(WIDTH - left - 16, height)
		box.BackgroundColor3 = Ui.Colors.Panel
		box.Parent = window
		Ui.chunky(box, 16, 3)
		local disc = Look.disc(box, Look.icon(PICTURES[id]), 62, Vector2.new(12, 0))
		disc.AnchorPoint = Vector2.new(0, 0.5)
		disc.Position = UDim2.new(0, 12, 0.5, 0)
		local name = Ui.label({
			Name = "Name",
			Text = Config.Drones.Upgrades[id].DisplayName,
			Size = UDim2.fromOffset(100, 28),
			Position = UDim2.fromOffset(84, 10),
			Color = color,
			Parent = box,
		})
		name.TextXAlignment = Enum.TextXAlignment.Left
		local now = Ui.label({
			Name = "Now",
			Text = "",
			Size = UDim2.fromOffset(222, 26),
			Position = UDim2.fromOffset(84, 42),
			Parent = box,
		})
		now.TextXAlignment = Enum.TextXAlignment.Left
		local about = Ui.label({
			Name = "About",
			Text = ABOUT[id],
			Size = UDim2.fromOffset(222, 20),
			Position = UDim2.fromOffset(84, 72),
			Color = Ui.Colors.Soft,
			Parent = box,
		})
		about.TextXAlignment = Enum.TextXAlignment.Left
		local pips: { Frame } = {}
		for level = 1, Drones.maxLevel(id) do
			local pip = Instance.new("Frame")
			pip.Name = "Pip" .. level
			pip.Position = UDim2.fromOffset(190 + (level - 1) * 23, 15)
			pip.Size = UDim2.fromOffset(18, 18)
			pip.BackgroundColor3 = UNLIT
			pip.Parent = box
			Ui.tube(pip, 4)
			Ui.stroke(pip, Ui.Colors.Outline, 2)
			table.insert(pips, pip)
		end
		local button = Ui.button({
			Name = "Buy",
			Text = "",
			Size = UDim2.fromOffset(148, 64),
			Position = UDim2.new(1, -14, 0.5, 0),
			AnchorPoint = Vector2.new(1, 0.5),
			Parent = box,
		})
		rows[id] = { Name = name, Now = now, Pips = pips, Button = button }
		button.Activated:Connect(function()
			if busy then
				return
			end
			busy = true
			local worked, ok, message = pcall(function()
				return Remotes.get().UpgradeDrones:InvokeServer(id, attribute("Drone" .. id))
			end)
			busy = false
			if worked and ok == true then
				BuySound.bought()
			end
			HudController.notify(
				if worked then tostring(message) else "That didn't go through. Please try again.",
				if worked and ok == true then "good" else "bad"
			)
		end)
	end

	local shown = "" -- the look in the picture, so it is only rebuilt when it changes
	refresh = function()
		if not window.Visible then
			return
		end
		local levels, rebirths, coins = levelsNow(), Rebirths.of(player), attribute("Coins")
		local drones = attribute("Drones")
		count.Text = if drones == 1 then "1 drone" else `{drones} drones`
		note.Text = if drones == 0 then Drones.howToStart(rebirths) else "Upgrades work on all, and stay for good"
		for _, id in Drones.UpgradeIds do
			local row = rows[id]
			local level = Drones.levelOf(levels, id)
			local price = Drones.price(levels, id, rebirths)
			if price then
				local after = table.clone(levels)
				after[id] = level + 1
				row.Now.Text = `{effect(id, levels)} to {effect(id, after)}`
			else
				row.Now.Text = effect(id, levels)
			end
			for i, pip in row.Pips do
				pip.BackgroundColor3 = if i <= level then COLORS[id] else UNLIT
			end
			if price == nil then
				row.Button.Text = "MAX"
				row.Button.BackgroundColor3 = Ui.Colors.Off
			elseif drones == 0 then
				row.Button.Text = "LOCKED"
				row.Button.BackgroundColor3 = Ui.Colors.Off
			else
				row.Button.Text = if FREE then "FREE TEST" else Ui.formatNumber(price)
				row.Button.BackgroundColor3 = if FREE or coins >= price then Ui.Colors.Good else Ui.Colors.Bad
			end
		end
		local skin = player:GetAttribute("WornDrone")
		local look: DroneModel.Look =
			{ IsMine = true, Skin = if typeof(skin) == "string" then skin else "", Levels = levels }
		local key = DroneModel.key(look)
		if key ~= shown then
			shown = key
			view.Show(look)
		end
	end
	onOpen = refresh

	RunService.RenderStepped:Connect(function()
		if window.Visible then
			view.Step(os.clock())
		end
	end)
	return window
end

-- Only the bay on your own plot works for you.
local function setUpPrompts()
	for _, prompt in CollectionService:GetTagged(TAG) do
		if prompt:IsA("ProximityPrompt") then
			local plot = prompt:FindFirstAncestorOfClass("Model")
			prompt.Enabled = plot ~= nil and plot:GetAttribute("Index") == player:GetAttribute("PlotIndex")
		end
	end
end

local function walkedAway(part: BasePart): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root == nil or not root:IsA("BasePart") or (root.Position - part.Position).Magnitude > Config.Stations.Range
end

function DroneBayController.init()
	frame = build()
	CollectionService:GetInstanceAddedSignal(TAG):Connect(setUpPrompts)
	player:GetAttributeChangedSignal("PlotIndex"):Connect(setUpPrompts)
	setUpPrompts()

	ProximityPromptService.PromptTriggered:Connect(function(prompt, who)
		local part = prompt.Parent
		if who == player and prompt.Name == TAG and part and part:IsA("BasePart") then
			open(part)
		end
	end)
	local watched = { "Coins", "Rebirths", "Drones", "WornDrone" }
	for _, id in Drones.UpgradeIds do
		table.insert(watched, "Drone" .. id)
	end
	for _, name in watched do
		player:GetAttributeChangedSignal(name):Connect(function()
			refresh()
		end)
	end
	task.spawn(function()
		while true do
			task.wait(0.25)
			local part = bay
			if part and walkedAway(part) then
				DroneBayController.close()
			end
		end
	end)
end

return DroneBayController
