--!strict
--[[
	PlaytimeController: the playtime prizes. A button at the top counts down to the next
	one, and its window shows all of them.

	The server (PlaytimeService) keeps the time and pays. It only says when today's clock
	started and how many prizes were taken; the countdown runs here.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local Playtime = require(ReplicatedStorage.Shared.Playtime)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local CosmeticIcons = require(script.Parent.Parent.CosmeticIcons)
local CosmeticPicture = require(script.Parent.Parent.CosmeticPicture)
local HudController = require(script.Parent.HudController)
local Look = require(script.Parent.Parent.Look)
local MenuBar = require(script.Parent.Parent.MenuBar)
local Moments = require(script.Parent.Parent.Moments)
local Ui = require(script.Parent.Parent.Ui)
local UiSound = require(script.Parent.Parent.UiSound)

local player = Players.LocalPlayer

local PlaytimeController = {}

local BLUE = Color3.fromRGB(38, 128, 190)
local COLUMNS = 6
local TILE_WIDTH, TILE_HEIGHT, GAP = 92, 112, 6
local TILES_TOP = 102
local LATE = 0.3 -- seconds a prize shows up after it is ready, so the server agrees

type Tile = { frame: Frame, amount: TextLabel, picture: GuiObject, done: Frame }

local function attribute(name: string): number?
	local value = player:GetAttribute(name)
	return if typeof(value) == "number" then value else nil
end

-- Seconds played today, or nil before the server has said so.
local function played(): number?
	local from = attribute("PlaytimeFrom")
	if from == nil then
		return nil
	end
	return math.max(0, (Workspace:GetServerTimeNow() - from - LATE) * Playtime.Speed)
end

local function ownsSkin(id: string): boolean
	local owned = player:GetAttribute("OwnedCosmetics")
	return typeof(owned) == "string" and table.find(owned:split(","), id) ~= nil
end

-- The skin in a prize, if the player doesn't have it yet.
local function newSkin(prize: number): Cosmetics.Skin?
	local skin = Cosmetics.skin(Config.Playtime.Prizes[prize].Skin or "")
	return if skin and not ownsSkin(skin.Id) then skin else nil
end

local function buildTile(parent: Instance, prize: number): Tile
	local numbers = Config.Playtime.Prizes[prize]
	local column, line = (prize - 1) % COLUMNS, (prize - 1) // COLUMNS
	local frame = Look.box(
		"Prize" .. prize,
		UDim2.fromOffset(TILE_WIDTH, TILE_HEIGHT),
		UDim2.fromOffset(20 + column * (TILE_WIDTH + GAP), TILES_TOP + line * (TILE_HEIGHT + GAP)),
		Ui.Colors.CardDeep,
		parent
	)
	Ui.chunky(frame, 14, 3)
	Ui.label({
		Name = "Time",
		Text = `{prize * Config.Playtime.Every} min`,
		Size = UDim2.new(1, -10, 0, 20),
		Position = UDim2.fromOffset(5, 6),
		Parent = frame,
	})
	local light = Ui.spot(frame, Look.Gold, 0.9)
	if light then
		light.ImageTransparency = 0.45
	end
	local middle = { Position = UDim2.new(0.5, 0, 0, 55), AnchorPoint = Vector2.new(0.5, 0.5) }
	local picture: GuiObject
	local skin = Cosmetics.skin(numbers.Skin or "")
	if skin then
		local holder = Look.box("Skin", UDim2.fromOffset(TILE_WIDTH - 8, 60), middle.Position, nil, frame)
		holder.AnchorPoint = middle.AnchorPoint
		local model = CosmeticPicture.new(holder)
		model.show(skin, true)
		model.turn(0)
		picture = holder
	else
		-- Coins grow along the row.
		local size = if numbers.Boost then 50 else 32 + math.floor(16 * prize / Playtime.Count)
		local icon: (Ui.IconProps) -> Frame = if numbers.Boost then Look.icon("DoubleCoins") else Ui.coin
		picture = icon({ Size = size, Position = middle.Position, AnchorPoint = middle.AnchorPoint, Parent = frame })
	end
	local done = CosmeticIcons.tick({
		Size = 46,
		Position = middle.Position,
		AnchorPoint = middle.AnchorPoint,
		Parent = frame,
	})
	local amount = Ui.label({
		Name = "Amount",
		Text = "",
		Size = UDim2.new(1, -8, 0, 20),
		Position = UDim2.fromOffset(4, 83),
		Color = Ui.Colors.Gold,
		Parent = frame,
	})
	return { frame = frame, amount = amount, picture = picture, done = done }
end

local function describe(prize: number): string
	local numbers = Config.Playtime.Prizes[prize]
	if newSkin(prize) then
		return if numbers.Boost then "Skin + 2x" else "New skin"
	elseif numbers.Boost then
		return `2x for {numbers.Boost} min`
	end
	return Ui.shortNumber(Playtime.coins(prize, attribute("FreeIncome") or 0))
end

function PlaytimeController.init()
	if not Config.Playtime.Enabled then
		return
	end
	local lines = math.ceil(Playtime.Count / COLUMNS)
	local buttonTop = TILES_TOP + lines * (TILE_HEIGHT + GAP) + 10

	local panel = Instance.new("Frame")
	panel.Name = "PlaytimePanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(40 + COLUMNS * TILE_WIDTH + (COLUMNS - 1) * GAP, buttonTop + 72)
	panel.BackgroundColor3 = Ui.Colors.Card
	panel.Active = true
	panel.Visible = false
	panel.ZIndex = 10
	panel.Parent = Ui.getScreen()
	Ui.chunky(panel, 22, 4)
	Ui.fit(panel)
	Look.header(panel, "Playtime prizes", BLUE, Look.icon("Clock"))
	local story = Ui.label({
		Name = "Story",
		Text = "",
		Size = UDim2.new(1, -40, 0, 22),
		Position = UDim2.fromOffset(20, 70),
		Color = Ui.Colors.Soft,
		Parent = panel,
	})
	local collect = Ui.button({
		Name = "Collect",
		Text = "",
		Size = UDim2.fromOffset(300, 54),
		Position = UDim2.new(0.5, 0, 0, buttonTop),
		AnchorPoint = Vector2.new(0.5, 0),
		Parent = panel,
	})

	local tiles: { Tile } = {} -- built when the window first opens
	local entry: MenuBar.Entry
	local busy = false
	local told = false

	-- Prizes reached and taken today, and seconds until the next one.
	local function progress(): (number, number, number)
		local seconds = played() or 0
		local reached, taken = Playtime.reached(seconds), attribute("PlaytimeTaken") or 0
		local wait = if reached < Playtime.Count then (Playtime.needed(reached + 1) - seconds) / Playtime.Speed else 0
		return reached, taken, wait
	end

	local function refreshPanel(reached: number, taken: number, wait: number)
		for prize, tile in tiles do
			local got, ready = prize <= taken, prize > taken and prize <= reached
			tile.frame.BackgroundColor3 = if got
				then Ui.Colors.Good
				elseif ready then Ui.Colors.Accent
				else Ui.Colors.CardDeep
			tile.amount.TextColor3 = if ready then Ui.Colors.Text else Ui.Colors.Gold
			Look.pick(tile.frame, ready or prize == taken + 1)
			tile.done.Visible = got
			tile.picture.Visible = not got
			tile.amount.Text = describe(prize)
		end

		local last = newSkin(Playtime.Count)
		local minutes = Playtime.Count * Config.Playtime.Every
		story.Text = if taken >= Playtime.Count
			then `All {Playtime.Count} prizes collected. New ones come every day!`
			elseif last then `Play {minutes} minutes today to win the {last.DisplayName} skin. Breaks are fine!`
			else "Your time is kept when you take a break. New prizes every day!"

		local ready = reached - taken
		if busy then
			collect.Text = "..."
		elseif ready > 0 then
			collect.Text = if ready > 1 then `Collect {ready} prizes` else "Collect"
		elseif reached >= Playtime.Count then
			collect.Text = `New prizes in {Ui.formatWait(Playtime.untilTomorrow())}`
		else
			collect.Text = `Next prize in {Ui.formatClock(wait)}`
		end
		collect.BackgroundColor3 = if ready > 0 and not busy then Ui.Colors.Good else Ui.Colors.Off
	end

	local function refresh()
		if played() == nil then
			return
		end
		local reached, taken, wait = progress()
		local ready = reached > taken
		entry.setBadge(ready)
		entry.setLabel(if ready then "Prize!" elseif reached >= Playtime.Count then "Done" else Ui.formatClock(wait))
		entry.Button.BackgroundColor3 = if ready then Ui.Colors.Good else BLUE
		-- One message per visit; after that the green button is enough.
		if ready and not told and not Ui.isCovered() then
			told = true
			if not Ui.isOpen(panel) then
				HudController.notify(`A playtime prize is ready! Tap the clock {MenuBar.Where}.`, "good", "Info")
			end
		end
		if panel.Visible then
			refreshPanel(reached, taken, wait)
		end
	end

	local function setOpen(on: boolean)
		if on and #tiles == 0 then
			for prize = 1, Playtime.Count do
				tiles[prize] = buildTile(panel, prize)
			end
		end
		Ui.setOpen(panel, on)
		refresh()
	end

	entry = MenuBar.add({
		Name = "Playtime",
		Label = "...",
		Order = 35,
		Color = BLUE,
		Icon = Look.icon("Clock"),
		Activated = function()
			setOpen(not Ui.isOpen(panel))
		end,
	})
	Look.close(panel, function()
		setOpen(false)
	end)
	collect.Activated:Connect(function()
		local reached, taken = progress()
		if busy then
			return
		elseif reached <= taken then
			UiSound.play("Bad")
			return
		end
		local skin: Cosmetics.Skin? = nil
		for prize = taken + 1, reached do
			skin = skin or newSkin(prize)
		end
		busy = true
		refresh()
		local worked, ok, message = pcall(function()
			return Remotes.get().Claim:InvokeServer("Playtime")
		end)
		busy = false
		local good = worked and ok == true
		if good and skin then
			Moments.reward("Playtime prize!", `{skin.DisplayName} skin`, "Yours to keep")
		end
		HudController.notify(
			if worked then tostring(message) else "That didn't go through. Please try again.",
			if good then "good" else "bad",
			if good then "Collect" else nil
		)
		refresh()
	end)

	for _, name in { "PlaytimeFrom", "PlaytimeTaken", "FreeIncome", "OwnedCosmetics" } do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end
	refresh()
	task.spawn(function()
		while true do
			task.wait(0.5)
			refresh()
		end
	end)
end

return PlaytimeController
