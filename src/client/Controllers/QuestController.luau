--!strict
--[[
	QuestController: quests on this player's screen.

	- A "?" floats over villagers with a new quest, and a "!" over those waiting
	  to give you a reward.
	- The tracker on the left lists your quests, with an arrow that points where
	  to go. With no quest, it points to the next villager who has one.
	- When there is room, the last row of the tracker is the next thing to save up
	  for (Shared/Goals), once a new player has their first pickaxe.
	- A finished quest that has been paid gets a card with the reward.

	The server keeps the real progress (QuestService) and copies it to the player's
	"Quests" attribute. TalkController is where quests are taken and handed in.
]]

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Goals = require(ReplicatedStorage.Shared.Goals)
local Planet = require(ReplicatedStorage.Shared.Planet)
local PlotSpots = require(ReplicatedStorage.Shared.PlotSpots)
local Quests = require(ReplicatedStorage.Shared.Quests)
local Rebirths = require(ReplicatedStorage.Shared.Rebirths)
local Shops = require(ReplicatedStorage.Shared.Shops)
local MiningController = require(script.Parent.MiningController)
local Moments = require(script.Parent.Parent.Moments)
local TopBar = require(script.Parent.Parent.TopBar)
local Ui = require(script.Parent.Parent.Ui)

local player = Players.LocalPlayer

local QuestController = {}

export type Status =
	"Offer" -- has a new quest for you
	| "Ready" -- waiting to give you a reward
	| "Working" -- you're on their quest
	| "Locked" -- won't have one until another villager's quests are done
	| "Finished" -- no more quests

local NEW_COLOR = Color3.fromRGB(255, 204, 60)
local READY_COLOR = Color3.fromRGB(110, 230, 120)
local ROW_HEIGHT = 74
local MARKER_HEIGHT = 2.5 -- studs above the middle of the head
local LOOK_EVERY = 0.4 -- seconds between looking again for the nearest meteor and so on

-- Goals that only some meteors count for. The arrow waits until one has landed.
local WANTED_METEORS: { [string]: { [string]: boolean } } = {
	Shower = { Shower = true, Golden = true },
	Golden = { Golden = true },
}

local state: Quests.State = { Done = {}, Active = {}, Daily = {} }
local dailyCoins = 0
local changed: { () -> () } = {}

-- What the player's quests look like -----------------------------------------------

local function read()
	local raw = player:GetAttribute("Quests")
	if typeof(raw) ~= "string" then
		return
	end
	local ok, sent = pcall(HttpService.JSONDecode, HttpService, raw)
	if ok and typeof(sent) == "table" then
		state = { Done = sent.Done or {}, Active = sent.Active or {}, Daily = sent.Daily or {} }
		dailyCoins = sent.DailyCoins or 0
	end
end

local function isReady(quest: Quests.Quest): boolean
	return (state.Active[quest.Id] or 0) >= Quests.target(quest)
end

-- What a villager has for you, and the quest it is about.
function QuestController.status(giver: Quests.Giver): (Status, Quests.Quest?)
	local quest = Quests.current(giver, state)
	if quest == nil then
		return "Finished", nil
	elseif not Quests.isOpen(giver, state.Done) then
		return "Locked", nil
	elseif quest.Radio and (state.Active[quest.Id] == nil or quest.Radio == "Both") then
		return "Working", quest -- starts and pays by itself, so there is nothing to talk about
	elseif state.Active[quest.Id] == nil then
		return "Offer", quest
	end
	return if isReady(quest) then "Ready" else "Working", quest
end

-- "3 / 15", or nothing for goals that are only done or not done.
function QuestController.progressText(quest: Quests.Quest): string
	local target = Quests.target(quest)
	if target <= 1 then
		return ""
	end
	return `{Ui.formatNumber(state.Active[quest.Id] or 0)} / {Ui.formatNumber(target)}`
end

function QuestController.rewardText(quest: Quests.Quest): string
	return Quests.describeReward(quest, dailyCoins)
