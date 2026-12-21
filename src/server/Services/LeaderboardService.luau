--!strict
--[[
	LeaderboardService: the all-time leaderboards in the village square.

	Each board ranks one saved stat (Config.Leaderboards) across every server.
	Scores live in an OrderedDataStore, which is a sorted copy: the real numbers
	stay in the player's save, so nothing here can harm a save.

	- Scores are saved every few minutes and when a player leaves, and only if
	  they changed, to stay well inside Roblox's request limits.
	- Boards are loaded every couple of minutes, then redrawn more often with the
	  live scores of the players in this server.
	- If Roblox's data service is down or switched off in Studio, the boards
	  still show the players in this server.
]]

local CollectionService = game:GetService("CollectionService")
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserService = game:GetService("UserService")

local Config = require(ReplicatedStorage.Shared.Config)
local DataService = require(script.Parent.DataService)
local SaveSlots = require(script.Parent.Parent.SaveSlots)
local WorldParts = require(script.Parent.Parent.World.WorldParts)

local LeaderboardService = {}

type Row = { rank: TextLabel, name: TextLabel, score: TextLabel }
type Entry = { userId: number, score: number }
type Board = {
	stat: string,
	store: OrderedDataStore?,
	saved: { [number]: number }, -- userId -> the score last written by this server
	loaded: { [number]: number }, -- userId -> score, from the last load
	screens: { { Row } },
}

local STORE_PREFIX = "Leaderboard_v1_"
local CLOSE_TIMEOUT = 20 -- seconds a closing server waits for the last scores to save

local boards: { Board } = {}
local names: { [number]: string } = {}
local saving = 0 -- scores being written right now

local TEXT = Color3.fromRGB(255, 246, 226)
local RANK_COLORS = {
	Color3.fromRGB(255, 208, 80),
	Color3.fromRGB(214, 222, 232),
	Color3.fromRGB(226, 154, 98),
}

-- 1234567 -> "1.23M", so long scores fit on the board.
local function shortNumber(n: number): string
	for _, unit in { { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } } do
		local size, suffix = unit[1] :: number, unit[2] :: string
		if n >= size then
			return string.format("%.2f", math.floor(n / size * 100) / 100):gsub("%.?0+$", "") .. suffix
		end
	end
	return tostring(math.floor(n))
end

-- A player's best over all their save slots.
local function statOf(data: DataService.PlayerData, stat: string): number
	return SaveSlots.best(data :: any, stat)
end

-- Saving -----------------------------------------------------------------------------

local function saveScore(board: Board, userId: number, score: number)
	local store = board.store
	-- Studio's fake test players have ids below 1. Keep them off the real boards.
	if store == nil or userId < 1 or score < 1 or board.saved[userId] == score then
		return
	end
	saving += 1
	local ok, problem = pcall(function()
		store:SetAsync(tostring(userId), score)
	end)
	saving -= 1
	if ok then
		board.saved[userId] = score
	else
		warn(`[Leaderboards] Could not save a {board.stat} score: {problem}`)
	end
end

local function saveAll(userId: number, data: DataService.PlayerData)
	for _, board in boards do
		-- Read the score now: the save may close while an earlier one is written.
		task.spawn(saveScore, board, userId, statOf(data, board.stat))
	end
end

-- Loading ----------------------------------------------------------------------------

local function loadBoard(board: Board)
	local store = board.store
	if store == nil then
		return
	end
	local ok, result = pcall(function(): { { key: string, value: number } }
		return store:GetSortedAsync(false, Config.Leaderboards.Size):GetCurrentPage() :: any
	end)
	if not ok then
		warn(`[Leaderboards] Could not load {board.stat}: {result}`)
		return -- keep showing the last scores
	end
	local loaded: { [number]: number } = {}
	for _, item in result do
		local userId = tonumber(item.key)
		if userId then
			loaded[userId] = item.value
		end
	end
	board.loaded = loaded
end

local function loadNames()
	local missing: { number } = {}
	for _, board in boards do
		for userId in board.loaded do
			if names[userId] == nil and not table.find(missing, userId) then
				table.insert(missing, userId)
			end
		end
	end
	if #missing == 0 then
		return
	end
	local ok, infos = pcall(function()
		return UserService:GetUserInfosByUserIdsAsync(missing)
	end)
	if ok then
		for _, info in infos :: { any } do
			names[info.Id] = info.DisplayName
		end
	end
end

-- Drawing -----------------------------------------------------------------------------

