--!strict
--[[
	QuestService: the villagers' quests.

	- Other services report what players do with QuestService.count(). Only the
	  server counts, so a client can't claim progress it didn't make.
	- Quest (RemoteFunction): the client asks to accept or hand in. The server
	  works out which quest that villager is on, and checks the player is standing
	  there and the goal is met. The client never names a quest or a reward.
	- Radio quests start, and most also pay, by themselves (see settleRadio).
	- Visit goals: the server looks where players are once in a while.
	- Copies quest progress to the "Quests" attribute for the player's screen, and
	  shows titles over players' heads.
]]

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Film = require(ReplicatedStorage.Shared.Film)
local Quests = require(ReplicatedStorage.Shared.Quests)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local CosmeticService = require(script.Parent.CosmeticService)
local DataService = require(script.Parent.DataService)
local StationService = require(script.Parent.StationService)
local EarthShape = require(script.Parent.Parent.World.EarthShape)
local RebirthCave = require(script.Parent.Parent.World.RebirthCave)

local QuestService = {}

local TITLE_NAME = "QuestTitle"
local VISIT_CHECK = 0.5 -- seconds between looking who has found their place

-- Quests a player has been told are finished, so they're told once.
local told: { [Player]: { [string]: boolean } } = {}

-- Players whose radio quest is about to pay or start.
local settling: { [Player]: boolean } = {}

local function stationOf(giverId: string): string
	return "Giver" .. giverId
end

-- Adds to every quest the player is on that counts this. Call it before
-- DataService.sync, which sends the new numbers to the player.
function QuestService.count(data: DataService.PlayerData, goal: Quests.Goal, amount: number)
	local active = data.Quests.Active
	for id, counted in active do
		local quest = Quests.get(id)
		if quest and quest.Goal == goal then
			active[id] = math.min(counted + amount, Quests.target(quest))
		end
	end
end

-- Which pieces of the rocket pad a player has earned: villager id -> true. Each
-- comes from finishing that villager's story.
function QuestService.padPieces(player: Player): { [string]: boolean }
	local data = DataService.getData(player)
	local pieces: { [string]: boolean } = {}
	for _, giver in Quests.Givers do
		if data and Quests.isLineDone(giver, data.Quests.Done) then
			pieces[giver.Id] = true
		end
	end
	return pieces
end

local function isReady(quest: Quests.Quest, data: DataService.PlayerData): boolean
	local counted = data.Quests.Active[quest.Id]
	return counted ~= nil and Quests.progress(quest, counted, data.OwnedPickaxes, data.Upgrades) >= Quests.target(quest)
end

local settleRadio: (player: Player) -> ()

-- Copies progress to the player's screen, and says so when a quest is finished.
local function publish(player: Player, data: DataService.PlayerData)
	local active: Quests.Active = {}
	local known = told[player] or {}
	told[player] = known
	for id, counted in data.Quests.Active do
		local quest = Quests.get(id)
		if quest == nil then
			continue -- taken out of the game for now. The save keeps it.
		end
		active[id] = Quests.progress(quest, counted, data.OwnedPickaxes, data.Upgrades)
		if not known[id] and quest.Radio ~= "Both" and isReady(quest, data) then
			known[id] = true
			Remotes.get().Notify:FireClient(player, `Quest done: {quest.Title}! Go back for your reward.`, "good")
		end
	end
	-- A short wait, so the last one can sink in before the next one starts.
	local _, radio = Quests.radio(data.Quests)
	if radio and not settling[player] then
		if data.Quests.Active[radio.Id] == nil or (radio.Radio == "Both" and isReady(radio, data)) then
			settling[player] = true
			task.delay(Config.FirstSteps.RadioDelay, settleRadio, player)
		end
	end
	player:SetAttribute(
		"Quests",
		HttpService:JSONEncode({
			Done = data.Quests.Done,
			Active = active,
			Daily = data.Quests.Daily,
			DailyCoins = Quests.dailyCoins(
				data.Upgrades,
				data.Building,
				data.Quests.Done,
				data.Rebirths,
				data.Book.Pages
			),
		})
	)
end

-- Titles ------------------------------------------------------------------------

local function showTitle(player: Player)
	local data = DataService.getData(player)
	local head = player.Character and player.Character:FindFirstChild("Head")
	if data == nil or head == nil then
		return
	end
	local old = head:FindFirstChild(TITLE_NAME)
	if old then
		old:Destroy()
	end
	if data.Quests.Title == "" then
		return
	end
	local board = Instance.new("BillboardGui")
	board.Name = TITLE_NAME
	board.Size = UDim2.fromScale(6, 0.8) -- in studs, so it shrinks with distance
	board.StudsOffsetWorldSpace = Vector3.new(0, 2.9, 0) -- above Roblox's own name tag
	board.MaxDistance = Config.Quests.TitleDistance
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.FontFace = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold)
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 208, 110)
	label.TextStrokeTransparency = 0.4
	label.Text = data.Quests.Title
	label.Parent = board
	board.Parent = head
end

-- Gives a title and shows it over the player's head. Call it before DataService.sync.
function QuestService.giveTitle(player: Player, data: DataService.PlayerData, title: string)
	data.Quests.Title = title
	showTitle(player)
end

-- Accepting and handing in ---------------------------------------------------------

local function accept(data: DataService.PlayerData, giver: Quests.Giver, quest: Quests.Quest): (boolean, string)
	if data.Quests.Active[quest.Id] then
		return false, "You're already on this quest."
	end
	if not Quests.isOpen(giver, data.Quests.Done) then
		return false, `{giver.Name} has nothing for you yet.`
	end
	if Quests.countActive(data.Quests.Active) >= Config.Quests.MaxActive then
		return false, `You can only do {Config.Quests.MaxActive} quests at once. Finish one first.`
	end
	data.Quests.Active[quest.Id] = 0
	return true, `New quest: {quest.Title}`