end

-- The radio quest the player is on, how far along it is, and what is done already.
function QuestController.radio(): (Quests.Giver?, Quests.Quest?, number)
	local giver, quest = Quests.radio(state)
	local count = quest and state.Active[quest.Id]
	if quest == nil or count == nil then
		return nil, nil, 0
	end
	return giver, quest, count
end

function QuestController.isDone(questId: string): boolean
	return state.Done[questId] == true
end

-- Whether this player has woken the rebirth gate.
function QuestController.isGateOpen(): boolean
	return Quests.isGateOpen(state, Rebirths.of(player))
end

-- Runs `callback` whenever quest progress changes.
function QuestController.onChanged(callback: () -> ())
	table.insert(changed, callback)
end

-- Where to go ----------------------------------------------------------------------

-- Places the server has told us about (see QuestService).
local function placeNamed(name: string): Vector3?
	local place = Workspace:GetAttribute("Place" .. name)
	return if typeof(place) == "Vector3" then place else nil
end

local function myPlotPart(name: string): Vector3?
	local index = player:GetAttribute("PlotIndex")
	local map = Workspace:FindFirstChild("Map")
	local plots = map and map:FindFirstChild("Plots")
	local plot = plots and typeof(index) == "number" and plots:FindFirstChild("Plot" .. index)
	local part = plot and plot:FindFirstChild(name)
	return if part and part:IsA("BasePart") then part.Position else nil
end

-- Coins the player still needs before they can buy the pickaxe a quest asks for.
local function coinsShort(quest: Quests.Quest): number
	local pickaxe = if quest.Goal == "Pickaxe" then Config.Pickaxes[quest.PickaxeId or ""] else nil
	local coins = player:GetAttribute("Coins")
	if pickaxe == nil or typeof(coins) ~= "number" or isReady(quest) then
		return 0
	end
	return math.max(0, Rebirths.price(pickaxe.Price, Rebirths.of(player)) - coins)
end

local function taskText(quest: Quests.Quest): string
	local short = coinsShort(quest)
	if short > 0 then
		return `Earn {Ui.formatNumber(short)} more Coins for the {Config.Pickaxes[quest.PickaxeId or ""].DisplayName}`
	end
	return quest.Task
end

-- Where to go, and whether that is a meteor.
local function placeFor(giver: Quests.Giver, quest: Quests.Quest?, from: Vector3): (Vector3?, boolean)
	local canPay = quest ~= nil and coinsShort(quest) == 0
	local left = if quest then Quests.target(quest) - (state.Active[quest.Id] or 0) else 0
	if quest == nil or (quest.Radio ~= "Both" and (state.Active[quest.Id] == nil or isReady(quest))) then
		return placeNamed("Giver" .. giver.Id), false
	elseif quest.Goal == "Pickaxe" and canPay then
		return placeNamed("PickaxeShop"), false
	elseif quest.Goal == "Upgrade" then
		local upgrade = Config.Upgrades[quest.UpgradeId or ""]
		return if upgrade and upgrade.Station then placeNamed(upgrade.Station) else nil, false
	elseif quest.Goal == "Visit" then
		return placeNamed(quest.Place or ""), false
	end
	local ore, capacity = player:GetAttribute("Ore"), player:GetAttribute("Capacity")
	local carried = if typeof(ore) == "number" then ore else 0
	local full = typeof(capacity) == "number" and carried >= capacity
	local delivering = quest.Goal == "Drop" or quest.Goal == "Earn"
	-- With a full backpack, or enough ore for a delivery, it's time to go home.
	if full or (delivering and carried >= left) then
		return myPlotPart("DepositPad"), false
	end
	return MiningController.nearestMeteor(from, WANTED_METEORS[quest.Goal]), true
end

-- Markers over villagers -------------------------------------------------------------

local markers: { [Instance]: { board: BillboardGui, label: TextLabel, giver: Quests.Giver } } = {}
local hiddenMarker: Instance? = nil