local function buildScreen(panel: BasePart, config: Config.LeaderboardConfig, face: Enum.NormalId): { Row }
	local gui = WorldParts.surfaceScreen(panel, "Scores" .. face.Name, face)
	gui.LightInfluence = 0.2
	gui.MaxDistance = 130
	local font = Enum.Font.FredokaOne
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.fromScale(1, 0.155)
	header.BackgroundColor3 = config.Color
	header.BorderSizePixel = 0
	header.Parent = gui
	WorldParts.screenText(
		header,
		"Title",
		config.Title,
		UDim2.fromScale(0.05, 0.15),
		UDim2.fromScale(0.9, 0.7),
		TEXT,
		font
	)

	local rows: { Row } = {}
	local count = Config.Leaderboards.Size
	local height = 0.8 / count
	for i = 1, count do
		local y = 0.175 + (i - 1) * height
		if i % 2 == 1 then
			local stripe = Instance.new("Frame")
			stripe.Name = "Stripe"
			stripe.Position = UDim2.fromScale(0.03, y)
			stripe.Size = UDim2.fromScale(0.94, height)
			stripe.BackgroundColor3 = Color3.new(1, 1, 1)
			stripe.BackgroundTransparency = 0.93
			stripe.BorderSizePixel = 0
			stripe.Parent = gui
		end
		local color = RANK_COLORS[i] or TEXT
		local function text(name: string, x: number, width: number, align: Enum.TextXAlignment): TextLabel
			local label = WorldParts.screenText(
				gui,
				name,
				"",
				UDim2.fromScale(x, y + height * 0.14),
				UDim2.fromScale(width, height * 0.72),
				color,
				font
			)
			label.TextXAlignment = align
			return label
		end
		rows[i] = {
			rank = text("Rank", 0.05, 0.1, Enum.TextXAlignment.Left),
			name = text("Name", 0.17, 0.5, Enum.TextXAlignment.Left),
			score = text("Score", 0.69, 0.26, Enum.TextXAlignment.Right),
		}
		rows[i].rank.Text = tostring(i)
	end
	return rows
end

local function draw(board: Board)
	-- Start from the saved scores, then use live ones for players who are here.
	local scores = table.clone(board.loaded)
	for _, player in Players:GetPlayers() do
		local data = DataService.getData(player)
		if data then
			names[player.UserId] = player.DisplayName
			scores[player.UserId] = math.max(scores[player.UserId] or 0, statOf(data, board.stat))
		end
	end
	local entries: { Entry } = {}
	for userId, score in scores do
		if score > 0 then
			table.insert(entries, { userId = userId, score = score })
		end
	end
	table.sort(entries, function(a: Entry, b: Entry)
		if a.score ~= b.score then
			return a.score > b.score
		end
		return a.userId < b.userId
	end)
	for _, rows in board.screens do
		for i, row in rows do
			local entry = entries[i]
			row.name.Text = if entry then names[entry.userId] or "Player" else "-"
			row.score.Text = if entry then shortNumber(entry.score) else ""
		end
	end
end

-- ----------------------------------------------------------------------------------------

function LeaderboardService.init()
	for _, config in Config.Leaderboards.Boards do
		local ok, store = pcall(function()
			return DataStoreService:GetOrderedDataStore(STORE_PREFIX .. config.Stat)
		end)
		local board: Board = {
			stat = config.Stat,
			store = if ok then store else nil,
			saved = {},
			loaded = {},
			screens = {},
		}
		for _, panel in CollectionService:GetTagged("LeaderboardPanel") do
			if panel:IsA("BasePart") and panel:GetAttribute("Stat") == config.Stat then
				for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
					table.insert(board.screens, buildScreen(panel, config, face))
				end
			end
		end
		table.insert(boards, board)
	end

	DataService.onLeaving(function(player, data)
		saveAll(player.UserId, data)
	end)
	Players.PlayerRemoving:Connect(function(player)
		-- Another server may save a newer score next, so forget this one.
		task.delay(CLOSE_TIMEOUT, function()
			if Players:GetPlayerByUserId(player.UserId) == nil then
				for _, board in boards do
					board.saved[player.UserId] = nil
				end
			end
		end)
	end)

	-- Give the last scores a moment to save when the server closes.
	game:BindToClose(function()
		local started = os.clock()
		task.wait(1) -- lets the leaving players' saves start
		while saving > 0 and os.clock() - started < CLOSE_TIMEOUT do
			task.wait(0.1)
		end
	end)

	task.spawn(function()
		while true do
			for _, board in boards do
				loadBoard(board)
			end
			loadNames()
			task.wait(Config.Leaderboards.RefreshTime)
		end
	end)
	task.spawn(function()
		while true do
			for _, board in boards do
				draw(board)
			end
			task.wait(Config.Leaderboards.RedrawTime)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(Config.Leaderboards.SaveTime)
			for _, player in Players:GetPlayers() do
				local data = DataService.getData(player)
				if data then
					saveAll(player.UserId, data)
				end
			end
		end
	end)
end

return LeaderboardService
