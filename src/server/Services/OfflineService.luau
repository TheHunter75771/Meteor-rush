--!strict
--[[
	OfflineService: Coins the refinery makes while a player is away.

	- While someone plays, their save notes the time every so often, and once more
	  when they leave. The next time they join, the gap is how long they were away.
	- What they earned waits in the save until they collect it (the Claim remote),
	  so closing the game early never loses it.
	- Ore in the silos isn't used up. It waits, and pays as usual.
	- Only the server's clock counts. The client never says how long it was gone.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Drones = require(ReplicatedStorage.Shared.Drones)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local RefineryService = require(script.Parent.RefineryService)

local OfflineService = {}

local SPEED = if RunService:IsStudio() then Config.Offline.StudioSpeed else 1

-- Saves whose time away has been worked out. Until then LastSeen must stay as it
-- is, or leaving right after joining would lose that time.
local settled: { [Player]: DataService.PlayerData } = {}

-- Minutes of refinery income a player gets for each hour away. Anything that
-- raises offline earnings belongs here.
function OfflineService.minutesPerHour(data: DataService.PlayerData): number
	return Config.Offline.MinutesPerHour + Drones.count(data.Rebirths) * Config.Drones.OfflineMinutes
end

-- Coins for being away this many seconds.
local function earned(player: Player, data: DataService.PlayerData, away: number): number
	if away < Config.Offline.MinAway * 60 then
		return 0
	end
	local hours = math.min(away / 3600, Config.Offline.MaxHours)
	return RefineryService.incomeCoins(player, data, hours * OfflineService.minutesPerHour(data))
end

local function onLoaded(player: Player)
	local data = DataService.getData(player)
	if data == nil then
		return
	end
	local joined = os.time()
	task.wait(Config.Offline.SettleTime)
	if DataService.getData(player) ~= data or settled[player] == data then
		return -- they left, or opened another save
	end
	local offline = data.Offline
	-- A new player, or a save from before offline earnings, starts counting now.
	local away = if offline.LastSeen > 0 then math.max(0, joined - offline.LastSeen) * SPEED else 0
	offline.LastSeen = os.time()
	settled[player] = data
	local coins = earned(player, data, away)
	if coins > 0 then
		offline.Pending += coins
		player:SetAttribute("OfflineSeconds", away)
	end
	DataService.sync(player)
end

-- Pays out what is waiting. Never waits, so it can't be paid twice.
local function collect(player: Player): (boolean, string)
	local data = DataService.getData(player)
	if data == nil then
		return false, "Your data is still loading."
	end
	local coins = data.Offline.Pending
	if coins <= 0 then
		return false, "There is nothing to collect."
	end
	data.Offline.Pending = 0
	data.Coins += coins
	data.Stats.CoinsEarned += coins
	DataService.sync(player)
	return true, "Collected!"
end

function OfflineService.init()
	Remotes.get().Claim.OnServerInvoke = function(player: Player, what: unknown): (boolean, string)
		if what == "Offline" then
			return collect(player)
		end
		return false, "That can't be collected."
	end

	DataService.onSync(function(player, data)
		player:SetAttribute("OfflineCoins", data.Offline.Pending)
	end)
	DataService.onLoaded(onLoaded)
	DataService.onLeaving(function(player, data)
		if settled[player] == data then
			data.Offline.LastSeen = os.time()
		end
		settled[player] = nil
	end)

	-- In case a server stops without saying goodbye.
	task.spawn(function()
		while true do
			task.wait(Config.Offline.SaveTime)
			for _, player in Players:GetPlayers() do
				local data = DataService.getData(player)
				if data and settled[player] == data then
					data.Offline.LastSeen = os.time()
				end
			end
		end
	end)
end

return OfflineService