local function refreshMarkers()
	for model, marker in markers do
		local status = QuestController.status(marker.giver)
		marker.board.Enabled = (status == "Offer" or status == "Ready") and model ~= hiddenMarker and not Ui.isFocused() -- a shop is on screen
		marker.label.Text = if status == "Ready" then "!" else "?"
		marker.label.TextColor3 = if status == "Ready" then READY_COLOR else NEW_COLOR
	end
end

-- Hides one villager's marker while their name card is up.
function QuestController.hideMarker(model: Instance?)
	hiddenMarker = model
	refreshMarkers()
end

local function addMarker(model: Instance)
	local id = model:GetAttribute("Giver")
	local giver = if typeof(id) == "string" then Quests.giver(id) else nil
	local head = if model:IsA("Model") then model.PrimaryPart else nil
	if giver == nil or head == nil or markers[model] then
		return
	end
	local board = Instance.new("BillboardGui")
	board.Name = "QuestMarker"
	board.Size = UDim2.fromScale(2.1, 2.1) -- in studs
	board.StudsOffsetWorldSpace = Vector3.new(0, MARKER_HEIGHT, 0)
	board.MaxDistance = Config.Quests.MarkerDistance
	board.LightInfluence = 0
	board.ResetOnSpawn = false
	board.Adornee = head
	board.Parent = player:WaitForChild("PlayerGui")
	local label = Ui.label({
		Name = "Mark",
		Text = "?",
		Size = UDim2.fromScale(1, 1),
		Color = NEW_COLOR,
		Parent = board,
	})
	label.TextStrokeColor3 = Color3.fromRGB(70, 40, 10)
	label.TextStrokeTransparency = 0
	markers[model] = { board = board, label = label, giver = giver }
	refreshMarkers()
end

local function removeMarker(model: Instance)
	local marker = markers[model]
	if marker then
		marker.board:Destroy()
		markers[model] = nil
	end
end

-- The tracker -------------------------------------------------------------------------

type Row = {
	frame: Frame,
	title: TextLabel,
	task: TextLabel,
	arrow: TextLabel,
	distance: TextLabel,
	bar: Frame,
	count: TextLabel,
	giver: Quests.Giver?,
	quest: Quests.Quest?,
	place: Vector3?,
	goal: boolean?, -- this row shows what to save up for
}

local CAN_BUY = "You can buy this!"

local rows: { Row } = {}
-- A phone shows one card. A tap on the tag under it shows the others for a while.
local unfolded = 0 -- when it was tapped; 0 = folded
local moreTag: TextButton? = nil
local goalRow: Row? = nil -- the one that shows what to save up for

