--!strict
--[[
	MainMenu: the first screen, over a slow flight around the village.

	Play continues the save you played last. Saves shows every slot, to play, start
	or erase one. The server keeps the slots and decides what may happen to them
	(SlotService). A save is picked once per visit: to switch, rejoin.

	init.client.luau calls waitForWorld, run and finish, in that order.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SettingsController = require(script.Parent.Controllers.SettingsController)
local Ui = require(script.Parent.Ui)
local LoadingScreen = require(ReplicatedFirst:WaitForChild("Loading"):WaitForChild("LoadingScreen"))
local Logo = require(ReplicatedFirst:WaitForChild("Loading"):WaitForChild("Logo"))

local player = Players.LocalPlayer

local MainMenu = {}

type SlotInfo = {
	Slot: number,
	Used: boolean,
	Coins: number,
	Rebirths: number,
	Pickaxe: string,
	PlayedAt: number,
	CanRestore: boolean,
}

local SLOW_LOAD = 20 -- seconds after which the player is told why it takes long
local SPAWN_TIMEOUT = 20 -- seconds to wait for the character before showing the world anyway
local GIVE_UP = 15 -- seconds after which the game shows, even if something in it broke while starting
local SETTLE_TIME = 0.5 -- seconds for the camera and the plot to fall into place
local ROW_HEIGHT, ROW_GAP = 96, 10
local WINDOW_WIDTH = 620
local PLAY_GREEN = Color3.fromRGB(80, 210, 120)

local slots: { SlotInfo } = {}
local orbit: RBXScriptConnection? = nil
local picked = false
local finished = false
local busy = false
local refresh: () -> () = function() end
local say: (string) -> () = function() end

-- Asking the server -----------------------------------------------------------------

local function ask(action: string, slot: number?): (boolean, string)
	local reached, ok, message, list = pcall(function()
		return Remotes.get().SaveSlot:InvokeServer(action, slot)
	end)
	if not reached then
		return false, "The server didn't answer. Please try again."
	end
	if typeof(list) == "table" and #list > 0 then
		slots = list
	end
	return ok == true, if typeof(message) == "string" then message else ""
end

-- Erase and restore: shows the answer and the changed list.
local function change(action: string, slot: number)
	if busy then
		return
	end
	busy = true
	local _, message = ask(action, slot)
	busy = false
	refresh()
	say(message)
end

local function play(slot: number)
	if busy then
		return
	end
	busy = true
	SettingsController.close()
	LoadingScreen.show()
	LoadingScreen.setStage(`Opening save {slot}`, 0.7)
	local ok, message = ask("Play", slot)
	busy = false
	if ok then
		picked = true
	else
		LoadingScreen.hide()
		refresh()
		say(message)
	end
end

-- The save Play continues: the one played last, or an empty first one.
local function lastPlayed(): SlotInfo?
	local best: SlotInfo? = nil
	for _, info in slots do
		if info.Used and (best == nil or info.PlayedAt > best.PlayedAt) then
			best = info
		end
	end
	return best or slots[1]
end

local function playedWhen(at: number): string
	local days = math.floor((os.time() - at) / 86400)
	if days < 1 then
		return "played today"
	elseif days == 1 then
		return "played yesterday"
	end
	return `played {days} days ago`
end

-- Drawing -----------------------------------------------------------------------------

local function box(name: string, size: UDim2, position: UDim2, color: Color3?, parent: Instance): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.Size = size
	frame.Position = position
	frame.BorderSizePixel = 0
	if color then
		frame.BackgroundColor3 = color
	else
		frame.BackgroundTransparency = 1
	end
	frame.Parent = parent
	return frame
end

local function leftLabel(
	parent: Instance,
	name: string,
	height: number,
	x: number,
	y: number,
	color: Color3?
): TextLabel
	local label = Ui.label({
		Name = name,
		Text = "",
		Size = UDim2.fromOffset(262, height),
		Position = UDim2.fromOffset(x, y),
		Color = color,
		Parent = parent,
	})
	label.TextXAlignment = Enum.TextXAlignment.Left
	return label
end

type Row = { update: (SlotInfo) -> () }

local function buildRow(parent: Instance, index: number, confirm: (number) -> ()): Row
	local row = box(
		"Save" .. index,
		UDim2.new(1, -36, 0, ROW_HEIGHT),
		UDim2.fromOffset(18, 78 + (index - 1) * (ROW_HEIGHT + ROW_GAP)),
		Ui.Colors.Well,
		parent
	)
	Ui.corner(row, 18)
	Ui.stroke(row, Ui.Colors.Outline, 3)

	local badge = box("Badge", UDim2.fromOffset(60, 60), UDim2.fromOffset(16, 18), Ui.Colors.PanelLight, row)
	Ui.chunky(badge, 30, 3)
	Ui.label({
		Name = "Number",
		Text = tostring(index),
		Size = UDim2.fromOffset(40, 40),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = badge,
	})

	local title = leftLabel(row, "Title", 30, 92, 9)
	local coin = Ui.coin({ Size = 20, Position = UDim2.fromOffset(93, 42), Parent = row })
	local coins = leftLabel(row, "Coins", 23, 119, 40, Ui.Colors.Gold)
	local details = leftLabel(row, "Details", 18, 92, 68, Ui.Colors.Soft)

	local playButton = Ui.button({
		Name = "Play",
		Text = "Play",
		Size = UDim2.fromOffset(126, 58),
		Position = UDim2.new(1, -16, 0.5, 0),
		AnchorPoint = Vector2.new(1, 0.5),
		Color = PLAY_GREEN,
		Parent = row,
	})
	local side = Ui.button({
		Name = "Side",
		Text = "Erase",
		Size = UDim2.fromOffset(82, 42),
		Position = UDim2.new(1, -152, 0.5, 0),
		AnchorPoint = Vector2.new(1, 0.5),
		Color = Ui.Colors.CardDeep,
		Parent = row,
	})
	playButton.Activated:Connect(function()
		play(index)
	end)
	side.Activated:Connect(function()
		local info = slots[index]
		if info and info.Used then
			confirm(index)
		elseif info and info.CanRestore then
			change("Restore", index)
		end
	end)

	return {
		update = function(info)
			title.Text = `Save {index}`
			coin.Visible = info.Used
			coins.Visible = info.Used
			side.Visible = info.Used or info.CanRestore
			badge.BackgroundColor3 = if info.Used then Ui.Colors.PanelLight else Ui.Colors.CardDeep
			details.Position = UDim2.fromOffset(92, if info.Used then 68 else 46)
			if info.Used then
				local pickaxe = Config.Pickaxes[info.Pickaxe]
				coins.Text = Ui.formatNumber(info.Coins)
				details.Text = (if info.Rebirths > 0 then `Rebirth {info.Rebirths}, ` else "")
					.. (if pickaxe then pickaxe.DisplayName .. ", " else "")
					.. playedWhen(info.PlayedAt)
				playButton.Text = "Play"
				side.Text = "Erase"
			else
				details.Text = if info.CanRestore then "Erased. Undo brings it back." else "Empty"
				playButton.Text = "New"
				side.Text = "Undo"
			end
		end,
	}
end

-- Asks once more before a save is erased. Covers the list.
local function buildConfirm(parent: Instance): (number) -> ()
	local cover = box("Confirm", UDim2.fromScale(1, 1), UDim2.new(), Ui.Colors.CardDeep, parent)
	cover.ZIndex = 5
	cover.Visible = false
	cover.Active = true
	Ui.corner(cover, 22)
	local function line(name: string, height: number, y: number, color: Color3?): TextLabel
		return Ui.label({
			Name = name,
			Text = "",
			Size = UDim2.new(1, -60, 0, height),
			Position = UDim2.fromOffset(30, y),
			Color = color,
			Parent = cover,
		})
	end
	local title = line("Title", 42, 74)
	line("What", 24, 136).Text = "Its Coins, gear, warehouse and quests go away."
	line("Stays", 24, 168, Ui.Colors.Soft).Text = "Your game passes and other saves stay."
	line("Undo", 24, 200, Ui.Colors.Soft).Text = "You can undo it until you start a new game here."
	local keep = Ui.button({
		Name = "Keep",
		Text = "Keep it",
		Size = UDim2.fromOffset(210, 64),
		Position = UDim2.new(0.5, -12, 0, 262),
		AnchorPoint = Vector2.new(1, 0),
		Color = PLAY_GREEN,
		Parent = cover,
	})
	local erase = Ui.button({
		Name = "Erase",
		Text = "Erase",
		Size = UDim2.fromOffset(210, 64),
		Position = UDim2.new(0.5, 12, 0, 262),
		Color = Ui.Colors.Bad,
		Parent = cover,
	})
	local slot = 0
	keep.Activated:Connect(function()
		cover.Visible = false
	end)
	erase.Activated:Connect(function()
		cover.Visible = false
		change("Erase", slot)
	end)
	return function(index)
		slot = index
		title.Text = `Erase save {index}?`
		cover.Visible = true
	end
end

local function buildSaves(screen: ScreenGui): Frame
	local count = Config.SaveSlots.Count
	local window = box(
		"Saves",
		UDim2.fromOffset(WINDOW_WIDTH, 78 + count * (ROW_HEIGHT + ROW_GAP) + 44),
		UDim2.fromScale(0.5, 0.5),
		Ui.Colors.Card,
		screen
	)
	window.AnchorPoint = Vector2.new(0.5, 0.5)
	window.Visible = false
	window.Active = true
	Ui.chunky(window, 24, 5)
	Ui.fit(window)
	Ui.label({
		Name = "Heading",
		Text = "Your saves",
		Size = UDim2.new(1, -150, 0, 42),
		Position = UDim2.new(0.5, 0, 0, 18),
		AnchorPoint = Vector2.new(0.5, 0),
		Parent = window,
	})
	local close = Ui.button({
		Name = "Close",
		Text = "X",
		Size = UDim2.fromOffset(50, 50),
		Position = UDim2.new(1, -14, 0, 14),
		AnchorPoint = Vector2.new(1, 0),
		Color = Ui.Colors.Bad,
		Parent = window,
	})
	close.Activated:Connect(function()
		window.Visible = false
	end)
	local message = Ui.label({
		Name = "Message",
		Text = "",
		Size = UDim2.new(1, -40, 0, 24),
		Position = UDim2.new(0.5, 0, 1, -12),
		AnchorPoint = Vector2.new(0.5, 1),
		Color = Ui.Colors.Gold,
		Parent = window,
	})

	local rows: { Row } = {}
	local confirm: (number) -> ()
	for i = 1, count do
		rows[i] = buildRow(window, i, function(index)
			confirm(index)
		end)
	end
	confirm = buildConfirm(window)

	local drawTitle = refresh
	refresh = function()
		drawTitle()
		for i, row in rows do
			local info = slots[i]
			if info then
				row.update(info)
			end
		end
	end
	say = function(what)
		message.Text = what
		if what ~= "" then
			window.Visible = true
		end
	end
	return window
end

local function buildTitle(screen: ScreenGui, openSaves: () -> ()): Frame
	-- A soft shadow on the side the buttons are on, so they stand out from any sky.
	local shadow = box("Shadow", UDim2.fromScale(1, 1), UDim2.new(), Color3.fromRGB(18, 14, 52), screen)
	local fade = Instance.new("UIGradient")
	fade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(0.3, 0.4),
		NumberSequenceKeypoint.new(0.62, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	fade.Parent = shadow

	local column = box("Title", UDim2.fromOffset(460, 500), UDim2.fromScale(0.28, 0.5), nil, screen)
	column.AnchorPoint = Vector2.new(0.5, 0.5)
	Ui.fit(column)
	Logo.create(column, UDim2.fromScale(0.5, 0), Vector2.new(0.5, 0), Ui.getScale())

	local playButton = Ui.button({
		Name = "Play",
		Text = "PLAY",
		Size = UDim2.fromOffset(330, 94),
		Position = UDim2.new(0.5, 0, 0, 246),
		AnchorPoint = Vector2.new(0.5, 0),
		Color = PLAY_GREEN,
		Parent = column,
	})
	local which = Ui.label({
		Name = "Which",
		Text = "",
		Size = UDim2.new(1, 0, 0, 25),
		Position = UDim2.fromOffset(0, 350),
		Parent = column,
	})
	local savesButton = Ui.button({
		Name = "SavesButton",
		Text = "Saves",
		Size = UDim2.fromOffset(159, 62),
		Position = UDim2.new(0.5, -6, 0, 392),
		AnchorPoint = Vector2.new(1, 0),
		Color = Ui.Colors.Info,
		Parent = column,
	})
	local settingsButton = Ui.button({
		Name = "SettingsButton",
		Text = "Settings",
		Size = UDim2.fromOffset(159, 62),
		Position = UDim2.new(0.5, 6, 0, 392),
		Color = Ui.Colors.PanelLight,
		Parent = column,
	})
	playButton.Activated:Connect(function()
		local info = lastPlayed()
		if info then
			play(info.Slot)
		end
	end)
	savesButton.Activated:Connect(function()
		openSaves()
	end)
	settingsButton.Activated:Connect(function()
		SettingsController.open()
	end)

	-- On a phone held upright there is no side to stand on, so it goes in the middle.
	local function place()
		local size = screen.AbsoluteSize
		column.Position = UDim2.fromScale(if size.X > size.Y then 0.28 else 0.5, 0.5)
	end
	screen:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	place()

	refresh = function()
		local info = lastPlayed()
		if info == nil then
			which.Text = ""
		elseif info.Used then
			which.Text = `Save {info.Slot}: {Ui.formatNumber(info.Coins)} Coins`
		else
			which.Text = "New game"
		end
	end
	return column
end

-- Camera and the rest of the screen ------------------------------------------------

local function setRobloxUi(on: boolean)
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, on)
	end)
	pcall(function()
		GuiService.TouchControlsEnabled = on
	end)
end

local function startOrbit()
	local tuning = Config.Menu
	local angle = tuning.StartAngle
	orbit = RunService.RenderStepped:Connect(function(dt)
		local camera = Workspace.CurrentCamera
		if camera == nil then
			return
		end
		angle += tuning.OrbitSpeed * dt
		local turn = math.rad(angle)
		local from =
			Vector3.new(math.cos(turn) * tuning.OrbitRadius, tuning.OrbitHeight, math.sin(turn) * tuning.OrbitRadius)
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfView = tuning.Fov
		camera.CFrame = CFrame.lookAt(from, Vector3.new(0, 12, 0))
	end)
end

-- ------------------------------------------------------------------------------------

-- Waits until the server has built the world and loaded the player's saves.
function MainMenu.waitForWorld()
	LoadingScreen.show()
	LoadingScreen.setStage("Getting the world ready", 0.9)
	setRobloxUi(false)
	Ui.setFocused(true)
	local started = os.clock()
	-- If the server broke while starting, it spawns players without a menu.
	while player:GetAttribute("SaveReady") ~= true and player.Character == nil do
		if os.clock() - started > SLOW_LOAD then
			LoadingScreen.setStage("Still opening your saves, hang on", 0.95)
		end
		task.wait(0.1)
	end
end

-- Shows the menu, and waits until the player has picked a save and stands in the world.
function MainMenu.run()
	if player:GetAttribute("SaveReady") == true then
		local screen = Ui.getTitleScreen()
		screen.IgnoreGuiInset = true -- the shadow reaches the top edge
		local saves: Frame
		local column = buildTitle(screen, function()
			say("")
			saves.Visible = true
		end)
		saves = buildSaves(screen)
		saves:GetPropertyChangedSignal("Visible"):Connect(function()
			column.Visible = not saves.Visible
		end)
		while not ask("List") or #slots == 0 do
			task.wait(1)
		end
		refresh()
		startOrbit()
		LoadingScreen.hide()
		while not picked do
			task.wait()
		end
		LoadingScreen.setStage("Landing at your base", 0.95)
	else
		MainMenu.finish()
	end

	while player:GetAttribute("DataLoaded") ~= true do
		player:GetAttributeChangedSignal("DataLoaded"):Wait()
	end
	local started = os.clock()
	while player.Character == nil and os.clock() - started < SPAWN_TIMEOUT do
		task.wait(0.1)
	end
	task.delay(GIVE_UP, MainMenu.finish)
end

-- Hands the screen and the camera to the game.
function MainMenu.finish()
	if finished then
		return
	end
	finished = true
	if orbit then
		orbit:Disconnect()
		orbit = nil
	end
	local camera = Workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Custom
		camera.FieldOfView = 70
	end
	Ui.getTitleScreen().Enabled = false
	setRobloxUi(true)
	task.wait(SETTLE_TIME)
	Ui.setFocused(false)
	LoadingScreen.hide()
end

return MainMenu