end

local function handIn(
	player: Player,
	data: DataService.PlayerData,
	giver: Quests.Giver,
	quest: Quests.Quest
): (boolean, string)
	if not isReady(quest, data) then
		return false, "That quest isn't finished yet."
	end
	local numbers = Quests.numbers(quest)
	local dailyCoins = Quests.dailyCoins(data.Upgrades, data.Building, data.Quests.Done, data.Rebirths, data.Book.Pages)
	local coins = numbers.Coins or 0
	data.Quests.Active[quest.Id] = nil
	if Quests.isDaily(quest) then
		coins = dailyCoins
		CosmeticService.dailyDone(data, giver.Id, Quests.today())
		data.Quests.Daily[giver.Id] = Quests.today()
		local known = told[player]
		if known then
			known[quest.Id] = nil -- it comes back another day
		end
	else
		data.Quests.Done[quest.Id] = true
	end
	data.Coins += coins
	data.Stats.CoinsEarned += coins
	if numbers.Title then
		QuestService.giveTitle(player, data, numbers.Title)
	end
	return true, `You got {Quests.describeReward(quest, dailyCoins)}!`
end

-- Pays for a radio quest that is finished and starts the next one. The server
-- does this by itself; no client asks for it.
function settleRadio(player: Player)
	settling[player] = nil
	local data = DataService.getData(player)
	if data == nil then
		return
	end
	local changed = false
	local giver, quest = Quests.radio(data.Quests)
	if giver and quest and quest.Radio == "Both" and isReady(quest, data) then
		handIn(player, data, giver, quest) -- the player's screen shows the reward (QuestController)
		changed = true
		giver, quest = Quests.radio(data.Quests)
	end
	if quest and data.Quests.Active[quest.Id] == nil then
		data.Quests.Active[quest.Id] = 0
		changed = true
	end
	if changed then
		DataService.sync(player)
	end
end

local function onQuest(player: Player, action: unknown, giverId: unknown): (boolean, string)
	local giver = if typeof(giverId) == "string" then Quests.giver(giverId) else nil
	if giver == nil or (action ~= "Accept" and action ~= "HandIn") then
		return false, "That can't be done."
	end
	local data = DataService.getData(player)
	if data == nil then
		return false, "Your data is still loading."
	end
	if not StationService.isNear(player, stationOf(giver.Id)) then
		return false, `Walk up to {giver.Name} first.`
	end
	local quest = Quests.current(giver, data.Quests)
	if quest == nil then
		return false, `{giver.Name} has no more quests for now.`
	end
	local ok, message
	if action == "Accept" then
		ok, message = accept(data, giver, quest)
	else
		ok, message = handIn(player, data, giver, quest)
	end
	if ok then
		DataService.sync(player)
	end
	return ok, message
end

-- ----------------------------------------------------------------------------------

-- Where Visit goals lead, by name, and how near counts as being there.
local places: { [string]: { Middle: Vector3, Reach: number } } = {}

-- Visit goals.
local function checkVisits(player: Player)
	local data = DataService.getData(player)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if data == nil or root == nil or not root:IsA("BasePart") or Film.isOn() then -- the trailer moves you around
		return
	end
	local found = false
	for id, counted in data.Quests.Active do
		local quest = Quests.get(id)
		local place = if quest and quest.Goal == "Visit" and counted < 1 then places[quest.Place or ""] else nil
		if place then
			local away = (root.Position - place.Middle) * Vector3.new(1, 0, 1)
			if away.Magnitude <= place.Reach then
				data.Quests.Active[id] = 1
				found = true
			end
		end
	end
	if found then
		DataService.sync(player)
	end
end

-- Tells every client where something is, for the quest arrow. Parts far away may
-- not be loaded on a client, so it can't look for itself.
local function publishPlace(name: string, position: Vector3)
	Workspace:SetAttribute("Place" .. name, position)
end

function QuestService.init()
	for name, site in EarthShape.Sites do
		local middle = Vector3.new(site.Spot.x, 0, site.Spot.z)
		places[name] = { Middle = middle, Reach = Config.Quests.VisitDistance }
		publishPlace(name, middle)
	end
	-- The arrow only leads to the waterfall. The cave behind it is for players to find.
	places.RebirthCave = { Middle = RebirthCave.middle(), Reach = EarthShape.Cave.Reach }
	publishPlace("RebirthCave", RebirthCave.mouth())
	for _, counter in CollectionService:GetTagged("ShopStation") do
		local id = counter:GetAttribute("Station")
		if typeof(id) == "string" and counter:IsA("BasePart") then
			publishPlace(id, counter.Position)
		end
	end
	for _, marker in CollectionService:GetTagged("VillagerSpot") do
		local id = marker:GetAttribute("Giver")
		local giver = if typeof(id) == "string" then Quests.giver(id) else nil
		if giver and marker:IsA("BasePart") then
			-- The Talk button itself is made on each device (see TalkController).
			StationService.register(stationOf(giver.Id), marker)
			publishPlace(stationOf(giver.Id), marker.Position)
		end
	end

	Remotes.get().Quest.OnServerInvoke = onQuest

	DataService.onSync(publish)
	DataService.onLoaded(function(player)
		DataService.sync(player) -- in case they loaded before this service started
		showTitle(player)
	end)

	local function onPlayerAdded(player: Player)
		player.CharacterAdded:Connect(function(character)
			character:WaitForChild("Head", 5)
			showTitle(player)
		end)
	end
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player)
		told[player] = nil
		settling[player] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(VISIT_CHECK)
			for _, player in Players:GetPlayers() do
				checkVisits(player)
			end
		end
	end)
end

return QuestService