local function makeRow(parent: Instance, order: number): Row
	local frame = Instance.new("Frame")
	frame.Name = "Quest" .. order
	frame.LayoutOrder = order
	frame.Size = UDim2.new(1, 0, 0, ROW_HEIGHT)
	frame.BackgroundColor3 = Ui.Colors.Panel
	frame.BackgroundTransparency = 0.1
	frame.Visible = false
	frame.Parent = parent
	Ui.chunky(frame, 14, 3)
	Ui.hazard(frame, UDim2.new(0, 10, 1, -18), UDim2.fromOffset(9, 9))
	Ui.bolt(frame, UDim2.new(1, -12, 0, 12))

	local title = Ui.label({
		Name = "Title",
		Text = "",
		Size = UDim2.new(1, -89, 0, 24),
		Position = UDim2.fromOffset(27, 6),
		Color = NEW_COLOR,
		Parent = frame,
	})
	title.TextXAlignment = Enum.TextXAlignment.Left
	local task_ = Ui.label({
		Name = "Task",
		Text = "",
		Size = UDim2.new(1, -89, 0, 21),
		Position = UDim2.fromOffset(27, 31),
		Parent = frame,
	})
	task_.TextXAlignment = Enum.TextXAlignment.Left

	local back = Instance.new("Frame")
	back.Name = "BarBack"
	back.Size = UDim2.new(1, -181, 0, 13)
	back.Position = UDim2.fromOffset(27, 56)
	back.BackgroundColor3 = Ui.Colors.Well
	back.BorderSizePixel = 0
	back.Parent = frame
	Ui.well(back, 4)
	local bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.Size = UDim2.fromScale(0, 1)
	bar.BackgroundColor3 = READY_COLOR
	bar.BorderSizePixel = 0
	bar.Parent = back
	Ui.tube(bar, 3)
	local count = Ui.label({
		Name = "Count",
		Text = "",
		Size = UDim2.fromOffset(84, 19),
		Position = UDim2.new(1, -66, 0, 52),
		AnchorPoint = Vector2.new(1, 0),
		Color = Ui.Colors.Muted,
		Parent = frame,
	})

	local arrow = Ui.label({
		Name = "Arrow",
		Text = "▲",
		Size = UDim2.fromOffset(28, 28),
		Position = UDim2.new(1, -33, 0, 24),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Color = NEW_COLOR,
		Parent = frame,
	})
	local distance = Ui.label({
		Name = "Distance",
		Text = "",
		Size = UDim2.fromOffset(58, 19),
		Position = UDim2.new(1, -33, 0, 58),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Color = Ui.Colors.Muted,
		Parent = frame,
	})
	return {
		frame = frame,
		title = title,
		task = task_,
		arrow = arrow,
		distance = distance,
		bar = bar,
		count = count,
	}
end

-- "a,b,c" from the server, as a set.
local function ownedSet(name: string): { [string]: boolean }
	local set: { [string]: boolean } = {}
	local list = player:GetAttribute(name)
	if typeof(list) == "string" then
		for _, id in list:split(",") do
			set[id] = true
		end
	end
	return set
end

local function nextGoal(): Goals.Goal?
	local levels: { [string]: number } = {}
	for id in Config.Upgrades do
		local level = player:GetAttribute("Upgrade" .. id)
		levels[id] = if typeof(level) == "number" then level else 1
	end
	return Goals.next({
		Rebirths = Rebirths.of(player),
		Upgrades = levels,
		Pickaxes = ownedSet("OwnedPickaxes"),
		Building = ownedSet("OwnedPieces"),
		GateOpen = QuestController.isGateOpen(),
	})
end

-- Where a goal is sold, in words and on the map.
local function goalPlace(goal: Goals.Goal): (string, Vector3?)
	for _, shop in Shops do
		if shop.Id == goal.Place then
			return `at the {shop.DisplayName}`, placeNamed(shop.Id)
		end
	end
	if goal.Place == "Base" then
		local index = player:GetAttribute("PlotIndex")
		return "at your base", if typeof(index) == "number" then PlotSpots.center(index) else nil
	end
	return "behind the waterfall", placeNamed(goal.Place)
end

-- Folds the cards on a phone. The first one is a quest if there is any.
local function fold()
	local tag = moreTag
	if tag == nil then
		return
	end
	local others, ready = 0, false
	for i, row in rows do
		local filled = row.giver ~= nil or (row == goalRow and row.goal == true)
		row.frame.Visible = filled and (i == 1 or unfolded > 0)
		if filled and i > 1 then
			others += 1
			ready = ready or row.title.TextColor3 == READY_COLOR
		end
	end
	tag.Visible = others > 0
	tag.Text = if unfolded > 0 then "Show less" else `+{others} more`
	-- Green when one of the hidden cards is done, or can be bought.
	tag.BackgroundColor3 = if ready and unfolded == 0 then Ui.Colors.Good else Ui.Colors.Off
end

local function toggleFold()
	if unfolded > 0 then
		unfolded = 0
	elseif moreTag and moreTag.Visible then
		unfolded = os.clock()
		local now = unfolded
		task.delay(Config.Quests.UnfoldFor, function()
			if unfolded == now then
				unfolded = 0
				fold()
			end
		end)
	end
	fold()
end

