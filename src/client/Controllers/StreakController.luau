--!strict
--[[
	StreakController: the daily rewards window and its button. Codes go here too.

	Shows the week of rewards and which one is next. The button gets a red dot
	while a reward is waiting, and the window opens by itself once per visit.
	The server (StreakService, CodeService) decides what is owed and pays.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Quests = require(ReplicatedStorage.Shared.Quests)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Streaks = require(ReplicatedStorage.Shared.Streaks)
local HudController = require(script.Parent.HudController)
local MenuBar = require(script.Parent.Parent.MenuBar)
local OfflineController = require(script.Parent.OfflineController)
local QuestController = require(script.Parent.QuestController)
local Ui = require(script.Parent.Parent.Ui)

local player = Players.LocalPlayer

local StreakController = {}

local GRAY = Color3.fromRGB(120, 122, 168)
local RED = Color3.fromRGB(240, 92, 92)
local FIRST_PICKAXE_QUEST = Quests.Givers[1].Line[4].Id -- Elder Maren's last one over the radio
local TILE_WIDTH, TILE_HEIGHT, TILE_GAP = 66, 104, 6

type Tile = { frame: Frame, amount: TextLabel, done: TextLabel, coin: Frame }

local function attribute(name: string): number
	local value = player:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

-- 12,340 is too long for a small tile: "12.3K".
local function short(n: number): string
	if n >= 1e6 then
		return string.format("%.1fM", n / 1e6)
	elseif n >= 1e5 then
		return string.format("%.0fK", n / 1e3)
	elseif n >= 1e4 then
		return string.format("%.1fK", n / 1e3)
	end
	return Ui.formatNumber(n)
end

local function describeWait(seconds: number): string
	local minutes = math.ceil(seconds / 60)
	local hours = math.floor(minutes / 60)
	return if hours > 0 then `{hours} h {minutes % 60} min` else `{minutes} min`
end

local function buildTile(parent: Instance, day: number): Tile
	local frame = Instance.new("Frame")
	frame.Name = "Day" .. day
	frame.Size = UDim2.fromOffset(TILE_WIDTH, TILE_HEIGHT)
	frame.Position = UDim2.fromOffset(20 + (day - 1) * (TILE_WIDTH + TILE_GAP), 98)
	frame.Parent = parent
	Ui.corner(frame, 14)
	Ui.stroke(frame, Ui.Colors.Outline, 3)
	Ui.label({
		Name = "Day",
		Text = `Day {day}`,
		Size = UDim2.new(1, -10, 0, 20),
		Position = UDim2.fromOffset(5, 7),
		Parent = frame,
	})
	local coin = Ui.coin({
		Size = 34,
		Position = UDim2.new(0.5, 0, 0, 34),
		AnchorPoint = Vector2.new(0.5, 0),
		Parent = frame,
	})
	local done = Ui.label({
		Name = "Done",
		Text = "Got it",
		Size = UDim2.new(1, -12, 0, 22),
		Position = UDim2.fromOffset(6, 48),
		Parent = frame,
	})
	local amount = Ui.label({
		Name = "Amount",
		Text = "",
		Size = UDim2.new(1, -8, 0, 20),
		Position = UDim2.fromOffset(4, 76),
		Color = Ui.Colors.Gold,
		Parent = frame,
	})
	return { frame = frame, amount = amount, done = done, coin = coin }
end

-- The row for typing in a code, at the bottom of the window.
local function buildCodes(panel: Frame)
	local top = 296
	local box = Instance.new("TextBox")
	box.Name = "Code"
	box.Size = UDim2.new(1, -170, 0, 44)
	box.Position = UDim2.fromOffset(20, top)
	box.BackgroundColor3 = Ui.Colors.Well
	box.TextColor3 = Ui.Colors.Text
	box.PlaceholderText = "Got a code? Type it here"
	box.PlaceholderColor3 = Ui.Colors.Soft
	box.Text = ""
	box.FontFace = Ui.Face
	box.TextSize = 20
	box.ClearTextOnFocus = false
	box.Parent = panel
	Ui.corner(box, 14)
	Ui.stroke(box, Ui.Colors.Outline, 3)
	local redeem = Ui.button({
		Name = "Redeem",
		Text = "Redeem",
		Size = UDim2.fromOffset(120, 48),
		Position = UDim2.new(1, -20, 0, top - 2),
		AnchorPoint = Vector2.new(1, 0),
		Parent = panel,
	})

	local busy = false
	local function send()
		local code = box.Text
		if busy or code == "" then
			return
		end
		busy = true
		redeem.Text = "..."
		local worked, ok, message = pcall(function()
			return Remotes.get().RedeemCode:InvokeServer(code)
		end)
		busy = false
		redeem.Text = "Redeem"
		local good = worked and ok == true
		if good then
			box.Text = ""
		end
		HudController.notify(
			if worked then tostring(message) else "That didn't go through. Please try again.",
			if good then "good" else "bad"
		)
	end
	redeem.Activated:Connect(send)

	-- A phone's keyboard covers the bottom half of the screen, so the window moves
	-- up until the box sits near the top.
	local middle = panel.Position
	box.Focused:Connect(function()
		if UserInputService.TouchEnabled then
			panel.Position = UDim2.new(0.5, 0, 0.2, panel.Size.Y.Offset / 2 - top - 22)
		end
	end)
	box.FocusLost:Connect(function(enterPressed)
		panel.Position = middle
		if enterPressed then
			send()
		end
	end)
end

function StreakController.init()
	local days = #Config.Streak.Minutes
	local width = 40 + days * TILE_WIDTH + (days - 1) * TILE_GAP

	local panel = Instance.new("Frame")
	panel.Name = "StreakPanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(width, 360)
	panel.BackgroundColor3 = Ui.Colors.Card
	panel.Active = true
	panel.Visible = false
	panel.ZIndex = 10
	panel.Parent = Ui.getScreen()
	Ui.chunky(panel, 22, 4)
	Ui.fit(panel)
	Ui.label({
		Name = "Title",
		Text = "Daily rewards",
		Size = UDim2.new(1, -140, 0, 36),
		Position = UDim2.new(0.5, 0, 0, 12),
		AnchorPoint = Vector2.new(0.5, 0),
		Parent = panel,
	})
	local close = Ui.button({
		Name = "Close",
		Text = "X",
		Size = UDim2.fromOffset(46, 44),
		Position = UDim2.new(1, -10, 0, 10),
		AnchorPoint = Vector2.new(1, 0),
		Color = Ui.Colors.Bad,
		Parent = panel,
	})
	local story = Ui.label({
		Name = "Story",
		Text = "",
		Size = UDim2.new(1, -40, 0, 22),
		Position = UDim2.fromOffset(20, 60),
		Color = Ui.Colors.Soft,
		Parent = panel,
	})
	local tiles: { Tile } = {}
	for day = 1, days do
		tiles[day] = buildTile(panel, day)
	end
	local claim = Ui.button({
		Name = "Claim",
		Text = "",
		Size = UDim2.fromOffset(280, 54),
		Position = UDim2.new(0.5, 0, 0, 222),
		AnchorPoint = Vector2.new(0.5, 0),
		Parent = panel,
	})

	buildCodes(panel)

	local busy = false
	local entry: MenuBar.Entry

	local function refresh()
		local today = Streaks.today()
		local last = attribute("StreakLast")
		local count = Streaks.count(last, attribute("StreakCount"), today)
		local ready = Streaks.canClaim(last, today)
		entry.setBadge(ready)
		if not panel.Visible then
			return
		end
		-- The week on show: this one, until tomorrow, even right after its last day.
		local taken = if ready then Streaks.step(count) - 1 else Streaks.step(count - 1)
		local income = attribute("FreeIncome")
		for day, tile in tiles do
			local got = day <= taken
			local isNext = day == taken + 1
			tile.frame.BackgroundColor3 = if got
				then Ui.Colors.Good
				elseif isNext and ready then Ui.Colors.Accent
				else Ui.Colors.Well
			tile.amount.TextColor3 = if isNext and ready then Ui.Colors.Text else Ui.Colors.Gold
			tile.done.Visible = got
			tile.coin.Visible = not got
			tile.amount.Visible = not got
			tile.amount.Text = short(Streaks.coins(day, income))
		end
		story.Text = if count > 0
			then `{count}-day streak! Rewards grow as you mine and upgrade.`
			else "Come back each day. Rewards grow as you mine and upgrade."
		if busy then
			claim.Text = "..."
			claim.BackgroundColor3 = GRAY
		elseif ready then
			claim.Text = `Collect day {taken + 1}`
			claim.BackgroundColor3 = Ui.Colors.Good
		else
			claim.Text = `Next in {describeWait(Streaks.untilTomorrow())}`
			claim.BackgroundColor3 = GRAY
		end
	end

	local function setOpen(on: boolean)
		Ui.setOpen(panel, on)
		refresh()
	end

	entry = MenuBar.add({
		Name = "Daily",
		Label = "Daily",
		Order = 30,
		Color = RED,
		Icon = Ui.calendarIcon,
		Activated = function()
			setOpen(not Ui.isOpen(panel))
		end,
	})
	close.Activated:Connect(function()
		setOpen(false)
	end)
	claim.Activated:Connect(function()
		if busy or not Streaks.canClaim(attribute("StreakLast"), Streaks.today()) then
			return
		end
		busy = true
		refresh()
		local worked, ok, message = pcall(function()
			return Remotes.get().Claim:InvokeServer("Streak")
		end)
		busy = false
		HudController.notify(
			if worked then tostring(message) else "That didn't go through. Please try again.",
			if worked and ok == true then "good" else "bad"
		)
		refresh()
	end)

	for _, name in { "StreakLast", "FreeIncome" } do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end
	refresh()

	-- Keeps the countdown right, and notices when a new day starts.
	task.spawn(function()
		while true do
			task.wait(5)
			refresh()
		end
	end)

	-- Someone who has never taken a reward doesn't get the window by itself: new
	-- players have enough to look at. One message after their first pickaxe quest
	-- tells them what the red dot is for.
	local told = false
	local function introduce()
		if told or attribute("StreakLast") > 0 or not QuestController.isDone(FIRST_PICKAXE_QUEST) then
			return
		end
		told = true
		task.delay(Config.Streak.OpenAfter, function()
			while OfflineController.isOpen() or Ui.isFocused() do
				task.wait(1)
			end
			if attribute("StreakLast") <= 0 then
				HudController.notify("Your first daily reward is ready! Open Daily at the top.", "good")
			end
		end)
	end
	QuestController.onChanged(introduce)
	introduce()

	-- Opens once per visit, after the Welcome back card.
	task.delay(Config.Streak.OpenAfter, function()
		while OfflineController.isOpen() or Ui.isFocused() do
			task.wait(1)
		end
		if attribute("StreakLast") > 0 and Streaks.canClaim(attribute("StreakLast"), Streaks.today()) then
			setOpen(true)
		end
	end)
end

return StreakController
