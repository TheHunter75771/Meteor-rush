--!strict
--[[
	SettingsController: the settings window and its gear button.

	SettingsController.open() works at any time, also before a save slot is
	picked, because the window has its own screen above everything else.
	A change works right away here and is sent to the server a moment later,
	which remembers it (SettingsService).
]]

local HttpService = game:GetService("HttpService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Settings = require(ReplicatedStorage.Shared.Settings)
local Options = require(script.Parent.Parent.Options)
local SoundMix = require(script.Parent.Parent.SoundMix)
local Look = require(script.Parent.Parent.Look)
local MenuBar = require(script.Parent.Parent.MenuBar)
local TopBar = require(script.Parent.Parent.TopBar)
local Ui = require(script.Parent.Parent.Ui)
local UiSound = require(script.Parent.Parent.UiSound)

local player = Players.LocalPlayer

local SettingsController = {}

local WIDTH, HEIGHT = 624, 414
local ROW_HEIGHT, ROW_GAP = 72, 10
local SEND_AFTER = 1 -- seconds without a change before the server is told

local window: Frame? = nil
local touched = false -- the player changed something, so a late load must not undo it
local edits = 0

local function change(edit: (Settings.Settings) -> ())
	local settings = table.clone(Options.get())
	edit(settings)
	touched = true
	Options.set(settings)
	edits += 1
	local mine = edits
	task.delay(SEND_AFTER, function()
		if mine == edits then
			Remotes.get().SaveSettings:FireServer(settings)
		end
	end)
end

-- The window -----------------------------------------------------------------------

local function row(parent: Instance, index: number, title: string, note: string, picture: string): Frame
	local frame = Instance.new("Frame")
	frame.Name = title
	frame.Size = UDim2.new(1, -32, 0, ROW_HEIGHT)
	frame.Position = UDim2.fromOffset(16, 74 + (index - 1) * (ROW_HEIGHT + ROW_GAP))
	frame.BackgroundColor3 = Ui.Colors.Panel
	frame.Parent = parent
	Ui.chunky(frame, 16, 3)
	Look.disc(frame, Look.icon(picture), 52, Vector2.new(10, 10))
	local name = Ui.label({
		Name = "Title",
		Text = title,
		Size = UDim2.fromOffset(226, 28),
		Position = UDim2.fromOffset(74, 11),
		Parent = frame,
	})
	name.TextXAlignment = Enum.TextXAlignment.Left
	local small = Ui.label({
		Name = "Note",
		Text = note,
		Size = UDim2.fromOffset(226, 19),
		Position = UDim2.fromOffset(74, 42),
		Color = Ui.Colors.Soft,
		Parent = frame,
	})
	small.TextXAlignment = Enum.TextXAlignment.Left
	return frame
end

-- Minus, ten little bars, plus.
local function volumeRow(
	parent: Instance,
	index: number,
	title: string,
	note: string,
	picture: string,
	key: "Effects" | "Nature"
)
	local frame = row(parent, index, title, note, picture)
	local function step(name: string, text: string, x: number, by: number)
		Ui.button({
			Name = name,
			Text = text,
			Size = UDim2.fromOffset(50, 50),
			Position = UDim2.new(1, x, 0.5, 0),
			AnchorPoint = Vector2.new(1, 0.5),
			Color = Ui.Colors.Info,
			Parent = frame,
		}).Activated
			:Connect(function()
				change(function(settings)
					local before: number = (settings :: any)[key]
					local now = math.clamp(before + by, 0, Settings.STEPS);
					(settings :: any)[key] = now
					if now ~= before then
						UiSound.play("Step", 0.8 + 0.5 * now / Settings.STEPS) -- higher is louder
					end
				end)
			end)
	end
	step("Less", "-", -226, -1)
	step("More", "+", -12, 1)
	local meter = Look.box("Meter", UDim2.fromOffset(154, 44), UDim2.new(1, -222, 0.5, 0), Look.Night, frame)
	meter.AnchorPoint = Vector2.new(0, 0.5)
	Ui.well(meter)
	local bars: { Frame } = {}
	for i = 1, Settings.STEPS do
		local bar = Instance.new("Frame")
		bar.Name = "Bar" .. i
		bar.AnchorPoint = Vector2.new(0, 0.5)
		bar.Size = UDim2.fromOffset(11, 32)
		bar.Position = UDim2.new(0, 7 + (i - 1) * 14.2, 0.5, 0)
		bar.BorderSizePixel = 0
		bar.Parent = meter
		Ui.tube(bar, 3)
		table.insert(bars, bar)
	end
	Options.onChanged(function(settings)
		for i, bar in bars do
			bar.BackgroundColor3 = if i <= (settings :: any)[key] then Ui.Colors.Good else Ui.Colors.CardDeep
		end
	end)
end

-- Three buttons, with the chosen one lit.
local function choiceRow(
	parent: Instance,
	index: number,
	title: string,
	picture: string,
	notes: { [string]: string },
	key: string,
	choices: { string }
)
	local frame = row(parent, index, title, "", picture)
	local buttons: { [string]: TextButton } = {}
	for i, choice in choices do
		local button = Ui.button({
			Name = choice,
			Text = choice,
			Size = UDim2.fromOffset(84, 50),
			Position = UDim2.new(1, -12 - (#choices - i) * 90, 0.5, 0),
			AnchorPoint = Vector2.new(1, 0.5),
			Sound = "Pick",
			Parent = frame,
		})
		button.Activated:Connect(function()
			change(function(settings)
				(settings :: any)[key] = choice
			end)
		end)
		buttons[choice] = button
	end
	local note = frame:FindFirstChild("Note") :: TextLabel
	Options.onChanged(function(settings)
		local chosen = (settings :: any)[key]
		note.Text = notes[chosen]
		for choice, button in buttons do
			button.BackgroundColor3 = if choice == chosen then Ui.Colors.Good else Ui.Colors.CardDeep
		end
	end)
end

local function build(): Frame
	local frame = Instance.new("Frame")
	frame.Name = "SettingsWindow"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromOffset(WIDTH, HEIGHT)
	frame.BackgroundColor3 = Ui.Colors.Card
	frame.Active = true -- taps on it don't mine or move the camera
	frame.Visible = false
	frame.Parent = Ui.getMenuScreen()
	Ui.chunky(frame, 24, 5)
	Ui.fit(frame)

	Look.header(frame, "Settings", Ui.Colors.Accent, Ui.gearIcon)
	Look.close(frame, SettingsController.close)

	volumeRow(frame, 1, "Sound effects", "Mining, machines, buttons", "Sound", "Effects")
	volumeRow(frame, 2, "Nature sounds", "Wind, rain, birds, thunder", "Forest", "Nature")
	choiceRow(frame, 3, "Graphics", "Screen", {
		Auto = "Fits your device",
		Low = "Smoother on phones",
		Full = "Everything on",
	}, "Graphics", { "Auto", "Low", "Full" })
	choiceRow(frame, 4, "UI size", "Gear", {
		Small = "More room to see",
		Normal = "Buttons and text",
		Big = "Easier to read",
	}, "UiSize", { "Small", "Normal", "Big" })
	return frame
end

function SettingsController.open()
	if window then
		Ui.setOpen(window, true)
	end
end

function SettingsController.close()
	if window then
		Ui.setOpen(window, false)
	end
end

-- The gear next to the backpack, always in reach. On a phone it is in the menu.
local function buildGear()
	local function toggle()
		if window and Ui.isOpen(window) then
			SettingsController.close()
		else
			SettingsController.open()
		end
	end
	if Ui.isPhone() then
		MenuBar.add({
			Name = "SettingsButton",
			Label = "Settings",
			Order = 60,
			Color = Ui.Colors.Card,
			Icon = Ui.gearIcon,
			Activated = toggle,
		})
		return
	end
	local gear = Ui.button({
		Name = "SettingsButton",
		Text = "",
		Size = UDim2.fromOffset(TopBar.HEIGHT, TopBar.HEIGHT),
		Position = UDim2.fromOffset(TopBar.WIDTH - TopBar.HEIGHT, 0),
		Color = Ui.Colors.Card,
		Parent = TopBar.getRow(),
	})
	-- Inside the button's padding the middle sits a little high, so aim lower.
	Ui.gearIcon({
		Size = 32,
		Position = UDim2.fromScale(0.5, 0.56),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = gear,
	})
	gear.Activated:Connect(toggle)
end

-- What the settings do -----------------------------------------------------------------

-- Low graphics also turns off sun shadows, glow and sun rays. The thinner rain,
-- grass, wildlife and so on follow Options.quality() by themselves.
local function applyGraphics(low: boolean)
	Lighting.GlobalShadows = not low
	for _, effect in Lighting:GetChildren() do
		if effect:IsA("BloomEffect") or effect:IsA("SunRaysEffect") then
			effect.Enabled = not low
		end
	end
end

local function loadSaved()
	local saved = player:GetAttribute("Settings")
	if typeof(saved) ~= "string" or touched then
		return
	end
	local ok, raw = pcall(function()
		return HttpService:JSONDecode(saved)
	end)
	if ok then
		Options.set(Settings.clean(raw))
	end
end

function SettingsController.init()
	SoundMix.init()
	window = build()
	buildGear()

	local wasLow = false
	Options.onChanged(function(settings)
		Ui.setSize(Config.Settings.UiSizes[settings.UiSize])
		local low = settings.Graphics == "Low"
		if low ~= wasLow then
			wasLow = low
			applyGraphics(low)
		end
	end)
	Lighting.ChildAdded:Connect(function()
		if wasLow then
			applyGraphics(true)
		end
	end)

	player:GetAttributeChangedSignal("Settings"):Connect(loadSaved)
	loadSaved()
end

return SettingsController