-- Whether a card on the screen says "You can buy this!" right now.
function QuestController.saysBuy(): boolean
	local row = goalRow
	return row ~= nil and row.goal == true and row.frame.Visible and row.title.Text == CAN_BUY
end

-- Coins change all the time, so this row is filled in again and again.
local function refreshGoal()
	local row = goalRow
	if row == nil then
		return
	end
	local goal = nextGoal()
	row.frame.Visible = goal ~= nil
	row.goal = goal ~= nil
	if goal == nil then
		row.place = nil
		fold()
		return
	end
	local coins = player:GetAttribute("Coins")
	local have = if typeof(coins) == "number" then coins else 0
	local ready = have >= goal.Price
	local where, place = goalPlace(goal)
	row.title.Text = if ready then CAN_BUY else "Save up for"
	row.title.TextColor3 = if ready then READY_COLOR else Ui.Colors.Muted
	row.task.Text = if ready then `{goal.Name}, {where}` else goal.Name
	row.count.Text = `{Ui.shortNumber(math.min(have, goal.Price))} / {Ui.shortNumber(goal.Price)}`
	row.bar.Size = UDim2.fromScale(math.clamp(have / goal.Price, 0, 1), 1)
	row.place = if ready then place else nil -- mining is the way there until then
	fold()
end

local function refreshTracker()
	local index = 0
	local function show(giver: Quests.Giver, quest: Quests.Quest?, title: string, text: string, share: number)
		index += 1
		local row = rows[index]
		if row == nil then
			return
		end
		row.giver, row.quest = giver, quest
		row.place = nil -- looked up again in a moment
		row.title.Text = title
		row.task.Text = text
		row.count.Text = if quest then QuestController.progressText(quest) else ""
		row.bar.Size = UDim2.fromScale(share, 1)
		row.title.TextColor3 = if share >= 1 then READY_COLOR else NEW_COLOR
		row.frame.Visible = true
	end

	for _, giver in Quests.Givers do
		local status, quest = QuestController.status(giver)
		if quest and status == "Ready" then
			show(giver, quest, `Quest: {quest.Title}`, `Go back to {giver.Name}`, 1)
		elseif quest and status == "Working" then
			local share = (state.Active[quest.Id] or 0) / Quests.target(quest)
			show(giver, quest, `Quest: {quest.Title}`, taskText(quest), share)
		end
	end
	if index == 0 then
		-- Nothing to do: point to the next villager with a quest.
		for _, giver in Quests.Givers do
			if QuestController.status(giver) == "Offer" then
				show(giver, nil, "New quest", `Talk to {giver.Name} in the village`, 0)
				break
			end
		end
	end
	for _, row in rows do
		row.goal = false
	end
	for i = index + 1, #rows do
		rows[i].frame.Visible = false
		rows[i].giver, rows[i].quest, rows[i].place = nil, nil, nil
	end
	-- Not while the radio is still showing a new player around.
	goalRow = if Quests.radio(state) == nil then rows[index + 1] else nil
	refreshGoal()
	fold()
end

-- Turns each arrow toward its place, as seen from the camera.
local function pointArrows()
	local camera = Workspace.CurrentCamera
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	for _, row in rows do
		local place = row.place
		if place and root and root:IsA("BasePart") and not Planet.sameWorld(place, root.Position) then
			place = nil -- no walking there from the planet
		end
		local pointing = camera ~= nil and place ~= nil and root ~= nil and root:IsA("BasePart")
		row.arrow.Visible = pointing
		row.distance.Visible = pointing
		if pointing and camera and place and root and root:IsA("BasePart") then
			local away = (place - root.Position) * Vector3.new(1, 0, 1)
			local right = camera.CFrame.RightVector
			local x = away:Dot(right)
			-- Level with the ground, so it also works when looking straight down.
			local ahead = -right:Cross(Vector3.yAxis)
			row.arrow.Rotation = math.deg(math.atan2(x, away:Dot(ahead)))
			row.distance.Text = `{math.floor(away.Magnitude / 5 + 0.5) * 5} m`
		end
	end
