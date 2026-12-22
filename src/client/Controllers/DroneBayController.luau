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
local PromptLock = require(script.Parent.Parent.PromptLock)
local Ui = require(script.Parent.Parent.Ui)

local player = Players.LocalPlayer

local DroneBayController = {}

local TAG = "DroneBayPrompt"
local WIDTH, HEIGHT = 780, 452
local SIDE = 270 -- width of the picture
local TEAL = Color3.fromRGB(34, 156, 196)
local GRAY = Color3.fromRGB(120, 122, 168)
local UNLIT = Color3.fromRGB(58, 58, 92)
local FREE = Config.Drones.StudioFreeUpgrades and RunService:IsStudio()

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
		return percent(Drones.starChance(levels))
	end
	return `{math.round(Drones.offlineMinutes(levels) * 60)} s`
end

local ABOUT: { [string]: string } = {
	Drill = "of refinery income per drone",
	Scanner = `chance of a star haul (x{Config.Drones.StarHaul} pay)`,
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

	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, -92, 0, 58)
	header.Position = UDim2.fromOffset(10, 10)
	header.BackgroundColor3 = TEAL
	header.Parent = window
	Ui.chunky(header, 18, 3)
	Ui.label({
		Name = "Title",
		Text = "Drone Bay",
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
		Parent = window,
	}).Activated
		:Connect(DroneBayController.close)

	-- Your drone.
	local stage = Instance.new("Frame")
	stage.Name = "Stage"
	stage.Position = UDim2.fromOffset(16, 82)
	stage.Size = UDim2.fromOffset(SIDE, HEIGHT - 98)
	stage.BackgroundColor3 = TEAL:Lerp(Ui.Colors.Outline, 0.45)
	stage.Parent = window
	Ui.corner(stage, 18)
	Ui.stroke(stage, Ui.Colors.Outline, 3)
	Ui.shade(stage, 0.45)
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
	local height = (HEIGHT - 98 - (#Drones.UpgradeIds - 1) * 10) / #Drones.UpgradeIds
	for i, id in Drones.UpgradeIds do
		local color = COLORS[id]
		local box = Instance.new("Frame")
		box.Name = id
		box.Position = UDim2.fromOffset(left, 82 + (i - 1) * (height + 10))
		box.Size = UDim2.fromOffset(WIDTH - left - 16, height)
		box.BackgroundColor3 = Ui.Colors.Well
		box.Parent = window
		Ui.corner(box, 16)
		Ui.stroke(box, Ui.Colors.Outline, 3)
		local band = Instance.new("Frame")
		band.Name = "Band"
		band.Position = UDim2.fromOffset(8, 10)
		band.Size = UDim2.new(0, 8, 1, -20)
		band.BackgroundColor3 = color
		band.Parent = box
		Ui.corner(band, 4)
		local name = Ui.label({
			Name = "Name",
			Text = Config.Drones.Upgrades[id].DisplayName,
			Size = UDim2.fromOffset(130, 30),
			Position = UDim2.fromOffset(28, 8),
			Color = color,
			Parent = box,
		})
		name.TextXAlignment = Enum.TextXAlignment.Left
		local now = Ui.label({
			Name = "Now",
			Text = "",
			Size = UDim2.fromOffset(244, 26),
			Position = UDim2.fromOffset(28, 42),
			Parent = box,
		})
		now.TextXAlignment = Enum.TextXAlignment.Left
		local about = Ui.label({
			Name = "About",
			Text = ABOUT[id],
			Size = UDim2.fromOffset(244, 20),
			Position = UDim2.fromOffset(28, 72),
			Color = Ui.Colors.Soft,
			Parent = box,
		})
		about.TextXAlignment = Enum.TextXAlignment.Left
		local pips: { Frame } = {}
		for level = 1, Drones.maxLevel(id) do
			local pip = Instance.new("Frame")
			pip.Name = "Pip" .. level
			pip.Position = UDim2.fromOffset(162 + (level - 1) * 23, 15)
			pip.Size = UDim2.fromOffset(18, 18)
			pip.BackgroundColor3 = UNLIT
			pip.Parent = box
			Ui.corner(pip, 5)
			Ui.stroke(pip, Ui.Colors.Outline, 2)
			table.insert(pips, pip)
		end
		local button = Ui.button({
			Name = "Buy",
			Text = "",
			Size = UDim2.fromOffset(150, 68),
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
		note.Text = if drones == 0
			then `First drone at rebirth {Config.Drones.FirstRebirth}`
			else "Upgrades work on all, and stay for good"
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
				row.Button.BackgroundColor3 = GRAY
			elseif drones == 0 then
				row.Button.Text = "LOCKED"
				row.Button.BackgroundColor3 = GRAY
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