end

local function findPlaces()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local guide: Vector3? = nil
	for _, row in rows do
		local giver = row.giver
		if giver and root and root:IsA("BasePart") then
			local place, isMeteor = placeFor(giver, row.quest, root.Position)
			row.place = place
			if row.quest and row.quest.Radio and not isMeteor then
				guide = place
			end
			if row.quest and not isReady(row.quest) then
				row.task.Text = taskText(row.quest) -- the Coins still needed change all the time
			end
		end
	end
	refreshGoal()
	-- For a new player the guide trail goes the same way as the arrow.
	MiningController.setGuide(guide)
end

local function buildTracker()
	local list = Instance.new("Frame")
	list.Name = "QuestTracker"
	-- On phones it sits high, clear of the thumb stick. On computers it sits lower,
	-- clear of the chat window.
	local phone = Ui.isPhone()
	-- On a phone held upright it goes under the top bar and the messages.
	TopBar.onPlaced(function(_, narrow)
		local tall = Ui.getScreen().AbsoluteSize.Y / Ui.getScale()
		list.Position = if not phone
			then UDim2.new(0, 12, 0.45, 0)
			else UDim2.fromOffset(12, if narrow and tall > 700 then 230 else 60)
	end)
	list.Size = UDim2.fromOffset(if phone then 310 else 340, ROW_HEIGHT * Config.Quests.MaxActive + 12)
	list.BackgroundTransparency = 1
	list.Parent = Ui.getPlayScreen()
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	for i = 1, Config.Quests.MaxActive do
		table.insert(rows, makeRow(list, i))
	end
	if phone then
		local tag = Ui.button({
			Name = "More",
			Text = "",
			Size = UDim2.fromOffset(110, 36),
			Color = Ui.Colors.Off,
			Parent = list,
		})
		tag.LayoutOrder = Config.Quests.MaxActive + 1
		tag.Visible = false
		tag.Activated:Connect(toggleFold)
		moreTag = tag
	end
end

-- Celebrates the quests that were paid since `before`. `coins` is what a daily quest paid then.
local function celebrate(before: Quests.State, coins: number)
	for id in before.Active do
		local quest = if state.Active[id] == nil then Quests.get(id) else nil
		if quest == nil or not (state.Done[id] or Quests.isDaily(quest)) then
			continue
		end
		local kicker = "Quest complete!"
		for _, giver in Quests.Givers do
			if giver.Line[#giver.Line] == quest then
				kicker = `{giver.Name}'s story complete!`
			end
		end
		Moments.reward(kicker, quest.Title, Quests.describeReward(quest, coins))
	end
end

function QuestController.init()
	read()
	buildTracker()

	local function refresh()
		local before, coins = state, dailyCoins
		read()
		celebrate(before, coins)
		refreshTracker()
		refreshMarkers()
		findPlaces()
		for _, callback in changed do
			callback()
		end
	end
	player:GetAttributeChangedSignal("Quests"):Connect(refresh)
	Ui.onFocus(refreshMarkers)
	refresh()

	CollectionService:GetInstanceAddedSignal("Villager"):Connect(addMarker)
	CollectionService:GetInstanceRemovedSignal("Villager"):Connect(removeMarker)
	for _, model in CollectionService:GetTagged("Villager") do
		addMarker(model)
	end

	local sinceLook = 0
	local day = Quests.today()
	RunService.Heartbeat:Connect(function(dt)
		sinceLook += dt
		if sinceLook >= LOOK_EVERY then
			sinceLook = 0
			findPlaces()
			if Quests.today() ~= day then
				day = Quests.today() -- new daily quests
				refresh()
			end
		end
		pointArrows()
		-- Markers bob gently.
		local bob = MARKER_HEIGHT + math.sin(os.clock() * 2.4) * 0.18
		for _, marker in markers do
			if marker.board.Enabled then
				marker.board.StudsOffsetWorldSpace = Vector3.new(0, bob, 0)
			end
		end
	end)
end

return QuestController
